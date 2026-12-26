import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/lab_study_screen.dart';
import 'package:net_builder/screens/practice_skill_map_screen.dart';
import 'package:net_builder/services/labs/practice_skill_map.dart';
import 'package:net_builder/services/labs/study_outcome_store.dart';
import 'package:net_builder/services/labs/study_pack.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Local extends MemoryService {
  @override
  bool get ready => true;
  @override
  Future<String?> readPref(String key) async => null;
}

final question = StudyPack.all.firstWhere(
  (q) => PracticeSkillMap.forQuestion(q) == PracticeSkill.addressing,
);
int get wrong => (question.answer + 1) % question.choices.length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'one latest assessed Study answer per real question, never a guessed miss',
    () async {
      final before = DateTime.utc(2026, 3, 6);
      await StudyOutcomeStore.record(question, wrong, now: before);
      await StudyOutcomeStore.record(
        question,
        -1,
        now: before.add(const Duration(days: 2)),
      );
      final results = await StudyOutcomeStore.load();
      expect(results, hasLength(1));
      final report = PracticeSkillMap.aggregate(
        study: [...results, (questionId: 'unknown', passed: false, at: before)],
      );
      expect(report.missedConcepts.single.skill, PracticeSkill.addressing);
      expect(
        report.missedQuestions[PracticeSkill.addressing]?.single.id,
        question.id,
      );
      await StudyOutcomeStore.record(
        question,
        question.answer,
        now: before.add(const Duration(days: 1)),
      );
      final updated = PracticeSkillMap.aggregate(
        study: await StudyOutcomeStore.load(),
      );
      expect(updated.missedConcepts, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(prefs.getKeys().single)!;
      expect(stored, isNot(contains(question.prompt)));
      expect(stored, contains('true'));
    },
  );

  testWidgets(
    'Study first click becomes a measured miss and exact prompt can be retried',
    (tester) async {
      final memory = _Local();
      await tester.pumpWidget(
        MaterialApp(home: LabStudyScreen(assignedQuestions: [question])),
      );
      final bad = find.text(question.choices[wrong]);
      await tester.ensureVisible(bad);
      await tester.tap(bad);
      await tester.pumpAndSettle();
      final correction = find.text(question.choices[question.answer]);
      await tester.ensureVisible(correction);
      await tester.tap(correction);
      await tester.pumpAndSettle();
      expect((await StudyOutcomeStore.load()).single.passed, isFalse);
      await tester.pumpWidget(
        ChangeNotifierProvider<MemoryService>.value(
          value: memory,
          child: const MaterialApp(home: PracticeSkillMapScreen()),
        ),
      );
      await tester.pumpAndSettle();
      final exact = find.byKey(const ValueKey('retry-missed-addressing'));
      await tester.ensureVisible(exact);
      expect(find.text('1 missed of 1 assessed checks'), findsOneWidget);
      await tester.tap(exact);
      await tester.pumpAndSettle();
      expect(find.text(question.prompt), findsOneWidget);
      final newAnswer = find.text(question.choices[question.answer]);
      await tester.ensureVisible(newAnswer);
      await tester.tap(newAnswer);
      await tester.pumpAndSettle();
      expect((await StudyOutcomeStore.load()).single.passed, isTrue);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('No recorded misses yet.'),
        350,
      );
      expect(
        find.byKey(const ValueKey('retry-missed-addressing')),
        findsNothing,
      );
    },
  );
}
