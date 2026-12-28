import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/pkt_capture_analysis.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'generated and reopened /29 DHCP pool uses the actual free addresses',
    () async {
      SharedPreferences.setMockInitialValues({});
      final folder = await Directory.systemTemp.createTemp('nb-pool-fixture-');
      addTearDown(() => folder.delete(recursive: true));

      final intent = NetworkIntent.parseSimple(
        'DHCP proof',
        'Build 1 router, 1 switch, 1 PC and 1 server on LAN 192.168.8.0/29. '
            'SRV1: DHCP and DNS.',
      );
      final server = intent.nodes.singleWhere((n) => n.type == 'server');
      final p = PacketTracerAdapter.serverServices(
        intent,
        server.name,
      )['dhcp']!;
      expect(p['designEvidence'], contains('pkt-dhcp-pool-bind'));
      final pool = (p['pools'] as List).single as Map;
      final host = intent.addressing
          .singleWhere((a) => a.node == server.name)
          .ipCidr
          .split('/')
          .first;
      expect(pool, containsPair('dnsServer', host));
      expect(pool, containsPair('gateway', '192.168.8.1'));
      expect(pool, containsPair('mask', '255.255.255.248'));
      final reserved = intent.addressing.map((a) => a.ipCidr.split('/').first);
      final first = int.parse((pool['startIp'] as String).split('.').last);
      final end = int.parse((pool['endIp'] as String).split('.').last);
      expect(first, greaterThanOrEqualTo(2));
      expect(end, lessThanOrEqualTo(6));
      for (var i = first; i <= end; i++) {
        expect(reserved, isNot(contains('192.168.8.$i')));
      }
      expect(pool['maxUsers'], '${end - first + 1}');

      final built = await OnDevicePktBuilder.buildFromPlan(
        plan: PacketTracerAdapter.autopilotPlan(intent),
        appDir: () async => folder,
        outDir: () async => folder,
        filename: 'isolated-dhcp-proof.pkt',
      );
      expect(built, isNotNull);
      final audit = await PktCaptureAnalysis.audit(built!.file.path);
      final reopened = (audit['devices'] as List).cast<Map>().singleWhere(
        (d) => d['name'] == server.name,
      );
      final savedPool = (reopened['dhcpPools'] as List).single as Map;
      expect(savedPool, containsPair('source', 'server-panel'));
      expect(savedPool, containsPair('enabled', true));
      expect(savedPool, containsPair('network', '192.168.8.0'));
      for (final field in ['mask', 'gateway', 'startIp', 'endIp']) {
        expect(savedPool[field], pool[field], reason: 'saved $field');
      }
      expect(built.xml, contains('<DNS_SERVER>$host</DNS_SERVER>'));
      expect(built.xml, contains('<MAX_USERS>${pool['maxUsers']}</MAX_USERS>'));
    },
  );

  test('implicit pools do not fabricate DNS or reuse a fully reserved LAN', () {
    final intent = NetworkIntent.parseSimple(
      'no fake pool',
      'Build 1 router, 1 switch and 1 server on LAN 192.168.9.0/30. '
          'SRV1: DHCP.',
    );
    final server = intent.nodes.singleWhere((n) => n.type == 'server');
    final p = PacketTracerAdapter.serverServices(intent, server.name)['dhcp']!;
    expect(p['pools'], isEmpty);
    final roomier = NetworkIntent.parseSimple(
      'no fake DNS',
      'Build 1 router, 1 switch and 1 server on LAN 192.168.9.0/29. '
          'SRV1: DHCP.',
    );
    final p2 = PacketTracerAdapter.serverServices(
      roomier,
      server.name,
    )['dhcp']!;
    expect((p2['pools'] as List).single as Map, isNot(contains('dnsServer')));
  });
  test(
    'reopened VLAN pool follows its real subnet, not an assumed /24',
    () async {
      SharedPreferences.setMockInitialValues({});
      final folder = await Directory.systemTemp.createTemp(
        'nb-vlan-pool-fixture-',
      );
      addTearDown(() => folder.delete(recursive: true));
      final intent = NetworkIntent(
        projectName: 'Isolated mixed-prefix VLAN lab',
        nodes: const [
          NetNode(name: 'R1', type: 'router', model: '2911'),
          NetNode(name: 'SW1', type: 'switch', model: '2960'),
          NetNode(name: 'SRV1', type: 'server', services: ['dhcp']),
          NetNode(name: 'PC1', type: 'pc'),
        ],
        vlans: const [10, 20],
        links: const [
          NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'g0/1'),
          NetLink(a: 'SW1', aIf: 'f0/1', b: 'SRV1', bIf: 'f0'),
          NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC1', bIf: 'f0'),
        ],
        addressing: const [
          InterfaceAddr(
            node: 'R1',
            iface: 'g0/0.10',
            ipCidr: '192.168.10.129/27',
          ),
          InterfaceAddr(node: 'SRV1', iface: 'f0', ipCidr: '192.168.10.130/27'),
          InterfaceAddr(
            node: 'R1',
            iface: 'g0/0.20',
            ipCidr: '192.168.20.193/28',
          ),
          InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.20.200/28'),
        ],
      );
      final built = await OnDevicePktBuilder.buildFromPlan(
        plan: PacketTracerAdapter.autopilotPlan(intent),
        appDir: () async => folder,
        outDir: () async => folder,
        filename: 'isolated-vlan-proof.pkt',
      );
      expect(built, isNotNull);
      final audit = await PktCaptureAnalysis.audit(built!.file.path);
      final server = (audit['devices'] as List).cast<Map>().singleWhere(
        (d) => d['name'] == 'SRV1',
      );
      final pools = {
        for (final row in (server['dhcpPools'] as List).cast<Map>())
          row['name']: row,
      };
      expect(pools.keys, unorderedEquals(['VLAN10', 'VLAN20']));
      expect(pools['VLAN10'], containsPair('network', '192.168.10.128'));
      expect(pools['VLAN10'], containsPair('mask', '255.255.255.224'));
      expect(pools['VLAN10'], containsPair('gateway', '192.168.10.129'));
      expect(pools['VLAN10'], containsPair('startIp', '192.168.10.131'));
      expect(pools['VLAN20'], containsPair('network', '192.168.20.192'));
      expect(pools['VLAN20'], containsPair('mask', '255.255.255.240'));
      expect(pools['VLAN20'], containsPair('gateway', '192.168.20.193'));
      expect(pools['VLAN20'], containsPair('startIp', '192.168.20.194'));
      expect(pools['VLAN20'], containsPair('endIp', '192.168.20.199'));
    },
  );
}
