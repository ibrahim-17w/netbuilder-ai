import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/break_fix_lab_screen.dart';
import 'package:net_builder/screens/lab_challenge_screen.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/labs/custom_assignment.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/portable_lab_assignment.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Picker implements FileDialogs {
  PickedFile? pick;
  Uint8List? saved;
  String? fileName;
  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async => pick;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) async {
    expect(mimeType, 'application/zip');
    this.fileName = fileName;
    saved = bytes;
    return Uri.file('C:/not-written/assignment.zip');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MissingBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => throw FlutterError('Not bundled');
}

Map<String, Uint8List> _readZip(Uint8List data) {
  final view = ByteData.sublistView(data);
  int u32(int offset) => view.getUint32(offset, Endian.little);
  int u16(int offset) => view.getUint16(offset, Endian.little);
  final end = data.length - 22;
  expect(u32(end), 0x06054b50);
  var at = u32(end + 16);
  final files = <String, Uint8List>{};
  for (var i = 0; i < u16(end + 10); i++) {
    expect(u32(at), 0x02014b50);
    final local = u32(at + 42);
    expect(u32(local), 0x04034b50);
    final start = local + 30 + u16(local + 26) + u16(local + 28);
    final name = ascii.decode(data.sublist(at + 46, at + 46 + u16(at + 28)));
    final bytes = data.sublist(start, start + u32(at + 20));
    files[name] = bytes;
    at += 46 + u16(at + 28) + u16(at + 30) + u16(at + 32);
  }
  expect(at, end);
  return files;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final lab = GradedLabCatalog.byId('labs-trunk-repair')!;
  Future<void> click(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pump();
  }

  Future<void> wait(WidgetTester t, bool Function() done) async {
    await t.runAsync(() async {
      for (var i = 0; i < 50 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 35));
        await t.pump();
      }
    });
    await t.pumpAndSettle();
    expect(done(), isTrue);
  }

  Future<void> screen(WidgetTester t, {bool arabic = false}) async {
    t.view.physicalSize = Size(arabic ? 380 : 900, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final memory = MemoryService();
    addTearDown(memory.dispose);
    await t.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(
          home: LabChallengeScreen(lab: lab, arabic: arabic),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  test(
    'published ZIP includes only two public briefs and exact catalog starter',
    () async {
      final portable = await PortableLabAssignment.create(lab);
      expect(portable.includedStarter, isTrue);
      final files = _readZip(portable.bytes);
      expect(files.keys, [
        'instructions-en.txt',
        'instructions-ar.txt',
        'starter.pkt',
      ]);
      expect(files['starter.pkt'], File(lab.starterAsset!).readAsBytesSync());
      final en = utf8.decode(files['instructions-en.txt']!);
      expect(en, contains(lab.briefEn));
      expect(
        en,
        contains(
          '${lab.objectives.first.title}: ${lab.objectives.first.points}',
        ),
      );
      expect(en, isNot(contains('assets/labs')));
      expect(utf8.decode(files['instructions-ar.txt']!), contains(lab.briefAr));
      final missing = await PortableLabAssignment.create(
        lab,
        bundle: _MissingBundle(),
      );
      expect(missing.includedStarter, isFalse);
      final noStarter = _readZip(missing.bytes);
      expect(noStarter, isNot(contains('starter.pkt')));
      expect(
        utf8.decode(noStarter['instructions-en.txt']!),
        contains('No starter file is included'),
      );
    },
  );

  test(
    'a custom ZIP excludes draft/private parameters and refuses sensitive public copy',
    () async {
      final private = CustomAssignmentBuilder.draft(
        'Configure VLAN 730 on two switches. password never-copy',
      ).toLab();
      final zip = _readZip(
        (await PortableLabAssignment.create(
          private,
          publicInstructions: 'Practice configuring the campus switches.',
        )).bytes,
      );
      for (final file in zip.values) {
        final text = utf8.decode(file);
        expect(text, contains('Practice configuring the campus switches.'));
        expect(text, isNot(contains('730')));
        expect(text, isNot(contains('never-copy')));
        expect(text, isNot(contains('params')));
      }
      await expectLater(
        PortableLabAssignment.create(
          private,
          publicInstructions: 'password privileged123',
        ),
        throwsFormatException,
      );
      await expectLater(
        PortableLabAssignment.create(
          private,
          publicInstructions: r'Open C:\private\answers.pkt',
        ),
        throwsFormatException,
      );
    },
  );

  testWidgets(
    'real Study handout button writes ZIP; Exam offers neither tool',
    (t) async {
      final dialogs = _Picker();
      final original = FileDialogs.instance;
      FileDialogs.instance = dialogs;
      addTearDown(() => FileDialogs.instance = original);
      await screen(t);
      await click(t, find.text('Save portable assignment'));
      await wait(t, () => dialogs.saved != null);
      expect(dialogs.fileName, 'netbuilder-assignment.zip');
      expect(_readZip(dialogs.saved!).keys, contains('starter.pkt'));
      await click(t, find.text('Exam'));
      await t.pumpAndSettle();
      expect(find.text('Check before starting'), findsNothing);
      expect(find.text('Save portable assignment'), findsNothing);
    },
  );

  testWidgets(
    'real preflight checks saved file evidence without answers; offline lab opens',
    (t) async {
      final dialogs = _Picker();
      final original = FileDialogs.instance;
      FileDialogs.instance = dialogs;
      addTearDown(() => FileDialogs.instance = original);
      final bytes = File(lab.starterAsset!).readAsBytesSync();
      dialogs.pick = PickedFile.memory(
        name: 'broken-starter.pkt',
        bytes: bytes,
      );
      await screen(t);
      await click(t, find.text('Check before starting'));
      await t.pumpAndSettle();
      expect(find.text('Pending file check'), findsWidgets);
      await click(t, find.text('Choose .pkt to check'));
      await wait(
        t,
        () => find.text('Checkable from saved evidence').evaluate().isNotEmpty,
      );
      expect(find.text('Objective results'), findsNothing);
      expect(find.text('Create verified repair copy'), findsNothing);
      expect(find.text('Requires live Packet Tracer'), findsOneWidget);
      expect(find.text(lab.objectives.first.expected), findsNothing);
      dialogs.pick = PickedFile.memory(
        name: 'corrupt.pkt',
        bytes: Uint8List.fromList([1, 2, 3]),
      );
      await click(t, find.text('Choose .pkt to check'));
      await wait(
        t,
        () => find.text('File could not be read').evaluate().isNotEmpty,
      );
      expect(find.text('Checkable from saved evidence'), findsNothing);
      await click(t, find.text('Open offline practice'));
      await t.pumpAndSettle();
      expect(find.byType(BreakFixLabScreen), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'the same Arabic Study entry and translated preflight fit on a phone',
    (t) async {
      await screen(t, arabic: true);
      await click(t, find.text('تحقّق قبل البدء'));
      await t.pumpAndSettle();
      expect(find.text('افتح التدريب دون اتصال'), findsOneWidget);
      expect(
        Directionality.of(t.element(find.text('افتح التدريب دون اتصال'))),
        TextDirection.rtl,
      );
      expect(t.takeException(), isNull);
    },
  );
}
