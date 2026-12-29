import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/lab_study_screen.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/screens/offline_learning_library_screen.dart';
import 'package:net_builder/screens/practice_exam_screen.dart';
import 'package:net_builder/screens/spaced_review_screen.dart';
import 'package:net_builder/services/labs/practice_exam.dart';
import 'package:net_builder/services/labs/spaced_review.dart';
import 'package:net_builder/services/labs/study_outcome_store.dart';
import 'package:net_builder/services/labs/study_pack.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/offline_reference_provenance.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Prefs extends MemoryService {
  final values = <String, String>{};
  @override
  bool get ready => true;
  @override
  Future<String?> readPref(String key) async => values[key];
  @override
  Future<void> setPref(String key, String value) async => values[key] = value;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester t, _Prefs prefs, Widget home) async {
    await t.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: prefs,
        child: MaterialApp(home: home),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target.first);
    await t.tap(target.first);
    await t.pumpAndSettle();
  }

  test('references distinguish reviewed claims from due source checks', () {
    final entry = NetworkStudy.byId('ospf-two-way-expected')!;
    expect(
      OfflineReferenceProvenance.status(entry, DateTime.utc(2026, 12, 29)),
      OfflineReferenceStatus.reviewed,
    );
    expect(
      OfflineReferenceProvenance.status(entry, DateTime.utc(2027, 12, 29)),
      OfflineReferenceStatus.recheckDue,
    );
    expect(OfflineLearningCatalog.search('ospf 2-way'), contains(entry));
    expect(OfflineLearningCatalog.search('OSPF 2-way normal'), contains(entry));
    expect(OfflineLearningCatalog.search('', onlyIds: {entry.id}), [entry]);
  });

  testWidgets(
    'Labs opens offline library, then article and curated related lab',
    (t) async {
      final prefs = _Prefs();
      addTearDown(prefs.dispose);
      await pump(t, prefs, Scaffold(body: LabsScreen(onUseBrief: (_, _) {})));
      await tap(t, find.byKey(const ValueKey('open-offline-learning-library')));
      expect(find.byType(OfflineLearningLibraryScreen), findsOneWidget);
      await t.enterText(
        find.byKey(const ValueKey('offline-library-query')),
        'OSPF 2-way normal',
      );
      await t.pumpAndSettle();
      final entry = NetworkStudy.byId('ospf-two-way-expected')!;
      final item = find.byKey(ValueKey('offline-reference-${entry.id}'));
      await tap(t, item);
      expect(find.text('Source and scope'), findsOneWidget);
      expect(find.textContaining('RFC 2328'), findsWidgets);
      expect(find.textContaining('Related lab:'), findsOneWidget);
    },
  );

  testWidgets('Review keeps early rotated choices and checks commitment', (
    t,
  ) async {
    final prefs = _Prefs();
    addTearDown(prefs.dispose);
    final first = StudyPack.all.first;
    expect(first.firstDisplayedChoice, greaterThan(0));
    await StudyOutcomeStore.record(
      first,
      (first.answer + 1) % first.choices.length,
    );
    await SpacedReviewStore(prefs).setEnabled(true);
    await pump(t, prefs, const SpacedReviewScreen());
    final check = find.byKey(const ValueKey('spaced-review-check-choice'));
    expect(t.widget<FilledButton>(check).onPressed, isNull);
    for (final choice in first.choices) {
      expect(find.text(choice), findsOneWidget);
    }
    expect(find.text(first.explanation), findsNothing);
    await tap(t, find.text(first.choices[first.answer]));
    await tap(t, check);
    expect(find.text(first.explanation), findsOneWidget);
    await tap(t, find.text('Schedule next review'));
    expect(find.textContaining('Next review'), findsOneWidget);
  });

  testWidgets('A timed exam can flag, jump, clear and reopen its position', (
    t,
  ) async {
    final prefs = _Prefs();
    addTearDown(prefs.dispose);
    final form = PracticeExam.forms.first;
    final attempt = PracticeExamAttempt.start(
      DateTime.now(),
      form: form,
    ).answer(form.questions[1], 0, DateTime.now());
    await PracticeExamStore(prefs).save(attempt);
    await pump(t, prefs, PracticeExamScreen(onReviewLab: (_) {}));
    await tap(t, find.text('Question navigator'));
    await tap(t, find.byKey(const ValueKey('exam-jump-1')));
    expect(find.text('Question 2 of ${form.questions.length}'), findsOneWidget);
    await tap(t, find.byKey(const ValueKey('exam-flag-question')));
    await tap(t, find.byKey(const ValueKey('exam-clear-choice')));
    expect((await PracticeExamStore(prefs).load())?.answers, isEmpty);
    await t.pumpWidget(const SizedBox());
    await pump(t, prefs, PracticeExamScreen(onReviewLab: (_) {}));
    expect(find.text('Question 2 of ${form.questions.length}'), findsOneWidget);
    expect(find.text('Remove flag'), findsOneWidget);
  });

  testWidgets(
    'Untimed five-question drill resumes without reselecting its questions',
    (t) async {
      final prefs = _Prefs();
      addTearDown(prefs.dispose);
      await pump(t, prefs, const LabStudyScreen());
      await tap(t, find.byKey(const ValueKey('study-start-drill-5')));
      final snapshot = (await SharedPreferences.getInstance()).getString(
        'netbuilder:untimed-study-drill:v1',
      )!;
      expect(find.text('Question 1 of 5'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await pump(t, prefs, const LabStudyScreen());
      await tap(t, find.byKey(const ValueKey('study-resume-drill')));
      expect(find.text('Question 1 of 5'), findsOneWidget);
      expect(
        (await SharedPreferences.getInstance()).getString(
          'netbuilder:untimed-study-drill:v1',
        ),
        snapshot,
      );
    },
  );
}
