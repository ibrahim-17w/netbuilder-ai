import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/screens/predict_network_screen.dart';
import 'package:net_builder/screens/simulator_output_practice_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Prefs extends MemoryService {
  @override
  Future<String?> readPref(String key) async => null;
}

void main() {
  Future<void> openLab(WidgetTester tester, Finder finder) async {
    tester.view.physicalSize = const Size(360, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final memory = _Prefs();
    addTearDown(memory.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(
          home: Scaffold(body: LabsScreen(onUseBrief: (_, _) {})),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    // A frame between scrolling and tapping: the tap lands where the widget
    // is drawn after the scroll, as it would for a person.
    await tester.pump();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'actual Practice entry explains wrong predictions based on the changed condition',
    (tester) async {
      await openLab(tester, find.text('Predict before reveal'));
      final screen = find.byType(PredictNetworkScreen);
      expect(screen, findsOneWidget);
      Finder text(String value) =>
          find.descendant(of: screen, matching: find.text(value));
      final contrast = find.byKey(const Key('prediction-contrast'));
      final contexts = [
        ('Route', 'No', '/16'),
        ('VLAN', 'Yes', 'VLAN 20 only'),
        ('Gateway', 'No', 'reachable gateway'),
      ];
      for (final (topic, wrong, clue) in contexts) {
        await tap(tester, text(topic));
        expect(contrast, findsNothing);
        await tap(tester, text(wrong));
        await tap(tester, text('Reveal answer'));
        expect(tester.widget<Text>(contrast).data, contains(clue));
      }
      await tap(tester, text('Change one condition'));
      expect(contrast, findsNothing);
      await tap(tester, text('Yes'));
      await tap(tester, text('Reveal answer'));
      expect(
        tester.widget<Text>(contrast).data,
        contains('does not identify a next hop'),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'actual compact Practice entry separates the clue and what it does not show',
    (tester) async {
      await openLab(tester, find.byKey(const Key('open-output-practice')));
      expect(find.byType(SimulatorOutputPracticeScreen), findsOneWidget);
      final check = find.byKey(const Key('output-explain'));
      final clue = find.byKey(const Key('output-evidence'));
      final limit = find.byKey(const Key('output-limit'));
      final scroller = find
          .descendant(
            of: find.byKey(const Key('output-practice-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      expect(tester.widget<FilledButton>(check).onPressed, isNull);
      await tap(tester, find.byKey(const Key('output-choice-0')));
      await tap(tester, check);
      expect(tester.widget<Text>(clue).data, contains('/24 is a closer match'));
      expect(tester.widget<Text>(limit).data, contains('return route'));
      final next = find.text('Next example');
      if (next.evaluate().isEmpty) {
        await tester.scrollUntilVisible(next, 120, scrollable: scroller);
      }
      await tap(tester, next);
      expect(clue, findsNothing);
      await tap(tester, find.byKey(const Key('output-choice-2')));
      await tap(tester, check);
      expect(find.text('Correct'), findsOneWidget);
      if (limit.evaluate().isEmpty) {
        await tester.scrollUntilVisible(limit, 120, scrollable: scroller);
      }
      expect(tester.widget<Text>(limit).data, contains('alternative path'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Arabic output labels remain RTL while evidence rows stay LTR', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: SimulatorOutputPracticeScreen(arabic: true)),
    );
    await tester.pumpAndSettle();
    final snippet = find.byType(SelectableText);
    expect(
      tester.widget<SelectableText>(snippet).textDirection,
      TextDirection.ltr,
    );
    expect(Directionality.of(tester.element(snippet)), TextDirection.rtl);
    await tap(tester, find.byKey(const Key('output-choice-1')));
    await tap(tester, find.byKey(const Key('output-explain')));
    expect(find.text('صحيح'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
