import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/lab_file_workspace.dart';
import 'package:net_builder/services/file_dialogs.dart';

class _RepairPicker implements FileDialogs {
  final File repair;
  _RepairPicker(this.repair);

  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async =>
      PickedFile.memory(name: 'repaired.pkt', path: repair.absolute.path);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'first action opens a PKT and no copy actions imply a file is loaded',
    (t) async {
      await t.pumpWidget(const MaterialApp(home: LabFileWorkspace()));
      await t.pumpAndSettle();
      final open = find.byKey(const Key('lab-file-open-pkt'));
      expect(t.widget<FilledButton>(open).onPressed, isNotNull);
      expect(find.byKey(const Key('lab-file-save-copy')), findsNothing);
      expect(find.byKey(const Key('lab-file-open-repaired')), findsNothing);
    },
  );

  testWidgets(
    'narrow RTL workspace opens and switches real revisions in one action group',
    (t) async {
      t.view.physicalSize = const Size(340, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final original = File('assets/labs/starter-trunk-repair.pkt');
      final repair = File('test/fixtures/labs/trunk-correct.pkt');
      final dialogs = FileDialogs.instance;
      FileDialogs.instance = _RepairPicker(repair);
      addTearDown(() => FileDialogs.instance = dialogs);

      Future<void> waitFor(Finder finder) async {
        await t.runAsync(() async {
          for (var i = 0; i < 100; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 30));
            await t.pump();
            if (finder.evaluate().isNotEmpty) return;
          }
          fail('Missing $finder');
        });
        await t.pumpAndSettle();
      }

      await t.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.25)),
            child: child!,
          ),
          home: LabFileWorkspace(
            initialPath: original.absolute.path,
            initialName: 'original.pkt',
            arabic: true,
          ),
        ),
      );
      final compare = find.byKey(const Key('lab-file-open-repaired'));
      await waitFor(compare);
      final save = find.byKey(const Key('lab-file-save-copy'));
      expect(t.widget<FilledButton>(save).onPressed, isNotNull);
      expect(t.getTopLeft(save).dx, greaterThanOrEqualTo(0));
      expect(t.getBottomRight(save).dx, lessThanOrEqualTo(340));
      await t.ensureVisible(compare);
      await t.tap(compare);
      final switcher = find.byKey(const Key('lab-file-revision-switcher'));
      await waitFor(switcher);
      final choices = find.descendant(
        of: switcher,
        matching: find.byType(ChoiceChip),
      );
      expect(t.widget<ChoiceChip>(choices.at(1)).selected, isTrue);
      final first = choices.at(0);
      await t.ensureVisible(first);
      await t.tap(first);
      await t.pumpAndSettle();
      expect(t.widget<ChoiceChip>(first).selected, isTrue);
      expect(find.textContaining('الأصلية · original.pkt'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
