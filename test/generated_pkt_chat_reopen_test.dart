import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:net_builder/services/file_dialogs.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/widgets/chat_markdown.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Pick extends PluginFileDialogs {
  String? path;
  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async => path == null
      ? null
      : PickedFile.memory(name: 'relocated.pkt', path: path);
}

void main() {
  for (final signed in [false, true]) {
    testWidgets(
      'generated file keeps its exact reply and basename across a cold reopen; content identity: $signed',
      (tester) async {
        sqfliteFfiInit();
        SharedPreferences.setMockInitialValues({});
        final dir = Directory.systemTemp.createTempSync('nb artifact ');
        final file = File('${dir.path}${Platform.pathSeparator}Campus Lab.pkt')
          ..writeAsStringSync('fake local file');
        final dbPath = '${dir.path}${Platform.pathSeparator}chat.db';
        final now = DateTime.now().toIso8601String();
        final reopened = (await tester.runAsync(() async {
          final original = await databaseFactoryFfi.openDatabase(dbPath);
          await MemoryService.createSchema(original);
          final store = MemoryService(injected: original);
          await store.logChat(
            ChatMessage(
              role: 'assistant',
              actions: [
                if (signed)
                  ChatAction(
                    kind: 'pkt_scan',
                    payload: {
                      'path': file.path,
                      'generatedSha256': sha256
                          .convert(file.readAsBytesSync())
                          .toString(),
                    },
                  ),
              ],
              text: 'Built a .pkt.\n\n- File: `${file.path}`',
              createdAt: now,
            ),
            conversation: 'lab',
          );
          await store.logChat(
            ChatMessage(
              role: 'assistant',
              text: 'Later unrelated reply',
              createdAt: now,
            ),
            conversation: 'lab',
          );
          await original.close();
          return databaseFactoryFfi.openDatabase(dbPath);
        }))!;
        addTearDown(() async {
          await reopened.close();
          dir.deleteSync(recursive: true);
        });
        await tester.pumpWidget(
          ChangeNotifierProvider<MemoryService>(
            create: (_) => MemoryService(injected: reopened),
            child: const MaterialApp(
              home: Scaffold(body: ChatScreen(initialProject: 'lab')),
            ),
          ),
        );
        for (
          var i = 0;
          i < 40 && find.byType(ChatFilePathSpan).evaluate().isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump(const Duration(milliseconds: 60));
        }
        expect(find.text('Campus Lab.pkt'), findsOneWidget);
        expect(find.text('Path: ${file.path}'), findsOneWidget);
        expect(
          tester.widget<ChatFilePathSpan>(find.byType(ChatFilePathSpan)).path,
          file.path,
        );
        final picker = _Pick();
        final previousPicker = FileDialogs.instance;
        FileDialogs.instance = picker;
        addTearDown(() => FileDialogs.instance = previousPicker);
        final moved = File('${dir.path}${Platform.pathSeparator}relocated.pkt');
        file.copySync(moved.path);
        file.deleteSync();
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byType(ChatFilePathSpan));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(ChatFilePathSpan));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump(const Duration(milliseconds: 350));
        if (signed) {
          Future<void> waitFor(Finder f) async {
            for (var i = 0; i < 100 && f.evaluate().isEmpty; i++) {
              await tester.pump(const Duration(milliseconds: 20));
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 30)),
              );
            }
            expect(f, findsOneWidget);
          }

          expect(find.text('Locate original lab file'), findsOneWidget);
          picker.path = moved.path;
          moved.writeAsStringSync('different bytes');
          await tester.runAsync(() => tester.tap(find.text('Locate file')));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 180)),
          );
          await waitFor(find.text('Not the same lab file. Link unchanged.'));
          moved.writeAsStringSync('fake local file');
          await tester.tap(find.byType(ChatFilePathSpan));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 130)),
          );
          await tester.pumpAndSettle();
          await tester.runAsync(() => tester.tap(find.text('Locate file')));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 300)),
          );
          await waitFor(find.text('relocated.pkt'));
          expect(find.text('Path: ${moved.path}'), findsOneWidget);
          final rows = await tester.runAsync(
            () => reopened.query(
              'chat',
              where: 'conversation=?',
              whereArgs: ['lab'],
            ),
          );
          expect(
            rows!.any((r) => (r['text'] as String).contains(moved.path)),
            isTrue,
          );
          return;
        }
        expect(
          find.text(
            'The file is no longer at its saved location: ${file.path}',
          ),
          findsOneWidget,
        );
      },
    );
  }
}
