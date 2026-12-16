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
    pKnown = mixed + (1 - mixed) * pLearn;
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

  static const skills = ['linux', 'permissions', 'crypto', 'logs', 'web', 'http', 'networking', 'forensics'];

  final Map<String, Bkt> skill = {for (final s in skills) s: Bkt()};
  final Map<String, int> solvedAt = {}; // lab id → epoch ms
  final Map<String, int> wrong = {}; // lab id → wrong flags
  final Map<String, int> hints = {}; // lab id → hints opened
  final Set<String> lessons = {};
  final Set<String> achievements = {};
  CurrentLab? currentLab;

  /// Labs in catalogue order (set by the lab manager): id, title, skills, level.
  List<(String, String, List<String>, int)> catalogue = [];

  late File _file;

  Future<void> load() async {
    final dir = await getApplicationSupportDirectory();
    _file = File(p.join(dir.path, 'mobsec', 'progress.json'));
    if (!await _file.exists()) return;
    try {
      final j = jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
      (j['skills'] as Map<String, dynamic>? ?? {}).forEach((k, v) => skill[k] = Bkt.fromJson(v as Map<String, dynamic>));
      (j['solved'] as Map<String, dynamic>? ?? {}).forEach((k, v) => solvedAt[k] = v as int);
      (j['wrong'] as Map<String, dynamic>? ?? {}).forEach((k, v) => wrong[k] = v as int);
      (j['hints'] as Map<String, dynamic>? ?? {}).forEach((k, v) => hints[k] = v as int);
      lessons.addAll((j['lessons'] as List? ?? []).cast<String>());
      achievements.addAll((j['achievements'] as List? ?? []).cast<String>());
    } catch (_) {}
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
    final open = catalogue.where((c) => !solvedAt.containsKey(c.$1)).toList()..sort((a, b) => a.$4.compareTo(b.$4));
    if (open.isEmpty) return ProgressSummary(solvedAt.length, 'none', 'none', 'All labs solved');
    final candidates = {for (final c in open) ...c.$3};
    final weakest = (candidates.toList()..sort((a, b) => (skill[a]?.pKnown ?? 0).compareTo(skill[b]?.pKnown ?? 0))).first;
    final next = open.firstWhere((c) => c.$3.contains(weakest));
    return ProgressSummary(solvedAt.length, weakest, next.$1, next.$2);
  }
}
