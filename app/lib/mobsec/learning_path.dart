import 'dart:convert';

import 'assessment.dart';

/// The learning path: units of the curriculum (assets/mobsec/curriculum.json), each with its
/// prerequisites, lessons and labs, and a mastery state computed from evidence only.
///
/// Evidence comes from the progress the app already records (solved labs and when, hints used,
/// wrong flags, lessons read), so existing learners need no migration: their path is computed
/// from what they did. Opening a lesson is exposure, never mastery; a lab solved with hints, or
/// after several wrong flags, is assisted; mastery needs independent solves.

/// How far a learner got in a unit, from evidence.
enum Mastery {
  notStarted,
  exposed, // a lesson read, no lab evidence
  practising, // wrong flags, nothing solved
  assisted, // solved, but with hints or after several wrong flags
  independent, // at least one lab solved with no hint and few wrong flags
  mastered, // two independent solves (or every lab of a one-lab unit), recent
  reviewDue, // was independent or mastered, but not practised for [reviewAfter]
}

class Unit {
  final String id, domain, stage, skill;
  final Map<String, String> title, objective;
  final List<String> prerequisites, lessons, labs;
  const Unit(this.id, this.domain, this.stage, this.skill, this.title, this.objective, this.prerequisites, this.lessons, this.labs);

  factory Unit.fromJson(Map<String, dynamic> j) => Unit(
        j['id'] as String,
        j['domain'] as String,
        j['stage'] as String,
        j['skill'] as String,
        (j['title'] as Map).cast<String, String>(),
        (j['objective'] as Map).cast<String, String>(),
        (j['prerequisites'] as List).cast<String>(),
        (j['lessons'] as List).cast<String>(),
        (j['labs'] as List).cast<String>(),
      );
}

/// A professional track: an ordered set of units with entry requirements (internal taxonomy for
/// tracking and recommendations; an unsolved case inside a track is still shown neutrally).
class Track {
  final String id, kind; // kind: defensive | offensive | purple
  final Map<String, String> title, summary, environment;
  final Map<String, List<String>> deliverables;
  final List<String> entry, units;
  const Track(this.id, this.kind, this.title, this.summary, this.environment, this.deliverables, this.entry, this.units);

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        j['id'] as String,
        j['kind'] as String,
        (j['title'] as Map).cast<String, String>(),
        (j['summary'] as Map).cast<String, String>(),
        (j['environment'] as Map).cast<String, String>(),
        {for (final e in (j['deliverables'] as Map).entries) e.key as String: (e.value as List).cast<String>()},
        (j['entry'] as List).cast<String>(),
        (j['units'] as List).cast<String>(),
      );
}

/// A layer of the curriculum: foundations, mixed practice, specializations, professional.
class Layer {
  final String id;
  final Map<String, String> title, summary;
  final List<String> units;
  const Layer(this.id, this.title, this.summary, this.units);
  factory Layer.fromJson(Map<String, dynamic> j) =>
      Layer(j['id'] as String, (j['title'] as Map).cast<String, String>(), (j['summary'] as Map).cast<String, String>(), (j['units'] as List).cast<String>());
}

/// One stage of a specialization: the real lessons and labs that cover it, or planned work.
class SpecStage {
  final List<String> lessons, labs;
  final String planned;
  const SpecStage(this.lessons, this.labs, this.planned);
  /// Something exists for this stage.
  bool get implemented => lessons.isNotEmpty || labs.isNotEmpty;
  /// A complete stage teaches (a lesson) and practises (a lab).
  bool get complete => lessons.isNotEmpty && labs.isNotEmpty;
}

/// A specialization (internal taxonomy): entry units and a five-stage progression.
class Specialization {
  static const stageIds = ['beginner', 'developing', 'intermediate', 'advanced', 'professional'];
  final String id, side, status;
  final Map<String, String> name;
  final List<String> entry, environments;
  final Map<String, SpecStage> stages;
  const Specialization(this.id, this.side, this.status, this.name, this.entry, this.environments, this.stages);
  factory Specialization.fromJson(Map<String, dynamic> j) => Specialization(
        j['id'] as String,
        j['side'] as String,
        j['status'] as String,
        (j['name'] as Map).cast<String, String>(),
        (j['entry'] as List).cast<String>(),
        (j['environments'] as List).cast<String>(),
        {
          for (final e in (j['stages'] as Map).entries)
            e.key as String: SpecStage(((e.value as Map)['lessons'] as List).cast<String>(), ((e.value as Map)['labs'] as List).cast<String>(), (e.value as Map)['planned'] as String? ?? '')
        },
      );
}

