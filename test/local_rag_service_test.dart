import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/chat_service.dart';
import 'package:net_builder/services/diagnosis_case.dart';
import 'package:net_builder/services/local_rag_service.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test(
    'a stale verified flag does not make a generated draft grounding',
    () async {
      final bundle = await LocalRagService.buildGrounding(
        query: 'VLAN trunk forwarding',
        semanticHits: const [
          UnifiedKnowledgeHit(
            docId: 'learned:9',
            kind: 'learned',
            title: 'Trunk forwarding',
            body: 'WRONG: a trunk forwards exactly one VLAN by definition.',
            source: 'semantic',
            score: 0.99,
            verified: true,
            named: true,
          ),
        ],
      );
      expect(bundle.promptBlock, isNot(contains('WRONG')));
      expect(bundle.hits.every((hit) => hit.kind != 'learned'), isTrue);
    },
  );

  test(
    'LocalRagService grounds prompt with FTS5 hits, DiagnosisCase, redacted secrets, and ChatService injects it',
    () async {
      final dir = await Directory.systemTemp.createTemp('nb-rag-test');
      addTearDown(() async {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      });
      final db = await databaseFactoryFfi.openDatabase('${dir.path}/memory.db');
      await MemoryService.createSchema(db);
      final mem = MemoryService(injected: db);
      await mem.syncKnowledgeIndex();

      const dCase = DiagnosisCase(
        checks: [
          DiagnosisCheck(
            command: 'show ip ospf neighbor',
            findings: ['Neighbor 2.2.2.2 stuck in EXSTART'],
            nextCommands: ['show ip ospf interface'],
            facts: ['ospf_stuck_exstart'],
          ),
          DiagnosisCheck(
            command: 'show interfaces Gi0/0',
            findings: ['MTU 1400 on Gi0/0 vs 1500'],
            nextCommands: ['ip mtu 1500'],
            facts: ['mtu_mismatch'],
          ),
        ],
      );

      final bundle = await LocalRagService.buildGrounding(
        query: 'ospf neighbor stuck exstart enable secret TopSecret99!',
        db: db,
        diagnosisCase: dCase,
        pktAnalysis: {
          'name': 'branch.pkt',
          'devices': [
            {'name': 'R1'},
            {'name': 'R2'},
          ],
          'findings': [
            {'device': 'R1', 'summary': 'Gi0/0 MTU mismatch with R2'},
          ],
        },
        maxChars: 2400,
      );

      expect(bundle.hits, isNotEmpty);
      expect(bundle.promptBlock, contains('VERIFIED LOCAL KNOWLEDGE'));
      expect(bundle.promptBlock, contains('ACTIVE TROUBLESHOOTING CASE'));
      expect(
        bundle.promptBlock,
        contains('OSPF EXSTART and MTU mismatch reported separately'),
      );
      expect(bundle.promptBlock, contains('branch.pkt'));
      expect(bundle.promptBlock, isNot(contains('TopSecret99!')));
      expect(bundle.promptBlock.length, lessThanOrEqualTo(2400));

      final system = ChatService.systemContext(
        target: 'packet-tracer',
        rulePacks: '',
        learnedRules: const [],
        preferences: const {},
        knownBlockers: const [],
        unsupportedCapabilities: const [],
        liveState: '',
        groundedKnowledge: bundle.promptBlock,
      );
      expect(system, contains('Grounded local networking references'));
      expect(system, contains('VERIFIED LOCAL KNOWLEDGE'));
    },
  );
}
