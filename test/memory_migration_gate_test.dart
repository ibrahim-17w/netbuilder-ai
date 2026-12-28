import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'dart:io';

/// The stored-privacy migration walked every table on EVERY launch. On a
/// real history that walk cost more than the whole 8s startup deadline, and
/// the app then ran on safe defaults - degraded - on exactly the machine
/// whose history needed protecting. A completed run now records itself in
/// the store's own bookkeeping table.
///
/// The first version of that gate read `PRAGMA user_version`, which sqflite
/// owns for the schema version and stamps (16) on every open. On a real
/// launch the gate therefore always said "done" and the migration never ran,
/// while its test passed: that test opened the store without a version. Every
/// store here is opened exactly as the app opens it.
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // The migration walks legacy credentials through the OS keystore; the
    // test keeps that in memory - protectText verifies every write by
    // reading it back, so the mock must actually store.
    final keystore = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async {
            final args = call.arguments as Map?;
            final key = args?['key'] as String?;
            switch (call.method) {
              case 'read':
                return keystore[key];
              case 'write':
                keystore[key!] = args!['value'] as String;
                return null;
              case 'delete':
                keystore.remove(key);
                return null;
              case 'readAll':
                return Map<String, String>.of(keystore);
            }
            return null;
          },
        );
  });

  /// A store opened through the app's own open path: schema version 16, the
  /// same PRAGMAs, the same on-open hooks.
  Future<(Database, MemoryService)> store(String tag) async {
    final dir = await Directory.systemTemp.createTemp('nb-migration-$tag');
    final db = await MemoryService.openStoreForTest('${dir.path}/memory.db');
    addTearDown(() async {
      await db.close();
      try {
        await dir.delete(recursive: true);
      } catch (_) {
        // A leftover temp directory is not worth failing a test over.
      }
    });
    return (db, MemoryService(injected: db));
  }

  Future<int> schemaVersion(Database db) async =>
      (await db.rawQuery('PRAGMA user_version')).single.values.single as int;

  Map<String, Object> legacyChatRow(String conversation) => {
    'role': 'user',
    'text': 'AAA password SuperSecret123 for the lab',
    'imagesJson': '',
    'actionsJson': '',
    'executedJson': '',
    'createdAt': DateTime.now().toIso8601String(),
    'conversation': conversation,
    'source': '',
  };

  test(
    'a store opened like the app carries the counter the old gate read',
    () async {
      final (db, _) = await store('counter');
      // This is the value the old gate saw on every real launch, and why it
      // always returned without migrating.
      expect(await schemaVersion(db), 16);
    },
  );

  test('on a real launch the first run redacts legacy rows', () async {
    final (db, memory) = await store('first-run');
    await db.insert('chat', legacyChatRow('legacy'));

    await memory.migrateStoredPrivacy();

    final rows = await db.query('chat', where: "conversation = 'legacy'");
    expect(rows.toString(), isNot(contains('SuperSecret123')));
    expect(memory.privacyError, isEmpty);
  });

  test('the privacy gate never writes the schema counter', () async {
    final (db, memory) = await store('counter-untouched');
    await db.insert('chat', legacyChatRow('legacy'));

    await memory.migrateStoredPrivacy();
    await memory.migrateStoredPrivacy();

    // Had the old gate run on a fresh store, it would have stamped the
    // schema counter down to 1 and re-run the whole upgrade chain next open.
    expect(await schemaVersion(db), 16);
  });

  test(
    'a completed migration records itself and skips the second run',
    () async {
      final (db, memory) = await store('gate');
      await memory.migrateStoredPrivacy();

      final marker = await db.query(
        'store_meta',
        where: 'key = ?',
        whereArgs: ['stored_privacy_migration'],
      );
      expect(marker, hasLength(1));

      // A legacy row that arrives after the first run is left alone: proof
      // that the second run gated itself instead of walking the tables again.
      await db.insert('chat', legacyChatRow('later'));
      await memory.migrateStoredPrivacy();
      final rows = await db.query('chat', where: "conversation = 'later'");
      expect(rows.single['text'], contains('SuperSecret123'));
    },
  );

  test(
    'a store from before the bookkeeping table gains it on its next open',
    () async {
      final dir = await Directory.systemTemp.createTemp('nb-migration-older');
      final path = '${dir.path}/memory.db';
      final older = await databaseFactoryFfi.openDatabase(path);
      await MemoryService.createSchema(older);
      // A store written by a build that had no bookkeeping table.
      await older.execute('DROP TABLE store_meta');
      await older.insert('chat', legacyChatRow('legacy'));
      await older.close();

      // The same file, reopened the way the app opens it.
      final db = await MemoryService.openStoreForTest(path);
      final memory = MemoryService(injected: db);
      addTearDown(() async {
        await db.close();
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      });
      await memory.migrateStoredPrivacy();

      final rows = await db.query('chat', where: "conversation = 'legacy'");
      expect(rows.toString(), isNot(contains('SuperSecret123')));
      expect(await schemaVersion(db), 16);
    },
  );

  test('the first run still redacts legacy plaintext rows', () async {
    final dir = await Directory.systemTemp.createTemp('nb-migration-gate2');
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/m2.db');
    await MemoryService.createSchema(db);
    final memory = MemoryService(injected: db);
    addTearDown(() async {
      await db.close();
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });
    await db.insert('chat', legacyChatRow('legacy'));

    await memory.migrateStoredPrivacy();

    final rows = await db.query('chat', where: "conversation = 'legacy'");
    expect(rows.toString(), isNot(contains('SuperSecret123')));
  });
}
