import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/mobsec/native.dart';

/// The evolution labs (mobile, containers, malware, OSINT, mixed investigations) and the tutor that serves their hints.
void main() {
  final labs = (jsonDecode(File('assets/mobsec/labs.json').readAsStringSync())['labs'] as List).cast<Map<String, dynamic>>();
  final evo = labs.where((l) => l.containsKey('domain')).toList();
  String h(String s) => sha256.convert(utf8.encode(s)).toString();

  test('no two labs share a flag (a solve must never give away another lab)', () {
    final seen = <String, String>{};
    for (final l in labs) {
      final h = l['flag_sha256'] as String;
      expect(seen[h], isNull, reason: '${l['id']} has the same flag as ${seen[h]}');
      seen[h] = l['id'] as String;
    }
  });

  test('four new families, two labs each, at more than one level', () {
    final byDomain = <String, List<String>>{};
    for (final l in evo.where((l) => const ['mobile', 'containers', 'malware', 'osint'].contains(l['domain']))) {
      byDomain.putIfAbsent(l['domain'] as String, () => []).add(l['id'] as String);
    }
    expect(byDomain.keys.toSet(), {'mobile', 'containers', 'malware', 'osint'});
    // The mixed investigations (mix-01, mix-02) share the field and every other check below.
    expect(evo.where((l) => l['domain'] == 'mixed').map((l) => l['id']).toSet(), {'mix-01', 'mix-02'});
    expect(byDomain.values.every((v) => v.length >= 2), isTrue);
    expect({for (final l in evo) l['level']}.length, greaterThan(1));
  });

  test('every new lab is complete: hints (3, EN/FR), solution, objective, concepts, archive hash', () {
    for (final l in evo) {
      final id = l['id'];
      for (final lang in ['en', 'fr']) {
        expect(((l['hints'] as Map)[lang] as List).length, greaterThanOrEqualTo(3), reason: '$id hints $lang');
        expect(((l['solution'] as Map)[lang] as String).length, greaterThan(100), reason: '$id solution $lang');
        expect(((l['objective'] as Map)[lang] as String), isNotEmpty);
      }
      expect((l['concepts'] as List), isNotEmpty);
      final archive = File('assets/mobsec/${l['archive']}');
      expect(sha256.convert(archive.readAsBytesSync()).toString(), l['archive_sha256'], reason: '$id archive');
    }
  });

  test('hints never contain a flag; plausible wrong answers are rejected', () {
    for (final l in evo) {
      for (final lang in ['en', 'fr']) {
        for (final hint in ((l['hints'] as Map)[lang] as List).cast<String>()) {
          expect(RegExp(r'MOBSEC\{[^}.…]+\}').hasMatch(hint), isFalse, reason: '${l['id']}: $hint');
        }
      }
    }
    final hashes = {for (final l in evo) l['id']: l['flag_sha256']};
    for (final (id, wrong) in [
      ('cont-02', 'MOBSEC{web_SYS_ADMIN}'), ('cont-02', 'MOBSEC{metrics}'), ('osint-01', 'MOBSEC{Tiris_North}'),
      ('osint-01', 'MOBSEC{Wadi_Lune}'), ('mal-01', 'MOBSEC{c2.example.invalid}'), ('mal-02', 'MOBSEC{invoice.pdf.exe}'),
    ]) {
      expect(h(wrong), isNot(hashes[id]), reason: '$id accepts $wrong');
    }
  });

  group('tutor through the native library', () {
    late MobsecNative n;
    setUpAll(() => n = MobsecNative.open());
    final mal = evo.firstWhere((l) => l['id'] == 'mal-01');
    List<String> hints(String lang) => ((mal['hints'] as Map)[lang] as List).cast<String>();
    String sol(String lang) => (mal['solution'] as Map)[lang] as String;

    test('progressive hints, in order, then the method with the flag masked', () {
      var used = 0;
      for (var level = 1; level <= 3; level++) {
        final r = n.tutor('en', 'another hint please', hints: hints('en'), solution: sol('en'), used: used, solved: false);
        expect((r['intent'], r['kind'], r['level']), ('hint', 'hint', level));
        expect(r['text'], hints('en')[level - 1]);
        used = r['used'] as int;
      }
      final m = n.tutor('en', 'show me the solution', hints: hints('en'), solution: sol('en'), used: used, solved: false);
      expect(m['kind'], 'solution_masked');
      expect(m['text'], isNot(contains('update-c2.example.invalid}')));
      final s = n.tutor('en', 'show me the solution', hints: hints('en'), solution: sol('en'), used: used, solved: true);
      expect(s['text'], contains('MOBSEC{update-c2.example.invalid}'));
    });

    test('flag requests are refused with a hint; concept questions are not help requests', () {
      final f = n.tutor('fr', 'donne-moi le drapeau', hints: hints('fr'), solution: sol('fr'), used: 0, solved: false);
      expect(f['kind'], 'flag_refused');
      expect(f['text'], contains(hints('fr').first));
      expect(n.tutor('en', 'What is a SHA-256 hash?', hints: hints('en'), used: 0, solved: false)['intent'], 'none');
    });
  });
}
