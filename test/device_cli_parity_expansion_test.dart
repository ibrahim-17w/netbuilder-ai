import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/device_cli_simulator.dart';

/// Minimal copy of the fixture style in device_cli_simulator_test.dart:
/// R1's Gi0/0 LAN address is first in addressing, the R1-R2 transit is
/// 10.0.0.0/30, and R1 Gi0/2 is cabled but unaddressed.
NetworkIntent buildIntent({String routing = 'none'}) => NetworkIntent(
  projectName: 'cli-parity-expansion',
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
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
    InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.0.0.1/30'),
    InterfaceAddr(node: 'R2', iface: 'Gi0/1', ipCidr: '10.0.0.2/30'),
    InterfaceAddr(node: 'R2', iface: 'Gi0/0', ipCidr: '192.168.2.1/24'),
    InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.2.10/24'),
  ],
  routing: routing,
);

DeviceCliSession sessionOn(String device, {String routing = 'none'}) =>
    DeviceCliSession(
      intent: buildIntent(routing: routing),
      deviceName: device,
    );

NetworkIntent buildApIntent() => NetworkIntent(
  projectName: 'cli-parity-ap',
  nodes: const [
    NetNode(name: 'AP1', type: 'wireless', model: 'AccessPoint-PT'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
  ],
  links: const [NetLink(a: 'SW1', aIf: 'Fa0/3', b: 'AP1', bIf: 'Port 0')],
  routing: 'none',
);

String joined(CliReply reply) => reply.lines.join('\n');

/// The interface block of a `show ip ospf interface` output, from its
/// header line to the next interface header (or the end).
List<String> ospfBlock(List<String> lines, String iface) {
  final start = lines.indexWhere((l) => l.startsWith('$iface is '));
  expect(start, isNonNegative, reason: 'no block for $iface in $lines');
  var end = lines.length;
  for (var i = start + 1; i < lines.length; i++) {
    if (RegExp(r'^\S+ is \S+, line protocol is ').hasMatch(lines[i])) {
      end = i;
      break;
    }
  }
  return lines.sublist(start, end);
}

void main() {
  group('disable', () {
    test('steps privileged back down to user EXEC, silently', () {
      final s = sessionOn('R1');
      s.handle('enable');
      expect(s.prompt, 'R1#');
      expect(s.handle('disable').lines, isEmpty);
      expect(s.prompt, 'R1>');
      expect(s.privileged, isFalse);
      // Already in user EXEC it is a silent no-op, as in Packet Tracer.
      expect(s.handle('disable').lines, isEmpty);
      expect(s.prompt, 'R1>');
    });

    test('abbreviations resolve and assess agrees', () {
      final s = sessionOn('R1');
      expect(s.assess('disable').state, CliTyping.valid);
      s.handle('enable');
      // disable and disconnect share the `dis` prefix, so `dis` is
      // ambiguous like in Packet Tracer; `disa` and `disc` resolve.
      expect(s.handle('dis').lines, ['% Ambiguous command.']);
      expect(s.prompt, 'R1#');
      expect(s.handle('disa').lines, isEmpty);
      expect(s.prompt, 'R1>');
      s.handle('enable');
      expect(s.handle('disc').lines.single, contains('No active'));
      expect(s.prompt, 'R1#');
    });
  });

  group('show clock', () {
    test('prints the Packet Tracer line format, labelled simulated', () {
      final s = sessionOn('R1');
      s.handle('enable');
      final lines = s.handle('show clock').lines;
      expect(lines, hasLength(1));
      expect(
        lines.single,
        matches(
          RegExp(
            r'^\*\d{1,2}:\d{2}:\d{2}\.\d{3} UTC '
            r'(Mon|Tue|Wed|Thu|Fri|Sat|Sun) '
            r'(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) '
            r'\d{1,2} \d{4} \(simulated\)$',
          ),
        ),
      );
      // The `detail` spelling Packet Tracer's `show clock ?` offers
      // answers with the same simulated line.
      expect(
        s.handle('show clock detail').lines.single,
        contains('(simulated)'),
      );
      expect(s.handle('sh clo').lines.single, contains('(simulated)'));
    });

    test('assess: show clock is valid and offers detail next', () {
      final s = sessionOn('R1');
      final assist = s.assess('show clock');
      expect(assist.state, CliTyping.valid);
      expect(assist.command, 'show clock');
      expect(assist.nextWords, ['detail']);
      expect(s.handle('show clock ?').lines, [
        '  detail  Display detailed information',
        '  <cr>',
      ]);
    });
  });

  group('show history', () {
    test('echoes this session typed lines, including itself', () {
      final s = sessionOn('R1');
      s.handle('enable');
      s.handle('show version');
      s.handle('show clock');
      expect(s.handle('show history').lines, [
        '  enable',
        '  show version',
        '  show clock',
        '  show history',
      ]);
    });

    test('is capped at the last 20 lines', () {
      final s = sessionOn('R1');
      s.handle('enable');
      for (var i = 0; i < 25; i++) {
        s.handle('ping host$i');
      }
      final lines = s.handle('show history').lines;
      expect(lines, hasLength(20));
      expect(lines.first, '  ping host6');
      expect(lines.last, '  show history');
      expect(lines, isNot(contains('  enable')));
      expect(lines, contains('  ping host24'));
    });
  });

  group('show flash', () {
    test('router layout names the model image and the flash totals', () {
      final s = sessionOn('R1');
      s.handle('enable');
      final lines = s.handle('show flash').lines;
      expect(lines.first, isEmpty);
      expect(lines, contains('System flash directory:'));
      expect(lines, contains('File  Length   Name/status'));
      expect(lines.where((l) => l.contains('c2900-universalk9')), hasLength(1));
      expect(
        lines.singleWhere((l) => l.contains('bytes used')),
        '[50938004 bytes used, 13078380 available, 64016384 total]',
      );
      expect(lines.last, contains('63488K bytes of processor board'));
      expect(joined(s.handle('show flash:')), contains('64016384 total'));
    });

    test('switch layout lists the LANBASE image in flash:/', () {
      final s = sessionOn('SW1', routing: 'none');
      final lines = s.handle('show flash').lines;
      expect(lines.first, 'Directory of flash:/');
      final text = lines.join('\n');
      expect(text, contains('2960-lanbasek9-mz.150-2.SE4.bin'));
      expect(text, contains('64016384 bytes total (59345929 bytes free)'));
    });

    test('assess accepts show flash and show flash:', () {
      final s = sessionOn('R1');
      expect(s.assess('show flash').state, CliTyping.valid);
      expect(s.assess('show flash:').state, CliTyping.valid);
    });
  });

  group('show users', () {
    test('prints the captured console line and empty interface section', () {
      final s = sessionOn('R1');
      s.handle('enable');
      expect(s.handle('show users').lines, [
        '    Line       User       Host(s)              Idle       Location',
        '*  0 con 0                idle                 00:00:00 ',
        '',
        '  Interface    User               Mode         Idle     Peer Address',
      ]);
    });
  });

  group('show ip arp', () {
    test('PT layout with own addresses, neighbours and ARPA rows', () {
      final s = sessionOn('R1');
      final lines = s.handle('show ip arp').lines;
      expect(
        lines.first,
        'Protocol  Address          Age (min)  Hardware Addr   Type   Interface',
      );
      final text = lines.join('\n');
      final own = lines.singleWhere((l) => l.contains('192.168.1.1 '));
      expect(own, contains('Gi0/0'));
      expect(own, contains('ARPA'));
      expect(
        RegExp(r'[0-9A-F]{4}(\.[0-9A-F]{4}){2}').hasMatch(own),
        isTrue,
        reason: own,
      );
      final pc1 = lines.singleWhere((l) => l.contains('192.168.1.10'));
      expect(pc1, contains('Gi0/0'));
      final r2 = lines.singleWhere((l) => l.contains('10.0.0.2'));
      expect(r2, contains('Gi0/1'));
      expect(text, contains('10.0.0.1'));
      // The `show arp` alias answers the same table.
      expect(s.handle('show arp').lines.first, lines.first);
    });
  });

  group('show ip protocols', () {
    test('OSPF plan renders the captured process block from the plan', () {
      final s = sessionOn('R1', routing: 'ospf');
      s.handle('enable');
      final lines = s.handle('show ip protocols').lines;
      final text = lines.join('\n');
      expect(lines.first, isEmpty);
      expect(text, contains('Routing Protocol is "ospf 1"'));
      // Highest addressed IP of R1 is its LAN address.
      expect(text, contains('  Router ID 192.168.1.1'));
      expect(text, contains('    10.0.0.0 0.0.0.3 area 0'));
      expect(text, contains('    192.168.1.0 0.0.0.255 area 0'));
      // Networks are listed in ascending network order, as captured.
      expect(
        text.indexOf('10.0.0.0 0.0.0.3'),
        lessThan(text.indexOf('192.168.1.0 0.0.0.255')),
      );
      // Sources: this router and the adjacent R2 router id (its highest
      // addressed IP), at the default OSPF distance.
      final selfSource = lines.singleWhere(
        (l) => l.startsWith('    192.168.1.1'),
      );
      expect(selfSource, contains('110'));
      final r2Source = lines.singleWhere(
        (l) => l.startsWith('    192.168.2.1'),
      );
      expect(r2Source, contains('110'));
      expect(text, contains('  Distance: (default is 110)'));
    });

    test('no protocol (or static only) prints nothing; rip names itself', () {
      expect(sessionOn('R1').handle('show ip protocols').lines, isEmpty);
      expect(
        sessionOn('R1', routing: 'static').handle('show ip protocols').lines,
        isEmpty,
      );
      expect(
        joined(sessionOn('R1', routing: 'rip').handle('show ip protocols')),
        contains('Routing Protocol is "rip"'),
      );
    });
  });

  group('show ip ospf interface', () {
    test('per-interface blocks with DR/BDR election from the plan', () {
      final s = sessionOn('R1', routing: 'ospf');
      s.handle('enable');
      final lines = s.handle('show ip ospf interface').lines;
      expect(lines.first, isEmpty);

      final lan = ospfBlock(lines, 'Gi0/0').join('\n');
      expect(lan, contains('  Internet address is 192.168.1.1/24, Area 0'));
      expect(
        lan,
        contains(
          '  Process ID 1, Router ID 192.168.1.1, Network Type '
          'BROADCAST, Cost: 1',
        ),
      );
      expect(lan, contains('State DR, Priority 1'));
      expect(
        lan,
        contains(
          '  Designated Router (ID) 192.168.1.1, Interface address '
          '192.168.1.1',
        ),
      );
      expect(lan, contains('  No backup designated router on this network'));
      expect(
        lan,
        contains('  Neighbor Count is 0, Adjacent neighbor count is 0'),
      );

      final transit = ospfBlock(lines, 'Gi0/1').join('\n');
      expect(transit, contains('  Internet address is 10.0.0.1/30, Area 0'));
      // R2 router id 192.168.2.1 string-compares above ours: it is DR.
      expect(transit, contains('State BDR, Priority 1'));
      expect(
        transit,
        contains(
          '  Designated Router (ID) 192.168.2.1, Interface address 10.0.0.2',
        ),
      );
      expect(
        transit,
        contains(
          '  Backup Designated Router (ID) 192.168.1.1, Interface '
          'address 10.0.0.1',
        ),
      );
      expect(
        transit,
        contains('  Neighbor Count is 1, Adjacent neighbor count is 1'),
      );
      expect(
        transit,
        contains('    Adjacent with neighbor 192.168.2.1  (Designated Router)'),
      );
    });

    test('without OSPF in the plan it says OSPF is not running', () {
      expect(sessionOn('R1').handle('show ip ospf interface').lines, [
        '% OSPF is not running on this device in this plan',
      ]);
    });

    test('the canonical show ip ospf neighbor spelling now resolves', () {
      final s = sessionOn('R1', routing: 'ospf');
      s.handle('enable');
      final text = joined(s.handle('show ip ospf neighbor'));
      expect(text, contains('10.0.0.2'));
      expect(text, contains('FULL/DR'));
      expect(joined(s.handle('show ip ospf neigh')), contains('FULL/DR'));
      // The older `show ospf neighbor` spelling still answers.
      expect(joined(s.handle('show ospf neighbor')), contains('FULL/DR'));
    });
  });

  group('show ip ospf database', () {
    test('router and network LSAs from this device and its neighbours', () {
      final s = sessionOn('R1', routing: 'ospf');
      s.handle('enable');
      final lines = s.handle('show ip ospf database').lines;
      expect(
        lines.first,
        '            OSPF Router with ID (192.168.1.1) (Process ID 1)',
      );
      final text = lines.join('\n');
      expect(text, contains('                Router Link States (Area 0)'));
      expect(text, contains('                Net Link States (Area 0)'));
      final selfRow = lines.singleWhere((l) => l.startsWith('192.168.1.1'));
      expect(selfRow, contains('192.168.1.1'));
      // R1 has two addressed interfaces in this plan.
      expect(selfRow.trim(), endsWith('2'));
      final r2Row = lines.singleWhere((l) => l.startsWith('192.168.2.1'));
      expect(r2Row, contains('192.168.2.1'));
      final netRow = lines.singleWhere((l) => l.startsWith('10.0.0.2'));
      expect(netRow, contains('192.168.2.1'));
    });

    test('without OSPF in the plan it says OSPF is not running', () {
      expect(sessionOn('R1').handle('show ip ospf database').lines, [
        '% OSPF is not running on this device in this plan',
      ]);
    });
  });

  group('show ip ospf border-routers and process', () {
    test('border-routers is the captured empty table on a backbone plan', () {
      final s = sessionOn('R1', routing: 'ospf');
      s.handle('enable');
      expect(s.handle('show ip ospf border-routers').lines, [
        'OSPF Process 1 internal Routing Table',
        '',
        'Codes: i - Intra-area route, I - Inter-area route',
      ]);
      expect(joined(s.handle('sh ip ospf border')), contains('OSPF Process 1'));
    });

    test('border-routers without OSPF says OSPF is not running', () {
      expect(sessionOn('R1').handle('show ip ospf border-routers').lines, [
        '% OSPF is not running on this device in this plan',
      ]);
    });

    test('plain show ip ospf summarises the process from the plan', () {
      final s = sessionOn('R1', routing: 'ospf');
      s.handle('enable');
      final text = joined(s.handle('show ip ospf'));
      expect(text, contains(' Routing Process "ospf 1" with ID 192.168.1.1'));
      expect(text, contains('        Number of interfaces in this area is 2'));
      // Two router LSAs (R1, R2) plus one network LSA (the transit DR).
      expect(text, contains('        Number of LSA 3'));
    });
  });

  group('typing assistance and ? for the new keywords', () {
    test('assess states for the new commands', () {
      final s = sessionOn('R1', routing: 'ospf');
      s.handle('enable');
      expect(s.assess('show clock').state, CliTyping.valid);
      final ospfInt = s.assess('show ip ospf int');
      expect(
        ospfInt.state,
        anyOf(CliTyping.partial, CliTyping.valid),
        reason: 'abbreviation of show ip ospf interface',
      );
      expect(ospfInt.state, CliTyping.valid);
      expect(ospfInt.command, 'show ip ospf interface');
      expect(s.assess('show ip ospf').state, CliTyping.valid);
      // A full abbreviation of a complete command is valid, as with
      // `show runn`; what can follow it is still offered.
      final osp = s.assess('show ip osp');
      expect(osp.state, CliTyping.valid);
      expect(osp.command, 'show ip ospf');
      expect(osp.nextWords, contains('interface'));
      expect(s.assess('show history').state, CliTyping.valid);
      expect(s.assess('show ip protocols').state, CliTyping.valid);
      expect(s.assess('disable').state, CliTyping.valid);
    });

    test('show ip ? now lists ospf and protocols in PT wording', () {
      final s = sessionOn('R1', routing: 'ospf');
      s.handle('enable');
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
      expect(s.assess('show ip').nextWords, [
        'arp',
        'dhcp',
        'interface',
        'nat',
        'ospf',
        'protocols',
        'route',
        'ssh',
      ]);
    });

    test('show ip ospf ? lists the ospf subcommands and <cr>', () {
      final s = sessionOn('R1', routing: 'ospf');
      s.handle('enable');
      final lines = s.handle('show ip ospf ?').lines;
      expect(lines.last, '  <cr>');
      expect(
        lines,
        contains('  border-routers  Border and Boundary Router Information'),
      );
      expect(lines.any((l) => l.startsWith('  database')), isTrue);
      expect(lines.any((l) => l.startsWith('  interface')), isTrue);
      expect(lines.any((l) => l.startsWith('  neighbor')), isTrue);
    });

    test('bare ? offers disable in user EXEC', () {
      final s = sessionOn('R1');
      final lines = s.handle('?').lines;
      expect(lines, contains('  disable     Turn off privileged commands'));
    });
  });

  group('hosts and GUI-only devices are untouched', () {
    test('PC1 still has ipconfig only: no show clock, no disable', () {
      final pc = sessionOn('PC1');
      expect(pc.handle('show clock').lines, [
        "% 'show' is not a host command here - try ipconfig",
      ]);
      expect(joined(pc.handle('disable')), contains('Unrecognized command'));
      expect(pc.isHost, isTrue);
      expect(joined(pc.handle('ipconfig')), contains('192.168.1.10'));
    });

    test('AP1 still answers the GUI note for the new shows', () {
      final ap = DeviceCliSession(intent: buildApIntent(), deviceName: 'AP1');
      expect(joined(ap.handle('show clock')), contains('GUI'));
      expect(joined(ap.handle('show ip ospf database')), contains('GUI'));
    });
  });
}
