import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/first_routed_lab_screen.dart';
import 'package:net_builder/screens/lab_study_screen.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/services/labs/first_routed_lab.dart';
import 'package:net_builder/services/labs/study_pack.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Prefs extends MemoryService {
  _Prefs(this.values);
  final Map<String, String> values;

  @override
  Future<String?> readPref(String key) async => values[key];

  @override
  Future<void> setPref(String key, String value) async => values[key] = value;
}

void main() {
  void compact(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 660);
    addTearDown(tester.view.reset);
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Widget wrap(MemoryService memory, Widget screen) =>
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.35)),
            child: child!,
          ),
          home: Scaffold(body: screen),
        ),
      );

  testWidgets('narrow first visit recommends a real beginner route', (
    tester,
  ) async {
    compact(tester);
    final memory = _Prefs({});
    addTearDown(memory.dispose);
    await tester.pumpWidget(
      wrap(
        memory,
        LabsScreen(
          onUseBrief: (_, _) =>
              fail('The suggested offline activity must open the lab.'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Build a small network'), findsOneWidget);
    expect(find.text('Guided plan labs'), findsOneWidget);
    expect(find.byKey(const Key('open-output-practice')), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('labs-open-recommendation')));
    expect(find.byType(FirstRoutedLabScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow Arabic landing routes directly to saved lab stage', (
    tester,
  ) async {
    compact(tester);
    final lab = FirstRoutedLab()..addresses[1] = '192.168.20.';
    final memory = _Prefs({
      'labs-language': 'ar',
      FirstRoutedLab.draftKey: lab.saveDraft(1, 0),
    });
    addTearDown(memory.dispose);
    await tester.pumpWidget(wrap(memory, LabsScreen(onUseBrief: (_, _) {})));
    await tester.pumpAndSettle();
    final open = find.byKey(const ValueKey('labs-open-recommendation'));
    expect(find.text('استأنف مختبر التوجيه'), findsOneWidget);
    expect(Directionality.of(tester.element(open)), TextDirection.rtl);
    await tap(tester, open);
    expect(find.byType(FirstRoutedLabScreen), findsOneWidget);
    final stage = find.byKey(const ValueKey('routed-stage-1-0'));
    expect(stage, findsOneWidget);
    // The address fields follow the cable checklist; a small viewport has
    // not built the saved input yet.
    final field = find.byKey(const ValueKey('routed-address-1-1'));
    await tester.scrollUntilVisible(
      field,
      140,
      scrollable: find
          .descendant(of: stage, matching: find.byType(Scrollable))
          .first,
    );
    final editor = tester.widget<EditableText>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    );
    expect(editor.controller.text, '192.168.20.');
    expect(tester.takeException(), isNull);
  });

  testWidgets('study filters show count and protect an answered set', (
    tester,
  ) async {
    compact(tester);
    final memory = _Prefs({});
    addTearDown(memory.dispose);
    await tester.pumpWidget(wrap(memory, const LabStudyScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('matching questions'), findsOneWidget);
    final question = StudyPack.all.first;
    final choice = find.text(question.choices[question.answer]).first;
    await tap(tester, choice);
    expect(find.text('Correct'), findsOneWidget);
    await tap(tester, find.text('Topic and difficulty'));
    final routing = find.widgetWithText(ChoiceChip, 'Routing');
    await tap(tester, routing);
    expect(find.text('Start a different question set?'), findsOneWidget);
    await tap(tester, find.text('Keep this set'));
    expect(find.text('Correct'), findsOneWidget);
    await tap(tester, routing);
    await tap(tester, find.text('Change set'));
    expect(find.text('Correct'), findsNothing);
    expect(
      find.text(
        'Routing · ${StudyPack.filtered(topic: 'Routing').length} matching questions',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