/// Where a learner stands in a specialization.
class SpecStatus {
  final bool ready; // the foundation gate is passed and every entry unit is shown
  final List<String> missingEntry;
  final String? current; // the first stage with unsolved labs, null when all are solved
  final Map<String, (int solved, int independent, int total)> perStage;
  /// Stages the learner has reached: in order, or skipped to by an independent solve there or later.
  final Set<String> open;
  const SpecStatus(this.ready, this.missingEntry, this.current, this.perStage, [this.open = const {'beginner'}]);
}

/// Where a learner stands in a track.
class TrackStatus {
  final bool open; // entry requirements met (by evidence or placement)
  final List<String> missing; // entry units still to show
  final int mastered, total;
  const TrackStatus(this.open, this.missing, this.mastered, this.total);
}

/// What the learner did, as the path reads it (a view of Progress).
class Evidence {
  final Map<String, int> solvedAt; // lab → epoch ms of the last solve
  final Map<String, int> hints, wrong; // lab → count
  final Set<String> lessons;
  /// Units the placement test assessed (prerequisites satisfied, skipped by recommendations).
  /// Never mastery: [LearningPath.mastery] ignores it.
  final Set<String> assessed;
  /// The last placement test's levels per domain (empty if never taken).
  final Map<String, int> placementLevels;
  /// Unguided cases (lab → mixed?), the answers given after solving them (lab → question →
  /// right?), and checkpoints of mixed cases (solved ids, wrong answers) with their counts.
  final Map<String, bool> cases;
  final Map<String, Map<String, bool>> reflections;
  final Map<String, Set<String>> stageOk;
  final Map<String, int> stageWrong, stageCount;
  const Evidence({this.solvedAt = const {}, this.hints = const {}, this.wrong = const {}, this.lessons = const {}, this.assessed = const {}, this.placementLevels = const {},
      this.cases = const {}, this.reflections = const {}, this.stageOk = const {}, this.stageWrong = const {}, this.stageCount = const {}});

  /// A case not solved yet: nothing about it may name its unit or domain.
  bool hidden(String lab) => cases.containsKey(lab) && !solvedAt.containsKey(lab);
}

/// The next thing to do, and why.
class Step {
  final String kind; // 'lab' | 'lesson' | 'review' | 'remedial' | 'done'
  final String unitId;
  final String? labId, lessonId;
  final Map<String, String> reason;
  const Step(this.kind, this.unitId, {this.labId, this.lessonId, required this.reason});
}

class LearningPath {
  final List<String> stages;
  final List<Unit> units;
  final Map<String, Unit> byId;
  final List<Track> tracks;
  final List<Layer> layers;
  final List<Specialization> specializations;
  /// Entry to the specialization layer: every core foundation unit shown, and one mixed
  /// foundation lab solved (transfer of skills), or every placement domain at [gateLevel] or more.
  final List<String> gateCore, gateMixed;
  final int gateLevel;

  /// Labs needing more wrong flags than this before a solve count as assisted, not independent.
  static const guessLimit = 3;

  /// Spaced revision: an independent or mastered unit not practised for this long is due.
  static const reviewAfter = Duration(days: 21);

  LearningPath(this.stages, this.units,
      [this.tracks = const [], this.layers = const [], this.specializations = const [], this.gateCore = const [], this.gateMixed = const [], this.gateLevel = 99])
      : byId = {for (final u in units) u.id: u};

  factory LearningPath.fromJson(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    final gate = j['gate'] as Map<String, dynamic>?;
    return LearningPath(
      (j['stages'] as List).cast<String>(),
      [for (final u in j['units'] as List) Unit.fromJson(u as Map<String, dynamic>)],
      [for (final t in (j['tracks'] as List? ?? const [])) Track.fromJson(t as Map<String, dynamic>)],
      [for (final l in (j['layers'] as List? ?? const [])) Layer.fromJson(l as Map<String, dynamic>)],
      [for (final s in (j['specializations'] as List? ?? const [])) Specialization.fromJson(s as Map<String, dynamic>)],
      ((gate?['core'] as List?) ?? const []).cast<String>(),
      ((gate?['mixed'] as List?) ?? const []).cast<String>(),
      (gate?['placement_all_at_least'] as int?) ?? 99,
    );
  }

