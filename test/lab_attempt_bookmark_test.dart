import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/lab_challenge_screen.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_attempt_store.dart';
import 'package:net_builder/services/labs/lab_grade_receipt.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/labs/lab_teaching_moment.dart';
import 'package:net_builder/services/labs/saved_lab_case.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final lab = GradedLabCatalog.byId('labs-trunk-repair')!;

LabGrade grade(String label, {int version = 1}) => LabGrade(
  labId: lab.id,
  labTitle: lab.title,
  labTitleAr: lab.titleAr,
  rubricVersion: version,
  fileHash: 'shared-file-hash',
  fileName: 'sensitive-filename.pkt',
  gradedAt: DateTime.utc(2026, 3, version).toIso8601String(),
  results: [
    for (final criterion in lab.objectives)
      LabObjectiveResult(
        objective: criterion,
        status: LabObjectiveStatus.failed,
        observed: label,
        observedAr: label,
      ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'only the chosen attempt is removed from reopened SQLite, with shared case files untouched',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'netbuilder-teaching-qa-',
      );
      final path = '${root.path}/test.db';
      var db = await databaseFactoryFfi.openDatabase(path);
      addTearDown(() async {
        if (db.isOpen) await db.close();
        await root.delete(recursive: true);
      });
      await MemoryService.createSchema(db);
      var memory = MemoryService(injected: db);
      var attempts = LabAttemptStore(memory);
      final starter = File(lab.starterAsset!);
      final original = await LabSubmissionService.inspectBytes(
        await starter.readAsBytes(),
        'starter.pkt',
      );
      final repaired = await LabSubmissionService.inspectBytes(
        File('test/fixtures/labs/trunk-correct.pkt').readAsBytesSync(),
        'repair.pkt',
      );
      final caseStore = SavedLabCaseStore(memory, root: root);
      final savedCase = await caseStore.save(
        name: 'Shared revision',
        lab: lab,
        original: original,
        repaired: repaired,
      );
      final originalCopy = await LabFileArchive.find(original.hash, root: root);
      final actual = original.grade(lab);
      final selected = await attempts.record(lab: lab, grade: actual);
      final other = await attempts.record(lab: lab, grade: actual);
      final exam = await attempts.record(
        lab: lab,
        grade: actual,
        mode: LabMode.exam,
        timed: true,
      );
      final bookmarks = const LabTeachingMomentStore();
      final mark = await bookmarks.save(selected, 1, 'private-study-journal');
      expect(mark.matches(selected), isTrue);
      expect(mark.matches(other), isFalse);
      await expectLater(bookmarks.save(exam, 0, ''), throwsArgumentError);
      final concurrent = attempts.record(lab: lab, grade: actual);
      final removed = attempts.remove(lab.id, selected.id);
      final newest = await concurrent;
      expect(await removed, isTrue);
      expect(await attempts.remove(lab.id, selected.id), isFalse);
      await db.close();
      memory.dispose();
      db = await databaseFactoryFfi.openDatabase(path);
      memory = MemoryService(injected: db);
      addTearDown(memory.dispose);
      attempts = LabAttemptStore(memory);
      expect((await attempts.load(lab.id)).map((row) => row.id).toSet(), {
        other.id,
        exam.id,
        newest.id,
      });
      expect(
        (await SavedLabCaseStore(memory, root: root).byId(savedCase.id))?.id,
        savedCase.id,
      );
      expect(await originalCopy!.readAsBytes(), await starter.readAsBytes());
      expect(await bookmarks.load(lab.id), hasLength(1));
      expect(await attempts.byId(lab.id, mark.attemptId), isNull);
      expect(
        (await memory.allPrefs()).values.join(),
        isNot(contains('private-study-journal')),
      );
      expect(
        LabGradeReceipt.forFile(actual).toPrintableHtml(),
        isNot(contains('private-study-journal')),
      );
    },
  );

  testWidgets(
    'real challenge bookmarks exact criterion, cancels deletion and retains private orphan',
    (t) async {
      final db = (await t.runAsync(() async {
        final handle = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
        );
        await MemoryService.createSchema(handle);
        return handle;
      }))!;
      final memory = MemoryService(injected: db);
      addTearDown(memory.dispose);
      addTearDown(db.close);
      final store = LabAttemptStore(memory);
      final rows = (await t.runAsync(
        () async => [
          await store.record(lab: lab, grade: grade('exact-older-evidence')),
          await store.record(
            lab: lab,
            grade: grade('different-newer-evidence', version: 2),
          ),
          await store.record(
            lab: lab,
            grade: grade('exam-evidence', version: 3),
            mode: LabMode.exam,
          ),
        ],
      ))!;
      final old = rows.first;
      final oldRemove = find.byKey(ValueKey('remove-lab-attempt-${old.id}'));
      await _mount(t, memory, ready: oldRemove);
      await _tap(
        t,
        find
            .ancestor(of: oldRemove, matching: find.byType(ListTile))
            .singleFinder,
      );
      await _tap(t, find.byKey(const ValueKey('bookmark-criterion-2')));
      await t.enterText(
        find.byKey(const ValueKey('private-teaching-note')),
        'my exact private note',
      );
      await _tap(t, find.text('Save bookmark'));
      final bookmark = find.byKey(ValueKey('moment-1-${old.id}'));
      await _pumpUntil(t, bookmark);
      await _tap(
        t,
        find
            .ancestor(
              of: find.byKey(ValueKey('remove-lab-attempt-${rows[1].id}')),
              matching: find.byType(ListTile),
            )
            .singleFinder,
      );
      expect(find.text('different-newer-evidence'), findsWidgets);
      await _tap(t, bookmark);
      await _pumpUntil(t, find.text('exact-older-evidence'));
      expect(find.text('exact-older-evidence'), findsWidgets);
      expect(find.text('different-newer-evidence'), findsNothing);
      expect(
        t.getTopLeft(find.byKey(const ValueKey('bookmark-criterion-2'))).dy,
        inInclusiveRange(0, 500),
      );

      await _tap(t, oldRemove);
      expect(find.text('Remove this saved attempt?'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('sensitive-filename.pkt'),
        ),
        findsNothing,
      );
      await _tap(t, find.text('Cancel'));
      expect(oldRemove, findsOneWidget);
      await _tap(t, oldRemove);
      await _tap(t, find.text('Remove attempt'));
      await _pumpUntil(t, find.textContaining('Original attempt unavailable'));
      expect(oldRemove, findsNothing);
      expect(find.textContaining('my exact private note'), findsOneWidget);
      expect(t.widget<ListTile>(bookmark).onTap, isNull);
      for (final saved in rows.skip(1)) {
        expect(
          find.byKey(ValueKey('remove-lab-attempt-${saved.id}')),
          findsOneWidget,
        );
      }
      await t.pumpWidget(const SizedBox.shrink());
      await _mount(t, memory, ready: bookmark, arabic: true);
      expect(find.textContaining('المحاولة الأصلية غير متاحة'), findsOneWidget);
      expect(find.textContaining('my exact private note'), findsOneWidget);
      await _tap(t, find.byKey(ValueKey('remove-lab-attempt-${rows[2].id}')));
      expect(find.text('هل تريد حذف هذه المحاولة المحفوظة؟'), findsOneWidget);
      await _tap(t, find.text('إلغاء'));
      expect(
        find.byKey(ValueKey('remove-lab-attempt-${rows[2].id}')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
}

extension on Finder {
  Finder get singleFinder => first;
}

Future<void> _mount(
  WidgetTester t,
  MemoryService memory, {
  required Finder ready,
  bool arabic = false,
}) async {
  t.view.physicalSize = const Size(480, 970);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ChangeNotifierProvider.value(
      value: memory,
      child: MaterialApp(
        home: LabChallengeScreen(lab: lab, arabic: arabic),
      ),
    ),
  );
  await _pumpUntil(t, ready);
}

Future<void> _pumpUntil(WidgetTester t, Finder finder) async {
  await t.runAsync(() async {
    for (var i = 0; i < 45 && finder.evaluate().isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      await t.pump();
    }
  });
  await t.pumpAndSettle();
  expect(finder, findsWidgets);
}

Future<void> _tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pump();
  await t.pumpAndSettle();
}
