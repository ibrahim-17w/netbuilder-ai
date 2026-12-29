import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/assistant_pipeline.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/phrasing_memory_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test(
    'paired route evidence stays local and read-only even with cloud enabled',
    () async {
      final result = await AssistantPipeline.evaluate(
        rawText: r'''
Compare the route in each direction.
alice@edge-a:~$ ip route get 198.51.100.8 from 192.0.2.4
198.51.100.8 from 192.0.2.4 via 192.0.2.1 dev eth0
bob@edge-b:~$ ip route get 192.0.2.4 from 198.51.100.8
RTNETLINK answers: Network is unreachable
''',
        target: 'packet-tracer',
        allowsCloud: true,
        autoOnlineLookup: true,
        semanticSearch: (_) async => throw StateError('No cloud lookup needed'),
      );
      expect(result.offlineReply?.readOnlyDiagnostics, isTrue);
      expect(result.offlineReply?.repairedPlan, isNull);
      expect(result.offlineReply?.text, contains('edge-a'));
      expect(result.offlineReply?.text, contains('edge-b'));
      expect(result.cliReport, isNull);
      expect(result.ragHits, isEmpty);
      expect(result.shouldAutoLookup, isFalse);
    },
  );

  test(
    'pipeline reads a specific pasted trunk table before generic CLI or retrieval',
    () async {
      final result = await AssistantPipeline.evaluate(
        rawText:
            '''Why is VLAN 20 not crossing Gi0/1? Here is show interfaces trunk:
Port        Mode         Encapsulation  Status        Native vlan
Gi0/1       on           802.1q         trunking      1
Port        Vlans allowed on trunk
Gi0/1       10,20,30
Port        Vlans allowed and active in management domain
Gi0/1       10,30
Port        Vlans in spanning tree forwarding state and not pruned
Gi0/1       10,30
''',
        target: 'packet-tracer',
        allowsCloud: true,
        autoOnlineLookup: true,
        semanticSearch: (_) async =>
            throw StateError('Evidence should not need retrieval'),
      );
      expect(result.cliReport, isNull);
      expect(
        result.offlineReply!.text.toLowerCase(),
        contains('show vlan id 20'),
      );
      expect(result.ragHits, isEmpty);
      expect(result.shouldAutoLookup, isFalse);
    },
  );

  test(
    'AssistantPipeline routes CLI output, rewrites learned phrasings, and computes lookup flags',
    () async {
      final dir = await Directory.systemTemp.createTemp('nb-pipeline-test');
      addTearDown(() async {
        PhrasingMemoryService.clearIndex();
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      });
      final db = await databaseFactoryFfi.openDatabase('${dir.path}/memory.db');
      await MemoryService.createSchema(db);
      final mem = MemoryService(injected: db);
      await mem.syncKnowledgeIndex();

      // 1. CLI output bypasses chat/plan synthesis cleanly
      final cliDecision = await AssistantPipeline.evaluate(
        rawText: '''
Interface                  IP-Address      OK? Method Status                Protocol
GigabitEthernet0/0         10.0.0.1        YES manual up                    up
GigabitEthernet0/1         unassigned      YES unset  administratively down down
''',
        target: 'packet-tracer',
        db: db,
      );
      expect(cliDecision.cliReport, isNotNull);
      expect(cliDecision.cliReport!.command, 'show ip interface brief');
      expect(cliDecision.offlineReply, isNull);

      // 2. Phrasing memory rewrite runs before NLU & offline reply
      await mem.teachPhrasing('check core ospf neighbors', 'what is ospf');
      final phrased = await AssistantPipeline.evaluate(
        rawText: 'check core ospf neighbors',
        target: 'packet-tracer',
        db: db,
      );
      expect(phrased.rewrittenQuery, 'what is ospf');
      expect(phrased.offlineReply, isNotNull);
      expect(phrased.offlineReply!.text.toLowerCase(), contains('ospf'));

      // 3. Uncovered networking question flags lookup chip vs auto-lookup cleanly
      final uncoveredChip = await AssistantPipeline.evaluate(
        rawText: 'how do i document rack elevation',
        target: 'packet-tracer',
        db: db,
        allowsCloud: true,
        autoOnlineLookup: false,
      );
      expect(uncoveredChip.offlineReply!.intent, 'missing');
      expect(uncoveredChip.shouldOfferLookupChip, isTrue);
      expect(uncoveredChip.shouldAutoLookup, isFalse);

      final uncoveredAuto = await AssistantPipeline.evaluate(
        rawText: 'how do i document rack elevation',
        target: 'packet-tracer',
        db: db,
        allowsCloud: true,
        autoOnlineLookup: true,
      );
      expect(uncoveredAuto.shouldAutoLookup, isTrue);
      expect(uncoveredAuto.shouldOfferLookupChip, isFalse);
    },
  );
}
