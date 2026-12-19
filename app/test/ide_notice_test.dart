import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/ui/widgets/ide_notice.dart';

/// An editor-like screen: content, then the terminal's key row (^C…) and the status bar at the
/// bottom, as in the IDE (37 dp + 22 dp measured on the emulator).
Widget screen() => MaterialApp(
      theme: ThemeData(snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating)),
      home: Scaffold(
        body: Column(children: [
          const Expanded(child: SizedBox()),
          SizedBox(height: 37, child: Row(children: [TextButton(key: const Key('ctrl-c'), onPressed: () {}, child: const Text('^C'))])),
          const SizedBox(height: 22, child: Text('status')),
        ]),
      ),
    );

void main() {
  Future<void> show(WidgetTester t, {required bool panelOpen}) async {
    await t.pumpWidget(screen());
    ScaffoldMessenger.of(t.element(find.byType(Scaffold))).showSnackBar(
        ideNotice('pylsp is not installed', 'Install', () {}, panelOpen: panelOpen, duration: const Duration(seconds: 10)));
    await t.pumpAndSettle();
  }

  testWidgets('with the panel open, the notice does not cover the terminal keys', (t) async {
    await show(t, panelOpen: true);
    // The visible card (the SnackBar widget's own box includes its margin).
    final notice = t.getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first);
    final keys = t.getRect(find.byKey(const Key('ctrl-c')));
    expect(notice.bottom, lessThanOrEqualTo(keys.top), reason: 'notice $notice, ^C $keys');
    // ^C still receives the tap.
    expect(t.hitTestOnBinding(keys.center).path.any((e) => e.target is RenderObject), isTrue);
    await t.tap(find.byKey(const Key('ctrl-c')));
  });

  testWidgets('a notice with an action goes away after its duration', (t) async {
    await show(t, panelOpen: true);
    expect(find.byType(SnackBar), findsOneWidget);
    await t.pump(const Duration(seconds: 11));
    await t.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('it can be closed at once', (t) async {
    await show(t, panelOpen: false);
    await t.tap(find.byIcon(Icons.close));
    await t.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  test('settings', () {
    final s = ideNotice('x', 'Go', () {}, panelOpen: true);
    expect(s.persist, isFalse);
    expect(s.showCloseIcon, isTrue);
  });
}
