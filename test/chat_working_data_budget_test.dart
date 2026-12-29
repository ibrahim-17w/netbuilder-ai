import 'dart:async';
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
        addTearDown(() => db.close().timeout(const Duration(seconds: 10)));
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
      Future<void> tick() async {
        await tester.pump(const Duration(milliseconds: 250));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }

      Future<void> settle() async {
        for (var i = 0; i < 30; i++) {
          await tick();
        }
      }

      Future<T> readWhilePumping<T>(String label, Future<T> operation) async {
        // A query may queue behind a widget's SQLite write. Pump until
        // both have made progress rather than blocking that write on the
        // same fake-async scheduler.
        late T value;
        Object? error;
        StackTrace? trace;
        var complete = false;
        unawaited(
          operation.then<void>(
            (result) {
              value = result;
              complete = true;
            },
            onError: (Object problem, StackTrace stack) {
              error = problem;
              trace = stack;
              complete = true;
            },
          ),
        );
        final timer = Stopwatch()..start();
        while (!complete && timer.elapsed < const Duration(seconds: 15)) {
          await tick();
        }
        if (!complete) fail('Timed out waiting for $label');
        if (error != null) Error.throwWithStackTrace(error!, trace!);
        return value;
      }

      Future<List<String>> savedReplies() async {
        final history = await readWhilePumping<List<ChatMessage>>(
          'saved replies',
          memory.recentChat(conversation: 'default'),
        );
        return history.where((m) => !m.isUser).map((m) => m.text).toList();
      }

      Future<String> send(String text) async {
        final before = (await savedReplies()).length;
        final composer = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Message',
        );
        await tester.enterText(composer, text);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        // Pump animations, but wait on the durable reply instead of assuming
        // that a fixed number of frames also finishes asynchronous database IO.
        final wait = Stopwatch()..start();
        while (wait.elapsed < const Duration(seconds: 15)) {
          await tester.pump(const Duration(milliseconds: 250));
          final replies = await savedReplies();
          if (replies.length > before) {
            expect(replies, hasLength(before + 1));
            return replies.last;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
        fail('No persisted reply for: $text');
      }

      Future<NetworkIntent?> recorded() async {
        final row = await readWhilePumping(
          'saved plan state',
          memory.conversationMeta('default'),
        );
        final raw = (row?['stateJson'] ?? '').toString();
        if (raw.isEmpty) return null;
        final state = jsonDecode(raw) as Map;
        final stored = (state['intentJson'] ?? '').toString();
        if (stored.isEmpty) return null;
        return NetworkIntent.fromJson(
          Map<String, dynamic>.from(jsonDecode(stored) as Map),
        );
      }

      await settle();
      await send('Build a network with 1 router, 1 switch and 2 PCs');
      NetworkIntent? initial;
      final stateTimer = Stopwatch()..start();
      while (initial == null &&
          stateTimer.elapsed < const Duration(seconds: 15)) {
        initial = await recorded();
        if (initial == null) await tick();
      }
      expect(initial?.nodes, hasLength(4));
      final before = initial!;
      final oversized = await send(
        'Create a new Packet Tracer network with 950000 switches',
      );
      expect(oversized, contains('950000 switches'));
      expect(oversized, contains('working-data budget'));
      expect((await recorded())?.buildRevision, before.buildRevision);

      final capacity = await send(
        'Create a new Packet Tracer network with 1 router, 1 switch and 6 PCs on LAN 192.168.8.0/29.',
      );
      expect(capacity, contains('7 are required'));
      expect('$oversized\n$capacity', contains('The plan is unchanged'));
      expect((await recorded())?.buildRevision, before.buildRevision);
    },
  );
}