  Layer? layer(String id) => layers.where((l) => l.id == id).firstOrNull;

  /// A unit belongs to the specialization layer when it is in neither the foundations nor the
  /// mixed-practice layer. Those units are not recommended before the gate (still open to anyone).
  bool _beyondFoundations(Unit u) => layers.isNotEmpty && !layers.where((l) => l.id == 'foundations' || l.id == 'mixed').any((l) => l.units.contains(u.id));

  /// Core foundation units not shown yet (no solve, not assessed).
  List<String> foundationGaps(Evidence e, DateTime now) =>
      [for (final id in gateCore) if (byId[id] case final u? when !_done(u, e, now) && !e.assessed.contains(id)) id];

  bool placementShowsReadiness(Evidence e) =>
      e.placementLevels.isNotEmpty && e.placementLevels.values.every((v) => v >= gateLevel);

  /// Demonstrated readiness for the specializations. Lessons alone never pass it.
  bool gatePassed(Evidence e, DateTime now) {
    if (gateCore.isEmpty) return true; // older curriculum files: no gate
    if (placementShowsReadiness(e)) return true;
    final mixedSolved = gateMixed.any((id) => byId[id]?.labs.any(e.solvedAt.containsKey) ?? false);
    return foundationGaps(e, now).isEmpty && mixedSolved;
  }

  SpecStatus specStatus(Specialization s, Evidence e, DateTime now) {
    final missing = [for (final id in s.entry) if (byId[id] case final u? when !_done(u, e, now) && !e.assessed.contains(id)) id];
    final per = <String, (int, int, int)>{};
    String? current;
    for (final k in Specialization.stageIds) {
      final labs = s.stages[k]?.labs ?? const <String>[];
      final solved = labs.where(e.solvedAt.containsKey).length;
      per[k] = (solved, labs.where((l) => _independent(l, e)).length, labs.length);
      // A stage is behind the learner when its labs are solved; a lesson-only stage when its lessons are read.
      final lessonsOnly = labs.isEmpty && (s.stages[k]?.lessons.isNotEmpty ?? false);
      final pending = lessonsOnly ? !s.stages[k]!.lessons.every(e.lessons.contains) : solved < labs.length;
      if (current == null && pending) current = k;
    }
    // Stages open in order: the next one when the previous is behind the learner. Demonstrated
    // competence (an independent solve at a stage or beyond) opens everything up to it, so an
    // experienced learner does not repeat what they already showed.
    final open = <String>{};
    final ids = Specialization.stageIds;
    var lastShown = -1;
    for (var i = 0; i < ids.length; i++) {
      if ((s.stages[ids[i]]?.labs ?? const <String>[]).any((l) => _independent(l, e))) lastShown = i;
    }
    for (var i = 0; i < ids.length; i++) {
      final prevBehind = i == 0 || ids.indexOf(current ?? 'done') >= i || current == null;
      if (prevBehind || i <= lastShown + 1) open.add(ids[i]);
    }
    return SpecStatus(gatePassed(e, now) && missing.isEmpty, missing, current, per, open);
  }

  /// A track opens when each entry unit has evidence (a solve) or was assessed by the placement
  /// test. Opening lessons never opens a track.
  TrackStatus trackStatus(Track t, Evidence e, DateTime now) {
    final missing = [for (final id in t.entry) if (byId[id] case final u? when !_done(u, e, now) && !e.assessed.contains(id)) id];
    final mastered = t.units.where((id) => byId[id] != null && mastery(byId[id]!, e, now) == Mastery.mastered).length;
    return TrackStatus(missing.isEmpty, missing, mastered, t.units.length);
  }

  /// The tracks a unit belongs to.
  List<Track> tracksOf(String unitId) => tracks.where((t) => t.units.contains(unitId)).toList();

  /// The unit a lab belongs to.
  Unit? unitOfLab(String lab) => units.where((u) => u.labs.contains(lab)).firstOrNull;

