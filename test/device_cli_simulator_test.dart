import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/device_cli_simulator.dart';

/// Fixture notes (reasoner behaviour was read, not assumed):
///
/// * R1's Gi0/0 row is FIRST in addressing, because
///   TopologyReasoner._endpointAddress judges a router by its first
///   addressing row. R1 -> PC1 is therefore same-subnet reachable.
/// * PC1 -> PC2 crosses R1/R2, both gateways derive cleanly from the
///   plan, so with routing `none` the ladder stops at Routing
///   (reachable == false) -> PT-style destination unreachable, 100% loss.
/// * R1 Gi0/2 is cabled to SW1 Fa0/24 but deliberately unaddressed, so
///   the brief shows it administratively down until `ip address` lands.
NetworkIntent buildIntent({
  String routing = 'none',
  String r2TransitCidr = '10.0.0.2/30',
}) => NetworkIntent(
  projectName: 'cli-test',
  nodes: const [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'R2', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
    NetNode(name: 'PC2', type: 'pc', model: 'PC-PT'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Fa0/1'),
    NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC1', bIf: 'f0'),
    NetLink(a: 'R1', aIf: 'Gi0/1', b: 'R2', bIf: 'Gi0/1'),
    NetLink(a: 'R2', aIf: 'Gi0/0', b: 'PC2', bIf: 'f0'),
    NetLink(a: 'R1', aIf: 'Gi0/2', b: 'SW1', bIf: 'Fa0/24'),
  ],
  addressing: [
    const InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
    const InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
    const InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.0.0.1/30'),
    InterfaceAddr(node: 'R2', iface: 'Gi0/1', ipCidr: r2TransitCidr),
    const InterfaceAddr(node: 'R2', iface: 'Gi0/0', ipCidr: '192.168.2.1/24'),
    const InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.2.10/24'),
  ],
  routing: routing,
);

DeviceCliSession sessionOn(
  String device, {
  String routing = 'none',
  String? r2TransitCidr,
}) => DeviceCliSession(
  intent: buildIntent(
    routing: routing,
    r2TransitCidr: r2TransitCidr ?? '10.0.0.2/30',
  ),
  deviceName: device,
);

/// Two switches in a line: SW1 is the STP root (lowest name, per
/// protocol_state's election), SW2's port facing it is a Root port.
NetworkIntent buildTwoSwitchIntent() => NetworkIntent(
  projectName: 'cli-stp',
  nodes: const [
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(name: 'SW2', type: 'switch', model: '2960'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: const [
    NetLink(a: 'SW1', aIf: 'Fa0/1', b: 'SW2', bIf: 'Fa0/1'),
    NetLink(a: 'SW2', aIf: 'Fa0/2', b: 'PC1', bIf: 'f0'),
  ],
  addressing: const [
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
  ],
  routing: 'none',
);

/// A DHCP host (no addressing row, addressing mode dhcp) on a LAN served
/// by a real DHCP server node.
NetworkIntent buildDhcpIntent() => NetworkIntent(
  projectName: 'cli-dhcp',
  nodes: const [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(
      name: 'DHCP1',
      type: 'server',
      model: 'Server-PT',
      services: ['dhcp'],
    ),
    NetNode(
      name: 'PC9',
      type: 'pc',
      model: 'PC-PT',
      serviceRules: {
        'addressing': {'mode': 'dhcp'},
      },
    ),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Fa0/1'),
    NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC9', bIf: 'f0'),
    NetLink(a: 'SW1', aIf: 'Fa0/3', b: 'DHCP1', bIf: 'f0'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'DHCP1', iface: 'f0', ipCidr: '192.168.1.101/24'),
  ],
  routing: 'none',
);

NetworkIntent buildAsaIntent() => NetworkIntent(
  projectName: 'cli-asa',
  nodes: const [
    NetNode(name: 'FW1', type: 'firewall', model: '5506'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: const [NetLink(a: 'FW1', aIf: 'g1/2', b: 'PC1', bIf: 'f0')],
  addressing: const [
    InterfaceAddr(node: 'FW1', iface: 'g1/1', ipCidr: '10.0.0.1/30'),
    InterfaceAddr(node: 'FW1', iface: 'g1/2', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
  ],
  routing: 'none',
);

NetworkIntent buildApIntent() => NetworkIntent(
  projectName: 'cli-ap',
  nodes: const [
    NetNode(name: 'AP1', type: 'wireless', model: 'AccessPoint-PT'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
  ],
  links: const [NetLink(a: 'SW1', aIf: 'Fa0/3', b: 'AP1', bIf: 'Port 0')],
  routing: 'none',
);

String joined(CliReply reply) => reply.lines.join('\n');

String lineContaining(List<String> lines, String needle) =>
    lines.firstWhere((l) => l.contains(needle));

void main() {
  group('prompt and mode transitions', () {
    test('enable / conf t / interface / end / exit walk the prompts', () {
      final s = sessionOn('R1');
      expect(s.prompt, 'R1>');
      expect(s.privileged, isFalse);
      expect(s.configMode, isFalse);

      expect(s.handle('').lines, isEmpty);
      expect(s.prompt, 'R1>');

      expect(s.handle('enable').lines, isEmpty);
      expect(s.prompt, 'R1#');
      expect(s.privileged, isTrue);

      expect(s.handle('configure terminal').lines, isEmpty);
      expect(s.prompt, 'R1(config)#');
      expect(s.configMode, isTrue);

      expect(s.handle('interface Gi0/2').lines, isEmpty);
      expect(s.prompt, 'R1(config-if)#');

      expect(s.handle('end').lines, isEmpty);
      expect(s.prompt, 'R1#');
      expect(s.configMode, isFalse);
      expect(s.privileged, isTrue);

      expect(s.handle('exit').lines, isEmpty);
      expect(s.prompt, 'R1>');
      expect(s.privileged, isFalse);
    });

    test('conf t alias, case-insensitivity, and exit climbs one rung', () {
      final s = sessionOn('R1');
      s.handle('ENABLE');
      s.handle('conf t');
      expect(s.prompt, 'R1(config)#');
      s.handle('interface Gi0/0');
      expect(s.prompt, 'R1(config-if)#');
      s.handle('exit');
      expect(s.prompt, 'R1(config)#');
      s.handle('logout');
      expect(s.prompt, 'R1#');
    });

    test('configure terminal without enable is refused', () {
      final s = sessionOn('R1');
      final reply = s.handle('configure terminal');
      expect(joined(reply), contains('Invalid input'));
      expect(s.prompt, 'R1>');
      expect(s.configMode, isFalse);
    });

    test('interface outside config mode says so', () {
      final s = sessionOn('R1');
      s.handle('enable');
      final reply = s.handle('interface Gi0/0');
      expect(joined(reply), contains('not in config mode'));
      expect(s.configMode, isFalse);
    });
  });

  group('show ip interface brief', () {
    test('addressed Gi0/0 is up with its IP; unaddressed Gi0/2 is down', () {
      final s = sessionOn('R1');
      final lines = s.handle('show ip interface brief').lines;
      expect(
        lines.first,
        'Interface              IP-Address      OK? Method Status                Protocol',
      );
      final gi00 = lineContaining(lines, 'Gi0/0');
      expect(gi00, contains('192.168.1.1'));
      expect(gi00, contains('YES'));
      expect(gi00, contains('manual'));
      expect(gi00, contains('up'));

      final gi02 = lineContaining(lines, 'Gi0/2');
      expect(gi02, contains('unassigned'));
      expect(gi02, contains('administratively down'));
      expect(gi02, contains('down'));
    });
  });

  group('show ip route', () {
    test('connected routes use the PT codes legend and subnetted rows', () {
      final s = sessionOn('R1');
      final text = joined(s.handle('show ip route'));
      expect(
        text,
        contains(
          'Codes: C - connected, S - static, I - IGRP, R - RIP, M - mobile, '
          'B - BGP',
        ),
      );
      expect(text, contains('Gateway of last resort is not set'));
      expect(text, contains('C    192.168.1.0/24 is directly connected'));
      expect(text, isNot(contains('192.168.1.1/32')));
    });

    test('static plan adds the remote subnet via the next hop', () {
      final s = sessionOn('R1', routing: 'static');
      final lines = s.handle('show ip route').lines;
      final remote = lineContaining(lines, '192.168.2.0/24');
      expect(remote.trim(), startsWith('S'));
      expect(remote, contains('[1/0] via 10.0.0.2'));
    });

    test('OSPF route row carries metric, simulated age and egress name', () {
      final s = sessionOn('R1', routing: 'ospf');
      final lines = s.handle('show ip route').lines;
      final remote = lineContaining(lines, '192.168.2.0/24');
      expect(
        remote,
        'O    192.168.2.0/24 [110/2] via 10.0.0.2, 01:10:33, '
        'GigabitEthernet0/1',
      );
    });
  });

  group('ping', () {
    test('R1 to PC1 on the same LAN succeeds 5/5 in IOS format', () {
      final s = sessionOn('R1');
      final lines = s.handle('ping PC1').lines;
      final text = lines.join('\n');
      expect(lines.first, isEmpty);
      expect(text, contains('Type escape sequence to abort.'));
      expect(
        text,
        contains(
          'Sending 5, 100-byte ICMP Echos to 192.168.1.10, timeout is 2 '
          'seconds:',
        ),
      );
      expect(lines, contains('!!!!!'));
      expect(
        text,
        contains(
          'Success rate is 100 percent (5/5), round-trip min/avg/max = '
          '0/0/0 ms',
        ),
      );
    });

    test('PC1 to PC2 across routers with no routing declared loses 4/4', () {
      final s = sessionOn('PC1');
      final text = joined(s.handle('ping PC2'));
      expect(
        text,
        contains('Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)'),
      );
      expect(text, contains('Destination host unreachable'));
      expect(text, contains('Reply from 192.168.1.1:'));
      expect(text, contains('Failure: Routing:'));
    });

    test('ping by IP literal resolves to the owning device', () {
      final s = sessionOn('R1');
      final text = joined(s.handle('ping 192.168.1.10'));
      expect(text, contains('Success rate is 100 percent (5/5)'));
    });

    test('R1 ping to an unknown subnet prints the IOS failure', () {
      final s = sessionOn('R1');
      expect(s.handle('ping 192.168.99.99').lines, [
        '',
        'Type escape sequence to abort.',
        'Sending 5, 100-byte ICMP Echos to 192.168.99.99, timeout is 2 '
            'seconds:',
        '.....',
        'Success rate is 0 percent (0/5)',
      ]);
    });

    test('an unknown name cannot be told from the plan', () {
      final s = sessionOn('PC1');
      final text = joined(s.handle('ping NOSUCHHOST'));
      expect(text, contains('No reply - '));
      expect(text, contains('Lost = 4 (100% loss)'));
    });
  });

  group('ip address in config-if', () {
    test('applies to the returned intent, the session, and later shows', () {
      final s = sessionOn('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('interface Gi0/2');

      // shutdown is accepted silently: the plan has no shutdown field.
      expect(s.handle('no shutdown').lines, isEmpty);
      expect(s.handle('shutdown').lines, isEmpty);
      expect(s.prompt, 'R1(config-if)#');

      final reply = s.handle('ip address 192.168.99.1 255.255.255.0');
      expect(reply.lines, isEmpty);
      expect(reply.updatedIntent, isNotNull);
      final row = reply.updatedIntent!.addressing.firstWhere(
        (a) => a.node == 'R1' && a.iface == 'Gi0/2',
      );
      expect(row.ipCidr, '192.168.99.1/24');

      // The session intent itself reflects the change...
      expect(
        s.intent.addressing.any(
          (a) =>
              a.node == 'R1' &&
              a.iface == 'Gi0/2' &&
              a.ipCidr == '192.168.99.1/24',
        ),
        isTrue,
      );

      // ...and so does the next brief: addressed, manual, and down because
      // the student shut the interface down above (`shutdown` now persists).
      final downBrief = s.handle('show ip interface brief').lines;
      final downGi02 = lineContaining(downBrief, 'Gi0/2');
      expect(downGi02, contains('192.168.99.1'));
      expect(downGi02, contains('administratively down'));
      expect(s.handle('no shutdown').lines, isEmpty);
      final brief = s.handle('show ip interface brief').lines;
      final gi02 = lineContaining(brief, 'Gi0/2');
      expect(gi02, contains('192.168.99.1'));
      expect(gi02, isNot(contains('administratively down')));
      expect(gi02, contains('up'));
    });

    test('re-addressing an existing interface replaces, never duplicates', () {
      final s = sessionOn('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('interface Gi0/0');
      final reply = s.handle('ip address 192.168.1.254 255.255.255.0');
      final rows = reply.updatedIntent!.addressing.where(
        (a) => a.node == 'R1' && a.iface.toLowerCase() == 'gi0/0',
      );
      expect(rows, hasLength(1));
      expect(rows.single.ipCidr, '192.168.1.254/24');
    });

    test('a non-contiguous mask is refused and changes nothing', () {
      final s = sessionOn('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('interface Gi0/2');
      final reply = s.handle('ip address 192.168.5.1 255.0.255.0');
      expect(joined(reply), contains('Invalid input'));
      expect(reply.updatedIntent, isNull);
      expect(s.intent.addressing.any((a) => a.iface == 'Gi0/2'), isFalse);
    });
  });

  group('hosts', () {
    test('PC1 is a host: ipconfig static, ping, no show', () {
      final s = sessionOn('PC1');
      expect(s.isHost, isTrue);
      expect(s.prompt, 'PC1>');
      expect(s.privileged, isFalse);
      expect(s.configMode, isFalse);

      final cfg = joined(s.handle('ipconfig'));
      expect(cfg, contains('IP Address'));
      expect(cfg, contains('192.168.1.10'));
      expect(cfg, contains('255.255.255.0'));
      expect(cfg, contains('192.168.1.1'));

      final ping = joined(s.handle('ping R1'));
      expect(ping, contains('Received = 4'));

      expect(s.handle('show ip route').lines, [
        "% 'show' is not a host command here - try ipconfig",
      ]);
      expect(s.handle('exit').lines, isEmpty);
      expect(s.prompt, 'PC1>');
    });

    test('routers and switches are not hosts', () {
      expect(sessionOn('R1').isHost, isFalse);
      expect(sessionOn('SW1').isHost, isFalse);
    });
  });

  group('other shows and misc', () {
    test('router running-config follows the PT layout and byte count', () {
      final s = sessionOn('R1');
      final text = joined(s.handle('show running-config'));
      expect(text, contains('Building configuration...'));
      expect(text, contains('Current configuration : '));
      expect(text, contains('version 12.4'));
      expect(text, contains('ip cef'));
      expect(text, contains('hostname R1'));
      expect(text, contains('interface GigabitEthernet0/0'));
      expect(text, contains(' ip address 192.168.1.1 255.255.255.0'));
      expect(text, contains(' duplex auto'));
      expect(text, contains('line vty 0 4'));
      expect(text, contains(' login'));
      expect(text, isNot(contains('write memory')));
    });

    test('show arp lists same-subnet neighbours on the right interface', () {
      final s = sessionOn('R1');
      final text = joined(s.handle('show arp'));
      expect(text, contains('192.168.1.10'));
      expect(text, contains('Gi0/0'));
    });

    test('show vlan brief is switch-only and lists host ports', () {
      final sw = sessionOn('SW1');
      final text = joined(sw.handle('show vlan brief'));
      expect(text, contains('active'));
      expect(text, contains('Fa0/2'));

      final r = sessionOn('R1');
      expect(
        joined(r.handle('show vlan brief')),
        contains('solely for switches'),
      );
    });

    test('show ospf neighbor forms a FULL adjacency on the transit', () {
      final s = sessionOn('R1', routing: 'ospf');
      final text = joined(s.handle('show ospf neighbor'));
      expect(text, contains('10.0.0.2'));
      // Neighbour IP 10.0.0.2 string-compares above ours (10.0.0.1): DR.
      expect(text, contains('FULL/DR'));
    });

    test('show ospf neighbor reports a subnet mismatch without adjacency', () {
      final s = sessionOn('R1', routing: 'ospf', r2TransitCidr: '10.0.1.2/30');
      final text = joined(s.handle('show ospf neighbor'));
      expect(text, contains('subnet mismatch on Gi0/1'));
      expect(text, isNot(contains('FULL')));
    });

    test('show ospf neighbor says so when OSPF is not running', () {
      final s = sessionOn('R1');
      expect(
        joined(s.handle('show ospf neighbor')),
        contains('OSPF is not running'),
      );
    });

    test('an unknown first word is tried as a computer name, as in Packet '
        'Tracer', () {
      final s = sessionOn('R1');
      expect(s.handle('frobnicate now').lines, [
        'Translating "frobnicate"...domain server (255.255.255.255)',
        '% Unknown command or computer name, or unable to find computer address',
      ]);
    });

    test('a word no command continues with gets the ^ marker', () {
      // The recorded Packet Tracer output for exactly this line.
      expect(sessionOn('R1').handle('show ip bogus').lines, [
        '             ^',
        "% Invalid input detected at '^' marker.",
      ]);
      expect(
        sessionOn('SW1').handle('show ip bogus').lines.first,
        '      '
        '       ^',
      );
    });

    test('help lists the commands for this device kind', () {
      final text = joined(sessionOn('R1').handle('help'));
      expect(text, contains('show ip route'));
      expect(text, contains('ping <ip-or-hostname>'));

      final hostText = joined(sessionOn('PC1').handle('?'));
      expect(hostText, contains('ipconfig'));
    });
  });

  group('IOS abbreviations', () {
    test('en / sh ip int br / show ip int brief / show run all resolve', () {
      final s = sessionOn('R1');
      expect(s.handle('en').lines, isEmpty);
      expect(s.prompt, 'R1#');

      final brief = joined(s.handle('sh ip int br'));
      expect(brief, contains('Gi0/0'));
      expect(brief, contains('192.168.1.1'));
      expect(joined(s.handle('show ip int brief')), contains('Gi0/2'));
      expect(joined(s.handle('show run')), contains('hostname R1'));
    });

    test('show int status on a switch and show cdp neigh resolve', () {
      final sw = sessionOn('SW1');
      final text = joined(sw.handle('show int status'));
      expect(text, contains('Fa0/2'));
      expect(text, contains('connected'));

      final cdp = joined(sessionOn('R1').handle('show cdp neigh'));
      expect(cdp, contains('SW1'));
    });

    test('a prefix of one keyword is incomplete, of several it is '
        'ambiguous', () {
      final s = sessionOn('R1');
      expect(s.handle('e').lines, ['% Ambiguous command.']);
      // However many commands start with it, `show` can only become show.
      expect(s.handle('show').lines, ['% Incomplete command.']);
      expect(s.handle('sh').lines, ['% Incomplete command.']);
      expect(s.handle('show ip').lines, ['% Incomplete command.']);
    });

    test('hostname works in config mode, refused elsewhere', () {
      final s = sessionOn('R1');
      expect(joined(s.handle('hostname R5')), contains('Invalid input'));
      expect(s.prompt, 'R1>');
    });
  });

  group('hostname rename', () {
    test('renames node, links and addressing, and the prompt follows', () {
      final s = sessionOn('R1');
      s.handle('enable');
      s.handle('configure terminal');
      final reply = s.handle('hostname R5');
      expect(reply.lines, isEmpty);
      expect(reply.updatedIntent, isNotNull);
      final next = reply.updatedIntent!;
      expect(next.nodes.map((n) => n.name), contains('R5'));
      expect(next.nodes.map((n) => n.name), isNot(contains('R1')));
      expect(next.links.any((l) => l.a == 'R5' || l.b == 'R5'), isTrue);
      expect(next.links.any((l) => l.a == 'R1' || l.b == 'R1'), isFalse);
      expect(next.addressing.any((a) => a.node == 'R5'), isTrue);
      expect(next.addressing.any((a) => a.node == 'R1'), isFalse);

      expect(s.prompt, 'R5(config)#');
      expect(
        joined(s.handle('show ip interface brief')),
        contains('192.168.1.1'),
      );
    });

    test('a name another device owns is refused without changes', () {
      final s = sessionOn('R1');
      s.handle('enable');
      s.handle('conf t');
      final reply = s.handle('hostname SW1');
      expect(joined(reply), contains('already used'));
      expect(reply.updatedIntent, isNull);
      expect(s.intent.nodes.map((n) => n.name), contains('R1'));
      expect(s.prompt, 'R1(config)#');
    });
  });

  group('expanded shows', () {
    test('show version names the host, model and IOS line', () {
      final text = joined(sessionOn('R1').handle('show version'));
      expect(text, contains('Cisco IOS Software'));
      expect(text, contains('Version 15.1'));
      expect(text, contains('R1'));
      expect(text, contains('2911'));
    });

    test('2811 router show version matches the PT C2800 image block', () {
      final s = DeviceCliSession(
        intent: const NetworkIntent(
          projectName: 'version-test',
          nodes: [NetNode(name: 'R1', type: 'router', model: '2811')],
          routing: 'none',
        ),
        deviceName: 'R1',
      );
      final text = joined(s.handle('show version'));
      expect(
        text,
        contains(
          'Cisco IOS Software, 2800 Software (C2800NM-ADVIPSERVICESK9-M), '
          'Version 12.4(15)T1, RELEASE SOFTWARE (fc2)',
        ),
      );
      expect(text, contains('cisco 2811 (MPC860) processor'));
      expect(text, contains('Configuration register is 0x2102'));
    });

    test('show interfaces detailed has blocks with simulated MACs', () {
      final lines = sessionOn('R1').handle('show interfaces').lines;
      final text = lines.join('\n');
      expect(text, contains('Gi0/0 is up, line protocol is up (connected)'));
      expect(text, contains('Internet address is 192.168.1.1/24'));
      expect(
        RegExp(
          r'address is [0-9a-f]{4}\.[0-9a-f]{4}\.[0-9a-f]{4} '
          r'\(bia [0-9a-f]{4}\.[0-9a-f]{4}\.[0-9a-f]{4}\)',
        ).hasMatch(text),
        isTrue,
      );
    });

    test('show ip route filters by suffix', () {
      final s = sessionOn('R1', routing: 'static');
      final ospfOnly = joined(s.handle('show ip route ospf'));
      expect(ospfOnly, contains('Codes:'));
      expect(ospfOnly, isNot(contains('192.168.2.0/24')));
      expect(ospfOnly, isNot(contains('is directly connected')));

      final connected = joined(s.handle('show ip route connected'));
      expect(connected, contains('192.168.1.0/24 is directly connected'));
      expect(connected, isNot(contains('via')));
    });

    test('show startup-config matches running-config content', () {
      final s = sessionOn('R1');
      expect(joined(s.handle('show startup-config')), contains('hostname R1'));
    });

    test('show users and show access-lists on a plain plan', () {
      final s = sessionOn('R1');
      expect(s.handle('show users').lines, [
        '    Line       User       Host(s)              Idle       Location',
        '*  0 con 0                idle                 00:00:00 ',
        '',
        '  Interface    User               Mode         Idle     Peer Address',
      ]);
      expect(
        joined(s.handle('show access-lists')),
        contains('(no access-lists)'),
      );
    });

    test('copy run start, reload and erase are simulated safely', () {
      final s = sessionOn('R1');
      expect(joined(s.handle('copy run start')), contains('Invalid input'));
      s.handle('enable');
      expect(joined(s.handle('copy run start')), contains('[OK]'));
      expect(
        joined(s.handle('erase startup-config')),
        contains('Erase simulated startup-config is disabled'),
      );
      expect(
        joined(s.handle('reload')),
        contains('session reset to user mode'),
      );
      expect(s.prompt, 'R1>');
    });

    test('cls answers nothing at the service layer', () {
      expect(sessionOn('R1').handle('cls').lines, isEmpty);
      expect(sessionOn('PC1').handle('clr').lines, isEmpty);
    });
  });

  group('switch shows', () {
    test('show interfaces trunk lists a configured trunk only', () {
      final s = sessionOn('SW1');
      // Switch ports are access by default, as in Packet Tracer.
      expect(s.handle('show interfaces trunk').lines, isEmpty);
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('interface Fa0/1');
      s.handle('switchport mode trunk');
      s.handle('end');
      final text = joined(s.handle('show interfaces trunk'));
      expect(text, contains('Fa0/1'));
      expect(text, contains('trunking'));
      expect(text, contains('Vlans allowed on trunk'));
    });

    test('show interfaces switchport marks trunk and access ports', () {
      final s = sessionOn('SW1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('interface Fa0/1');
      s.handle('switchport mode trunk');
      s.handle('end');
      final text = joined(s.handle('show interfaces switchport'));
      expect(text, contains('Name: Fa0/1'));
      expect(text, contains('Administrative Mode: trunk'));
      expect(text, contains('Operational Mode: trunk'));
      expect(text, contains('Operational Trunking Encapsulation: dot1q'));
      expect(text, contains('Name: Fa0/2'));
      // An untouched PT switch port is dynamic auto, operating as access.
      expect(text, contains('Administrative Mode: dynamic auto'));
      expect(text, contains('Operational Mode: static access'));
    });

    test('show mac address-table learns the connected PC port', () {
      final text = joined(sessionOn('SW1').handle('show mac address-table'));
      expect(text, contains('Mac Address Table'));
      expect(text, contains('DYNAMIC'));
      expect(text, contains('Fa0/2'));
      expect(RegExp(r'[0-9a-f]{2}(:[0-9a-f]{2}){5}').hasMatch(text), isTrue);
    });

    test('show spanning-tree reports protocol_state roles and root', () {
      final sw2 = DeviceCliSession(
        intent: buildTwoSwitchIntent(),
        deviceName: 'SW2',
      );
      final text = joined(sw2.handle('show spanning-tree'));
      expect(text, contains('VLAN0001'));
      expect(text, contains('Root ID    Priority    32769'));
      expect(text, contains('Bridge ID  Priority    32769'));
      expect(text, contains('Fa0/1'));
      expect(text, contains('Root'));

      final sw1 = DeviceCliSession(
        intent: buildTwoSwitchIntent(),
        deviceName: 'SW1',
      );
      final rootText = joined(sw1.handle('show spanning-tree'));
      expect(rootText, contains('This bridge is the root'));
      expect(rootText, contains('Desg'));
    });
  });

  group('cdp neighbors', () {
    test('lists direct peers with platform and holdtime', () {
      final lines = sessionOn('R1').handle('show cdp neighbors').lines;
      final text = lines.join('\n');
      expect(text, contains('Capability Codes:'));
      expect(text, contains('SW1'));
      expect(text, contains('Gig 0/0'));
      expect(text, contains('2960'));
      expect(text, contains('140'));
      expect(text, contains('Fas 0/1'));
    });

    test('detail adds entry addresses', () {
      final text = joined(sessionOn('R1').handle('show cdp neighbors detail'));
      expect(text, contains('Device ID: SW1'));
      expect(text, contains('Entry address(es):'));
    });
  });

  group('ping self and unowned addresses', () {
    test('ping to self by name and by own IP succeeds in IOS format', () {
      final s = sessionOn('R1');
      final byName = s.handle('ping R1').lines;
      expect(byName, contains('!!!!!'));
      expect(byName.join('\n'), contains('Success rate is 100 percent (5/5)'));
      expect(s.handle('ping 192.168.1.1').lines, contains('!!!!!'));
    });

    test('unowned IP in a known subnet times out naming the gap', () {
      final text = joined(sessionOn('PC1').handle('ping 192.168.1.99'));
      expect(text, contains('Request timed out.'));
      expect(text, contains('Lost = 4 (100% loss)'));
      expect(text, contains('no device owns 192.168.1.99'));
    });

    test('unowned IP in an unknown subnet unreachable via the gateway', () {
      final text = joined(sessionOn('PC1').handle('ping 203.0.113.5'));
      expect(text, contains('Reply from 192.168.1.1:'));
      expect(text, contains('Destination host unreachable'));
      expect(text, contains('no device owns 203.0.113.5'));
    });
  });

  group('traceroute', () {
    test('reachable trace prints hop IPs and completes', () {
      final s = sessionOn('R1', routing: 'static');
      final text = joined(s.handle('traceroute PC2'));
      expect(text, contains('Tracing route to 192.168.2.10'));
      expect(text, contains('192.168.2.10'));
      expect(text, contains('Trace complete.'));
    });

    test('blocked trace stops with timeouts and the ping Failure line', () {
      final s = sessionOn('PC1');
      final text = joined(s.handle('tracert PC2'));
      expect(text, contains('Tracing route to 192.168.2.10'));
      expect(text, contains('192.168.1.1'));
      expect(text, contains('* * * Request timed out.'));
      expect(text, contains('Failure: Routing:'));
    });

    test('reachable host tracert completes', () {
      final s = sessionOn('PC1', routing: 'static');
      final text = joined(s.handle('tracert PC2'));
      expect(text, contains('192.168.2.10'));
      expect(text, contains('Trace complete.'));
    });
  });

  group('hosts expanded', () {
    test('ipconfig /all extends the plain output', () {
      final text = joined(sessionOn('PC1').handle('ipconfig /all'));
      expect(text, contains('Connection:(default port)'));
      expect(text, contains('Physical Address'));
      expect(text, contains('192.168.1.10'));
      expect(text, contains('DHCP Servers'));
      expect(text, contains('Bluetooth Connection:'));
    });

    test('arp -a lists same-subnet neighbours, not self', () {
      final lines = sessionOn('PC1').handle('arp -a').lines;
      expect(
        lines.where((l) => l.trim().startsWith('192.168.1.1 ')),
        isNotEmpty,
      );
      expect(lines.where((l) => l.trim().startsWith('192.168.1.10')), isEmpty);
    });

    test('DHCP host release zeroes and renew leases from the pool', () {
      final s = DeviceCliSession(intent: buildDhcpIntent(), deviceName: 'PC9');
      expect(s.isHost, isTrue);

      final all = joined(s.handle('ipconfig /all'));
      expect(all, contains('DHCP Server'));
      expect(all, contains('192.168.1.101'));

      expect(s.handle('ipconfig /release').lines, isEmpty);
      final released = lineContaining(s.handle('ipconfig').lines, 'IP Address');
      expect(released, contains('0.0.0.0'));
      expect(joined(s.handle('ipconfig')), contains('DHCP Enabled'));

      expect(s.handle('ipconfig /renew').lines, isEmpty);
      final renewed = lineContaining(s.handle('ipconfig').lines, 'IP Address');
      expect(renewed, isNot(contains('0.0.0.0')));
      expect(renewed, contains('192.168.1.'));
    });
  });

  group('firewall (ASA)', () {
    test('show version is ASA-flavoured', () {
      final s = DeviceCliSession(intent: buildAsaIntent(), deviceName: 'FW1');
      final text = joined(s.handle('show version'));
      expect(text, contains('Cisco Adaptive Security Appliance Software'));
      expect(text, contains('9.12'));
      expect(text, contains('FW1'));
    });

    test('show interface ip brief and show route aliases work', () {
      final s = DeviceCliSession(intent: buildAsaIntent(), deviceName: 'FW1');
      expect(
        joined(s.handle('show interface ip brief')),
        contains('192.168.1.1'),
      );
      expect(joined(s.handle('show route')), contains('192.168.1.0/24'));
    });

    test('nameif accepts silently in config mode', () {
      final s = DeviceCliSession(intent: buildAsaIntent(), deviceName: 'FW1');
      s.handle('enable');
      s.handle('conf t');
      expect(s.handle('nameif inside security-level 100').lines, isEmpty);
      expect(s.prompt, 'FW1(config)#');
    });
  });

  group('GUI-only devices', () {
    test('AP show version works and carries the GUI note', () {
      final s = DeviceCliSession(intent: buildApIntent(), deviceName: 'AP1');
      expect(s.isHost, isFalse);
      final text = joined(s.handle('show version'));
      expect(text, contains('AccessPoint-PT'));
      expect(text, contains('GUI'));
    });

    test('AP does not fall into the router shows', () {
      final s = DeviceCliSession(intent: buildApIntent(), deviceName: 'AP1');
      final brief = joined(s.handle('show ip interface brief'));
      expect(brief, contains('GUI'));
      expect(brief, isNot(contains('IP-Address')));
      expect(joined(s.handle('help')), contains('show version'));
    });
  });

  group('help reflects the kind tables', () {
    test('router help has hostname/traceroute but no switch shows', () {
      final text = joined(sessionOn('R1').handle('help'));
      expect(text, contains('hostname <name>'));
      expect(text, contains('show version'));
      expect(text, contains('traceroute <ip-or-hostname>'));
      expect(text, contains('show cdp neighbors'));
      expect(text, isNot(contains('show mac address-table')));
    });

    test('switch help has the switch shows', () {
      final text = joined(sessionOn('SW1').handle('help'));
      expect(text, contains('show mac address-table'));
      expect(text, contains('show spanning-tree'));
      expect(text, contains('show interfaces trunk'));
    });

    test('host help lists the Windows commands', () {
      final text = joined(sessionOn('PC1').handle('help'));
      expect(text, contains('ipconfig /all'));
      expect(text, contains('tracert <ip-or-hostname>'));
      expect(text, contains('arp -a'));
    });
  });

  group('typing assistance', () {
    test('a whole command is valid, with or without abbreviations', () {
      final s = sessionOn('R1');
      expect(s.assess('').state, CliTyping.empty);
      expect(s.assess('   ').state, CliTyping.empty);
      s.handle('enable');

      final full = s.assess('show ip interface brief');
      expect(full.state, CliTyping.valid);
      expect(full.command, 'show ip interface brief');
      expect(
        full.description,
        'IP interface status and configuration, in brief',
      );
      expect(s.assess('sh ip int br').state, CliTyping.valid);
      expect(s.assess('  show   ip  int br ').state, CliTyping.valid);
      // A whole command that can still be extended says what the extension is.
      expect(s.assess('show ip route').nextWords, [
        'connected',
        'ospf',
        'static',
        '<IPv4-address>',
      ]);
      expect(s.assess('show cdp neighbors').nextWords, ['detail']);
    });

    test('a start of a command is unfinished, and says what comes next', () {
      final s = sessionOn('R1');
      s.handle('enable');

      final ip = s.assess('show ip');
      expect(ip.state, CliTyping.partial);
      expect(ip.nextWords, [
        'arp',
        'dhcp',
        'interface',
        'nat',
        'ospf',
        'protocols',
        'route',
        'ssh',
      ]);
      expect(ip.command, isNull); // more than one command can come of it
      expect(s.assess('show ip ').nextWords, [
        'arp',
        'dhcp',
        'interface',
        'nat',
        'ospf',
        'protocols',
        'route',
        'ssh',
      ]);
      // `int` now spells a whole command (`show ip interface`, the IP detail),
      // so it is valid rather than an unfinished word.
      final ipDetail = s.assess('show ip int');
      expect(ipDetail.state, CliTyping.valid);
      expect(ipDetail.command, 'show ip interface');
      // One command is left, and it is named as it is written in full.
      final run = s.assess('show runn');
      expect(run.state, CliTyping.valid); // a full abbreviation, as in IOS
      expect(run.command, 'show running-config');
      // `show cdp` alone is now a whole command (the global CDP summary),
      // and the neighbor table is offered as its continuation.
      final cdp = s.assess('show cdp');
      expect(cdp.state, CliTyping.valid);
      expect(cdp.command, 'show cdp');
      expect(cdp.nextWords, contains('neighbors'));
      // A command that needs an argument is not finished without it.
      expect(s.assess('ping').state, CliTyping.partial);
      expect(s.assess('ping').nextWords, ['<ip-or-hostname>']);
      expect(s.assess('enable').state, CliTyping.valid);
      expect(s.assess('cls').state, CliTyping.valid);
      expect(s.assess('show ip ?').state, CliTyping.valid);
    });

    test('arguments are checked as they are typed', () {
      final s = sessionOn('R1');
      s.handle('enable');
      expect(s.assess('ping PC1').state, CliTyping.valid);
      expect(s.assess('ping 192.168.1.10').state, CliTyping.valid);
      // On its way: an address with fewer than four parts is not judged.
      expect(s.assess('ping 192.168.1.').state, CliTyping.valid);
      expect(
        s.assess('ping 300.1.1.1').problem,
        "'300.1.1.1' is not a valid IPv4 address",
      );

      s.handle('configure terminal');
      s.handle('interface Gi0/0');
      expect(s.assess('ip address').nextWords, ['<ip>', '<mask>']);
      expect(s.assess('ip address 10.0.0.1').nextWords, ['<mask>']);
      expect(
        s.assess('ip address 10.0.0.1 255.255.255.0').state,
        CliTyping.valid,
      );
      expect(
        s.assess('ip address 10.0.0.1 999.0.0.0').problem,
        "'999.0.0.0' is not a valid IPv4 address or mask",
      );
      expect(s.assess('no ip address').state, CliTyping.valid);
      expect(s.assess('no').nextWords, [
        'description',
        'ip',
        'shutdown',
        'switchport',
      ]);
    });

    test('an interface name is checked against the device', () {
      final s = sessionOn('R1');
      s.handle('enable');
      s.handle('configure terminal');
      // Any spelling the device itself accepts, in any case.
      expect(s.assess('interface gi0/0').state, CliTyping.valid);
      expect(s.assess('interface GigabitEthernet0/0 ').state, CliTyping.valid);

      final wrong = s.assess('interface gi0/9');
      expect(wrong.state, CliTyping.invalid);
      expect(wrong.problem, "R1 has no interface 'gi0/9'");
      expect(
        [for (final fix in wrong.suggestions) fix.command],
        ['interface Gi0/0', 'interface Gi0/1', 'interface Gi0/2'],
      );
    });

    test('a command of another mode says which mode and how to get there', () {
      final s = sessionOn('R1');
      expect(
        s.assess('reload').problem,
        "'reload' is a privileged EXEC command. Type enable first.",
      );
      expect(
        s.assess('configure terminal').problem,
        "'configure terminal' is a configuration command. "
        'Type enable, then configure terminal.',
      );
      s.handle('enable');
      expect(
        s.assess('interface Gi0/0').problem,
        "'interface Gi0/0' is a configuration command. "
        'Type configure terminal first.',
      );
      s.handle('configure terminal');
      expect(
        s.assess('reload').problem,
        "'reload' is a privileged EXEC command. Type end first.",
      );
      s.handle('interface Gi0/0');
      expect(
        s.assess('hostname R5').problem,
        "'hostname R5' is a configuration command. Type exit first.",
      );
      // Commands of the mode itself are never reported this way.
      expect(s.assess('ip address 10.0.0.1 255.255.255.0').problem, isNull);
    });

    test('a wrong line is told where it stops, and offered the closest '
        'commands', () {
      final s = sessionOn('R1');
      s.handle('enable');

      final swapped = s.assess('shwo ip route');
      expect(swapped.state, CliTyping.invalid);
      expect(
        swapped.problem,
        "'shwo' is not a command of privileged EXEC mode",
      );
      expect(swapped.suggestions.first.command, 'show ip route');
      expect(swapped.suggestions.first.description, 'IP routing table');

      final tail = s.assess('show ip rouet');
      expect(tail.problem, "'rouet' does not follow 'show ip'");
      expect(
        [for (final fix in tail.suggestions) fix.command],
        ['show ip route'],
      );
      expect(
        s.assess('show version extra').problem,
        "'extra' does not follow 'show version'",
      );
      // Nothing is anywhere near an arbitrary word.
      expect(
        s.assess('xyzzy').problem,
        "'xyzzy' is not a command of privileged EXEC mode",
      );
      expect(s.assess('xyzzy').suggestions, isEmpty);
    });

    test('a host command prompt checks its own commands', () {
      final pc = sessionOn('PC1');
      expect(pc.assess('ipconfig /all').state, CliTyping.valid);
      expect(pc.assess('arp -a').state, CliTyping.valid);
      expect(pc.assess('tracert 192.168.1.1').state, CliTyping.valid);
      expect(pc.assess('arp').nextWords, ['-a']);
      expect(
        pc.assess('ipconfig /x').problem,
        "'/x' does not go with ipconfig: it takes /all, /release or /renew",
      );
      expect(
        pc.assess('show ip route').problem,
        "'show' is not a host command here - try ipconfig",
      );
      expect(pc.assess('shwo').state, CliTyping.invalid);
    });
  });

  group('? lists the commands of the current mode', () {
    // Packet Tracer's layout: two spaces, the keyword, then the description
    // two columns past the longest keyword.
    String row(String keyword, String text, {int width = 12}) =>
        '  ${keyword.padRight(width)}$text';

    test('a bare ? lists only the mode it is typed in', () {
      final s = sessionOn('R1');
      final user = s.handle('?').lines;
      // Packet Tracer's user EXEC `?` list, word for word: the client
      // commands are present; `help` and `quit` are not listed there (they
      // still work when typed).
      expect(user, [
        'Exec commands:',
        row('<1-99>', 'Session number to resume', width: 12),
        row('connect', 'Open a terminal connection', width: 12),
        row('disable', 'Turn off privileged commands', width: 12),
        row(
          'disconnect',
          'Disconnect an existing network connection',
          width: 12,
        ),
        row('enable', 'Turn on privileged commands', width: 12),
        row('exit', 'Exit from the EXEC', width: 12),
        row('logout', 'Exit from the EXEC', width: 12),
        row('ping', 'Send echo messages', width: 12),
        row('resume', 'Resume an active network connection', width: 12),
        row('show', 'Show running system information', width: 12),
        row('ssh', 'Open a secure shell client connection', width: 12),
        row('telnet', 'Open a telnet connection', width: 12),
        row('terminal', 'Set terminal line parameters', width: 12),
        row('traceroute', 'Trace route to destination', width: 12),
      ]);
      expect(user.any((line) => line.contains('hostname')), isFalse);

      s.handle('enable');
      s.handle('configure terminal');
      final config = s.handle('?').lines;
      expect(config.first, 'Configure commands:');
      expect(
        config.any(
          (line) =>
              line.startsWith('  hostname') &&
              line.contains("Set system's network name"),
        ),
        isTrue,
      );
      // Packet Tracer prints one page (22 lines) here; the first page stops
      // at hostname, so `interface` appears in the overview `help` instead.
      expect(config.any((line) => line.startsWith('  aaa')), isTrue);
      // `enable` appears here only as `enable secret`/`enable password`
      // (global configuration commands); privileged-only `reload` stays out.
      expect(config.any((line) => line.startsWith('  reload')), isFalse);
      // `help` still lists every mode, for an overview.
      expect(joined(s.handle('help')), contains('Interface configuration:'));
    });

    test('? after a word lists what can follow it', () {
      final s = sessionOn('R1');
      s.handle('enable');
      // Both recorded from Packet Tracer word for word.
      expect(s.handle('show cdp neighbors ?').lines, [
        row('detail', 'Show detailed information', width: 8),
        '  <cr>',
      ]);
      expect(s.handle('show ip arp ?').lines, ['  <cr>']);
      expect(s.handle('show ip ?').lines, [
        '  access-lists  List access lists',
        '  arp           IP ARP table',
        '  bgp           BGP information',
        '  cache         IP fast-switching route cache',
        '  cef           Cisco Express Forwarding',
        '  dhcp          Show items in the DHCP database',
        '  eigrp         IP-EIGRP show commands',
        '  inspect       CBAC (Context Based Access Control) information',
        '  interface     IP interface status and configuration',
        '  ips           IPS (Intrusion Prevention System) information',
        '  nat           IP NAT information',
        '  nbar          Network-Based Application Recognition',
        '  ospf          OSPF information',
        '  protocols     IP routing protocol process parameters and statistics',
        '  rip           IP RIP show commands',
        '  route         IP routing table',
        '  ssh           Information on SSH',
      ]);
      // Glued to the word being typed, ? spells that word out instead.
      expect(s.handle('show ip int?').lines, [
        row('interface', 'IP interface status and configuration', width: 11),
      ]);
      expect(s.prompt, 'R1#'); // asking does not change anything
    });
  });
}
