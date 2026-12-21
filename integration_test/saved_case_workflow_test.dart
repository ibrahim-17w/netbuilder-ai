import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/theme/app_theme.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart' as mobile_db;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Real-IO paths for this app run. LabFileArchive asks for the application
/// support directory; the build path asks for documents.
class _TempPathProvider extends PathProviderPlatform {
  _TempPathProvider(this.docs, this.support);

  final String docs;
  final String support;

  @override
  Future<String?> getApplicationDocumentsPath() async => docs;

  @override
  Future<String?> getApplicationSupportPath() async => support;
}

Future<void> _drain(WidgetTester tester, {int frames = 24}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder target, {
  int frames = 240,
}) async {
  for (var i = 0; i < frames && target.evaluate().isEmpty; i++) {
    await _drain(tester, frames: 1);
  }
  expect(target, findsWidgets);
}

Future<void> _tapVisible(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target.first);
  await tester.tap(target.first);
  await tester.pump();
}

Future<void> _pumpLabs(WidgetTester tester, MemoryService memory) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<MemoryService>.value(
      value: memory,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: LabsScreen(onUseBrief: (_, _) {})),
      ),
    ),
  );
  await _drain(tester);
}

Future<void> _openWorkspace(WidgetTester tester) async {
  await _tapVisible(tester, find.text('Packet Tracer file workspace'));
  await _waitFor(tester, find.text('Choose a lab rubric'));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final where =
      'platform=${Platform.operatingSystem} '
      '(${Platform.operatingSystemVersion})';
  testWidgets(
    'saves both trunk revisions and reopens their comparison ($where)',
    (tester) async {
      final root = Directory.systemTemp.createTempSync(
        'netbuilder-saved-case-',
      );
      final docs = Directory('${root.path}/docs')..createSync();
      final support = Directory('${root.path}/support')..createSync();
      final realPathProvider = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TempPathProvider(
        docs.path,
        support.path,
      );
      late Database db;
      await tester.runAsync(() async {
        if (Platform.isWindows || Platform.isLinux) {
          sqfliteFfiInit();
          databaseFactory = databaseFactoryFfi;
          db = await databaseFactoryFfi.openDatabase('${root.path}/history.db');
        } else {
          db = await mobile_db.openDatabase('${root.path}/history.db');
        }
        await MemoryService.createSchema(db);
      });
      var memory = MemoryService(injected: db);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(db.close);
        PathProviderPlatform.instance = realPathProvider;
        if (root.existsSync()) root.deleteSync(recursive: true);
      });

      await _pumpLabs(tester, memory);
      // The landing page sorts practice into kinds; the guided
      // troubleshooting guides sit behind their own row.
      await _tapVisible(tester, find.text('Guided troubleshooting'));
      await _waitFor(tester, find.text('Restore guest VLAN connectivity'));
      await _tapVisible(tester, find.text('Restore guest VLAN connectivity'));
      await _waitFor(tester, find.text('Packet Tracer verification steps'));
      await _waitFor(tester, find.text('Generate starting .pkt'));
      await _tapVisible(tester, find.text('Generate starting .pkt'));
      await _waitFor(tester, find.textContaining('40 of 100 points earned'));
      await _waitFor(tester, find.text('Create verified repair copy'));

      // Create the verified repair. Its regrade must reach 100/100 and the
      // comparison must name the trunk port and the objective transition.
      await _tapVisible(tester, find.text('Create verified repair copy'));
      await _waitFor(tester, find.textContaining('100 of 100 points earned'));
      expect(
        find.textContaining('FastEthernet0/24'),
        findsWidgets,
        reason: 'the trunk port is named',
      );
      expect(find.textContaining('allowed VLANs 10'), findsWidgets);
      expect(find.textContaining('10,20'), findsWidgets);
      await _waitFor(tester, find.text('Save case'));

      // Save explicitly. The dialog is app-owned, so it runs on both targets.
      await _tapVisible(tester, find.text('Save case'));
      await _drain(tester, frames: 8);
      final caseName = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      expect(caseName, findsOneWidget);
      await tester.enterText(caseName, 'Native trunk case');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Save case'),
        ),
      );
      await _waitFor(tester, find.text('Saved cases (1)'));

      // Fresh app session: unmount, close the database, reopen it, and build a
      // new MemoryService. Only the prefs row and archived bytes survive.
      await tester.pumpWidget(const SizedBox());
      await _drain(tester, frames: 4);
      await tester.runAsync(() async {
        await db.close();
        if (Platform.isWindows || Platform.isLinux) {
          db = await databaseFactoryFfi.openDatabase('${root.path}/history.db');
        } else {
          db = await mobile_db.openDatabase('${root.path}/history.db');
        }
      });
      memory = MemoryService(injected: db);

      await _pumpLabs(tester, memory);
      await _openWorkspace(tester);
      await _waitFor(tester, find.text('Saved cases (1)'));
      await _tapVisible(tester, find.text('Saved cases (1)'));
      await _drain(tester, frames: 8);
      await _tapVisible(tester, find.text('Native trunk case'));
      await _waitFor(tester, find.textContaining('Original revision ·'));
      await _waitFor(tester, find.textContaining('Repaired revision ·'));
      await _waitFor(tester, find.text('Repaired · trunk-repair-repaired.pkt'));
      expect(find.text('Repaired · trunk-repair-repaired.pkt'), findsOneWidget);
      expect(find.textContaining('Missed → Passed'), findsWidgets);
      expect(find.text('Verification status'), findsOneWidget);
      expect(find.textContaining('Next verification step'), findsWidgets);
      expect(
        find.textContaining('Live verification · Pending'),
        findsOneWidget,
      );

      // The explicit selector controls which file the panel and export name.
      await _tapVisible(tester, find.text('Original'));
      await tester.pump();
      expect(find.text('Original · trunk-repair.pkt'), findsOneWidget);
    },
  );
}
