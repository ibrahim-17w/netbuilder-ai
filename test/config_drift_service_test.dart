import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/config_drift_service.dart';
import 'package:net_builder/services/dhcp_pool_plan.dart';

/// Plan: R1 (router) with two interfaces, static route, OSPF 1; SW1 with
/// access VLAN 10, trunk VLANs 10,20, native VLAN 99, shutdown spare port.
NetworkIntent basePlan() => NetworkIntent(
  projectName: 'drift',
  nodes: const [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
  ],
  links: const [NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Fa0/1')],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.0.0.1/30'),
  ],
  routing: 'ospf',
  vlans: const [10, 20],
  interfaces: const [
    InterfaceConfig(
      device: 'R1',
      iface: 'Gi0/0',
      aclIn: 'LAN_IN',
      natSide: 'inside',
    ),
    InterfaceConfig(device: 'R1', iface: 'Gi0/1', natSide: 'outside'),
    InterfaceConfig(
      device: 'SW1',
      iface: 'Fa0/2',
      mode: 'access',
      accessVlan: 10,
    ),
    InterfaceConfig(
      device: 'SW1',
      iface: 'Fa0/1',
      mode: 'trunk',
      nativeVlan: 99,
      trunkAllowedVlans: [10, 20],
    ),
    InterfaceConfig(device: 'SW1', iface: 'Fa0/3', shutdown: true),
  ],
  routingInstances: const [
    RoutingInstanceConfig(
      device: 'R1',
      protocol: 'ospf',
      processId: 1,
      networks: ['192.168.1.0 0.0.0.255 area 0', '10.0.0.0 0.0.0.3 area 0'],
      ospfAreas: [0],
    ),
    RoutingInstanceConfig(
      device: 'R1',
      protocol: 'static',
      staticRoutes: [
        StaticRouteConfig(
          prefix: '192.168.2.0',
          prefixLength: 24,
          nextHop: '10.0.0.2',
        ),
      ],
    ),
  ],
);

String syncedR1() => '''
Building configuration...

Current configuration : 980 bytes
!
version 15.1
hostname R1
!
interface GigabitEthernet0/0
 ip address 192.168.1.1 255.255.255.0
 ip access-group LAN_IN in
 ip nat inside
 no shutdown
!
interface GigabitEthernet0/1
 ip address 10.0.0.1 255.255.255.252
 ip nat outside
!
ip route 192.168.2.0 255.255.255.0 10.0.0.2
!
router ospf 1
 network 192.168.1.0 0.0.0.255 area 0
 network 10.0.0.0 0.0.0.3 area 0
!
end
''';

String syncedSw1() => '''
hostname SW1
!
vlan 10
!
vlan 20
!
interface FastEthernet0/1
 switchport mode trunk
 switchport trunk native vlan 99
 switchport trunk allowed vlan 10,20
!
interface FastEthernet0/2
 switchport mode access
 switchport access vlan 10
!
interface FastEthernet0/3
 shutdown
!
end
''';

ConfigDriftFinding? firstOf(
  ConfigDriftReport report,
  String area, {
  ConfigDriftSeverity? severity,
}) {
  for (final f in report.findings) {
    if (f.area == area && (severity == null || f.severity == severity)) {
      return f;
    }
  }
  return null;
}

