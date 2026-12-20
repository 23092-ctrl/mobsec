import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/mobsec/learning_path.dart';
import 'package:mobcode/mobsec/lessons.dart';

void main() {
  final path = LearningPath.fromJson(File('assets/mobsec/curriculum.json').readAsStringSync());
  final labs = (jsonDecode(File('assets/mobsec/labs.json').readAsStringSync())['labs'] as List).cast<Map<String, dynamic>>();
  final labIds = {for (final l in labs) l['id'] as String};
  final now = DateTime(2027, 3, 1);
  int ago(int days) => now.subtract(Duration(days: days)).millisecondsSinceEpoch;

  group('curriculum', () {
    test('no cycles, known prerequisites, stages', () {
      expect(path.cycles(), isEmpty);
      for (final u in path.units) {
        for (final p in u.prerequisites) {
          expect(path.byId.containsKey(p), isTrue, reason: '${u.id} → $p');
        }
        expect(path.stages, contains(u.stage));
      }
    });
    test('every lab is in exactly one unit, every unit lab exists', () {
      final seen = <String, String>{};
      for (final u in path.units) {
        for (final l in u.labs) {
          expect(labIds, contains(l), reason: '${u.id}: $l');
          expect(seen.containsKey(l), isFalse, reason: '$l in ${seen[l]} and ${u.id}');
          seen[l] = u.id;
        }
      }
      expect(seen.keys.toSet(), labIds);
    });
    test('every unit lesson exists; every lesson belongs to a unit', () {
      final ids = {for (final l in lessons) l.id};
      final used = {for (final u in path.units) ...u.lessons};
      expect(used.difference(ids), isEmpty);
      expect(ids.difference(used), isEmpty);
    });
    test('a prerequisite is never at a later stage than its unit', () {
      for (final u in path.units) {
        for (final p in u.prerequisites) {
          expect(path.stages.indexOf(path.byId[p]!.stage), lessThanOrEqualTo(path.stages.indexOf(u.stage)), reason: '${u.id} ← $p');
        }
      }
    });
  });

  group('mastery from evidence', () {
    final u = path.byId['linux-basics']!;
    test('reading a lesson is exposure, not mastery', () {
      expect(path.mastery(u, Evidence(lessons: {'l0-terminal'}), now), Mastery.exposed);
    });
    test('wrong flags without a solve: practising', () {
      expect(path.mastery(u, const Evidence(wrong: {'linux-01': 2}), now), Mastery.practising);
    });
    test('solved with hints: assisted; after many wrong flags (guessing): assisted', () {
      expect(path.mastery(u, Evidence(solvedAt: {'linux-01': ago(1)}, hints: const {'linux-01': 2}), now), Mastery.assisted);
      expect(path.mastery(u, Evidence(solvedAt: {'linux-01': ago(1)}, wrong: const {'linux-01': 5}), now), Mastery.assisted);
    });
    test('one independent solve: independent; two: mastered', () {
      expect(path.mastery(u, Evidence(solvedAt: {'linux-01': ago(1)}), now), Mastery.independent);
      expect(path.mastery(u, Evidence(solvedAt: {'linux-01': ago(1), 'linux-03': ago(1)}), now), Mastery.mastered);
    });
    test('mastered long ago: review due', () {
      expect(path.mastery(u, Evidence(solvedAt: {'linux-01': ago(40), 'linux-03': ago(40)}), now), Mastery.reviewDue);
    });
  });

  group('learner scenarios', () {
    test('beginner with nothing done: starts with safe practice and security principles, a lesson first', () {
      final s = path.next(const Evidence(), now);
      expect(s.kind, 'lesson');
      expect(s.unitId, 'security-principles');
      expect(s.lessonId, 'l0-safety');
      // With principles shown, the first Linux lesson follows.
      final s2 = path.next(Evidence(solvedAt: {'fnd-01': ago(1)}), now);
      expect((s2.kind, s2.unitId), ('lesson', 'linux-basics'));
    });

    test('strong in Linux, nothing in networking: networking or another foundational unit, not Linux', () {
      final e = Evidence(solvedAt: {for (final l in ['linux-01', 'linux-03', 'linux-04', 'linux-05', 'linux-02', 'linux-07', 'linux-06', 'linux-08', 'linux-09']) l: ago(2)});
      final s = path.next(e, now);
      expect(s.unitId, isNot(startsWith('linux')));
      // Still within the foundations layer: principles (beginner, not Linux) or a foundational unit.
      expect(path.layer('foundations')!.units, contains(s.unitId));
      expect(path.ready(path.byId['net-basics']!, e, now), isTrue);
    });

    test('repeated web failures: sent to the lesson, then to an easier lab of the unit', () {
      final base = {for (final l in ['linux-01', 'linux-03', 'net-03', 'net-04']) l: ago(2)};
      final s = path.next(Evidence(solvedAt: base, wrong: const {'web-05': 4}), now);
      expect((s.kind, s.unitId, s.lessonId), ('remedial', 'web-http', 'l3-http'));
      final s2 = path.next(Evidence(solvedAt: base, wrong: const {'web-05': 4}, lessons: const {'l3-http', 'l3-enum'}), now);
      expect((s2.kind, s2.labId), ('remedial', 'web-01'));
    });

    test('independent solver: moves on; reaches advanced units once prerequisites are shown', () {
      final solved = {for (final l in ['linux-01', 'linux-03', 'linux-02', 'linux-07', 'linux-06', 'linux-08']) l: ago(1)};
      expect(path.ready(path.byId['linux-privesc']!, Evidence(solvedAt: solved), now), isTrue);
      expect(path.ready(path.byId['containers']!, Evidence(solvedAt: solved), now), isTrue);
      expect(path.mastery(path.byId['linux-basics']!, Evidence(solvedAt: solved), now), Mastery.mastered);
    });

    test('succeeds only with detailed hints: never mastered, asked to solve one without hints', () {
      final e = Evidence(solvedAt: {'linux-01': ago(1), 'linux-03': ago(1)}, hints: const {'linux-01': 3, 'linux-03': 3});
      expect(path.mastery(path.byId['linux-basics']!, e, now), Mastery.assisted);
      final s = path.next(e, now);
      expect((s.kind, s.unitId), ('lab', 'linux-basics'));
      expect(s.reason['en'], contains('without hints'));
    });

    test('placement by evidence: solving an advanced lab independently unlocks without the basics', () {
      final e = Evidence(solvedAt: {'sys-01': ago(1)});
      expect(path.ready(path.byId['linux-privesc']!, e, now), isTrue);
      expect(path.ready(path.byId['containers']!, e, now), isTrue);
    });

    test('a mastered unit not practised for weeks is proposed for review', () {
      final e = Evidence(solvedAt: {'linux-01': ago(30), 'linux-03': ago(30)}, lessons: const {'l0-terminal'});
      final s = path.next(e, now);
      expect((s.kind, s.unitId), ('review', 'linux-basics'));
    });

    test('every recommendation explains itself in both languages', () {
      for (final e in [const Evidence(), Evidence(solvedAt: {'linux-01': ago(1)}), Evidence(wrong: const {'crypto-01': 3})]) {
        final s = path.next(e, now);
        expect(s.reason['en'], isNotEmpty);
        expect(s.reason['fr'], isNotEmpty);
      }
    });
  });

  test('existing progress files need no migration (path computed from the old fields)', () {
    // The shape Progress has written since version 1.0.0.
    final old = jsonDecode('{"skills":{"linux":{"p":0.43,"n":1}},"solved":{"linux-01":1797643724532},"wrong":{"linux-02":1},'
        '"hints":{},"lessons":["l0-terminal"],"achievements":["first_lab"],"install_id":"x"}') as Map<String, dynamic>;
    final e = Evidence(
      solvedAt: (old['solved'] as Map).cast<String, int>(),
      hints: (old['hints'] as Map).cast<String, int>(),
      wrong: (old['wrong'] as Map).cast<String, int>(),
      lessons: (old['lessons'] as List).cast<String>().toSet(),
    );
    expect(path.mastery(path.byId['linux-basics']!, e, DateTime.fromMillisecondsSinceEpoch(1797643724532)), Mastery.independent);
  });
}
