import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';

void main() {
  test('new search kinds survive reload and resync exactly once', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('nb-design-fts-');
    final path = '${dir.path}/design.db';
    Database? opened;
    try {
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      opened = db;
      await UnifiedKnowledgeStore.syncStaticCorpus(db);
      for (final pair in [
        ('design:vlsm-host-budget', 'design_lesson'),
        ('iana:ipProtocol:89', 'assigned_number'),
      ]) {
        final rows = await db.query(
          'knowledge_fts',
          columns: ['doc_id', 'kind'],
          where: 'doc_id=? AND kind=?',
          whereArgs: [pair.$1, pair.$2],
        );
        expect(rows.length, 1);
      }
      final hits = await UnifiedKnowledgeStore.searchFts(
        db,
        'Optimistic DAD startup latency',
        kinds: {'design_lesson'},
      );
      expect(hits.any((h) => h.docId == 'design:ipv6-optimistic-dad'), isTrue);
      await db.insert('knowledge_fts', {
        'doc_id': 'learned:user-kept',
        'kind': 'learned',
        'body': 'stored locally',
      });
      await db.update(
        'knowledge_fts_meta',
        {'value': 'old-snapshot'},
        where: 'key=?',
        whereArgs: ['corpus_hash'],
      );
      await db.close();
      opened = null;
      final again = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      opened = again;
      await UnifiedKnowledgeStore.syncStaticCorpus(again);
      final rows = await again.rawQuery(
        "SELECT kind, COUNT(*) AS n,COUNT(DISTINCT doc_id) AS distinct_n FROM knowledge_fts WHERE kind IN ('assigned_number','design_lesson','learned') GROUP BY kind",
      );
      for (final row in rows) {
        expect(row['n'], row['distinct_n'], reason: row['kind'].toString());
      }
      expect(rows.singleWhere((r) => r['kind'] == 'learned')['n'], 1);
      expect(rows.singleWhere((r) => r['kind'] == 'assigned_number')['n'], 590);
    } finally {
      await opened?.close();
      await dir.delete(recursive: true);
    }
  });
}
