import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/widgets/chat_markdown.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets(
    'generated file keeps its exact reply and basename across a cold reopen',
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
      file.deleteSync();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(ChatFilePathSpan));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ChatFilePathSpan));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.text('The file is no longer at its saved location: ${file.path}'),
        findsOneWidget,
      );
    },
  );
}
