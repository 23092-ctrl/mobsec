import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/mobsec/assessment.dart';
import 'package:mobcode/mobsec/labs.dart';
import 'package:mobcode/mobsec/learning_path.dart';

/// Unguided cases: hidden classification, mixed investigations, and the separate rubric.
void main() {
  final raw = (jsonDecode(File('assets/mobsec/labs.json').readAsStringSync())['labs'] as List).cast<Map<String, dynamic>>();
  final labs = [for (final j in raw) Lab(j)];
  final cases = labs.where((l) => l.mode == 'unguided').toList();
  final path = LearningPath.fromJson(File('assets/mobsec/curriculum.json').readAsStringSync());
  final now = DateTime(2027, 1, 10);

  // Words that name a discipline or a technique (EN/FR stems). Artifact file names (anything with
  // a dot or a slash, like ftp.pcap or docker-compose.yml) are evidence, not labels: stripped first.
  const leaks = [
    'hash', 'sha1', 'sha256', 'sha-', 'salt', 'xor', 'base64', 'encod', 'crypt', 'steg', 'lsb', 'least significant', 'sql', 'inject',
    'travers', 'brute', 'dictionar', 'wordlist', 'revers', 'osint', 'forensic', 'malware', 'ioc', 'indicator', 'capabilit',
    'privileg', 'container', 'docker', 'android', 'mobile', 'exif', 'metadata', 'packet', 'capture', 'pcap', 'cipher',
    'token', 'cookie', 'magic byte', 'signature', 'escalat', 'phish', 'exploit', 'vulnerab',
    'empreinte', 'sel ', 'chiffr', 'stégano', 'force brute', 'dictionnaire', 'rétro', 'conteneur', 'capacité', 'malveillant',
    'paquet', 'jeton', 'signature', 'métadonn',
  ];
  String visible(String s) => s.toLowerCase().split(RegExp(r'\s+')).where((w) => !w.contains('.') && !w.contains('/')).join(' ');

  test('every unguided lab is a case: unique neutral code, scenario title and brief (EN/FR), 5 questions, a debrief', () {
    expect(cases.length, 49);
    final codes = cases.map((l) => l.code).toSet();
    expect(codes.length, cases.length);
    for (final l in cases) {
      expect(l.code, matches(RegExp(r'^case-[0-9a-f]{4}$')));
      expect(l.dir, '/root/cases/${l.code}');
      for (final lang in ['en', 'fr']) {
        expect(l.brief(lang), isNotEmpty);
      }
      expect(l.assess.map((q) => q['key']).toList(), ['problem', 'approach', 'why', 'tool', 'explain']);
      for (final q in l.assess) {
        final n = ((q['options'] as Map)['en'] as List).length;
        expect(n, 4, reason: '${l.id} ${q['key']}');
        expect(((q['options'] as Map)['fr'] as List).length, n);
        expect(q['answer'] as int, inInclusiveRange(0, n - 1));
      }
      expect((l.debrief['concepts'] as Map)['en'], isNotEmpty);
      expect((l.debrief['techniques'] as Map)['fr'], isNotEmpty);
    }
  });

  test('nothing shown before the solve names the category, technique, tools or id', () {
    final failures = <String>[];
    for (final l in cases) {
      // Tools named like everyday words ("file") cannot be kept out of English sentences.
      final banned = {...leaks, l.id, ...l.skills, ...l.domains, ...l.tools.where((t) => t.length > 2 && t != 'file')};
      for (final lang in ['en', 'fr']) {
        final shown = {
          'code': l.code,
          'dir': l.dir,
          'title': l.caseTitle(lang),
          'brief': visible(l.brief(lang)),
          if (l.hints(lang).isNotEmpty) 'hint 1': visible(l.hints(lang).first),
          for (final s in l.stages) 'checkpoint ${s['id']}': visible((s['q'] as Map)[lang] as String),
        };
        shown.forEach((where, text) {
          for (final b in banned) {
            if (RegExp('(^|[^a-z])${RegExp.escape(b.toLowerCase())}').hasMatch(text.toLowerCase())) failures.add('${l.id} $lang $where: "$b"');
          }
        });
      }
    }
    expect(failures, isEmpty);
    // The check has teeth: the internal objectives (never shown for a case) do trip it.
    final revealing = cases.where((l) {
      final banned = {...leaks, ...l.skills, ...l.domains};
      final text = visible('${l.title('en')} ${l.objective('en')}');
      return banned.any((b) => RegExp('(^|[^a-z])${RegExp.escape(b.toLowerCase())}').hasMatch(text));
    }).length;
    // 7 of 17 internal texts use a banned word; the rest leak by meaning, which a word list cannot
    // catch: the 17 briefs were also reviewed by hand (reports/MOBSEC_CASES.md).
    expect(revealing, greaterThanOrEqualTo(7), reason: 'internal titles/objectives flagged: $revealing');
  });

  test('cases are listed by level then neutral code, not grouped by family', () {
    final order = sortedForDisplay(labs).where((l) => l.isCase).map((l) => (l.level, l.code)).toList();
    final sorted = [...order]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2.compareTo(b.$2));
    expect(order, sorted);
  });

  test('wrong options never come from a case of the same domain (a question cannot name the domain alone)', () {
    for (final l in cases) {
      for (final q in l.assess.where((q) => q['key'] == 'problem')) {
        final opts = ((q['options'] as Map)['en'] as List).cast<String>();
        for (final (i, o) in opts.indexed) {
          if (i == q['answer']) continue;
          final owner = cases.firstWhere((c) => c.assess.any((x) => x['key'] == 'problem' && ((x['options'] as Map)['en'] as List)[x['answer'] as int] == o));
          expect(owner.domains.toSet().intersection(l.domains.toSet()), isEmpty, reason: '${l.id} ← ${owner.id}');
        }
      }
    }
  });

  test('mixed investigations: several domains, checkpoints with answers checked offline', () {
    final mixed = cases.where((l) => l.mixed).toList();
    expect(mixed.map((l) => l.id).toSet(), {'mix-01', 'mix-02', 'sim-01', 'mixf-03', 'ad-05', 'th-04', 'cl-05', 'mb-04', 'sy-02', 'fd-05', 'mx-ir1'});
    for (final l in mixed) {
      expect(l.domains.length, greaterThanOrEqualTo(3), reason: l.id);
      expect(l.stages.length, greaterThanOrEqualTo(3), reason: '${l.id}: checkpoints measure how evidence is connected');
      expect(path.unitOfLab(l.id), isNotNull);
    }
    // Every professional simulation has checkpoints, mixed or single-domain (nw-02, k8-05 are single-domain).
    for (final l in labs.where((l) => l.simulation)) {
      expect(l.stages.length, greaterThanOrEqualTo(3), reason: '${l.id} simulation checkpoints');
    }
    expect(labs.firstWhere((l) => l.id == 'nw-02').mixed, isFalse);
    // Guided and semi-guided mixed labs carry checkpoints too.
    for (final id in ['mixf-01', 'mixf-02']) {
      expect(labs.firstWhere((l) => l.id == id).stages.length, 3, reason: id);
    }
    final m1 = mixed.firstWhere((l) => l.id == 'mix-01'), m2 = mixed.firstWhere((l) => l.id == 'mix-02');
    Map<String, dynamic> st(Lab l, String id) => l.stages.firstWhere((s) => s['id'] == id);
    expect(m1.checkStage(st(m1, 'who'), ' 198.51.100.23 '), isTrue);
    expect(m1.checkStage(st(m1, 'what'), 'ZIP'), isTrue);
    expect(m1.checkStage(st(m1, 'what'), 'jpeg'), isFalse);
    expect(m1.checkStage(st(m1, 'where'), 'sync.night-run.example.invalid'), isTrue);
    expect(m2.checkStage(st(m2, 'who'), 'bilal'), isTrue);
    expect(m2.checkStage(st(m2, 'who'), 'chloe'), isFalse);
    expect(m2.checkStage(st(m2, 'what'), 'gzip'), isTrue);
    expect(sha256.convert(utf8.encode('MOBSEC{sunset_over_tiris}')).toString(), m2.j['flag_sha256']);
  });

  group('rubric', () {
    const lab = 'crypto-05';
    final solved = {lab: now.millisecondsSinceEpoch};
    final good = {'problem': true, 'approach': true, 'tool': true, 'why': true, 'explain': true};
    Evidence ev({Map<String, int> hints = const {}, Map<String, int> wrong = const {}, Map<String, Map<String, bool>> refl = const {}}) =>
        Evidence(solvedAt: solved, hints: hints, wrong: wrong, cases: const {lab: false}, reflections: refl);

    test('a correct flag alone is not an independent solve', () {
      expect(caseDemonstrated(lab, ev()), isFalse);
      final u = path.unitOfLab(lab)!;
      expect(path.mastery(u, ev(), now), Mastery.assisted);
    });

    test('flag + identified problem + reasoning + explanation, no hints → independent', () {
      expect(caseDemonstrated(lab, ev(refl: {lab: good})), isTrue);
      expect(path.mastery(path.unitOfLab(lab)!, ev(refl: {lab: good}), now), Mastery.independent);
    });

    test('a hint means the problem was not identified alone', () {
      final r = unguidedRubric(lab, ev(hints: {lab: 1}, refl: {lab: good}));
      expect(r.firstWhere((c) => c.key == 'identify').met, isFalse);
      expect(caseDemonstrated(lab, ev(hints: {lab: 1}, refl: {lab: good})), isFalse);
    });

    test('wrong problem, reasoning or explanation each block it; approach or tool may be missed once', () {
      for (final k in ['problem', 'why', 'explain']) {
        expect(caseDemonstrated(lab, ev(refl: {lab: {...good, k: false}})), isFalse, reason: k);
      }
      expect(caseDemonstrated(lab, ev(refl: {lab: {...good, 'tool': false}})), isTrue);
      expect(caseDemonstrated(lab, ev(refl: {lab: {...good, 'tool': false, 'approach': false}})), isFalse);
    });

    test('guessing (3 wrong flags) blocks it', () {
      expect(caseDemonstrated(lab, ev(wrong: {lab: 3}, refl: {lab: good})), isFalse);
    });

    test('a skipped questionnaire (stored all wrong) is assisted', () {
      expect(caseDemonstrated(lab, ev(refl: {lab: {for (final k in reflectionKeys) k: false}})), isFalse);
    });

    test('mixed: connected evidence needs every checkpoint, at most one wrong answer each', () {
      const m = 'mix-02';
      Evidence mev(Set<String> ok, int wrong) => Evidence(
          solvedAt: {m: now.millisecondsSinceEpoch}, cases: const {m: true}, reflections: {m: good}, stageOk: {m: ok}, stageWrong: {m: wrong}, stageCount: const {m: 3});
      expect(caseDemonstrated(m, mev({'who', 'from'}, 0), stages: 3), isFalse);
      expect(caseDemonstrated(m, mev({'who', 'from', 'what'}, 2), stages: 3), isTrue);
      expect(caseDemonstrated(m, mev({'who', 'from', 'what'}, 5), stages: 3), isFalse);
      expect(path.mastery(path.byId['investigations']!, mev({'who', 'from', 'what'}, 0), now), Mastery.independent);
    });

    test('guided labs keep their own criteria: result, no hints, no guessing', () {
      final g = guidedRubric('linux-01', Evidence(solvedAt: {'linux-01': 1}, hints: const {'linux-01': 1}));
      expect({for (final c in g) c.key: c.met}, {'result': true, 'unaided': false, 'no_guessing': true});
    });
  });

  test('the path never names an unsolved case\'s unit in its reason', () {
    // A learner who has everything but the passwords unit's unguided cases.
    final cs = {for (final l in cases) l.id: l.mixed};
    final passwords = path.byId['passwords']!;
    final solved = {
      for (final u in path.units)
        for (final l in u.labs)
          if (!(u.id == 'passwords' && cs.containsKey(l)) && u.id != 'investigations') l: now.millisecondsSinceEpoch,
    };
    final e = Evidence(solvedAt: solved, cases: cs, reflections: {for (final l in cs.keys) l: {for (final k in reflectionKeys) k: true}});
    final step = path.next(e, now);
    expect(step.labId, isNotNull);
    expect(cs.containsKey(step.labId), isTrue);
    for (final lang in ['en', 'fr']) {
      expect(step.reason[lang], isNot(contains(passwords.title[lang]!)));
      expect(step.reason[lang]!.toLowerCase(), isNot(contains('password')));
    }
  });
}
