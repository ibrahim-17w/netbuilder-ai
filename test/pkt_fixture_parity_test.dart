// Fixture parity: the Dart on-device reader must extract the same devices,
// links and key configurations from every .pkt in the repo as the Python
// sidecar does.
//
// Every expected value below was recorded from the sidecar itself
// (`pkt_audit.devices` / `pkt_audit.links` over `pkt_builder.decode_pkt_file`,
// plus its RUNNINGCONFIG lines and PORT flags) - see the ground-truth notes
// in the accompanying report. Where the sidecar's own extractors are blind
// (its `vlans()` regex expects a synthetic `<ID>` child the real attribute
// form never has, and `devices()` only sees port-element IPs, missing
// config-only router addresses), the expectation is the file's actual
// content, verified from the decoded XML, and the Dart reader is asserted
// against that.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/pkt/pkt_capture_analysis.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';

/// One expected device: name, CamelCase kind as saved, and model.
typedef _Dev = (String, String, String);

/// One expected cable: a, aIf, b, bIf, medium, cable kind.
typedef _Link = (String, String, String, String, String, String);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Map<String, dynamic>> auditOf(String path) =>
      PktCaptureAnalysis.audit(path, includeConfigs: true);

  Map<String, dynamic> rowOf(Map<String, dynamic> report, String name) {
    for (final raw in report['devices'] as List) {
      final row = (raw as Map).cast<String, dynamic>();
      if (row['name'] == name) return row;
    }
    fail('no device named $name in $report');
  }

  LabConfig configOf(Map<String, dynamic> report, String name) =>
      LabConfig.parse('${rowOf(report, name)['config'] ?? ''}');

  LabDevice evidenceOf(Map<String, dynamic> report, String name) =>
      LabEvidence.fromAudit(report).device(name)!;

  String? hostIp(Map<String, dynamic> report, String name) {
    final port = evidenceOf(
      report,
      name,
    ).ports.firstWhere((p) => '${p['name'] ?? ''}'.isNotEmpty);
    return port['ip'] as String?;
  }

  Map<String, String?> interfaceIps(Map<String, dynamic> report, String name) =>
      {
        for (final iface in configOf(report, name).interfaces.values)
          iface.name: iface.ipCidr,
      };

  List<String> ospfOf(Map<String, dynamic> report, String name) => [
    for (final net in configOf(report, name).ospfNetworks)
      '${net.network} ${net.wildcard} area ${net.area}',
  ];

  void expectInventory(
    Map<String, dynamic> report,
    List<_Dev> devices,
    List<_Link> links,
  ) {
    expect(report['inventoryComplete'], isTrue);
    final rows = (report['devices'] as List).cast<Map>();
    expect(rows.length, devices.length, reason: 'device count');
    expect(
      [for (final d in rows) '${d['name']}|${d['type']}|${d['model']}'],
      [for (final d in devices) '${d.$1}|${d.$2}|${d.$3}'],
    );
    String key(_Link link) =>
        '${link.$1}:${link.$2}->${link.$3}:${link.$4}|${link.$5}|${link.$6}';
    final actual = [
      for (final raw in report['links'] as List)
        '${raw['a']}:${raw['aIf']}->${raw['b']}:${raw['bIf']}'
            '|${raw['medium']}|${raw['cable']}',
    ];
    expect(actual.toSet(), links.map(key).toSet(), reason: 'links as a set');
    expect(actual.length, links.length, reason: 'link count');
  }

  const copper = ('eCopper', 'eStraightThrough');

  group('lab fixtures', () {
    test('dhcp-correct: router pool, both PCs automatic', () async {
      final report = await auditOf('test/fixtures/labs/dhcp-correct.pkt');
      expectInventory(
        report,
        [
          ('R1', 'Router', '2811'),
          ('SW1', 'Switch', '2960-24TT'),
          ('PC1', 'Pc', 'PC-PT'),
          ('PC2', 'Pc', 'PC-PT'),
        ],
        [
          (
            'R1',
            'FastEthernet0/0',
            'SW1',
            'FastEthernet0/1',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/2',
            'PC1',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/3',
            'PC2',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
        ],
      );
      expect(interfaceIps(report, 'R1'), {
        'FastEthernet0/0': '192.168.50.1/24',
      });
      final pools = rowOf(report, 'R1')['dhcpPools'] as List;
      expect(pools, hasLength(1));
      final pool = (pools.single as Map).cast<String, dynamic>();
      expect(pool['name'], 'BRANCH');
      expect(pool['network'], '192.168.50.0');
      expect(pool['mask'], '255.255.255.0');
      expect(pool['gateway'], '192.168.50.1');
      expect(pool['source'], 'router-config');
      expect(evidenceOf(report, 'PC1').dhcpClient, isTrue);
      expect(evidenceOf(report, 'PC2').dhcpClient, isTrue);
      expect(hostIp(report, 'PC1'), '0.0.0.0');
      expect(rowOf(report, 'SW1')['vlans'], isEmpty);
    });

    test('dhcp-incomplete: wrong pool gateway, PC2 static', () async {
      final report = await auditOf('test/fixtures/labs/dhcp-incomplete.pkt');
      expectInventory(
        report,
        [
          ('R1', 'Router', '2811'),
          ('SW1', 'Switch', '2960-24TT'),
          ('PC1', 'Pc', 'PC-PT'),
          ('PC2', 'Pc', 'PC-PT'),
        ],
        [
          (
            'R1',
            'FastEthernet0/0',
            'SW1',
            'FastEthernet0/1',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/2',
            'PC1',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/3',
            'PC2',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
        ],
      );
      final pools = rowOf(report, 'R1')['dhcpPools'] as List;
      final pool = (pools.single as Map).cast<String, dynamic>();
      expect(pool['gateway'], '192.168.60.1');
      expect(evidenceOf(report, 'PC1').dhcpClient, isTrue);
      expect(evidenceOf(report, 'PC2').dhcpClient, isFalse);
      expect(hostIp(report, 'PC2'), '192.168.50.77');
    });

    test('ospf-correct: single-area OSPF on both routers', () async {
      final report = await auditOf('test/fixtures/labs/ospf-correct.pkt');
      expectInventory(
        report,
        [
          ('R1', 'Router', '2811'),
          ('R2', 'Router', '2811'),
          ('SW1', 'Switch', '2960-24TT'),
          ('SW2', 'Switch', '2960-24TT'),
          ('PC1', 'Pc', 'PC-PT'),
          ('PC2', 'Pc', 'PC-PT'),
        ],
        [
          // Both readers agree the fixture cables R1-R2 with a straight-through;
          // that is the saved cable kind, whatever Packet Tracer would make of it.
          (
            'R1',
            'FastEthernet0/1',
            'R2',
            'FastEthernet0/1',
            copper.$1,
            copper.$2,
          ),
          (
            'R1',
            'FastEthernet0/0',
            'SW1',
            'FastEthernet0/1',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/2',
            'PC1',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
          (
            'R2',
            'FastEthernet0/0',
            'SW2',
            'FastEthernet0/1',
            copper.$1,
            copper.$2,
          ),
          (
            'SW2',
            'FastEthernet0/2',
            'PC2',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
        ],
      );
      expect(interfaceIps(report, 'R1'), {
        'FastEthernet0/1': '10.0.0.1/30',
        'FastEthernet0/0': '192.168.10.1/24',
      });
      expect(interfaceIps(report, 'R2'), {
        'FastEthernet0/1': '10.0.0.2/30',
        'FastEthernet0/0': '192.168.20.1/24',
      });
      expect(configOf(report, 'R1').ospfProcesses, 1);
      expect(ospfOf(report, 'R1'), [
        '10.0.0.0 0.0.0.3 area 0',
        '192.168.10.0 0.0.0.255 area 0',
      ]);
      expect(ospfOf(report, 'R2'), [
        '10.0.0.0 0.0.0.3 area 0',
        '192.168.20.0 0.0.0.255 area 0',
      ]);
      expect(hostIp(report, 'PC1'), '192.168.10.10');
      expect(hostIp(report, 'PC2'), '192.168.20.10');
    });

    test('trunk-correct: explicit allow-list 10,20 both ends', () async {
      final report = await auditOf('test/fixtures/labs/trunk-correct.pkt');
      expectInventory(
        report,
        [
          ('SW1', 'Switch', '2960-24TT'),
          ('SW2', 'Switch', '2960-24TT'),
          ('PC-STAFF-1', 'Pc', 'PC-PT'),
          ('PC-GUEST-1', 'Pc', 'PC-PT'),
          ('PC-STAFF-2', 'Pc', 'PC-PT'),
          ('PC-GUEST-2', 'Pc', 'PC-PT'),
        ],
        [
          (
            'SW1',
            'FastEthernet0/1',
            'PC-STAFF-1',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/2',
            'PC-GUEST-1',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
          (
            'SW2',
            'FastEthernet0/1',
            'PC-STAFF-2',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
          (
            'SW2',
            'FastEthernet0/2',
            'PC-GUEST-2',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/24',
            'SW2',
            'FastEthernet0/24',
            copper.$1,
            copper.$2,
          ),
        ],
      );
      for (final sw in ['SW1', 'SW2']) {
        expect(rowOf(report, sw)['vlans'], [10, 20], reason: sw);
        final parsed = configOf(report, sw);
        expect(parsed.declaredVlans, {10, 20}, reason: sw);
        expect(parsed.interfaceNamed('FastEthernet0/1')!.accessVlan, 10);
        expect(parsed.interfaceNamed('FastEthernet0/2')!.accessVlan, 20);
        final trunk = parsed.interfaceNamed('FastEthernet0/24')!;
        expect(trunk.isTrunk, isTrue);
        expect(trunk.trunkAllowed, {10, 20});
      }
      expect(hostIp(report, 'PC-STAFF-1'), '192.168.10.11');
      expect(hostIp(report, 'PC-GUEST-2'), '192.168.20.12');
    });

    test('trunk-implicit-all: trunk with no allow-list line', () async {
      final report = await auditOf('test/fixtures/labs/trunk-implicit-all.pkt');
      expect((report['devices'] as List), hasLength(6));
      expect((report['links'] as List), hasLength(5));
      for (final sw in ['SW1', 'SW2']) {
        expect(rowOf(report, sw)['vlans'], [10, 20], reason: sw);
        final trunk = configOf(report, sw).interfaceNamed('FastEthernet0/24')!;
        expect(trunk.isTrunk, isTrue);
        // No allow-list saved: Packet Tracer carries every VLAN.
        expect(trunk.trunkAllowed, isNull, reason: sw);
        expect(trunk.carries(10).carries, isTrue);
        expect(trunk.carries(20).carries, isTrue);
      }
    });
  });

  group('starter assets', () {
    test('starter-trunk-repair: SW1 allows only VLAN 10', () async {
      final report = await auditOf('assets/labs/starter-trunk-repair.pkt');
      expect((report['devices'] as List), hasLength(6));
      expect((report['links'] as List), hasLength(5));
      expect(rowOf(report, 'SW1')['vlans'], [10, 20]);
      expect(
        configOf(
          report,
          'SW1',
        ).interfaceNamed('FastEthernet0/24')!.trunkAllowed,
        {10},
      );
      expect(
        configOf(
          report,
          'SW2',
        ).interfaceNamed('FastEthernet0/24')!.trunkAllowed,
        {10, 20},
      );
    });

    test('starter-ospf-area: R1 LAN advertised in area 1', () async {
      final report = await auditOf('assets/labs/starter-ospf-area.pkt');
      expect((report['devices'] as List), hasLength(6));
      expect((report['links'] as List), hasLength(5));
      expect(ospfOf(report, 'R1'), [
        '10.0.0.0 0.0.0.3 area 0',
        '192.168.10.0 0.0.0.255 area 1',
      ]);
      expect(ospfOf(report, 'R2'), [
        '10.0.0.0 0.0.0.3 area 0',
        '192.168.20.0 0.0.0.255 area 0',
      ]);
      expect(interfaceIps(report, 'R1')['FastEthernet0/1'], '10.0.0.1/30');
    });
  });

  group('sidecar seeds', () {
    test('demo-lab: serial transit, R2 has no OSPF', () async {
      final report = await auditOf('sidecar/demo-lab.pkt');
      expectInventory(
        report,
        [
          ('R1', 'Router', '2811'),
          ('R2', 'Router', '2811'),
          ('SW1', 'Switch', '2960-24TT'),
          ('PC1', 'Pc', 'PC-PT'),
          ('PC2', 'Pc', 'PC-PT'),
        ],
        [
          // The serial LINK has no inner cable TYPE; both readers report the
          // medium (eSerial) as the cable kind.
          ('R1', 'Serial0/2/0', 'R2', 'Serial0/2/0', 'eSerial', 'eSerial'),
          (
            'R1',
            'FastEthernet0/0',
            'SW1',
            'FastEthernet0/1',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/2',
            'PC1',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/3',
            'PC2',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
        ],
      );
      // The sidecar's device IPs come from port elements, which are empty in
      // this native-style save; the addresses live in the running-config,
      // and the Dart reader reports those.
      expect(interfaceIps(report, 'R1'), {
        'Serial0/2/0': '10.0.0.1/30',
        'FastEthernet0/0': '192.168.10.1/24',
      });
      expect(interfaceIps(report, 'R2'), {'Serial0/2/0': '10.0.0.2/30'});
      expect(ospfOf(report, 'R1'), [
        '192.168.10.0 0.0.0.255 area 0',
        '10.0.0.0 0.0.0.3 area 0',
      ]);
      expect(configOf(report, 'R2').ospfProcesses, 0);
      final uplink = configOf(report, 'SW1').interfaceNamed('FastEthernet0/1')!;
      expect(uplink.isTrunk, isTrue);
      expect(uplink.trunkAllowed, isNull);
      expect(
        configOf(report, 'SW1').interfaceNamed('FastEthernet0/2')!.accessVlan,
        isNull,
      );
      expect(rowOf(report, 'SW1')['vlans'], isEmpty);
      expect(hostIp(report, 'PC1'), '192.168.10.11');
      expect(hostIp(report, 'PC2'), '192.168.10.12');
    });

    test('prompt-star: 2911 star with two laptops', () async {
      final report = await auditOf('sidecar/pkt_seed/prompt-star.pkt');
      expectInventory(
        report,
        [
          ('R1', 'Router', '2911'),
          ('SW1', 'Switch', '2960-24TT'),
          ('PC1', 'Pc', 'PC-PT'),
          ('LT1', 'Laptop', 'Laptop-PT'),
          ('LT2', 'Laptop', 'Laptop-PT'),
        ],
        [
          (
            'R1',
            'GigabitEthernet0/1',
            'SW1',
            'FastEthernet0/1',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/2',
            'PC1',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/3',
            'LT1',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/4',
            'LT2',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
        ],
      );
      expect(interfaceIps(report, 'R1'), {
        'GigabitEthernet0/1': '192.168.1.1/24',
      });
      expect(hostIp(report, 'PC1'), '192.168.1.10');
      expect(hostIp(report, 'LT1'), '192.168.1.11');
      expect(hostIp(report, 'LT2'), '192.168.1.12');
      expect(configOf(report, 'SW1').interfaces, isEmpty);
    });

    test('resume-isr2911: single LAN behind an ISR', () async {
      final report = await auditOf('sidecar/pkt_seed/resume-isr2911.pkt');
      expectInventory(
        report,
        [
          ('R1', 'Router', '2911'),
          ('SW1', 'Switch', '2960-24TT'),
          ('PC1', 'Pc', 'PC-PT'),
        ],
        [
          (
            'R1',
            'GigabitEthernet0/0',
            'SW1',
            'FastEthernet0/1',
            copper.$1,
            copper.$2,
          ),
          (
            'SW1',
            'FastEthernet0/2',
            'PC1',
            'FastEthernet0',
            copper.$1,
            copper.$2,
          ),
        ],
      );
      expect(interfaceIps(report, 'R1'), {'GigabitEthernet0/0': '10.9.9.1/24'});
      expect(hostIp(report, 'PC1'), '10.9.9.5');
    });

    test('netbuilder-202609201923: two routers, OSPF area 0', () async {
      final report = await auditOf(
        'sidecar/pkt_seed/netbuilder-202609201923.pkt',
      );
      expectInventory(
        report,
        [
          ('R1', 'Router', '2911'),
          ('R2', 'Router', '2911'),
          ('SW1', 'Switch', '2960-24TT'),
        ],
        [
          (
            'R1',
            'GigabitEthernet0/0',
            'R2',
            'GigabitEthernet0/0',
            copper.$1,
            copper.$2,
          ),
          (
            'R1',
            'GigabitEthernet0/1',
            'SW1',
            'FastEthernet0/1',
            copper.$1,
            copper.$2,
          ),
        ],
      );
      expect(interfaceIps(report, 'R1'), {
        'GigabitEthernet0/0': '10.0.0.1/30',
        'GigabitEthernet0/1': '192.168.1.1/24',
      });
      expect(ospfOf(report, 'R1'), [
        '10.0.0.0 0.0.0.3 area 0',
        '192.168.1.0 0.0.0.255 area 0',
      ]);
      expect(ospfOf(report, 'R2'), ['10.0.0.0 0.0.0.3 area 0']);
    });
  });

  test('identify agrees every fixture is a save', () async {
    for (final path in [
      'test/fixtures/labs/dhcp-correct.pkt',
      'test/fixtures/labs/dhcp-incomplete.pkt',
      'test/fixtures/labs/ospf-correct.pkt',
      'test/fixtures/labs/trunk-correct.pkt',
      'test/fixtures/labs/trunk-implicit-all.pkt',
      'assets/labs/starter-trunk-repair.pkt',
      'assets/labs/starter-ospf-area.pkt',
      'sidecar/demo-lab.pkt',
      'sidecar/pkt_seed/prompt-star.pkt',
      'sidecar/pkt_seed/resume-isr2911.pkt',
      'sidecar/pkt_seed/netbuilder-202609201923.pkt',
    ]) {
      final ident = await PktCaptureAnalysis.identify(path);
      expect(ident['isPkt'], isTrue, reason: path);
      expect(ident['kind'], 'pkt', reason: path);
    }
  });

  test('a VLAN carried only by the <VLANS> database is still read', () async {
    // Real Packet Tracer saves carry the VLAN database as attribute entries
    // (`<VLAN name="STAFF" number="10" .../>`); this fixture also spells the
    // VLANs as `vlan 10` config lines. Strip those lines: the database
    // entries alone must still define VLANs 10 and 20 for the grader.
    final bytes = File(
      'test/fixtures/labs/trunk-correct.pkt',
    ).readAsBytesSync();
    final xml = utf8.decode(decryptPkt(bytes));
    final stripped = xml
        .replaceAll('<LINE>vlan 10</LINE>', '')
        .replaceAll('<LINE>vlan 20</LINE>', '');
    final dir = Directory.systemTemp.createTempSync('nb_vlandb');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/db-only.pkt')
      ..writeAsBytesSync(encryptPkt(stripped));
    final report = await auditOf(file.path);
    for (final sw in ['SW1', 'SW2']) {
      expect(rowOf(report, sw)['vlans'], [10, 20], reason: sw);
      expect(configOf(report, sw).declaredVlans, isEmpty, reason: sw);
      final device = evidenceOf(report, sw);
      expect(device.definesVlan(10), isTrue, reason: sw);
      expect(device.definesVlan(20), isTrue, reason: sw);
    }
  });
}
