import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/chat_turn_continuity.dart';
import 'package:net_builder/services/dhcp_pool_plan.dart';
import 'package:net_builder/services/validator_service.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/pkt_capture_analysis.dart';
import 'package:net_builder/services/request_understanding/request_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';

const office = 'Build 2 routers, 2 switches, 4 PCs and 1 server.';
const dhcpBrief =
    'Build 1 router, 1 switch, 1 PC and 1 server on LAN 192.168.8.0/24. SRV1: DHCP and DNS.';
NetworkIntent parse(String text) => NetworkIntent.parseSimple('matrix', text);
String snapshot(NetworkIntent intent) => jsonEncode(intent.toJson());
Iterable<String> ips(NetworkIntent intent, String name) =>
    intent.addressing.where((a) => a.node == name).map((a) => a.ipCidr);

RequestCoordinatorOutcome change(NetworkIntent base, String message) {
  final normalized = ChatTurnContinuity.isGroupedAddition(message)
      ? ChatTurnContinuity.canonicalGroup(message)!
      : ChatTurnContinuity.editText(message, hasPlan: true);
  final legacy = NetworkIntent.followUp(
    previous: base,
    previousBrief: office,
    brief: normalized,
    parsed: parse(normalized),
    project: 'matrix',
  );
  return RequestCoordinator.coordinate(
    text: normalized,
    turnId: 'qa',
    conversationId: 'qa',
    projectId: 'qa',
    target: 'packet-tracer',
    base: base,
    baseBrief: office,
    legacyCandidate: legacy.plan,
    legacyBrief: legacy.brief,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const inventories = <(String, Map<String, int>)>[
    (
      'Build 1 router, 1 switch and 6 PCs for my apartment.',
      {'router': 1, 'switch': 1, 'pc': 6},
    ),
    (
      'Need 2 routers, 2 switches, 4 PCs and 1 server.',
      {'router': 2, 'switch': 2, 'pc': 4, 'server': 1},
    ),
    ('build 2 switches and 8 workstations', {'switch': 2, 'pc': 8}),
    ('Make a lab with 1 router and 2 laptops.', {'router': 1, 'laptop': 2}),
    (
      'One router, one switch and three PCs.',
      {'router': 1, 'switch': 1, 'pc': 3},
    ),
    (
      '1 router, 1 switch, 1 AP, 2 tablets, 1 smartphone.',
      {'router': 1, 'switch': 1, 'wireless': 1, 'tablet': 2, 'smartphone': 1},
    ),
    (
      'Please make 1 router, 1 switch and 1 printer.',
      {'router': 1, 'switch': 1, 'printer': 1},
    ),
    (
      'Build 1 router, 1 switch and 2 IP phones.',
      {'router': 1, 'switch': 1, 'phone': 2},
    ),
    (
      'Build 1 router, 1 switch, 1 firewall and 1 cloud.',
      {'router': 1, 'switch': 1, 'firewall': 1, 'cloud': 1},
    ),
    (
      'I want 1 router, 1 switch and 24 PCs.',
      {'router': 1, 'switch': 1, 'pc': 24},
    ),
    ('Build 2 routers and 1 hub.', {'router': 2, 'hub': 1}),
    ('Build 1 switch and 6 PCs with no routers.', {'switch': 1, 'pc': 6}),
    (
      'Build this: 1 router (2911), 1 switch (2960), 1 PC.',
      {'router': 1, 'switch': 1, 'pc': 1},
    ),
    (
      'Make a network with 2 routers, 4 switches and 63 PCs.',
      {'router': 2, 'switch': 4, 'pc': 63},
    ),
    (
      '1 router, 6 switches and 125 PCs.',
      {'router': 1, 'switch': 6, 'pc': 125},
    ),
    (
      'Build 1 router, 10 switches and 128 PCs.',
      {'router': 1, 'switch': 10, 'pc': 128},
    ),
    (
      'اعمل شبكة فيها ١ router و١ switch و٤ PCs',
      {'router': 1, 'switch': 1, 'pc': 4},
    ),
    (
      'شبكة فيها ۲ router و ۲ switch و ۶ PC',
      {'router': 2, 'switch': 2, 'pc': 6},
    ),
    (
      'Build 1 router, 1 switch, 1 file server and 4 PCs.',
      {'router': 1, 'switch': 1, 'server': 1, 'pc': 4},
    ),
    (
      'build 1 router, 1 switch, 3 servers and 2 PCs in Packet Tracer',
      {'router': 1, 'switch': 1, 'server': 3, 'pc': 2},
    ),
    (
      '1 switch and 2 PCs on LAN 172.21.11.0/24, no router.',
      {'switch': 1, 'pc': 2},
    ),
    (
      '1 router, 1 switch, 2 desktops and 1 laptop.',
      {'router': 1, 'switch': 1, 'pc': 2, 'laptop': 1},
    ),
  ];
  for (final row in inventories) {
    test('inventory: ${row.$1}', () {
      final n = parse(row.$1);
      final counts = <String, int>{};
      for (final d in n.nodes) {
        counts.update(d.type, (v) => v + 1, ifAbsent: () => 1);
      }
      expect(counts, row.$2, reason: n.notes.join(' '));
      if (row.$1.contains('1 switch and 24 PCs')) {
        // The builder must not add a switch the user didn't request; the
        // app must surface physical port limits before attempting export.
        expect(
          ValidatorService.validate(
            n,
            target: 'packet-tracer',
          ).where((i) => i.blocks && i.message.contains('has only')),
          isNotEmpty,
        );
      }
      final names = n.nodes.map((d) => d.name).toSet();
      expect(names, hasLength(n.nodes.length));
      expect(
        n.links.every(
          (l) => names.contains(l.a) && names.contains(l.b) && l.a != l.b,
        ),
        isTrue,
      );
    });
  }

  const addresses = <(String, String, String, String)>[
    (
      '1 router, 1 switch and 1 PC on LAN 172.19.1.4/30.',
      'PC1',
      '255.255.255.252',
      '172.19.1.5',
    ),
    (
      '1 router, 1 switch and 3 PCs on LAN 10.23.16.8/29.',
      'PC3',
      '255.255.255.248',
      '10.23.16.9',
    ),
    (
      '1 router, 1 switch, 5 PCs on LAN 192.168.58.64/29.',
      'PC5',
      '255.255.255.248',
      '192.168.58.65',
    ),
    (
      '1 router, 1 switch, 10 PCs on LAN 172.30.24.112/28.',
      'PC10',
      '255.255.255.240',
      '172.30.24.113',
    ),
    (
      '1 router, 1 switch, 13 PCs on LAN 10.4.0.192/28.',
      'PC13',
      '255.255.255.240',
      '10.4.0.193',
    ),
    (
      '1 router, 1 switch, 4 PCs on LAN 192.168.0.128/26.',
      'PC4',
      '255.255.255.192',
      '192.168.0.129',
    ),
    (
      '1 router, 2 switches, 22 PCs on LAN 10.2.5.64/27.',
      'PC22',
      '255.255.255.224',
      '10.2.5.65',
    ),
    (
      '1 router, 1 switch, 3 PCs on LAN 172.18.0.0/23.',
      'PC3',
      '255.255.254.0',
      '172.18.0.1',
    ),
    (
      '1 router, 1 switch, 3 PCs on LAN 10.13.0.0/24, gateway 10.13.0.10.',
      'PC3',
      '255.255.255.0',
      '10.13.0.10',
    ),
    (
      '1 router, 1 switch, 3 PCs on LAN 192.168.71.128/26, gateway 192.168.71.134.',
      'PC3',
      '255.255.255.192',
      '192.168.71.134',
    ),
    (
      '1 switch and 2 PCs on LAN 10.0.0.0/30 with no routers.',
      'PC2',
      '255.255.255.252',
      '0.0.0.0',
    ),
  ];
  for (final row in addresses) {
    test('IPv4: ${row.$1}', () {
      final p = parse(row.$1);
      final c = PacketTracerAdapter.endpointIpConfig(p, row.$2);
      expect(c['ip'], isNot('0.0.0.0'));
      expect(c['mask'], row.$3);
      expect(c['gw'], row.$4);
      expect(
        p.addressing.map((a) => a.ipCidr.split('/').first).toSet(),
        hasLength(p.addressing.length),
      );
      expect(c['ip'], isNot(c['gw']));
    });
  }
  for (final brief in [
    '1 router, 1 switch, 6 PCs on LAN 192.168.33.8/29.',
    '1 router, 1 switch, 2 PCs on LAN 172.20.18.4/30.',
    '1 router, 1 switch, 1 PC on LAN 192.168.53.0/31.',
    '1 router, 1 switch, 1 PC on LAN 10.1.1.2/32.',
    '1 switch and 3 PCs on LAN 172.24.0.16/30 with no routers.',
    '1 router, 1 switch, 17 PCs on LAN 10.7.0.0/28.',
  ]) {
    test('IPv4 no silent oversubscription: $brief', () {
      final p = parse(brief);
      expect(p.planningSource, 'address-capacity-review');
      expect(p.nodes, isEmpty);
      expect(p.addressing, isEmpty);
    });
  }
  const edits = <(String, int, int)>[
    ('add 1 PC', 5, 1),
    ('ad 3 pcs', 7, 1),
    ('add two PCs', 6, 1),
    ('ضيف ٢ PC', 6, 1),
    ('ضيف ۳ PCs', 7, 1),
    ('add 2 servers', 4, 3),
    ('زيد 1 server', 4, 2),
    ('add 2 PCs and 1 server', 6, 2),
    ('ضيف ٢ PCs and ٣ servers', 6, 4),
    ('add 1 PC to SW2', 5, 1),
    ('Add 2 PCs to SW1', 6, 1),
    ('Add 1 server to SW2', 4, 2),
  ];
  for (final row in edits) {
    test('local follow-up keeps old plan: ${row.$1}', () {
      final base = parse(office);
      final orig = snapshot(base);
      final r = change(base, row.$1);
      if (RegExp(
        r'\bserver to SW[0-9]+\b',
        caseSensitive: false,
      ).hasMatch(row.$1)) {
        // Unsupported placement must not crash or silently wire elsewhere.
        expect(r.isBlocked, isTrue);
        expect(r.candidate, isNull);
        expect(
          r.interpretation.issues.map((i) => i.code),
          contains('inventory_placement_needs_review'),
        );
        expect(snapshot(base), orig);
        return;
      }
      expect(
        r.isBlocked,
        isFalse,
        reason: r.interpretation.issues.map((i) => i.message).join(' '),
      );
      final n = r.candidate!;
      final old = base.nodes.map((d) => d.name).toSet();
      expect(n.nodes.where((d) => d.type == 'pc'), hasLength(row.$2));
      expect(n.nodes.where((d) => d.type == 'server'), hasLength(row.$3));
      expect(n.nodes.map((d) => d.name).toSet(), containsAll(old));
      expect(
        n.links.map((l) => l.toJson()),
        containsAll(base.links.map((l) => l.toJson())),
      );
      for (final d in n.nodes.where((d) => !old.contains(d.name))) {
        expect(n.links.any((l) => l.a == d.name || l.b == d.name), isTrue);
        expect(ips(n, d.name), isNotEmpty);
        final named = RegExp(
          r' to (SW[0-9]+)',
          caseSensitive: false,
        ).firstMatch(row.$1);
        if (named != null) {
          expect(
            n.links.where((l) => l.b == d.name).single.a.toLowerCase(),
            named[1]!.toLowerCase(),
          );
        }
      }
      expect(snapshot(base), orig);
    });
  }
  for (final line in [
    'add 2 PCs to either SW1 or SW2 and 1 server',
    'add 2 PCs and enable OSPF',
    'add 2 PCs and 3 PCs',
    'ضيف ٢ PCs to SW99 and ١ server',
  ]) {
    test('ambiguous compound edit waits: $line', () {
      final base = parse(office);
      final before = snapshot(base);
      expect(ChatTurnContinuity.isGroupedAddition(line), isTrue);
      expect(ChatTurnContinuity.canonicalGroup(line), isNull);
      expect(snapshot(base), before);
    });
  }
  for (final line in [
    'add more PCs',
    'add more routers',
    'add more servers',
    'ضيف كمان PCs',
  ]) {
    test('missing count: $line', () {
      final reply = ChatTurnContinuity.reply(
        line,
        previousQuestion: '',
        previousAnswer: '',
        routers: 2,
        hasPlan: true,
      );
      expect(reply, isNotNull);
      expect(ChatTurnContinuity.canonicalGroup(line), isNull);
    });
  }
  for (final line in [
    'thanks',
    'hi',
    '?',
    '???',
    'what is dns',
    'how does ospf work',
    'why do networks use a gateway',
    'مرحبا',
  ]) {
    test('no phantom network: $line', () {
      final p = parse(office);
      final before = snapshot(p);
      final reply = OfflineAssistantService.reply(
        rawText: line,
        normalized: line,
        target: 'packet-tracer',
        plan: p,
        previousPlan: p,
      );
      expect(reply.intent, isNot(anyOf('build', 'change', 'fix')));
      expect(reply.repairedPlan, isNull);
      expect(snapshot(p), before);
    });
  }

  const poolCases = <(String, String?, String?)>[
    ('', '192.168.8.100', '192.168.8.199'),
    (
      'Exclude 192.168.8.100 through 192.168.8.200 from DHCP.',
      '192.168.8.12',
      '192.168.8.99',
    ),
    (
      'Exclude 192.168.8.60 through 192.168.8.120 from DHCP.',
      '192.168.8.121',
      '192.168.8.220',
    ),
    (
      'Reserve 192.168.8.200 to 192.168.8.254 from the DHCP pool.',
      '192.168.8.100',
      '192.168.8.199',
    ),
    ('Exclude 192.168.8.150 from DHCP.', '192.168.8.12', '192.168.8.111'),
    ('Reserve 192.168.8.1-192.168.8.254 from DHCP.', null, null),
    (
      'Exclude 192.168.8.20 to 192.168.8.10 from DHCP.',
      '192.168.8.100',
      '192.168.8.199',
    ),
    ('Exclude 192.168.88.10 from DHCP.', '192.168.8.100', '192.168.8.199'),
    ('Exclude 192.168.8.300 from DHCP.', '192.168.8.100', '192.168.8.199'),
    (
      'Do not exclude 192.168.8.100 through 192.168.8.200 from DHCP.',
      '192.168.8.100',
      '192.168.8.199',
    ),
    (
      'احجز 192.168.8.60 إلى 192.168.8.120 من DHCP.',
      '192.168.8.121',
      '192.168.8.220',
    ),
    (
      'Exclude 192.168.8.60-192.168.8.120 from DHCP. Exclude 192.168.8.80-192.168.8.90 from DHCP.',
      '192.168.8.121',
      '192.168.8.220',
    ),
  ];
  for (final row in poolCases) {
    test('DHCP reservations: ${row.$1}', () {
      final plan = parse('$dhcpBrief ${row.$1}');
      final pools = DhcpPoolPlan.configFor(plan, 'SRV1')!['pools'] as List;
      if (row.$2 == null) {
        expect(pools, isEmpty);
        expect(plan.questions.join(' '), contains('No contiguous DHCP'));
      } else {
        expect(pools, hasLength(1));
        expect((pools.single as Map)['startIp'], row.$2);
        expect((pools.single as Map)['endIp'], row.$3);
      }
    });
  }
  const routes = <(String, String, String)>[
    ('Use OSPF area 0 between two routers.', 'ospf', 'router ospf'),
    ('Run OSPF on both routers, please.', 'ospf', 'router ospf'),
    ('Use EIGRP on both routers.', 'eigrp', 'router eigrp'),
    ('Use RIPv2 on the two routers.', 'rip', 'router rip'),
    ('Use static routing only.', 'static', 'ip route'),
    (
      'Run OSPF with area 0 between LANs on the two routers.',
      'ospf',
      'router ospf',
    ),
    ('I need EIGRP for the WAN.', 'eigrp', 'router eigrp'),
    ('Configure RIP version 2.', 'rip', 'router rip'),
    ('No dynamic routing, use static routes.', 'static', 'ip route'),
    ('فعّل OSPF على الراوترات.', 'ospf', 'router ospf'),
  ];
  for (final row in routes) {
    test('real router configuration: ${row.$1}', () {
      final n = parse('$office ${row.$1}');
      expect(n.routing, row.$2);
      final cfg = PacketTracerAdapter.deviceConfigs(n);
      expect(cfg['R1'], contains(row.$3));
      expect(cfg['R2'], contains(row.$3));
      expect(cfg.containsKey('PC1'), isFalse);
    });
  }

  const saved = <String>[
    '$dhcpBrief Exclude 192.168.8.100-192.168.8.200 from DHCP.',
    'Build 1 router, 1 switch, 1 PC and 1 server on LAN 10.41.0.16/29. SRV1: DHCP.',
    'Build 2 routers, 2 switches and 2 PCs with OSPF area 0.',
    'Build 2 routers, 2 switches and 4 PCs with static routing.',
    'Build 1 switch and 3 PCs on LAN 172.22.0.0/27, no router.',
    'Build 1 router, 2 switches and 22 PCs on LAN 10.2.5.64/27.',
    'Build 2 routers, 2 switches and 2 PCs. Join the routers with a back-to-back serial WAN.',
  ];
  for (final brief in saved) {
    test('save and reopen .pkt: $brief', () async {
      SharedPreferences.setMockInitialValues({});
      final temp = await Directory.systemTemp.createTemp('nb-user-matrix-');
      addTearDown(() => temp.delete(recursive: true));
      final n = parse(brief);
      final built = await OnDevicePktBuilder.buildFromPlan(
        plan: PacketTracerAdapter.autopilotPlan(n),
        appDir: () async => temp,
        outDir: () async => temp,
        filename: 'matrix-local.pkt',
      );
      expect(built, isNotNull);
      final report = await PktCaptureAnalysis.audit(built!.file.path);
      final devices = (report['devices'] as List).cast<Map>();
      expect(
        devices.map((d) => d['name']),
        unorderedEquals(n.nodes.map((d) => d.name)),
      );
      if (brief.contains('10.2.5.64/27')) {
        final savedPcs = devices.where(
          (d) => (d['name'] as String).startsWith('PC'),
        );
        expect(savedPcs, hasLength(22));
        final savedAddresses = <String>{};
        for (final device in savedPcs) {
          final routedPort = (device['interfaces'] as List)
              .cast<Map>()
              .singleWhere(
                (port) =>
                    (port['family'] as String).endsWith('ethernet') &&
                    (port['ip'] as String? ?? '').isNotEmpty &&
                    port['ip'] != '0.0.0.0',
              );
          expect(routedPort['ip'], startsWith('10.2.5.'));
          expect(routedPort['mask'], '255.255.255.224');
          expect(routedPort['gateway'], '10.2.5.65');
          savedAddresses.add(routedPort['ip'] as String);
        }
        expect(savedAddresses, hasLength(22));
        final router = devices.singleWhere((d) => d['name'] == 'R1');
        expect((router['ipcfg'] as Map)['addresses'], ['10.2.5.65/27']);
      }
      final links = (report['links'] as List).cast<Map>();
      expect(links, hasLength(n.links.length));
      final planPools = DhcpPoolPlan.configFor(n, 'SRV1')?['pools'] as List?;
      if (planPools != null) {
        final actual =
            (devices.singleWhere((d) => d['name'] == 'SRV1')['dhcpPools']
                    as List)
                .cast<Map>();
        expect(actual, hasLength(planPools.length));
        for (final expected in planPools.cast<Map>()) {
          expect(
            actual.any(
              (m) => [
                'startIp',
                'endIp',
                'mask',
                'gateway',
              ].every((k) => m[k] == expected[k]),
            ),
            isTrue,
          );
        }
      }
      if (brief.contains('serial')) {
        expect(
          links.any(
            (link) => '${link['cable']}'.toLowerCase().contains('serial'),
          ),
          isTrue,
        );
      }
    });
  }

  const serial = <String>[
    'Join the routers with a back-to-back serial WAN.',
    'Use a serial link between R1 and R2.',
    'Connect routers by serial cable. R1 is the only DCE end.',
    'Connect routers by serial cable. R2 is the only DCE end.',
    'Join the routers by serial WAN. Use 10.40.0.0/30 on the WAN.',
  ];
  for (final brief in serial) {
    test('serial owner: $brief', () {
      final n = parse('$office $brief');
      final link = n.links.singleWhere((l) => l.isSerial);
      final clockingNode = link.dceEnd == 'a' ? link.a : link.b;
      final dt = link.dceEnd == 'a' ? link.b : link.a;
      final cfg = PacketTracerAdapter.deviceConfigs(n);
      expect(cfg[clockingNode], contains('clock rate'));
      expect(cfg[dt], isNot(contains('clock rate')));
      if (brief.contains('R2 is')) expect(clockingNode, 'R2');
    });
  }
}
