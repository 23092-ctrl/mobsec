import 'learning_path.dart';
import 'placement.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Bayesian Knowledge Tracing for one skill (Corbett & Anderson): the probability that the
/// learner has mastered it, updated by each piece of evidence.
class Bkt {
  static const pInit = 0.1, pLearn = 0.15, pSlip = 0.1, pGuess = 0.2;
  double pKnown;
  int observations;
  Bkt([this.pKnown = pInit, this.observations = 0]);

  /// One observation: `correct` (a lab solved) or not (a wrong flag). `weight` < 1 for weaker
  /// evidence, such as a lab solved after hints.
  void observe(bool correct, {double weight = 1.0}) {
    final k = pKnown;
    final posterior = correct
        ? k * (1 - pSlip) / (k * (1 - pSlip) + (1 - k) * pGuess)
        : k * pSlip / (k * pSlip + (1 - k) * (1 - pGuess));
    final mixed = k + weight * (posterior - k);
    // The learning step follows a solved lab, the practice opportunity. A wrong flag is evidence
    // inside the same lab, not a new opportunity: applying the step to it made one wrong flag
    // raise the estimate (10% → 20%) and "wrong, then solved" beat a clean solve.
    pKnown = correct ? mixed + (1 - mixed) * pLearn : mixed;
    observations++;
  }

  /// Too little evidence to trust the estimate.
  bool get uncertain => observations < 3;

  Map<String, dynamic> toJson() => {'p': pKnown, 'n': observations};
  static Bkt fromJson(Map<String, dynamic> j) => Bkt((j['p'] as num).toDouble(), j['n'] as int);
}

class CurrentLab {
  final String id, title, status, mode;
  final int port;
  const CurrentLab(this.id, this.title, this.status, this.port, this.mode);
}

class ProgressSummary {
  final int solved;
  final String weakest, nextId, nextTitle;
  const ProgressSummary(this.solved, this.weakest, this.nextId, this.nextTitle);
}

/// What the learner did, on this device only (no account): solved labs, attempts, hints,
/// lessons read, skill estimates, achievements.
class Progress extends ChangeNotifier {
  Progress._();
  static final instance = Progress._();

  /// Every skill a lab trains (labs.json); one missing here would never be tracked.
  static const skills = [
    'linux', 'permissions', 'crypto', 'passwords', 'logs', 'web', 'http', 'sqli', 'networking', 'forensics',
    'privesc', 'programming', 'reversing', 'mobile', 'containers', 'malware', 'osint', 'soc', 'detection',
  ];

  final Map<String, Bkt> skill = {for (final s in skills) s: Bkt()};
  final Map<String, int> solvedAt = {}; // lab id → epoch ms
  final Map<String, int> wrong = {}; // lab id → wrong flags
  final Map<String, int> hints = {}; // lab id → hints opened
  final Set<String> lessons = {};
  final Set<String> achievements = {};
  CurrentLab? currentLab;

  /// A random identifier made on first use for this install (never a hardware or account id),
  /// written into learning receipts so two receipts from the same install can be matched.
  String installId = '';

  /// Labs in catalogue order (set by the lab manager): id, title, skills, level.
  List<(String, String, List<String>, int)> catalogue = [];

  /// The learning path (assets/mobsec/curriculum.json), loaded with the labs.
  LearningPath? path;

  /// What the path reads from this progress (no extra storage: existing data works as is).
  Evidence get evidence => Evidence(solvedAt: solvedAt, hints: hints, wrong: wrong, lessons: lessons,
      assessed: path == null ? const {} : assessedUnits(path!, placement),
      placementLevels: placement?.levels ?? const {},
      cases: cases, reflections: reflections, stageOk: stageOk, stageWrong: stageWrong, stageCount: stageCount);

  /// Unguided cases of the catalogue (lab → mixed?) and their checkpoint counts (set by the lab manager).
  Map<String, bool> cases = {};
  Map<String, int> stageCount = {};

  /// Answers to the questions after an unguided solve: lab → question → right? Given once,
  /// before the debrief (a skipped set is stored as all wrong).
  final Map<String, Map<String, bool>> reflections = {};
  /// Checkpoints of mixed investigations: solved checkpoint ids and wrong answers per lab.
  final Map<String, Set<String>> stageOk = {};
  final Map<String, int> stageWrong = {};

  Future<void> reflect(String lab, Map<String, bool> answers) async {
    reflections[lab] = Map.of(answers);
    await _save();
  }

  Future<void> checkpoint(String lab, String stage, bool ok) async {
    if (ok) {
      (stageOk[lab] ??= {}).add(stage);
    } else {
      stageWrong[lab] = (stageWrong[lab] ?? 0) + 1;
    }
    await _save();
  }

  /// The last placement test (null if never taken). Retaking replaces it and nothing else.
  PlacementResult? placement;

  Future<void> savePlacement(PlacementResult r) async {
    placement = r;
    await _save();
  }

  /// The next step on the path, with its reason; null before the curriculum is loaded.
  Step? nextStep() => path?.next(evidence, DateTime.now(), labTitle: (id) => titleOf?.call(id) ?? catalogue.where((c) => c.$1 == id).firstOrNull?.$2 ?? id);

  /// How the app names a lab to the learner (a case stays neutral until solved); set by the lab manager.
  String Function(String lab)? titleOf;

  late File _file;

