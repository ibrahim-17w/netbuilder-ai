import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The v16 hot indexes: attempts-by-build and clarifications-by-question.
/// Created on fresh stores, added by the re-runnable upgrade step, and
/// skipped (never fatal) on a legacy table that lacks the columns.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  Future<Set<String>> indexNames(Database db) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index'",
    );
    return {for (final row in rows) '${row['name']}'};
  }

  test('a fresh store carries the hot indexes', () async {
    final tmp = Directory.systemTemp.createTempSync('mem-idx-');
    final path = '${tmp.path}${Platform.pathSeparator}memory.db';
    final db = await databaseFactoryFfi.openDatabase(path);
    await MemoryService.createSchema(db);

    final indexes = await indexNames(db);
    expect(indexes, contains('idx_attempts_build'));
    expect(indexes, contains('idx_clarification_question'));
    await db.close();
  });

  test('the v16 upgrade adds them and is safe to run twice', () async {
    final tmp = Directory.systemTemp.createTempSync('mem-idx-up-');
    final path = '${tmp.path}${Platform.pathSeparator}memory.db';
    final db = await databaseFactoryFfi.openDatabase(path);
    await MemoryService.createSchema(db);
    await db.execute('DROP INDEX idx_attempts_build');
    await db.execute('DROP INDEX idx_clarification_question');

    await MemoryService.upgradeSchema(db, 15, 16);
    await MemoryService.upgradeSchema(db, 15, 16);

    final indexes = await indexNames(db);
    expect(indexes, contains('idx_attempts_build'));
    expect(indexes, contains('idx_clarification_question'));
    await db.close();
  });

  test(
    'a legacy attempts table without buildId does not break the upgrade',
    () async {
      final tmp = Directory.systemTemp.createTempSync('mem-idx-legacy-');
      final path = '${tmp.path}${Platform.pathSeparator}memory.db';
      final db = await databaseFactoryFfi.openDatabase(path);
      await db.execute('''
CREATE TABLE attempts(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 projectName TEXT NOT NULL
)''');

      // Must not throw "no such column" - the guard skips the index.
      await MemoryService.upgradeSchema(db, 15, 16);
      final indexes = await indexNames(db);
      expect(indexes, isNot(contains('idx_attempts_build')));
      await db.close();
    },
  );
}
