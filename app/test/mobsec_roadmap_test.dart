import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/mobsec/labs.dart';
import 'package:mobcode/mobsec/learning_path.dart';
import 'package:mobcode/mobsec/lessons.dart';
import 'package:mobcode/mobsec/placement.dart';

/// The learning architecture: foundations → mixed practice → 23 specializations → professional.
void main() {
  final path = LearningPath.fromJson(File('assets/mobsec/curriculum.json').readAsStringSync());
  final labs = {
    for (final j in (jsonDecode(File('assets/mobsec/labs.json').readAsStringSync())['labs'] as List)) (j as Map)['id'] as String: Lab(j.cast<String, dynamic>())
  };
  final lessonIds = {for (final l in lessons) l.id};
  final now = DateTime(2027, 2, 1);
  int ago(int days) => now.subtract(Duration(days: days)).millisecondsSinceEpoch;
  final core = path.layer('foundations')!.units;
  Map<String, int> solveOne(Iterable<String> units) => {for (final u in units) path.byId[u]!.labs.first: ago(1)};

  test('all 23 specializations: five stages, a lesson at the beginner stage, no dangling reference', () {
    expect(path.specializations.length, 23);
    expect(path.specializations.where((s) => s.side == 'offensive').length, 10);
    expect(path.specializations.where((s) => s.side == 'defensive').length, 13);
    for (final s in path.specializations) {
      expect(s.stages.keys.toList(), Specialization.stageIds, reason: s.id);
      expect(s.stages['beginner']!.lessons, isNotEmpty, reason: '${s.id}: teach before practice');
      for (final st in s.stages.values) {
        for (final l in st.lessons) {
          expect(lessonIds, contains(l), reason: '${s.id} lesson $l');
        }
        for (final l in st.labs) {
          expect(labs, contains(l), reason: '${s.id} lab $l');
        }
        if (!st.implemented) expect(st.planned, isNotEmpty, reason: '${s.id}: an empty stage must say what is planned');
      }
      for (final u in s.entry) {
        expect(path.byId, contains(u), reason: '${s.id} entry $u');
      }
      // Complete = a lesson that teaches the stage AND a practical activity.
      final complete = s.stages.values.where((x) => x.complete).length;
      final started = s.stages.values.where((x) => x.implemented).length;
      expect(s.status, complete == 5 ? 'implemented' : (started > 0 ? 'partial' : 'planned'), reason: '${s.id}: status follows the content');
    }
  });

  test('every lesson links to a real lab and belongs to a unit; every unit lesson exists', () {
    final inUnits = {for (final u in path.units) ...u.lessons};
    for (final l in lessons) {
      expect(labs, contains(l.lab), reason: l.id);
      expect(inUnits, contains(l.id), reason: '${l.id} is reachable from the path');
      for (final b in l.builds) {
        expect(lessonIds, contains(b), reason: '${l.id} builds on $b');
      }
    }
    for (final id in inUnits) {
      expect(lessonIds, contains(id));
    }
  });

  test('foundations teach first: each core unit has a lesson and labs, with a guided start', () {
    for (final id in core) {
      final u = path.byId[id]!;
      expect(u.lessons, isNotEmpty, reason: '$id lesson');
      expect(u.labs, isNotEmpty, reason: '$id practice');
    }
    final modes = {for (final id in core) for (final l in path.byId[id]!.labs) labs[l]!.mode};
    expect(modes, containsAll(['guided', 'semi-guided']));
    expect(path.byId['security-principles']!.lessons.first, 'l0-safety', reason: 'safe practice comes first');
  });

  test('mixed practice rises from guided to unguided, at increasing levels', () {
    final m = path.byId['foundation-mixed']!.labs.map((id) => labs[id]!).toList();
    expect(m.map((l) => l.mode).toList(), ['guided', 'semi-guided', 'unguided']);
    expect(m.map((l) => l.level).toList(), orderedEquals([...m.map((l) => l.level)]..sort()));
    expect(m.last.isCase, isTrue, reason: 'the independent one hides its category');
    expect(path.layer('mixed')!.units, contains('investigations'), reason: 'difficult mixed investigations follow');
  });

  group('the gate to specializations', () {
    test('a beginner, or lessons alone, do not pass', () {
      expect(path.gatePassed(const Evidence(), now), isFalse);
      expect(path.gatePassed(Evidence(lessons: lessonIds), now), isFalse);
    });
    test('all foundations shown is not enough without a mixed solve', () {
      expect(path.gatePassed(Evidence(solvedAt: solveOne(core)), now), isFalse);
      expect(path.gatePassed(Evidence(solvedAt: {...solveOne(core), 'mixf-01': ago(1)}), now), isTrue);
    });
    test('a mixed solve without the foundations is not enough', () {
      expect(path.gatePassed(Evidence(solvedAt: {'mixf-02': ago(1)}), now), isFalse);
    });
    test('a strong placement (intermediate everywhere) passes; a mixed one does not', () {
      final strong = {for (final d in placementDomains) d: 2};
      expect(path.gatePassed(Evidence(placementLevels: strong), now), isTrue);
      expect(path.gatePassed(Evidence(placementLevels: {...strong, 'web': 1}), now), isFalse);
    });
  });

  test('recommendations stay in foundations, then mixed practice, before any specialization', () {
    final s1 = path.next(Evidence(solvedAt: solveOne(core.take(3))), now);
    expect(core, contains(s1.unitId));
    // Every core unit shown (and mastered, so none is pending): the next step is mixed practice.
    final allCore = {for (final u in core) for (final l in path.byId[u]!.labs) l: ago(1)};
    final s2 = path.next(Evidence(solvedAt: allCore), now);
    expect(s2.unitId, 'foundation-mixed');
    // After a mixed solve, specialization units can be recommended.
    final s3 = path.next(Evidence(solvedAt: {...allCore, for (final l in path.byId['foundation-mixed']!.labs) l: ago(1)}, cases: const {'mixf-03': false}), now);
    expect([...core, 'foundation-mixed'], isNot(contains(s3.unitId)));
  });

  test('a started specialization unit stays recommendable before the gate (no lock-out)', () {
    final e = Evidence(solvedAt: solveOne(['security-principles', 'linux-basics']), wrong: const {'ad-01': 1});
    expect(path.mastery(path.byId['ad-foundations']!, e, now), Mastery.practising);
    expect(path.ready(path.byId['ad-foundations']!, e, now), isFalse, reason: 'its entry needs permissions first');
  });

  test('stages open in order; an independent solve further on shows competence and opens up to it', () {
    final ad = path.specializations.firstWhere((s) => s.id == 'active-directory');
    final gateEv = {...solveOne(core), 'mixf-01': ago(1)};
    expect(path.specStatus(ad, Evidence(solvedAt: gateEv), now).open, {'beginner'});
    expect(path.specStatus(ad, Evidence(solvedAt: {...gateEv, 'ad-01': ago(1)}), now).open, {'beginner', 'developing'});
    // An experienced learner solves the attack-path case directly, on their own.
    final skip = Evidence(solvedAt: {...gateEv, 'ad-04': ago(1)}, cases: const {'ad-04': false},
        reflections: const {'ad-04': {'problem': true, 'approach': true, 'tool': true, 'why': true, 'explain': true}});
    expect(path.specStatus(ad, skip, now).open, containsAll(['beginner', 'developing', 'intermediate', 'advanced', 'professional']));
    // The same flag without the post-solve questions is not independent: no skipping.
    final guess = Evidence(solvedAt: {...gateEv, 'ad-04': ago(1)}, cases: const {'ad-04': false});
    expect(path.specStatus(ad, guess, now).open, {'beginner'});
  });

  test('complete specializations really teach and practise every stage, with assistance decreasing', () {
    for (final s in path.specializations.where((s) => s.status == 'implemented')) {
      final modes = [for (final k in Specialization.stageIds) {for (final l in s.stages[k]!.labs) labs[l]!.mode}];
      expect(modes.first, contains('guided'), reason: '${s.id}: guided start');
      expect(modes.last.contains('unguided') || s.stages['professional']!.labs.any((l) => labs[l]!.simulation), isTrue, reason: '${s.id}: independent finish');
    }
    expect(path.specializations.where((s) => s.status == 'implemented').map((s) => s.id), containsAll(['active-directory', 'threat-hunting']));
  });

  test('batch 7: every specialization complete; red team, research and binary paths end independent', () {
    expect(path.specializations.where((s) => s.status != 'implemented').map((s) => s.id), isEmpty);
    for (final id in ['rt-05', 'vr-05', 'bx-05']) {
      final l = labs[id]!;
      expect([l.mode, l.simulation, l.stages.length >= 3], ['unguided', true, true], reason: id);
    }
    for (final id in ['rt-04', 'vr-04', 'bx-04']) {
      expect(labs[id]!.mode, 'unguided', reason: id);
    }
    // Binary exploitation has its own labs, not relabelled reverse-engineering ones.
    final bx = path.specializations.firstWhere((s) => s.id == 'binary-exploitation');
    final re = path.specializations.firstWhere((s) => s.id == 'reverse-engineering');
    final reLabs = {for (final st in re.stages.values) ...st.labs};
    for (final st in bx.stages.values) {
      expect(st.labs.toSet().intersection(reLabs), isEmpty);
    }
  });

  test('batch 6: container runtime, monitoring/triage and SIEM complete; their final stages are independent', () {
    final done = path.specializations.where((s) => s.status == 'implemented').map((s) => s.id);
    expect(done, containsAll(['container-runtime', 'monitoring-triage', 'siem-log-analysis']));
    for (final id in ['cr-04', 'cr-05', 'sl-01']) {
      expect(labs[id]!.mode, 'unguided');
    }
    expect([labs['cr-05']!.simulation, labs['sl-01']!.simulation, labs['cr-05']!.stages.length >= 3, labs['sl-01']!.stages.length >= 3], [true, true, true, true]);
  });

  test('batch 5: malware, reversing, memory/disk and incident response complete; the cross investigation is mixed and unguided', () {
    final done = path.specializations.where((s) => s.status == 'implemented').map((s) => s.id);
    expect(done, containsAll(['malware-analysis', 'reverse-engineering', 'memory-disk-forensics', 'incident-response']));
    final x = labs['mx-ir1']!;
    expect([x.mode, x.mixed, x.simulation, x.stages.length >= 3], ['unguided', true, true, true]);
    for (final id in ['malware-analysis', 'incident-response']) {
      expect(path.specializations.firstWhere((s) => s.id == id).stages['professional']!.labs, contains('mx-ir1'));
    }
  });

  test('difficulty does not go backwards: the median lab level never drops from one stage to the next', () {
    final bad = <String>[];
    for (final s in path.specializations) {
      int? prev;
      for (final k in Specialization.stageIds) {
        final lv = [for (final l in s.stages[k]!.labs) labs[l]!.level]..sort();
        if (lv.isEmpty) continue;
        final med = lv[lv.length ~/ 2];
        if (prev != null && med < prev) bad.add('${s.id} $k ($med < $prev)');
        prev = med;
      }
    }
    expect(bad, isEmpty);
  });

  test('specialization status: readiness, current stage, assisted vs independent', () {
    final soc = path.specializations.firstWhere((s) => s.id == 'soc-analyst');
    final gateEv = {...solveOne(core), 'mixf-01': ago(1)};
    var st = path.specStatus(soc, Evidence(solvedAt: gateEv), now);
    expect(st.ready, isTrue);
    expect(st.current, 'beginner', reason: 'only one of the two beginner labs is solved');
    st = path.specStatus(soc, Evidence(solvedAt: {...gateEv, 'logs-g1': ago(1), 'logs-01': ago(1)}), now);
    expect(st.current, 'developing');
    st = path.specStatus(soc, Evidence(solvedAt: {...gateEv, 'logs-g1': ago(1), 'logs-01': ago(1), 'soc-02': ago(1), 'logs-03': ago(1)}, hints: const {'soc-02': 2}), now);
    expect(st.current, 'intermediate');
    expect(st.perStage['developing'], (1, 0, 1), reason: 'soc-02 with hints is solved but not independent');
    // Reading a stage's lessons is not enough while it has practice: the lab must be solved too.
    final crt = path.specializations.firstWhere((s) => s.id == 'container-runtime');
    const read = {'l3-oci-images', 'l4-containers'};
    expect(path.specStatus(crt, Evidence(solvedAt: gateEv), now).current, 'beginner');
    expect(path.specStatus(crt, Evidence(solvedAt: gateEv, lessons: read), now).current, 'beginner');
    expect(path.specStatus(crt, Evidence(solvedAt: {...gateEv, 'cr-01': ago(1)}, lessons: read), now).current, 'developing');
    final ad = path.specializations.firstWhere((s) => s.id == 'active-directory');
    expect(path.specStatus(ad, const Evidence(), now).ready, isFalse);
  });

  test('new roadmap labs are complete (3 hints EN/FR, solution, objective) and flag-free hints', () {
    const ids = ['fnd-01', 'mixf-01', 'mixf-02', 'mixf-03', 'ad-01', 'cloud-01', 'cdef-01', 'crt-01', 'rt-01', 'vr-01', 'bx-01', 'md-01'];
    for (final id in ids) {
      final l = labs[id]!;
      for (final lang in ['en', 'fr']) {
        expect(l.hints(lang).length, 3, reason: '$id $lang');
        expect(l.solution(lang).length, greaterThan(250), reason: '$id debrief');
        expect(l.objective(lang), isNotEmpty);
        expect(l.hints(lang).any((h) => h.contains('MOBSEC{')), isFalse);
      }
      expect(['files', 'synthetic'], contains(l.environment), reason: '$id: analysis only, said so on the page');
    }
  });
}
