import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/knowledge_pack_service.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  Future<MemoryService> freshMem() async {
    final dir = await Directory.systemTemp.createTemp('nb-pack-test');
    addTearDown(() async {
      UnifiedKnowledgeIndex.clearDynamic();
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/memory.db');
    await MemoryService.createSchema(db);
    final mem = MemoryService(injected: db);
    await mem.syncKnowledgeIndex();
    return mem;
  }

  test(
    'exportPack redacts secrets and verifies checksum; importPack never overwrites confirmed concepts',
    () async {
      final sourceMem = await freshMem();
      await sourceMem.saveConcept(
        concept: 'contoso_wan_profile',
        label: 'Contoso WAN',
        answer: 'Use DMVPN phase 3 with password SuperSecretPassword123.',
      );
      await sourceMem.teachOpenQuestion(
        question: 'what is our contoso branch vlan',
        topic: 'contoso branch vlan',
        answer: 'Users sit on VLAN 120 across every branch.',
      );
      await sourceMem.teachPhrasing(
        'check branch wan',
        'explain dmvpn phase 3',
      );

      final exported = await KnowledgePackService.exportPack(sourceMem);
      expect(exported, isNot(contains('SuperSecretPassword123')));

      // Tampered checksum fails cleanly
      final decoded = jsonDecode(exported) as Map<String, dynamic>;
      decoded['sha256'] = '0' * 64;
      await expectLater(
        () => KnowledgePackService.importPack(sourceMem, jsonEncode(decoded)),
        throwsFormatException,
      );

      // Oversized pack (> cap) fails cleanly
      await expectLater(
        () =>
            KnowledgePackService.importPack(sourceMem, exported, maxBytes: 32),
        throwsFormatException,
      );

      // Fresh destination imports all entries and protects confirmed entries on conflict
      final destMem = await freshMem();
      await destMem.saveConcept(
        concept: 'contoso_wan_profile',
        label: 'Contoso WAN',
        answer: 'Production uses WireGuard mesh exclusively with 1420 MTU.',
      );

      final summary = await KnowledgePackService.importPack(destMem, exported);
      expect(summary.importedPhrasings, 1);
      expect(summary.importedAnswers, 1);
      expect(summary.skippedConflicts, greaterThanOrEqualTo(1));

      final destConcepts = await destMem.allConcepts();
      final wan = destConcepts.firstWhere(
        (c) => c.concept == 'contoso_wan_profile',
      );
      expect(wan.answer, contains('WireGuard'));
      expect(wan.verified, isTrue);
    },
  );
}
