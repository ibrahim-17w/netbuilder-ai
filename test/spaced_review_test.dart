import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/screens/spaced_review_screen.dart';
import 'package:net_builder/services/labs/practice_skill_map.dart';
import 'package:net_builder/services/labs/spaced_review.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _LocalPrefs extends MemoryService {
  final data = <String, String>{};
  @override
  bool get ready => true;
  @override
  Future<String?> readPref(String key) async => data[key];
  @override
  Future<void> setPref(String key, String value) async => data[key] = value;
}

void main() {
  final miss = DateTime.utc(2026, 4, 20, 8);
  PracticeSkillScore score(
    PracticeSkill skill,
    bool? outcome, [
    DateTime? at,
  ]) => PracticeSkillScore(skill, [
    (
      skill: skill,
      source: SkillSource.gradedFile,
      passed: outcome,
      at: at ?? miss,
    ),
  ]);

  test(
    'only assessed misses make cards, with review metadata kept separately',
    () async {
      final memory = _LocalPrefs();
      final store = SpacedReviewStore(memory);
      final report = PracticeSkillReport([
        score(PracticeSkill.addressing, false),
        score(PracticeSkill.switching, null),
        score(PracticeSkill.routing, true),
      ]);
      expect(await store.enabled, isFalse);
      await store.setEnabled(true);
      expect(await SpacedReviewStore(memory).enabled, isTrue);
      final card = (await store.load(report: report)).single;
      expect(card.skill, PracticeSkill.addressing);
      expect(card.dueAt, miss);
      await store.answer(card, remembered: false, at: miss);
      final retry = (await SpacedReviewStore(
        memory,
      ).load(report: report)).single;
      expect(retry.dueAt, miss.add(const Duration(minutes: 10)));
      await store.answer(card, remembered: true, at: miss);
      expect((await store.load(report: report)).single.dueAt, retry.dueAt);
      await store.answer(retry, remembered: true, at: retry.dueAt);
      final recalled = (await SpacedReviewStore(
        memory,
      ).load(report: report)).single;
      expect(recalled.dueAt, retry.dueAt.add(const Duration(days: 1)));
      await store.answer(recalled, remembered: true, at: recalled.dueAt);
      expect(
        (await store.load(report: report)).single.dueAt,
        recalled.dueAt.add(const Duration(days: 3)),
      );
      final renewed = miss.add(const Duration(days: 8));
      expect(
        (await store.load(
          report: PracticeSkillReport([
            score(PracticeSkill.addressing, false, renewed),
          ]),
        )).single.dueAt,
        renewed,
      );
      expect(
        await store.load(
          report: PracticeSkillReport([
            score(PracticeSkill.addressing, true, renewed),
          ]),
        ),
        isEmpty,
      );
      expect(
        memory.data[SpacedReviewStore.key],
        isNot(contains(card.question.prompt)),
      );
    },
  );

  testWidgets('review UI is opt-in and reports no fabricated missed cards', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 1250);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final memory = _LocalPrefs();
    await tester.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(
          home: Scaffold(body: LabsScreen(onUseBrief: (_, _) {})),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No assessed misses with a review card yet.'),
      findsNothing,
    );
    await tester.ensureVisible(find.text('Spaced review'));
    await tester.tap(find.text('Spaced review'));
    await tester.pumpAndSettle();
    expect(find.byType(SpacedReviewScreen), findsOneWidget);
    await tester.tap(find.text('Enable local reviews'));
    await tester.pumpAndSettle();
    expect(
      find.text('No assessed misses with a review card yet.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Pause reviews'));
    await tester.pumpAndSettle();
    expect(find.text('Enable local reviews'), findsOneWidget);
  });
}
