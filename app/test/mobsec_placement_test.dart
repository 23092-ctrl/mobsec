import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/mobsec/learning_path.dart';
import 'package:mobcode/mobsec/lessons.dart';
import 'package:mobcode/mobsec/placement.dart';

/// A simulated learner answers right up to [tier] in the listed domains (else "I don't know").
PlacementResult take(Map<String, int> knows, {Map<String, int> wrongAt = const {}}) {
  final s = PlacementSession();
  for (var q = s.next(); q != null; q = s.next()) {
    final k = knows[q.domain] ?? 0;
    final wrong = wrongAt[q.domain];
    if (wrong != null && q.tier == wrong) {
      s.answer(q, (q.answer + 1) % q.options['en']!.length);
    } else {
      s.answer(q, q.tier <= k ? q.answer : null);
    }
  }
  return s.result(DateTime(2027, 1, 1));
}

void main() {
  final path = LearningPath.fromJson(File('assets/mobsec/curriculum.json').readAsStringSync());
  final now = DateTime(2027, 1, 2);

  test('question bank: 3 tiers in each of 6 domains, answers in range, EN/FR', () {
    for (final d in placementDomains) {
      expect(placementQuestions.where((q) => q.domain == d).map((q) => q.tier).toSet(), {1, 2, 3}, reason: d);
      expect(path.units.any((u) => u.domain == d), isTrue, reason: '$d is a curriculum domain');
    }
    for (final q in placementQuestions) {
      expect(q.options['en']!.length, q.options['fr']!.length);
      expect(q.answer, inInclusiveRange(0, q.options['en']!.length - 1));
      expect(q.why['en'], isNotEmpty);
    }
  });

  test('beginner: short test, beginner entry, gaps listed, nothing assessed', () {
    final s = PlacementSession();
    var asked = 0;
    for (var q = s.next(); q != null; q = s.next()) {
      s.answer(q, null);
      asked++;
    }
    expect(asked, 6, reason: 'one question per domain when every basic one is missed');
    final r = s.result(now);
    final sum = placementSummary(r);
    expect(sum.stage, 'beginner');
    expect(sum.gaps.length, 6);
    expect(assessedUnits(path, r), isEmpty);
    expect(path.next(const Evidence(), now).unitId, 'security-principles', reason: 'safe practice and principles come first');
  });

  test('intermediate learner: Linux and crypto to tier 2, web to 1 → foundations/intermediate entry, units skipped', () {
    final r = take({'linux': 2, 'networking': 2, 'crypto': 2, 'web': 1, 'logs': 1});
    final sum = placementSummary(r);
    expect(sum.stage, anyOf('foundational', 'intermediate'));
    final assessed = assessedUnits(path, r);
    expect(assessed, containsAll(['linux-basics', 'linux-permissions', 'crypto-encoding', 'crypto-hashes', 'passwords']));
    expect(assessed, isNot(contains('linux-privesc')), reason: 'advanced needs tier 3');
    final e = Evidence(assessed: assessed);
    final step = path.next(e, now);
    expect(assessed, isNot(contains(step.unitId)), reason: 'recommendation skips assessed units');
    expect(path.ready(path.byId['mobile']!, e, now), isTrue, reason: 'prerequisites satisfied by placement');
  });

  test('advanced learner: advanced entry, advanced units unlocked, expert never placed', () {
    final r = take({for (final d in placementDomains) d: 3});
    expect(placementSummary(r).stage, 'advanced');
    final assessed = assessedUnits(path, r);
    expect(assessed, contains('linux-privesc'));
    expect(assessed.where((u) => path.byId[u]!.stage == 'expert'), isEmpty);
    expect(path.ready(path.byId['reversing']!, Evidence(assessed: assessed), now), isTrue);
  });

  test('guessing cannot jump tiers: a miss at tier 1 ends the domain even if later answers would be right', () {
    final r = take({'linux': 3}, wrongAt: {'linux': 1});
    expect(r.levels['linux'], 0);
  });

  test('placement is never mastery and never changes solved labs', () {
    final r = take({for (final d in placementDomains) d: 3});
    final e = Evidence(assessed: assessedUnits(path, r));
    for (final u in path.units) {
      expect(path.mastery(u, e, now).index, lessThan(Mastery.assisted.index), reason: u.id);
    }
  });

  test('retaking replaces only the placement: solved labs and mastery stay', () {
    final solved = {'linux-01': now.millisecondsSinceEpoch, 'linux-03': now.millisecondsSinceEpoch};
    final first = take({for (final d in placementDomains) d: 3});
    final second = take(const {});
    for (final r in [first, second]) {
      final e = Evidence(solvedAt: solved, assessed: assessedUnits(path, r));
      expect(path.mastery(path.byId['linux-basics']!, e, now), Mastery.mastered);
    }
    expect(PlacementResult.fromJson(second.toJson())!.levels, second.levels);
  });

  test('gap lessons exist for every domain', () {
    for (final d in placementDomains) {
      final u = path.units.where((u) => u.domain == d && u.lessons.isNotEmpty).firstOrNull;
      expect(u, isNotNull, reason: d);
      expect(lessons.any((l) => l.id == u!.lessons.first), isTrue);
    }
  });
}
