import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/mobsec/progress.dart';

void main() {
  test('a new learner is sent to the first level-0 lab, whatever the catalogue order', () {
    final labs = (jsonDecode(File('assets/mobsec/labs.json').readAsStringSync())['labs'] as List).cast<Map<String, dynamic>>();
    final catalogue = [
      for (final l in labs) (l['id'] as String, (l['title'] as Map)['en'] as String, (l['skills'] as List).cast<String>(), l['level'] as int),
    ];
    final p = Progress.instance;
    for (final order in [catalogue, catalogue.reversed.toList()]) {
      p.catalogue = order;
      final s = p.summary();
      final level = order.firstWhere((c) => c.$1 == s.nextId).$4;
      expect(level, 0, reason: 'recommended ${s.nextId} (${s.nextTitle})');
    }
    p.catalogue = catalogue;
    expect(p.summary().nextId, 'linux-01');
  });

  test('every skill a lab trains is tracked', () {
    final labs = (jsonDecode(File('assets/mobsec/labs.json').readAsStringSync())['labs'] as List).cast<Map<String, dynamic>>();
    final used = {for (final l in labs) ...(l['skills'] as List).cast<String>()};
    expect(used.difference(Progress.skills.toSet()), isEmpty);
  });

  // Simulated learning histories (true = a lab solved, false = a wrong flag at weight 0.5, as
  // Progress.wrongFlag records it).
  double run(List<bool> history) {
    final b = Bkt();
    for (final ok in history) {
      ok ? b.observe(true) : b.observe(false, weight: 0.5);
    }
    return b.pKnown;
  }

  test('BKT: a wrong flag lowers the estimate, a solve raises it', () {
    expect(run([false]), lessThan(Bkt.pInit));
    expect(run([true]), greaterThan(Bkt.pInit));
  });

  test('BKT: a clean solve is worth more than a solve after a wrong flag', () {
    expect(run([true]), greaterThan(run([false, true])));
  });

  test('BKT: four learner histories are ordered as their performance', () {
    final beginnerFailing = run([false, false, false, false]);
    final alternating = run([true, false, true, false, true, false]);
    final consistent = run([true, true, true, true, true]);
    expect(beginnerFailing, lessThan(0.05));
    expect(consistent, greaterThan(0.95));
    expect(alternating, inInclusiveRange(beginnerFailing, consistent));
    // Success on basics, failure on advanced: two skills, each with its own estimate.
    final basics = run([true, true, true]), advanced = run([false, false]);
    expect(basics, greaterThan(0.8));
    expect(advanced, lessThan(Bkt.pInit));
  });

  test('recommendations follow the weakest skill', () {
    final labs = (jsonDecode(File('assets/mobsec/labs.json').readAsStringSync())['labs'] as List).cast<Map<String, dynamic>>();
    final p = Progress.instance;
    p.catalogue = [
      for (final l in labs) (l['id'] as String, (l['title'] as Map)['en'] as String, (l['skills'] as List).cast<String>(), l['level'] as int),
    ];
    final saved = {for (final e in p.skill.entries) e.key: (e.value.pKnown, e.value.observations)};
    try {
      // A learner strong in linux: the next lab is no longer a linux one.
      for (var i = 0; i < 4; i++) {
        p.skill['linux']!.observe(true);
      }
      final s = p.summary();
      expect(s.weakest, isNot('linux'));
      final next = labs.firstWhere((l) => l['id'] == s.nextId);
      expect(next['skills'], contains(s.weakest));
      // Then every skill but crypto is strong: the recommendation moves to crypto.
      for (final k in Progress.skills.where((k) => k != 'crypto')) {
        for (var i = 0; i < 4; i++) {
          p.skill[k]!.observe(true);
        }
      }
      expect(p.summary().weakest, 'crypto');
    } finally {
      saved.forEach((k, v) => p.skill[k] = Bkt(v.$1, v.$2));
    }
  });
}
