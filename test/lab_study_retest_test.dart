import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/lab_challenge_screen.dart';
import 'package:net_builder/screens/lab_file_workspace.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _LocalFiles implements FileDialogs {
  final Directory folder;
  final List<File> queue = [];
  _LocalFiles(this.folder);
  @override
  Future<String?> pickDirectoryPath({String? dialogTitle}) async => folder.path;
  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async {
    final file = queue.removeAt(0);
    return PickedFile.memory(name: file.uri.pathSegments.last, path: file.path);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final lab = GradedLabCatalog.byId('labs-trunk-repair')!;

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final memory = MemoryService();
    addTearDown(memory.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(home: LabChallengeScreen(lab: lab)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> click(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(f);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> waitFor(WidgetTester t, Finder f) async {
    await t.runAsync(() async {
      for (var i = 0; i < 50; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await t.pump();
        if (f.evaluate().isNotEmpty) return;
      }
    });
    expect(f, findsWidgets);
  }

  testWidgets(
    'actual graded lab reveals concept, inspection, then example in Study only',
    (t) async {
      await open(t);
      final objective = lab.objectives.first;
      // Expand the hint entry, not the copy of the title in the rubric.
      final tile = find.widgetWithText(ExpansionTile, objective.title).last;
      await click(t, tile);
      expect(find.text('Concept'), findsNothing);
      await click(t, find.text('Reveal hint 1 of 3'));
      expect(find.text('Concept'), findsOneWidget);
      expect(find.text('What to inspect'), findsNothing);
      await click(t, find.text('Reveal hint 2 of 3'));
      expect(find.text('What to inspect'), findsOneWidget);
      expect(find.text('Read-only simulator example'), findsNothing);
      await click(t, find.text('Reveal hint 3 of 3'));
      expect(find.text('Read-only simulator example'), findsOneWidget);
      await click(t, find.text('Exam'));
      expect(find.text('Hints are hidden in Exam mode'), findsOneWidget);
      expect(find.text('Concept'), findsNothing);
      expect(find.text('Read-only simulator example'), findsNothing);
      expect(find.text('Explain your result'), findsNothing);
    },
  );

  testWidgets(
    'submit, explain from evidence, clone without overwrite and compare a separately saved revision',
    (t) async {
      final dir = Directory.systemTemp.createTempSync('netbuilder-retest-qa-');
      final source = File('${dir.path}/submitted.pkt');
      final oldCopy = File('${dir.path}/netbuilder-lab-working-copy.pkt');
      final clone = File('${dir.path}/netbuilder-lab-working-copy-2.pkt');
      addTearDown(() {
        for (final f in [clone, oldCopy, source]) {
          if (f.existsSync()) f.deleteSync();
        }
        dir.deleteSync();
      });
      final originalBytes = File(
        'assets/labs/starter-trunk-repair.pkt',
      ).readAsBytesSync();
      final repairedBytes = File(
        'test/fixtures/labs/trunk-correct.pkt',
      ).readAsBytesSync();
      source.writeAsBytesSync(originalBytes);
      final sentinel = Uint8List(originalBytes.length)..[0] = 99;
      oldCopy.writeAsBytesSync(sentinel);
      final files = _LocalFiles(dir)..queue.add(source);
      final priorPicker = FileDialogs.instance;
      FileDialogs.instance = files;
      addTearDown(() => FileDialogs.instance = priorPicker);
      final status = await t.runAsync(
        () async => (await LabSubmissionService.gradeFile(
          lab: lab,
          path: source.path,
          name: 'submitted.pkt',
        )).results.first.status,
      );
      await open(t);
      await click(t, find.text('Submit a saved .pkt'));
      await waitFor(t, find.text('Explain your result'));
      await click(t, find.text('Explain your result'));
      expect(find.text('Check evidence choice'), findsOneWidget);
      expect(
        t
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Check evidence choice'),
            )
            .onPressed,
        isNull,
      );
      await click(
        t,
        find.byWidgetPredicate((w) => w is DropdownButton<LabObjectiveStatus>),
      );
      await click(
        t,
        find.text(switch (status!) {
          LabObjectiveStatus.passed => 'Requirement observed',
          LabObjectiveStatus.failed => 'Mismatch observed',
          LabObjectiveStatus.notChecked => 'Insufficient evidence',
        }).last,
      );
      await click(t, find.text('Check evidence choice'));
      expect(
        find.text('Your choice matches the saved evidence.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Written reasoning is not assessed'),
        findsOneWidget,
      );

      await click(t, find.text('Fix and retest a copy'));
      await waitFor(t, find.text('Create working copy'));
      expect(find.byType(LabFileWorkspace), findsOneWidget);
      expect(
        t
            .widget<Text>(
              find.byKey(const ValueKey('submission-revision-binding')),
            )
            .data,
        'Matches last inspected file revision',
      );
      final output = find.byWidgetPredicate(
        (w) => w is TextField && w.maxLength == 24000,
      );
      await t.ensureVisible(output);
      await t.enterText(
        output,
        'Port        Vlans allowed on trunk\nFa0/24      10',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await click(t, find.text('Review output'));
      expect(
        find.textContaining('User-provided evidence · 1 row'),
        findsOneWidget,
      );
      await click(t, find.text('Create working copy'));
      await waitFor(
        t,
        find.textContaining('Open this working copy in Packet Tracer'),
      );
      expect(clone.readAsBytesSync(), originalBytes);
      expect(oldCopy.readAsBytesSync(), sentinel);
      expect(source.readAsBytesSync(), originalBytes);
      files.queue.add(source);
      await click(t, find.text('Retest saved copy'));
      await waitFor(t, find.textContaining('not the original file'));
      clone.writeAsBytesSync(repairedBytes);
      files.queue.add(clone);
      await click(t, find.text('Retest saved copy'));
      await waitFor(t, find.textContaining('Repaired ·'));
      expect(find.textContaining('Original ·'), findsOneWidget);
      expect(find.text('Repaired · 100 of 100 points earned'), findsOneWidget);
      expect(
        find.text('Stale: belongs to a different file revision'),
        findsOneWidget,
      );
      expect(
        find.text('Native saved-file evidence · 100 of 100 points earned'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Pasted output is stale for this revision'),
        findsOneWidget,
      );
      expect(source.readAsBytesSync(), originalBytes);
      expect(oldCopy.readAsBytesSync(), sentinel);
      expect(clone.readAsBytesSync(), repairedBytes);
    },
  );
}
