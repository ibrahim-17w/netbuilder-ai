import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/lab_challenge_screen.dart';
import 'package:net_builder/screens/lab_custom_screen.dart';
import 'package:net_builder/screens/spaced_review_screen.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_attempt_store.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/pinned_criterion_review.dart';
import 'package:net_builder/services/labs/spaced_review.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/widgets/author_accessibility.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final lab = GradedLabCatalog.byId('labs-trunk-repair')!;
final result = LabGrade(
  labId: lab.id,
  labTitle: lab.title,
  labTitleAr: lab.titleAr,
  rubricVersion: lab.rubricVersion,
  fileHash: 'private-example-hash',
  fileName: 'private-test.pkt',
  gradedAt: DateTime.utc(2026, 1).toIso8601String(),
  results: [
    for (var i = 0; i < lab.objectives.length; i++)
      LabObjectiveResult(
        objective: lab.objectives[i],
        status: i == 0
            ? LabObjectiveStatus.failed
            : i == 1
            ? LabObjectiveStatus.passed
            : LabObjectiveStatus.notChecked,
        observed: 'REDACTED-ACTUAL-EVIDENCE',
        observedAr: 'REDACTED-ACTUAL-EVIDENCE',
      ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'author hints only flag weak text; named cable and description are accepted',
    () {
      expect(
        AuthorAccessibility.inspect('See the diagram. Select the red cable.'),
        [AuthorAccessIssue.color, AuthorAccessIssue.diagram],
      );
      expect(
        AuthorAccessibility.inspect('انظر إلى المخطط واختر الرابط الأحمر.'),
        [AuthorAccessIssue.color, AuthorAccessIssue.diagram],
      );
      expect(
        AuthorAccessibility.inspect(
          'See the diagram. Select the red cable on Gi0/1.\nDiagram description: R1 is connected to SW1 on Gi0/1.',
        ),
        isEmpty,
      );
      expect(
        AuthorAccessibility.inspect(
          'Configure VLAN 20 and verify that DHCP assigns an IP.',
        ),
        isEmpty,
      );
    },
  );

  testWidgets(
    'custom assignment form shows an advisory without blocking draft',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MaterialApp(home: LabCustomScreen()));
      await tester.enterText(
        find.byType(TextField).first,
        'See the diagram. Select the red cable. Create VLAN 20.',
      );
      await tester.pumpAndSettle();
      final advisory = find.byKey(
        const ValueKey('lab-author-accessibility-advisory'),
      );
      await tester.ensureVisible(advisory);
      expect(advisory, findsOneWidget);
      final draft = find.widgetWithText(FilledButton, 'Draft the rubric');
      await tester.ensureVisible(draft);
      expect(tester.widget<FilledButton>(draft).onPressed, isNotNull);
      await tester.tap(draft);
      await tester.pumpAndSettle();
      expect(find.textContaining('Review the draft rubric'), findsOneWidget);
    },
  );

  testWidgets(
    'missed practice row pins only safe criterion and review persists',
    (tester) async {
      late MemoryService memory;
      late LabAttempt practice, exam;
      Future<void> settleDb() async {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 90));
          await Future<void>.delayed(const Duration(milliseconds: 26));
        }
      }

      Widget app(Widget body) => ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(home: body),
      );
      await tester.runAsync(() async {
        final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
        addTearDown(db.close);
        await MemoryService.createSchema(db);
        memory = MemoryService(injected: db);
        final repo = LabAttemptStore(memory);
        practice = await repo.record(lab: lab, grade: result);
        exam = await repo.record(lab: lab, grade: result, mode: LabMode.exam);
        await tester.pumpWidget(app(LabChallengeScreen(lab: lab)));
        await settleDb();
      });
      final row = find.byKey(ValueKey('remove-lab-attempt-${practice.id}'));
      await tester.ensureVisible(row);
      await tester.tap(
        find.ancestor(of: row, matching: find.byType(ListTile)).first,
      );
      await tester.pumpAndSettle();
      final pin = find.byKey(const ValueKey('pin-missed-criterion-1'));
      await tester.ensureVisible(pin);
      expect(pin, findsOneWidget);
      expect(
        find.byKey(const ValueKey('pin-missed-criterion-2')),
        findsNothing,
      );
      await tester.runAsync(() async {
        await tester.tap(pin);
        await settleDb();
        final store = PinnedCriterionStore(memory);
        expect(await store.pin(practice, 0), isTrue);
        expect(await store.pin(practice, 1), isFalse);
        expect(await store.pin(exam, 0), isFalse);
        expect((await store.load()).single.number, 1);
        final stored = await memory.readPref(PinnedCriterionStore.key);
        expect(stored, isNot(contains(result.fileHash)));
        expect(stored, isNot(contains(result.fileName)));
        expect(stored, isNot(contains('REDACTED-ACTUAL-EVIDENCE')));
        expect(
          stored,
          isNot(contains(result.results.first.objective.expected)),
        );
        await SpacedReviewStore(memory).setEnabled(true);
        await tester.pumpWidget(app(const SpacedReviewScreen()));
        await settleDb();
      });
      final card = find.byKey(const ValueKey('pinned-criterion-review-card'));
      expect(card, findsOneWidget);
      expect(find.text('Missed criterion 1'), findsOneWidget);
      expect(find.text('REDACTED-ACTUAL-EVIDENCE'), findsNothing);
      await tester.runAsync(() async {
        await tester.ensureVisible(find.text('Mark as remembered'));
        await tester.tap(find.text('Mark as remembered'));
        await settleDb();
        final selected = (await PinnedCriterionStore(memory).load()).single;
        expect(selected.step, 1);
        expect(selected.due.isAfter(DateTime.now()), isTrue);
      });
      expect(card, findsNothing);
    },
  );
}