  /// Units whose prerequisites form a cycle (empty when the graph is sound).
  List<String> cycles() {
    final state = <String, int>{}; // 0 visiting, 1 done
    final bad = <String>[];
    void visit(String id) {
      if (state[id] == 1) return;
      if (state[id] == 0) {
        bad.add(id);
        return;
      }
      state[id] = 0;
      for (final p in byId[id]?.prerequisites ?? const <String>[]) {
        visit(p);
      }
      state[id] = 1;
    }

    for (final u in units) {
      visit(u.id);
    }
    return bad;
  }

  /// Guided labs: solved, no hint, no guessing. Unguided cases: the full rubric
  /// ([caseDemonstrated]); a correct flag alone is an assisted solve.
  bool _independent(String lab, Evidence e) {
    if (!e.cases.containsKey(lab)) return e.solvedAt.containsKey(lab) && (e.hints[lab] ?? 0) == 0 && (e.wrong[lab] ?? 0) < guessLimit;
    return caseDemonstrated(lab, e, stages: e.stageCount[lab] ?? 0);
  }

  Mastery mastery(Unit u, Evidence e, DateTime now) {
    final solved = u.labs.where(e.solvedAt.containsKey).toList();
    final independent = u.labs.where((l) => _independent(l, e)).length;
    if (solved.isNotEmpty) {
      final last = solved.map((l) => e.solvedAt[l]!).reduce((a, b) => a > b ? a : b);
      final stale = now.difference(DateTime.fromMillisecondsSinceEpoch(last)) > reviewAfter;
      final needed = u.labs.length < 2 ? u.labs.length : 2;
      if (independent >= needed) return stale ? Mastery.reviewDue : Mastery.mastered;
      if (independent > 0) return stale ? Mastery.reviewDue : Mastery.independent;
      return Mastery.assisted;
    }
    if (u.labs.any((l) => (e.wrong[l] ?? 0) > 0)) return Mastery.practising;
    if (u.lessons.any(e.lessons.contains)) return Mastery.exposed;
    return Mastery.notStarted;
  }

  /// A unit counts as having evidence of skill when one of its labs is solved.
  bool _done(Unit u, Evidence e, DateTime now) => mastery(u, e, now).index >= Mastery.assisted.index;

  /// Prerequisites are met when each has a solve, or when a unit that depends on it was solved
  /// independently (solving a harder lab shows the basics: a placement by evidence).
  bool ready(Unit u, Evidence e, DateTime now) {
    bool shown(String pre) {
      final p = byId[pre];
      if (p == null || _done(p, e, now) || e.assessed.contains(pre)) return true;
      return units.any((d) => d.prerequisites.contains(pre) && d.labs.any((l) => _independent(l, e)));
    }

    return u.prerequisites.every(shown);
  }

  int _stage(Unit u) => stages.indexOf(u.stage);

  /// The labs of [u] that are not solved yet, in path order.
  List<String> openLabs(Unit u, Evidence e) => u.labs.where((l) => !e.solvedAt.containsKey(l)).toList();

