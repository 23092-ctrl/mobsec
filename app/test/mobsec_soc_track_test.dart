import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/mobsec/labs.dart';
import 'package:mobcode/mobsec/learning_path.dart';
import 'package:mobcode/mobsec/lessons.dart';
import 'package:mobcode/mobsec/placement.dart';

/// The SOC analyst and detection engineering tracks: structure, coverage, entry, progression.
void main() {
  final path = LearningPath.fromJson(File('assets/mobsec/curriculum.json').readAsStringSync());
  final labs = {
    for (final j in (jsonDecode(File('assets/mobsec/labs.json').readAsStringSync())['labs'] as List)) (j as Map)['id'] as String: Lab(j.cast<String, dynamic>())
  };
  final now = DateTime(2027, 1, 10);
  final soc = path.tracks.firstWhere((t) => t.id == 'soc-analyst');
  final det = path.tracks.firstWhere((t) => t.id == 'detection-engineering');
  const newLabs = ['soc-02', 'soc-03', 'soc-04', 'det-01', 'det-02', 'det-03', 'sim-01'];

  test('tracks reference real units; every new lab is in a track unit, complete in EN/FR', () {
    for (final t in path.tracks) {
      for (final id in [...t.entry, ...t.units]) {
        expect(path.byId[id], isNotNull, reason: '${t.id}: $id');
      }
      expect(t.kind, 'defensive');
      expect(t.summary['en'], isNotEmpty);
      expect(t.environment['fr'], isNotEmpty);
    }
    for (final id in newLabs) {
      final unit = path.unitOfLab(id);
      expect(unit, isNotNull, reason: id);
      expect(path.tracksOf(unit!.id), isNotEmpty, reason: id);
      final l = labs[id]!;
      for (final lang in ['en', 'fr']) {
        expect(l.hints(lang).length, greaterThanOrEqualTo(3), reason: '$id hints $lang');
        expect(l.solution(lang).length, greaterThan(200), reason: '$id debrief $lang');
      }
      expect(l.environment, 'synthetic', reason: '$id is synthetic telemetry, said so on the lab page');
    }
  });

  test('each track has lessons, guided, unguided and simulation work, at rising levels', () {
    for (final t in [soc, det]) {
      final ls = [for (final u in t.units) ...path.byId[u]!.labs].map((id) => labs[id]!).toList();
      final lessonIds = [for (final u in t.units) ...path.byId[u]!.lessons];
      expect(lessonIds.where((id) => lessons.any((l) => l.id == id)).length, greaterThanOrEqualTo(2), reason: t.id);
      expect(ls.any((l) => l.mode == 'guided'), isTrue, reason: '${t.id} guided');
      expect(ls.any((l) => l.mode == 'unguided' && !l.simulation), isTrue, reason: '${t.id} unguided');
      expect(ls.any((l) => l.simulation && l.mixed && l.stages.length >= 3), isTrue, reason: '${t.id} simulation');
      expect(ls.map((l) => l.level).toSet().length, greaterThanOrEqualTo(3), reason: '${t.id} progressive difficulty');
    }
    expect(lessons.firstWhere((l) => l.id == 'l3-soc').intro['en'], contains('not a red team'));
  });

  test('a beginner sees the tracks closed, with what to show first', () {
    final s = path.trackStatus(soc, const Evidence(), now);
    expect(s.open, isFalse);
    expect(s.missing, ['linux-basics', 'logs-analysis']);
  });

  test('lessons alone never open a track', () {
    final s = path.trackStatus(soc, const Evidence(lessons: {'l0-terminal', 'l2-logs', 'l3-soc'}), now);
    expect(s.open, isFalse);
  });

  test('solved entry labs open it; so does a placement showing the basics (no solve needed)', () {
    final solved = Evidence(solvedAt: {'linux-01': 1, 'logs-01': 1}, hints: const {'logs-01': 2});
    expect(path.trackStatus(soc, solved, now).open, isTrue, reason: 'assisted solves are evidence for entry');
    final placed = PlacementResult({'linux': 1, 'logs': 1, 'networking': 0, 'crypto': 0, 'web': 0, 'forensics': 0}, 0);
    final e = Evidence(assessed: assessedUnits(path, placed));
    expect(path.trackStatus(det, e, now).open, isTrue);
    expect(path.ready(path.byId['soc-monitoring']!, e, now), isTrue);
    expect(path.ready(path.byId['detection-engineering']!, e, now), isFalse, reason: 'track units still need the track foundations');
  });

  test('assisted vs independent: hints and guessing keep a unit below mastery', () {
    final u = path.byId['detection-engineering']!;
    final t = now.millisecondsSinceEpoch;
    expect(path.mastery(u, Evidence(solvedAt: {'det-01': t, 'det-02': t}, hints: const {'det-01': 1, 'det-02': 2}), now), Mastery.assisted);
    expect(path.mastery(u, Evidence(solvedAt: {'det-01': t, 'det-02': t}, wrong: const {'det-01': 5}), now), Mastery.independent);
    expect(path.mastery(u, Evidence(solvedAt: {'det-01': t, 'det-02': t}), now), Mastery.mastered);
    // The hunt is an unguided case: a flag without the post-solve questions is assisted.
    final hunt = Evidence(solvedAt: {'det-03': t}, cases: const {'det-03': false});
    expect(path.mastery(u, hunt, now), Mastery.assisted);
  });

  test('remediation: repeated wrong flags on a track lab send the learner to its lesson, with the reason', () {
    final base = {'linux-01': 1, 'logs-01': 1};
    final e = Evidence(solvedAt: base, wrong: const {'soc-02': 3});
    final step = path.next(e, now);
    expect(step.kind, 'remedial');
    expect(step.lessonId, 'l3-soc');
    expect(step.reason['en'], contains('wrong flags'));
  });

  test('the final simulation is never named before it is solved, even when recommended', () {
    final cases = {for (final l in labs.values) if (l.isCase) l.id: l.mixed};
    final solved = {for (final u in path.units) for (final l in u.labs) if (l != 'sim-01') l: now.millisecondsSinceEpoch};
    final step = path.next(Evidence(solvedAt: solved, cases: cases), now);
    expect(step.labId, 'sim-01');
    expect(step.reason['en'], isNot(contains('Night shift')));
    expect(step.reason['en'], contains('unguided case'));
  });
}
