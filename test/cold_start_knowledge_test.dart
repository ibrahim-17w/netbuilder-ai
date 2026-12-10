import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test(
    'MemoryService.createSchema defers static backfill and searchFts hydrates lazily on first query',
    () async {
      final dir = await Directory.systemTemp.createTemp('nb-cold-start');
      addTearDown(() async {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      });

      final db = await databaseFactoryFfi.openDatabase('${dir.path}/cold.db');
      await MemoryService.createSchema(db);

      // Static corpus has not yet blocked createSchema; fast-path hash check is false.
      expect(await UnifiedKnowledgeStore.isStaticCorpusCurrent(db), isFalse);

      // First FTS query lazily hydrates static docs and returns matching results.
      final hits = await UnifiedKnowledgeStore.searchFts(
        db,
        'ospf adjacency',
        limit: 4,
      );
      expect(hits, isNotEmpty);
      expect(await UnifiedKnowledgeStore.isStaticCorpusCurrent(db), isTrue);

      await db.close();
    },
  );
}
