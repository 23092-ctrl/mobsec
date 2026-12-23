import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/l10n.dart';
import 'package:mobcode/mobsec/coach_service.dart';
import 'package:mobcode/mobsec/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('coach exposes an explicit explanation action and a return path', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1200, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final c = CoachService.instance;
    c.messages
      ..clear()
      ..add(
        CoachMessage(
          user: false,
          text: 'Cybersecurity protects three things.',
          source: 'lesson',
          lang: 'en',
          question: 'What is cybersecurity?',
          localKind: 'lesson',
          refs: const [
            {'id': 'lesson:l0-what#intro'},
          ],
          explainEligible: true,
        ),
      );

    await tester.pumpWidget(const MaterialApp(home: CoachTab()));

    expect(find.text('Cybersecurity protects three things.'), findsOneWidget);
    expect(find.text('Explain with Online AI'), findsOneWidget);
    expect(find.text('Answer with online AI (my key)'), findsNothing);
    expect(find.text('Back to local answer'), findsNothing);

    c.messages.add(
      CoachMessage(
        user: false,
        source: 'online',
        text: 'A simpler way to say the same thing.',
        docId: 'byok-explain:unit-model',
        lang: 'en',
        notice: "AI-generated explanation of the local lesson; not verified by MOBSEC.",
        refs: const [
          {'id': 'lesson:l0-what#intro'},
        ],
        replyTo: 0,
      ),
    );
    c.notifyListeners();
    await tester.pump();

    expect(find.textContaining('AI-generated explanation'), findsOneWidget);
    expect(find.text('Back to local answer'), findsOneWidget);
    expect(find.text('Explain with Online AI'), findsOneWidget);
  });

  testWidgets('coach uses French wording for explicit explanation and return path', (tester) async {
    SharedPreferences.setMockInitialValues({'ui_language': 'fr'});
    appLanguage.value = 'fr';
    addTearDown(() => appLanguage.value = 'en');
    await tester.binding.setSurfaceSize(const Size(1200, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final c = CoachService.instance;
    c.messages
      ..clear()
      ..add(
        CoachMessage(
          user: false,
          text: 'La cybersécurité protège trois choses.',
          source: 'lesson',
          lang: 'fr',
          question: 'C\'est quoi la cybersécurité ?',
          localKind: 'lesson',
          refs: const [
            {'id': 'lesson:l0-what#intro'},
          ],
          explainEligible: true,
        ),
      )
      ..add(
        CoachMessage(
          user: false,
          source: 'online',
          text: 'Une autre façon de dire la même chose.',
          docId: 'byok-explain:unit-model',
          lang: 'fr',
          notice: 'Explication de la leçon locale générée par l\'IA ; non vérifiée par MOBSEC.',
          refs: const [
            {'id': 'lesson:l0-what#intro'},
          ],
          replyTo: 0,
        ),
      );

    await tester.pumpWidget(const MaterialApp(home: CoachTab()));

    expect(find.text('Expliquer avec l’IA en ligne'), findsOneWidget);
    expect(find.text('Revenir à la réponse locale'), findsOneWidget);
    expect(find.textContaining('non vérifiée par MOBSEC'), findsOneWidget);
  });
}