void main() {
  group('in sync', () {
    test('router config that matches the plan has no findings', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1(),
      );
      expect(report.inSync, isTrue, reason: report.findings.join('\n'));
      expect(report.driftCount, 0);
      expect(report.summary, 'R1 matches the plan.');
    });

    test('switch config that matches the plan has no findings', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'SW1',
        pastedConfig: syncedSw1(),
      );
      expect(report.inSync, isTrue, reason: report.findings.join('\n'));
    });

    test('unknown device is one clear finding', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R9',
        pastedConfig: 'hostname R9\n',
      );
      expect(report.inSync, isFalse);
      expect(report.findings, hasLength(1));
      expect(report.findings.single.area, 'device');
      expect(report.findings.single.message, contains('not in this plan'));
      expect(report.findings.single.fix, isEmpty);
    });
  });

  group('markdown', () {
    test('in-sync report says the device matches the plan', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1(),
      );
      final md = report.toMarkdown();
      expect(md, startsWith('**Plan check - R1**'));
      expect(md, contains('matches the standing plan'));
      expect(md, isNot(contains('Suggested fixes')));
    });

    test('drift report lists each difference and one fix block', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1().replaceFirst(
          'ip address 192.168.1.1 255.255.255.0',
          'ip address 192.168.1.254 255.255.255.0',
        ),
      );
      final md = report.toMarkdown();
      expect(md, contains('**Plan check - R1**'));
      expect(md, contains('difference'));
      expect(md, contains('- Interface GigabitEthernet0/0 has ip address'));
      expect(md, contains('**Suggested fixes** (review before applying):'));
      expect(md, contains('```'));
      expect(md, contains('interface GigabitEthernet0/0'));
      expect(md, contains('ip address 192.168.1.1 255.255.255.0'));
    });

    test('unknown device is one note with no fix block', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R9',
        pastedConfig: 'hostname R9\n',
      );
      final md = report.toMarkdown();
      expect(md, contains('**Plan check**'));
      expect(md, contains('not in this plan'));
      expect(md, isNot(contains('```')));
      expect(md, isNot(contains('Suggested fixes')));
    });
  });

  group('hostname', () {
    test('a different hostname is a mismatch with hostname fix', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1().replaceFirst('hostname R1', 'hostname Core'),
      );
      final f = firstOf(report, 'hostname')!;
      expect(f.severity, ConfigDriftSeverity.mismatch);
      expect(f.message, contains('"Core"'));
      expect(f.message, contains('"R1"'));
      expect(f.fix, 'hostname R1');
    });

    test('a config without hostname is a missing finding', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1().replaceFirst('hostname R1\n', ''),
      );
      final f = firstOf(report, 'hostname')!;
      expect(f.severity, ConfigDriftSeverity.missing);
      expect(f.fix, 'hostname R1');
    });
  });

  group('interfaces', () {
    test('a wrong IP is a mismatch and the fix updates the interface', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1().replaceFirst(
          'ip address 192.168.1.1 255.255.255.0',
          'ip address 192.168.1.254 255.255.255.0',
        ),
      );
      final f = firstOf(report, 'interface')!;
      expect(f.severity, ConfigDriftSeverity.mismatch);
      expect(f.message, contains('192.168.1.254'));
      expect(f.message, contains('192.168.1.1/24'));
      expect(
        f.fix,
        'interface GigabitEthernet0/0\n ip address 192.168.1.1 255.255.255.0\nexit',
      );
    });

    test('a missing address is a missing finding', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1().replaceFirst(
          ' ip address 10.0.0.1 255.255.255.252\n',
          '',
        ),
      );
      final f = firstOf(report, 'interface')!;
      expect(f.severity, ConfigDriftSeverity.missing);
      expect(f.message, contains('GigabitEthernet0/1'));
      expect(
        f.fix,
        'interface GigabitEthernet0/1\n ip address 10.0.0.1 255.255.255.252\nexit',
      );
    });

    test('a cabled interface shut down against the plan gets no shutdown', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1().replaceFirst(
          ' ip nat outside\n',
          ' ip nat outside\n shutdown\n',
        ),
      );
      final f = firstOf(report, 'interface')!;
      expect(f.severity, ConfigDriftSeverity.mismatch);
      expect(f.message, contains('up in the plan'));
      expect(f.message, contains('shows shutdown'));
      expect(f.fix, 'interface GigabitEthernet0/1\n no shutdown\nexit');
    });

    test('a plan shutdown port that is up gets shutdown', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'SW1',
        pastedConfig: syncedSw1().replaceFirst(
          'interface FastEthernet0/3\n shutdown\n',
          'interface FastEthernet0/3\n no shutdown\n',
        ),
      );
      final f = firstOf(report, 'interface')!;
      expect(f.severity, ConfigDriftSeverity.mismatch);
      expect(f.fix, 'interface FastEthernet0/3\n shutdown\nexit');
    });

    test('access VLAN, mode, native VLAN and trunk allowed VLANs drift', () {
      final drifted = syncedSw1()
          .replaceFirst(
            ' switchport mode trunk\n switchport trunk native vlan 99\n'
                ' switchport trunk allowed vlan 10,20\n',
            ' switchport mode access\n switchport access vlan 1\n',
          )
          .replaceFirst(
            ' switchport mode access\n switchport access vlan 10\n',
            ' switchport mode access\n',
          );
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'SW1',
        pastedConfig: drifted,
      );
      final fixes = report.findings.map((f) => f.fix).toList();
      expect(
        fixes,
        contains('interface FastEthernet0/1\n switchport mode trunk\nexit'),
      );
      expect(
        fixes,
        contains(
          'interface FastEthernet0/1\n switchport trunk native vlan 99\nexit',
        ),
      );
      expect(
        fixes,
        contains(
          'interface FastEthernet0/1\n switchport trunk allowed vlan 10,20\nexit',
        ),
      );
      expect(
        fixes,
        contains('interface FastEthernet0/2\n switchport access vlan 10\nexit'),
      );
    });

    test('trunk allowed VLAN lists with ranges compare as sets', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'SW1',
        pastedConfig: syncedSw1().replaceFirst(
          'switchport trunk allowed vlan 10,20',
          'switchport trunk allowed vlan 10,18-21,20',
        ),
      );
      // 18,19,21 are extra on the device.
      final f = firstOf(report, 'interface')!;
      expect(f.severity, ConfigDriftSeverity.mismatch);
      expect(f.fix, contains('switchport trunk allowed vlan 10,20'));
    });

    test('ACL binding and NAT side drift are reported with fixes', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1()
            .replaceFirst(' ip access-group LAN_IN in\n', '')
            .replaceFirst(' ip nat inside\n', ''),
      );
      final fixes = report.findings.map((f) => f.fix).toList();
      expect(
        fixes,
        contains(
          'interface GigabitEthernet0/0\n ip access-group LAN_IN in\nexit',
        ),
      );
      expect(
        fixes,
        contains('interface GigabitEthernet0/0\n ip nat inside\nexit'),
      );
    });
  });

  group('VLANs', () {
    test('a plan VLAN missing on the device is missing with vlan fix', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'SW1',
        pastedConfig: syncedSw1().replaceFirst('vlan 20\n!\n', ''),
      );
      final f = firstOf(report, 'vlan')!;
      expect(f.severity, ConfigDriftSeverity.missing);
      expect(f.message, contains('VLAN 20'));
      expect(f.fix, 'vlan 20\nexit');
    });

    test('extra device VLANs are flagged when the plan lists VLANs', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'SW1',
        pastedConfig: syncedSw1().replaceFirst(
          'hostname SW1\n',
          'hostname SW1\n!\nvlan 30\n',
        ),
      );
      final f = firstOf(report, 'vlan')!;
      expect(f.severity, ConfigDriftSeverity.extra);
      expect(f.message, contains('VLAN 30'));
      expect(f.fix, 'no vlan 30');
    });
  });

  group('static routes', () {
    test('a missing plan route has the exact ip route fix', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1().replaceFirst(
          'ip route 192.168.2.0 255.255.255.0 10.0.0.2\n',
          '',
        ),
      );
      final f = firstOf(report, 'static-route')!;
      expect(f.severity, ConfigDriftSeverity.missing);
      expect(f.fix, 'ip route 192.168.2.0 255.255.255.0 10.0.0.2');
    });

    test('a wrong next hop is a mismatch that removes the old route first', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1().replaceFirst(
          'ip route 192.168.2.0 255.255.255.0 10.0.0.2',
          'ip route 192.168.2.0 255.255.255.0 10.0.0.6',
        ),
      );
      final f = firstOf(report, 'static-route')!;
      expect(f.severity, ConfigDriftSeverity.mismatch);
      expect(f.message, contains('10.0.0.6'));
      expect(f.message, contains('10.0.0.2'));
      expect(
        f.fix,
        'no ip route 192.168.2.0 255.255.255.0 10.0.0.6\n'
        'ip route 192.168.2.0 255.255.255.0 10.0.0.2',
      );
    });

    test('a device-only route is an extra finding with no ip route fix', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1().replaceFirst(
          'ip route 192.168.2.0 255.255.255.0 10.0.0.2',
          'ip route 192.168.2.0 255.255.255.0 10.0.0.2\n'
              'ip route 172.16.0.0 255.255.0.0 10.0.0.2',
        ),
      );
      final f = firstOf(report, 'static-route')!;
      expect(f.severity, ConfigDriftSeverity.extra);
      expect(f.message, contains('172.16.0.0'));
      expect(f.fix, 'no ip route 172.16.0.0 255.255.0.0 10.0.0.2');
    });
  });

  group('routing protocols', () {
    test('a missing OSPF process is one finding with a full router block', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1().replaceFirst(
          '!\nrouter ospf 1\n network 192.168.1.0 0.0.0.255 area 0\n'
              ' network 10.0.0.0 0.0.0.3 area 0\n',
          '',
        ),
      );
      final f = firstOf(report, 'ospf')!;
      expect(f.severity, ConfigDriftSeverity.missing);
      expect(f.message, contains('OSPF process 1'));
      expect(
        f.fix,
        'router ospf 1\n'
        ' network 192.168.1.0 0.0.0.255 area 0\n'
        ' network 10.0.0.0 0.0.0.3 area 0\n'
        'exit',
      );
    });

    test('a missing network and an extra network both point at the router', () {
      final report = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig: syncedR1().replaceFirst(
          ' network 10.0.0.0 0.0.0.3 area 0',
          ' network 172.16.0.0 0.0.255.255 area 0',
        ),
      );
      final missing = firstOf(
        report,
        'ospf',
        severity: ConfigDriftSeverity.missing,
      )!;
      expect(missing.message, contains('10.0.0.0 0.0.0.3 area 0'));
      expect(
        missing.fix,
        'router ospf 1\n network 10.0.0.0 0.0.0.3 area 0\nexit',
      );
      final extra = firstOf(
        report,
        'ospf',
        severity: ConfigDriftSeverity.extra,
      )!;
      expect(extra.message, contains('172.16.0.0 0.0.255.255 area 0'));
      expect(
        extra.fix,
        'router ospf 1\n no network 172.16.0.0 0.0.255.255 area 0\nexit',
      );
    });

    test('EIGRP process and networks compare the same way', () {
      final plan = basePlan().copyWith(
        routingInstances: const [
          RoutingInstanceConfig(
            device: 'R1',
            protocol: 'eigrp',
            autonomousSystem: 100,
            networks: ['192.168.1.0'],
          ),
        ],
      );
      final report = ConfigDriftService.compare(
        plan,
        deviceName: 'R1',
        pastedConfig:
            'hostname R1\n'
            'interface Gi0/0\n ip address 192.168.1.1 255.255.255.0\n'
            'interface Gi0/1\n ip address 10.0.0.1 255.255.255.252\n'
            'router eigrp 100\n network 192.168.1.0\n'
            'router ospf 1\n network 192.168.1.0 0.0.0.255 area 0\n'
            ' network 10.0.0.0 0.0.0.3 area 0\n'
            'ip route 192.168.2.0 255.255.255.0 10.0.0.2\n',
      );
      expect(report.findings.where((f) => f.area == 'eigrp'), isEmpty);
      // Protocol blocks not in the plan are not compared (plan has no ospf).
      expect(report.findings.where((f) => f.area == 'ospf'), isEmpty);
    });
  });

  group('DHCP pools', () {
    NetworkIntent dhcpPlan() => basePlan().copyWith(
      nodes: const [
        NetNode(name: 'R1', type: 'router', model: '2911'),
        NetNode(name: 'SW1', type: 'switch', model: '2960'),
        NetNode(
          name: 'SRV1',
          type: 'server',
          model: 'Server-PT',
          services: ['dhcp'],
        ),
      ],
      links: const [
        NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Fa0/1'),
        NetLink(a: 'SW1', aIf: 'Fa0/4', b: 'SRV1', bIf: 'Fa0'),
      ],
      addressing: const [
        InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.0.0.1/30'),
        InterfaceAddr(node: 'SRV1', iface: 'Fa0', ipCidr: '192.168.1.20/24'),
      ],
    );

    /// The same lab plus one DNS server on the LAN. Only then does the pool
    /// carry a dns-server, and only then can a wrong one be a mismatch.
    NetworkIntent dhcpPlanWithDns() => dhcpPlan().copyWith(
      nodes: [
        ...dhcpPlan().nodes,
        const NetNode(
          name: 'DNS1',
          type: 'server',
          model: 'Server-PT',
          services: ['dns'],
        ),
      ],
      links: [
        ...dhcpPlan().links,
        const NetLink(a: 'SW1', aIf: 'Fa0/5', b: 'DNS1', bIf: 'Fa0'),
      ],
      addressing: [
        ...dhcpPlan().addressing,
        const InterfaceAddr(
          node: 'DNS1',
          iface: 'Fa0',
          ipCidr: '192.168.1.53/24',
        ),
      ],
    );

    String syncedPool() => '''
hostname SRV1
!
ip dhcp pool LAN
 network 192.168.1.0 255.255.255.0
 default-router 192.168.1.1
 dns-server 192.168.1.1
!
end
''';

    test('a matching pool block produces no dhcp-pool findings', () {
      final report = ConfigDriftService.compare(
        dhcpPlan(),
        deviceName: 'SRV1',
        pastedConfig: syncedPool(),
      );
      expect(report.findings.where((f) => f.area == 'dhcp-pool'), isEmpty);
    });

    test('a missing pool is reported with a full paste-ready block', () {
      final report = ConfigDriftService.compare(
        dhcpPlan(),
        deviceName: 'SRV1',
        pastedConfig: 'hostname SRV1\n',
      );
      final f = firstOf(report, 'dhcp-pool')!;
      expect(f.severity, ConfigDriftSeverity.missing);
      expect(f.message, contains('LAN'));
      // No dns-server line: this lab has no DNS server. The pool used to name
      // the router as one, but the generated router config never runs
      // `ip dns server`, so every client got a resolver that does not answer.
      expect(
        f.fix,
        'ip dhcp pool LAN\n'
        ' network 192.168.1.0 255.255.255.0\n'
        ' default-router 192.168.1.1\n'
        'exit',
      );
    });

    test(
      'a pool names the DNS server the plan names, never an invented one',
      () {
        List<Map<String, dynamic>> poolsOf(NetworkIntent intent) =>
            (DhcpPoolPlan.configFor(intent, 'SRV1')!['pools'] as List)
                .cast<Map<String, dynamic>>();
        // No DNS server anywhere: nothing is invented.
        expect(poolsOf(dhcpPlan()).single.containsKey('dnsServer'), isFalse);
        // One DNS server on the LAN: the pool points at it, not at the router.
        expect(poolsOf(dhcpPlanWithDns()).single['dnsServer'], '192.168.1.53');
        // The DHCP server is also the DNS server: it points at itself.
        final self = dhcpPlan().copyWith(
          nodes: [
            ...dhcpPlan().nodes.where((n) => n.name != 'SRV1'),
            const NetNode(
              name: 'SRV1',
              type: 'server',
              model: 'Server-PT',
              services: ['dhcp', 'dns'],
            ),
          ],
        );
        expect(poolsOf(self).single['dnsServer'], '192.168.1.20');
        // Two DNS servers: which one to hand out is the designer's call.
        final two = dhcpPlanWithDns().copyWith(
          nodes: [
            ...dhcpPlanWithDns().nodes,
            const NetNode(
              name: 'DNS2',
              type: 'server',
              model: 'Server-PT',
              services: ['dns'],
            ),
          ],
          addressing: [
            ...dhcpPlanWithDns().addressing,
            const InterfaceAddr(
              node: 'DNS2',
              iface: 'Fa0',
              ipCidr: '192.168.1.54/24',
            ),
          ],
        );
        expect(poolsOf(two).single.containsKey('dnsServer'), isFalse);
      },
    );

    test('a pool matching a plan with a DNS server produces no findings', () {
      final report = ConfigDriftService.compare(
        dhcpPlanWithDns(),
        deviceName: 'SRV1',
        pastedConfig: syncedPool().replaceAll(
          'dns-server 192.168.1.1',
          'dns-server 192.168.1.53',
        ),
      );
      expect(report.findings.where((f) => f.area == 'dhcp-pool'), isEmpty);
    });

    test('network, default-router and dns-server mismatches are separate', () {
      final report = ConfigDriftService.compare(
        dhcpPlanWithDns(),
        deviceName: 'SRV1',
        pastedConfig: '''
hostname SRV1
ip dhcp pool LAN
 network 10.99.0.0 255.255.255.0
 default-router 192.168.1.254
 dns-server 8.8.8.8
''',
      );
      final pools = report.findings
          .where((f) => f.area == 'dhcp-pool')
          .toList();
      expect(pools, hasLength(3));
      expect(
        pools.every((f) => f.severity == ConfigDriftSeverity.mismatch),
        isTrue,
      );
      expect(
        pools.map((f) => f.fix),
        containsAll([
          'ip dhcp pool LAN\n network 192.168.1.0 255.255.255.0\nexit',
          'ip dhcp pool LAN\n default-router 192.168.1.1\nexit',
          'ip dhcp pool LAN\n dns-server 192.168.1.53\nexit',
        ]),
      );
      expect(pools.map((f) => f.message).join(' '), contains('10.99.0.0'));
      expect(pools.map((f) => f.message).join(' '), contains('8.8.8.8'));
    });

    test('an extra pool on a DHCP node is removed; other nodes are not blamed', () {
      final report = ConfigDriftService.compare(
        dhcpPlan(),
        deviceName: 'SRV1',
        pastedConfig:
            '${syncedPool()}ip dhcp pool EXTRA\n network 172.16.0.0 255.255.0.0\n!\n',
      );
      final extra = firstOf(
        report,
        'dhcp-pool',
        severity: ConfigDriftSeverity.extra,
      )!;
      expect(extra.message, contains('EXTRA'));
      expect(extra.fix, 'no ip dhcp pool EXTRA');

      // basePlan has no DHCP service on R1, so its pool is not compared.
      final noDhcp = ConfigDriftService.compare(
        basePlan(),
        deviceName: 'R1',
        pastedConfig:
            '${syncedR1()}ip dhcp pool EXTRA\n network 172.16.0.0 255.255.0.0\n',
      );
      expect(noDhcp.findings.where((f) => f.area == 'dhcp-pool'), isEmpty);
    });

    test('explicit plan pools match pool names without case sensitivity', () {
      final plan = dhcpPlan().copyWith(
        nodes: const [
          NetNode(name: 'R1', type: 'router', model: '2911'),
          NetNode(name: 'SW1', type: 'switch', model: '2960'),
          NetNode(
            name: 'SRV1',
            type: 'server',
            model: 'Server-PT',
            services: ['dhcp'],
            serviceRules: {
              'dhcp': {
                'pools': [
                  {
                    'poolName': 'Staff',
                    'gateway': '10.10.0.1',
                    'dnsServer': '10.10.0.10',
                    'startIp': '10.10.0.50',
                    'mask': '255.255.255.0',
                  },
                ],
              },
            },
          ),
        ],
      );
      final report = ConfigDriftService.compare(
        plan,
        deviceName: 'SRV1',
        pastedConfig: '''
hostname SRV1
ip dhcp pool staff
 network 10.10.0.0 255.255.255.0
 default-router 10.10.0.1
 dns-server 10.10.0.10
''',
      );
      expect(report.findings.where((f) => f.area == 'dhcp-pool'), isEmpty);
    });

    NetworkIntent routerDhcpPlan() => basePlan().copyWith(
      nodes: const [
        NetNode(
          name: 'R1',
          type: 'router',
          model: '2911',
          services: ['dhcp'],
          serviceRules: {
            'dhcp': {'mode': 'server'},
          },
        ),
        NetNode(name: 'R2', type: 'router', model: '2911'),
        NetNode(name: 'SW1', type: 'switch', model: '2960'),
      ],
      links: const [
        NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Fa0/1'),
        NetLink(a: 'R1', aIf: 'Gi0/1', b: 'R2', bIf: 'Gi0/1'),
      ],
      addressing: const [
        InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.0.0.1/30'),
        InterfaceAddr(node: 'R2', iface: 'Gi0/1', ipCidr: '10.0.0.2/30'),
      ],
    );

    test('DHCP on a router derives the pool from its own LAN interface', () {
      final report = ConfigDriftService.compare(
        routerDhcpPlan(),
        deviceName: 'R1',
        pastedConfig: '''
hostname R1
ip dhcp excluded-address 192.168.1.1
ip dhcp pool LAN_192_168_1_0
 network 192.168.1.0 255.255.255.0
 default-router 192.168.1.1
!
end
''',
      );
      expect(report.findings.where((f) => f.area == 'dhcp-pool'), isEmpty);
    });

    test('a router pool drifts from its LAN address, not the transit link', () {
      final missing = ConfigDriftService.compare(
        routerDhcpPlan(),
        deviceName: 'R1',
        pastedConfig: 'hostname R1\n',
      );
      final poolFindings = missing.findings
          .where((f) => f.area == 'dhcp-pool')
          .toList();
      // One finding: the missing-pool fix already carries the excluded line.
      expect(poolFindings, hasLength(1));
      expect(
        poolFindings.single.fix,
        'ip dhcp excluded-address 192.168.1.1\n'
        'ip dhcp pool LAN_192_168_1_0\n'
        ' network 192.168.1.0 255.255.255.0\n'
        ' default-router 192.168.1.1\n'
        'exit',
      );

      // A present pool with no excluded line gets its own missing finding.
      final noExcluded = ConfigDriftService.compare(
        routerDhcpPlan(),
        deviceName: 'R1',
        pastedConfig:
            'hostname R1\nip dhcp pool LAN_192_168_1_0\n'
            ' network 192.168.1.0 255.255.255.0\n'
            ' default-router 192.168.1.1\n',
      );
      final excludedFindings = noExcluded.findings
          .where((f) => f.area == 'dhcp-pool')
          .toList();
      expect(excludedFindings, hasLength(1));
      expect(
        excludedFindings.single.fix,
        'ip dhcp excluded-address 192.168.1.1',
      );

      final wrong = ConfigDriftService.compare(
        routerDhcpPlan(),
        deviceName: 'R1',
        pastedConfig: '''
hostname R1
ip dhcp excluded-address 192.168.1.1
ip dhcp pool LAN_192_168_1_0
 network 192.168.2.0 255.255.255.0
 default-router 192.168.2.1
''',
      );
      final wrongPools = wrong.findings
          .where((f) => f.area == 'dhcp-pool')
          .toList();
      expect(wrongPools, hasLength(2));
      expect(
        wrongPools.every((f) => f.severity == ConfigDriftSeverity.mismatch),
        isTrue,
      );
      expect(
        wrongPools.map((f) => f.fix),
        containsAll([
          'ip dhcp pool LAN_192_168_1_0\n'
              ' network 192.168.1.0 255.255.255.0\nexit',
          'ip dhcp pool LAN_192_168_1_0\n'
              ' default-router 192.168.1.1\nexit',
        ]),
      );
      expect(
        wrongPools.map((f) => f.message).join(' '),
        isNot(contains('10.0.0.')),
      );
    });

    test('excluded-address ranges compare, fix and join missing-pool fixes', () {
      final base = routerDhcpPlan();
      final plan = base.copyWith(
        nodes: [
          ...base.nodes,
          const NetNode(name: 'SRV1', type: 'server', model: 'Server-PT'),
        ],
        addressing: [
          ...base.addressing,
          const InterfaceAddr(
            node: 'SRV1',
            iface: 'Fa0',
            ipCidr: '192.168.1.20/24',
          ),
        ],
      );
      final pool = '''
ip dhcp pool LAN_192_168_1_0
 network 192.168.1.0 255.255.255.0
 default-router 192.168.1.1
''';
      final synced = ConfigDriftService.compare(
        plan,
        deviceName: 'R1',
        pastedConfig:
            'hostname R1\nip dhcp excluded-address 192.168.1.1 192.168.1.20\n$pool',
      );
      expect(synced.findings.where((f) => f.area == 'dhcp-pool'), isEmpty);

      final missing = ConfigDriftService.compare(
        plan,
        deviceName: 'R1',
        pastedConfig: 'hostname R1\n',
      );
      final poolFix = missing.findings
          .where((f) => f.area == 'dhcp-pool')
          .map((f) => f.fix)
          .firstWhere((f) => f.contains('ip dhcp pool'));
      expect(
        poolFix,
        'ip dhcp excluded-address 192.168.1.1 192.168.1.20\n'
        'ip dhcp pool LAN_192_168_1_0\n'
        ' network 192.168.1.0 255.255.255.0\n'
        ' default-router 192.168.1.1\n'
        'exit',
      );

      final drifted = ConfigDriftService.compare(
        plan,
        deviceName: 'R1',
        pastedConfig:
            'hostname R1\n'
            'ip dhcp excluded-address 192.168.1.1 192.168.1.30\n'
            'ip dhcp excluded-address 10.0.0.1\n'
            '$pool',
      );
      final findings = drifted.findings
          .where((f) => f.area == 'dhcp-pool')
          .toList();
      expect(findings, hasLength(2));
      final mismatch = findings.firstWhere(
        (f) => f.severity == ConfigDriftSeverity.mismatch,
      );
      expect(
        mismatch.fix,
        'no ip dhcp excluded-address 192.168.1.1 192.168.1.30\n'
        'ip dhcp excluded-address 192.168.1.1 192.168.1.20',
      );
      final extra = findings.firstWhere(
        (f) => f.severity == ConfigDriftSeverity.extra,
      );
      expect(extra.fix, 'no ip dhcp excluded-address 10.0.0.1');
    });
  });

  group('interface range blocks', () {
    NetworkIntent rangePlan() => basePlan().copyWith(
      interfaces: const [
        InterfaceConfig(
          device: 'SW1',
          iface: 'Fa0/2',
          mode: 'access',
          accessVlan: 10,
        ),
        InterfaceConfig(
          device: 'SW1',
          iface: 'Fa0/3',
          mode: 'access',
          accessVlan: 10,
        ),
        InterfaceConfig(
          device: 'SW1',
          iface: 'Fa0/4',
          mode: 'access',
          accessVlan: 10,
        ),
      ],
    );

    test('a range block expands its commands to every member interface', () {
      final report = ConfigDriftService.compare(
        rangePlan(),
        deviceName: 'SW1',
        pastedConfig: '''
hostname SW1
interface range FastEthernet0/2 - 4
 switchport mode access
 switchport access vlan 10
!
''',
      );
      expect(report.findings.where((f) => f.area == 'interface'), isEmpty);
    });

    test('comma-separated ranges and a short last-member form expand', () {
      final report = ConfigDriftService.compare(
        rangePlan(),
        deviceName: 'SW1',
        pastedConfig: '''
hostname SW1
interface range Fa0/2 - 3, Fa0/4
 switchport mode access
 switchport access vlan 10
!
''',
      );
      expect(report.findings.where((f) => f.area == 'interface'), isEmpty);
    });

    test('a wrong command inside a range is reported per member interface', () {
      final report = ConfigDriftService.compare(
        rangePlan(),
        deviceName: 'SW1',
        pastedConfig: '''
hostname SW1
interface range Fa0/2 - 4
 switchport mode access
 switchport access vlan 20
!
''',
      );
      final findings = report.findings
          .where((f) => f.area == 'interface')
          .toList();
      expect(findings, hasLength(3));
      expect(
        findings.every((f) => f.severity == ConfigDriftSeverity.mismatch),
        isTrue,
      );
      expect(
        findings.map((f) => f.fix),
        containsAll([
          'interface Fa0/2\n switchport access vlan 10\nexit',
          'interface Fa0/3\n switchport access vlan 10\nexit',
          'interface Fa0/4\n switchport access vlan 10\nexit',
        ]),
      );
    });
  });
}
