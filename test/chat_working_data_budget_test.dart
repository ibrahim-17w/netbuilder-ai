import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _OfflineSettings extends SettingsService {
  @override
  Future<String?> getApiKey() async => '';
  @override
  Future<String?> getOpenAiKey() async => '';
}

void main() {
  sqfliteFfiInit();
  testWidgets(
    'Chat reports the exact refused working-data count and retains its saved lab',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      late MemoryService memory;
      await tester.runAsync(() async {
        final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
        addTearDown(db.close);
        await MemoryService.createSchema(db);
        memory = MemoryService(injected: db);
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsService>(
              create: (_) => _OfflineSettings(),
            ),
            ChangeNotifierProvider<MemoryService>.value(value: memory),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ChatScreen(initialProject: 'default')),
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 250));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
      }

      Future<void> send(String text) async {
        final composer = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Message',
        );
        await tester.enterText(composer, text);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await settle();
      }

      Future<NetworkIntent?> recorded() async {
        NetworkIntent? plan;
        await tester.runAsync(() async {
          final row = await memory.conversationMeta('default');
          final raw = (row?['stateJson'] ?? '').toString();
          if (raw.isEmpty) return;
          final state = jsonDecode(raw) as Map;
          final stored = (state['intentJson'] ?? '').toString();
          if (stored.isEmpty) return;
          plan = NetworkIntent.fromJson(
            Map<String, dynamic>.from(jsonDecode(stored) as Map),
          );
        });
        return plan;
      }

      await settle();
      await send('Build a network with 1 router, 1 switch and 2 PCs');
      final before = await recorded();
      expect(before?.nodes, hasLength(4));
      await send('Create a new Packet Tracer network with 950000 switches');
      await send(
        'Create a new Packet Tracer network with 1 router, 1 switch and 6 PCs on LAN 192.168.8.0/29.',
      );
      final after = await recorded();
      expect(after?.buildRevision, before!.buildRevision);
      List<ChatMessage> history = [];
      await tester.runAsync(
        () async => history = await memory.recentChat(conversation: 'default'),
      );
      final replies = history
          .where((m) => !m.isUser)
          .map((m) => m.text)
          .join('\n');
      expect(replies, contains('950000 switches'));
      expect(replies, contains('7 are required'));
      expect(replies, contains('working-data budget'));
      expect(replies, contains('The plan is unchanged'));
    },
  );
}
