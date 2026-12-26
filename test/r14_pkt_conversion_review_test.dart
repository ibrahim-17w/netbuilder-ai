import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/pkt_plan_import_service.dart';
import 'package:net_builder/services/session_state.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _NoWritePicker extends PluginFileDialogs {
  List<int>? received;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) async {
    received = List.of(bytes);
    return null;
  }
}

const _before = NetworkIntent(
  projectName: 'Old plan',
  nodes: [NetNode(name: 'Before', type: 'pc')],
);
const _after = NetworkIntent(
  projectName: 'Review fixture',
  nodes: [NetNode(name: 'Recognized', type: 'switch')],
);

void main() {
  testWidgets(
    'chat review gates conversion, exact copy cancellation, source changes and save failure',
    (tester) async {
      sqfliteFfiInit();
      SharedPreferences.setMockInitialValues({});
      const originalBytes = [1, 0, 22, 10];
      final dir = Directory.systemTemp.createTempSync('nb-r14-review-');
      final source = File('${dir.path}/source.fixture')
        ..writeAsBytesSync(originalBytes);
      final db = (await tester.runAsync(() async {
        final db = await databaseFactoryFfi.openDatabase('${dir.path}/db');
        await MemoryService.createSchema(db);
        return db;
      }))!;
      final store = MemoryService(injected: db);
      final pickerBefore = FileDialogs.instance;
      final picker = _NoWritePicker();
      FileDialogs.instance = picker;
      addTearDown(() async {
        FileDialogs.instance = pickerBefore;
        await db.close();
        dir.deleteSync(recursive: true);
      });
      await tester.runAsync(() async {
        await store.setSessionState(
          'review',
          SessionState()
              .withIntentJson(jsonEncode(_before.toJson()))
              .withCaptureAnalysis(
                path: source.path,
                name: 'source.pkt',
                analysisJson: jsonEncode({
                  'version': 1,
                  'name': 'source.pkt',
                  'path': source.path,
                }),
              )
              .encode(),
        );
        await store.logChat(
          ChatMessage(
            role: 'model',
            text: 'Review candidate',
            createdAt: '2026-12-22T10:00:00Z',
          ),
          conversation: 'review',
        );
      });
      Future<void> drainIo() async {
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 18)),
          );
          await tester.pump(const Duration(milliseconds: 40));
        }
      }

      Future<SessionState> state() async {
        await drainIo();
        return (await tester.runAsync(() async {
          final row = await store.conversationMeta('review');
          return SessionState.decode(row!['stateJson'] as String);
        }))!;
      }

      Future<void> until(Finder f) async {
        for (var i = 0; i < 50 && f.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(
          f,
          findsWidgets,
          reason: tester
              .widgetList<Text>(find.byType(Text))
              .map((w) => w.data ?? w.textSpan?.toPlainText())
              .whereType<String>()
              .take(28)
              .join(' | '),
        );
        await tester.pump(const Duration(milliseconds: 350));
      }

      Future<void> tap(Finder f) async {
        await until(f);
        await tester.ensureVisible(f);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(f);
        await tester.pump(const Duration(milliseconds: 350));
      }

      await tester.binding.setSurfaceSize(const Size(720, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ChangeNotifierProvider<MemoryService>.value(
          value: store,
          child: MaterialApp(
            home: Scaffold(
              body: ChatScreen(
                initialProject: 'review',
                initialFileAnalysis: {
                  'version': 1,
                  'name': 'source.pkt',
                  'path': source.path,
                },
                pktReviewLoaderOverride: (bytes, _) async =>
                    const ImportedPktPlan(
                      intent: _after,
                      preservedDetails: ['Fixture coverage'],
                      limitations: ['Simulation events not imported'],
                    ),
              ),
            ),
          ),
        ),
      );
      Future<void> requestConversion() async {
        final field = find.byType(TextField).last;
        await until(field);
        await tester.enterText(field, 'Use this file as my lab');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pump();
      }

      await until(find.text('Review candidate'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 350));
      final review = find.text('Review editable conversion');
      final conversion = find.text('Open editable plan');
      await requestConversion();
      await until(review);
      expect(find.text('Unsupported or not verified'), findsOneWidget);
      expect((await state()).intentJson, contains('Before'));
      await tap(find.text('Save separate exact copy'));
      await until(find.textContaining('Cancelled'));
      expect(picker.received, originalBytes);
      expect((await state()).intentJson, contains('Before'));
      await tap(find.text('Keep original only'));
      await until(find.textContaining('editable plan is unchanged'));
      expect(find.text('Done'), findsNothing);

      await requestConversion();
      await until(review);
      source.writeAsBytesSync([9, 9, 9, 9]);
      await tap(conversion);
      await until(find.textContaining('source file changed'));
      expect((await state()).intentJson, contains('Before'));
      source.writeAsBytesSync(originalBytes);

      await requestConversion();
      await until(review);
      await tester.runAsync(
        () => db.execute(
          'CREATE TRIGGER deny_fixture_save BEFORE UPDATE OF stateJson ON conversations '
          'BEGIN SELECT RAISE(IGNORE); END',
        ),
      );
      await tap(conversion);
      await until(find.textContaining('could not be saved'));
      expect((await state()).intentJson, contains('Before'));
      await tester.runAsync(() => db.execute('DROP TRIGGER deny_fixture_save'));

      await requestConversion();
      await until(review);
      await tap(conversion);
      await until(find.textContaining('is the lab now'));
      final finalState = await state();
      expect(finalState.intentJson, contains('Recognized'));
      expect(finalState.intentJson, isNot(contains('Before')));
      expect(source.readAsBytesSync(), originalBytes);
    },
  );
}