  /// The single next step, with its reason (EN/FR).
  Step next(Evidence e, DateTime now, {String Function(String lab)? labTitle}) {
    String title(String lab) => labTitle?.call(lab) ?? lab;
    // 1. Struggling: a lab with repeated wrong flags and no solve → the unit's lesson, or an
    //    easier lab of the same unit.
    for (final u in units) {
      final stuck = u.labs.where((l) => !e.hidden(l) && !e.solvedAt.containsKey(l) && (e.wrong[l] ?? 0) >= guessLimit).firstOrNull;
      if (stuck == null) continue;
      final lesson = u.lessons.where((x) => !e.lessons.contains(x)).firstOrNull;
      if (lesson != null) {
        return Step('remedial', u.id, lessonId: lesson, reason: {
          'en': '$guessLimit+ wrong flags on "${title(stuck)}": read the lesson first, then try again.',
          'fr': '$guessLimit mauvais drapeaux ou plus sur « ${title(stuck)} » : lis d\'abord la leçon, puis réessaie.',
        });
      }
      final easier = openLabs(u, e).where((l) => l != stuck).firstOrNull;
      if (easier != null && u.labs.indexOf(easier) < u.labs.indexOf(stuck)) {
        return Step('remedial', u.id, labId: easier, reason: {
          'en': '"${title(stuck)}" is hard right now: "${title(easier)}" practises the same skill.',
          'fr': '« ${title(stuck)} » est difficile pour l\'instant : « ${title(easier)} » entraîne la même compétence.',
        });
      }
    }
    // 2. Spaced revision.
    for (final u in units) {
      if (mastery(u, e, now) != Mastery.reviewDue) continue;
      final lab = u.labs.firstWhere(e.solvedAt.containsKey);
      return Step('review', u.id, labId: lab, reason: {
        'en': 'Time to review "${u.title['en']}": you last practised it over ${reviewAfter.inDays} days ago. Reset "${title(lab)}" and solve it again.',
        'fr': 'Révision de « ${u.title['fr']} » : ta dernière pratique date de plus de ${reviewAfter.inDays} jours. Réinitialise « ${title(lab)} » et résous-le à nouveau.',
      });
    }
    // 3. The easiest ready unit not mastered: units in progress first, then by stage, then path order.
    final gate = gatePassed(e, now);
    // Units the placement assessed are skipped unless the learner already started them.
    final candidates = units
        .where((u) => ready(u, e, now) && mastery(u, e, now) != Mastery.mastered && openLabs(u, e).isNotEmpty)
        .where((u) => !e.assessed.contains(u.id) || mastery(u, e, now).index >= Mastery.practising.index)
        // Specialization units wait for demonstrated foundations (unless already started).
        .where((u) => gate || !_beyondFoundations(u) || mastery(u, e, now).index >= Mastery.practising.index)
        .toList()
      ..sort((a, b) {
        final pa = mastery(a, e, now).index >= Mastery.assisted.index ? 0 : 1, pb = mastery(b, e, now).index >= Mastery.assisted.index ? 0 : 1;
        if (pa != pb) return pa - pb;
        final s = _stage(a) - _stage(b);
        return s != 0 ? s : units.indexOf(a) - units.indexOf(b);
      });
    if (candidates.isEmpty) {
      return const Step('done', '', reason: {'en': 'Every lab is solved.', 'fr': 'Tous les labs sont résolus.'});
    }
    final u = candidates.first;
    final m = mastery(u, e, now);
    final lesson = u.lessons.where((x) => !e.lessons.contains(x)).firstOrNull;
    if (m == Mastery.notStarted && lesson != null && !e.hidden(openLabs(u, e).first)) {
      return Step('lesson', u.id, lessonId: lesson, reason: {
        'en': u.prerequisites.isEmpty ? 'Start here: "${u.title['en']}" has no prerequisites.' : 'You have the prerequisites for "${u.title['en']}". Start with its lesson.',
        'fr': u.prerequisites.isEmpty ? 'Commence ici : « ${u.title['fr']} » n\'a pas de prérequis.' : 'Tu as les prérequis de « ${u.title['fr']} ». Commence par sa leçon.',
      });
    }
    final lab = openLabs(u, e).first;
    if (e.hidden(lab)) {
      return Step('lab', u.id, labId: lab, reason: const {
        'en': 'An unguided case at your level. No category, no steps: working out what kind of problem it is, is part of the exercise.',
        'fr': 'Un cas libre à ton niveau. Ni catégorie, ni étapes : comprendre de quel problème il s\'agit fait partie de l\'exercice.',
      });
    }
    final why = switch (m) {
      Mastery.assisted => {
          'en': 'You solved "${u.title['en']}" with help: solve "${title(lab)}" without hints to show it.',
          'fr': 'Tu as résolu « ${u.title['fr']} » avec de l\'aide : résous « ${title(lab)} » sans indice pour le montrer.',
        },
      Mastery.independent => {
          'en': 'One more independent solve in "${u.title['en']}" makes it mastered.',
          'fr': 'Encore une résolution sans aide dans « ${u.title['fr']} » et c\'est maîtrisé.',
        },
      _ => {
          'en': 'Next in your path: "${u.title['en']}" (${u.stage}). ${u.objective['en']}',
          'fr': 'Suite de ton parcours : « ${u.title['fr']} ». ${u.objective['fr']}',
        },
    };
    return Step('lab', u.id, labId: lab, reason: why);
  }
}