  Future<void> load() async {
    final dir = await getApplicationSupportDirectory();
    _file = File(p.join(dir.path, 'mobsec', 'progress.json'));
    if (!await _file.exists()) {
      installId = _newInstallId();
      await _save();
      return;
    }
    try {
      final j = jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
      (j['skills'] as Map<String, dynamic>? ?? {}).forEach((k, v) => skill[k] = Bkt.fromJson(v as Map<String, dynamic>));
      (j['solved'] as Map<String, dynamic>? ?? {}).forEach((k, v) => solvedAt[k] = v as int);
      (j['wrong'] as Map<String, dynamic>? ?? {}).forEach((k, v) => wrong[k] = v as int);
      (j['hints'] as Map<String, dynamic>? ?? {}).forEach((k, v) => hints[k] = v as int);
      lessons.addAll((j['lessons'] as List? ?? []).cast<String>());
      achievements.addAll((j['achievements'] as List? ?? []).cast<String>());
      installId = j['install_id'] as String? ?? '';
      placement = PlacementResult.fromJson(j['placement']);
      (j['reflections'] as Map<String, dynamic>? ?? {}).forEach((k, v) => reflections[k] = (v as Map).cast<String, bool>());
      (j['stage_ok'] as Map<String, dynamic>? ?? {}).forEach((k, v) => stageOk[k] = (v as List).cast<String>().toSet());
      (j['stage_wrong'] as Map<String, dynamic>? ?? {}).forEach((k, v) => stageWrong[k] = v as int);
    } catch (_) {}
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(installId)) {
      installId = _newInstallId();
      await _save();
    }
    // Screens built before the file was read (the Labs list, whose case names depend on what
    // is solved) must rebuild now.
    notifyListeners();
  }

  static String _newInstallId() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> _save() async {
    await _file.parent.create(recursive: true);
    await _file.writeAsString(jsonEncode({
      'skills': skill.map((k, v) => MapEntry(k, v.toJson())),
      'solved': solvedAt,
      'wrong': wrong,
      'hints': hints,
      'lessons': lessons.toList(),
      'achievements': achievements.toList(),
      'install_id': installId,
      if (placement != null) 'placement': placement!.toJson(),
      if (reflections.isNotEmpty) 'reflections': reflections,
      if (stageOk.isNotEmpty) 'stage_ok': stageOk.map((k, v) => MapEntry(k, v.toList())),
      if (stageWrong.isNotEmpty) 'stage_wrong': stageWrong,
    }));
    notifyListeners();
  }

  Future<void> wrongFlag(String lab, List<String> labSkills) async {
    wrong[lab] = (wrong[lab] ?? 0) + 1;
    for (final s in labSkills) {
      skill[s]?.observe(false, weight: 0.5);
    }
    await _save();
  }

  Future<void> hintUsed(String lab) async {
    hints[lab] = (hints[lab] ?? 0) + 1;
    await _save();
  }

  /// A solved lab is strong evidence, weaker when hints were needed.
  Future<List<String>> solved(String lab, List<String> labSkills, {required String mode}) async {
    final first = !solvedAt.containsKey(lab);
    solvedAt[lab] = DateTime.now().millisecondsSinceEpoch;
    if (first) {
      final w = max(0.4, 1.0 - 0.25 * (hints[lab] ?? 0));
      for (final s in labSkills) {
        skill[s]?.observe(true, weight: w);
      }
    }
    final newly = <String>[];
    void award(String a) {
      if (achievements.add(a)) newly.add(a);
    }

    award('first_lab');
    if (mode == 'unguided') award('first_unguided');
    if (solvedAt.length >= 5) award('five_labs');
    if ((hints[lab] ?? 0) == 0 && (wrong[lab] ?? 0) == 0) award('clean_solve');
    await _save();
    return newly;
  }

  Future<void> lessonRead(String id) async {
    if (lessons.add(id)) {
      if (lessons.length == 1) achievements.add('first_lesson');
      await _save();
    }
  }

  /// The weakest skill (lowest mastery among skills with labs left), and the next unsolved lab
  /// that trains it, easiest first.
  ProgressSummary summary() {
    if (catalogue.every((c) => solvedAt.containsKey(c.$1))) return ProgressSummary(solvedAt.length, 'none', 'none', 'All labs solved');
    // Ties (a new learner has the same prior everywhere) go to the skill with the easiest open
    // lab, so a beginner starts at level 0, not at an arbitrary skill.
    // Remaining ties: catalogue order, so the choice never depends on the sort's stability.
    final easiest = <String, (int, int)>{};
    for (final (i, c) in catalogue.indexed) {
      if (solvedAt.containsKey(c.$1)) continue;
      for (final s in c.$3) {
        final e = easiest[s];
        if (e == null || c.$4 < e.$1) easiest[s] = (c.$4, i);
      }
    }
    final weakest = (easiest.keys.toList()
          ..sort((a, b) {
            final byMastery = (skill[a]?.pKnown ?? Bkt.pInit).compareTo(skill[b]?.pKnown ?? Bkt.pInit);
            if (byMastery != 0) return byMastery;
            final (la, ia) = easiest[a]!;
            final (lb, ib) = easiest[b]!;
            return la != lb ? la.compareTo(lb) : ia.compareTo(ib);
          }))
        .first;
    // The easiest open lab for that skill, first in catalogue order among equals.
    final next = catalogue[easiest[weakest]!.$2];
    return ProgressSummary(solvedAt.length, weakest, next.$1, next.$2);
  }
}
