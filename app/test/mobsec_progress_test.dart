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
}
