import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/mobsec/coach_presentation.dart';
import 'package:mobcode/mobsec/native.dart';

bool _nativeAvailable() {
  try {
    DynamicLibrary.open('libmobsec_core.so');
    return true;
  } catch (_) {
    return false;
  }
}

void main() {
  group('coach presentation', () {
    test('only a checked answer carries the MOBSEC-SLM label', () {
      expect(present(source: 'model', text: 'cat affiche le contenu de fichiers.', lang: 'fr').label, 'MOBSEC-SLM');
      for (final s in ['documented', 'app', 'none', 'system', 'unexpected', '']) {
        final v = present(source: s, text: 'x', docId: 'cmd:cat', lang: 'fr');
        expect(v.label, isNot('MOBSEC-SLM'), reason: s);
        expect(v.kind, isNot('model'), reason: s);
      }
    });

    test('a rejected answer says so, in French, and points to the lesson', () {
      final v = present(source: 'documented', text: 'cat affiche le contenu de fichiers.', docId: 'cmd:cat', lang: 'fr');
      expect(v.notice, 'Je ne sais pas encore répondre avec certitude. Voici la leçon correspondante.');
      expect(v.lesson?.id, 'l0-terminal');
      expect(v.text, 'cat affiche le contenu de fichiers.');
      // No lesson covers proot: the notice does not promise one.
      final p = present(source: 'documented', text: 'proot permet…', docId: 'concept:proot', lang: 'fr');
      expect(p.lesson, isNull);
      expect(p.notice, contains('Voici ce que dit la documentation'));
      expect(lessonFor('concept:cybersecurity')?.id, 'l0-what');
    });

    test('nothing to show is an explicit refusal with no text', () {
      final v = present(source: 'none', text: 'plorf is a networking tool', lang: 'en');
      expect(v.kind, 'none');
      expect(v.text, isEmpty);
      expect(v.notice, contains('local knowledge base has nothing'));
    });
  });

  // The real native coach with the embedded run 5 model:
  //   (cd ../core && cargo build --release -p mobsec-ffi)
  //   LD_LIBRARY_PATH=../core/target/release flutter test test/mobsec_coach_test.dart
  test(
    'run 5 on the five observed prompts is never shown as an unsupported model answer',
    () {
      final n = MobsecNative.open();
      final kb = Directory('../slm/kb').absolute.path;
      n.init(File('assets/mobsec/mobsec-slm.mbai').absolute.path, kb);
      const cases = {
        'aide sur export': 'cmd:export',
        'comment utiliesr export ?': 'cmd:export',
        'que fait proot ?': 'concept:proot',
        'que fait cat ?': 'cmd:cat',
        'c\'est quoi la cybersécurité ?': 'concept:cybersecurity',
      };
      cases.forEach((q, doc) {
        var r = n.begin('fr', 'screen=coach lang=fr online=no lab=none', q);
        if (r['done'] != true) r = n.finish('error=unexpected_call');
        final v = present(source: r['source'] as String, text: r['text'] as String, docId: r['doc_id'] as String?, lang: 'fr');
        if (v.kind == 'model') {
          // A model answer may stand only if it is about what was asked.
          expect(v.text.toLowerCase(), contains(doc.split(':').last.substring(0, 4)), reason: q);
        } else {
          expect(v.kind, 'documented', reason: q);
          expect(r['doc_id'], doc, reason: q);
          expect(v.notice, startsWith('Je ne sais pas encore répondre avec certitude.'), reason: q);
        }
      });
    },
    skip: _nativeAvailable() ? false : 'libmobsec_core not on the library path',
  );
}
