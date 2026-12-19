import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/device_cli_simulator.dart';

/// Structural Packet Tracer 9 output shapes, pinned independent of the
/// volatile values (simulated MACs, serial numbers, counters and timers) that
/// the strict parity gate compares byte for byte.
NetworkIntent shapePlan() => NetworkIntent(
  projectName: 'pt-shape',
  nodes: const [
    NetNode(name: 'R1', type: 'router', model: '2811'),
    NetNode(name: 'R2', type: 'router', model: '2811'),
    NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
    NetNode(name: 'PC2', type: 'pc', model: 'PC-PT'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'FastEthernet0/0', b: 'SW1', bIf: 'Fa0/1'),
    NetLink(a: 'R1', aIf: 'FastEthernet0/1', b: 'R2', bIf: 'FastEthernet0/0'),
    NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC1', bIf: 'f0'),
    NetLink(a: 'R2', aIf: 'FastEthernet0/1', b: 'PC2', bIf: 'f0'),
  ],
  addressing: const [
    // Deliberately out of interface order: show interfaces must sort.
    InterfaceAddr(node: 'R1', iface: 'FastEthernet0/1', ipCidr: '10.0.0.1/30'),
    InterfaceAddr(node: 'R1', iface: 'FastEthernet0/0', ipCidr: '192.168.10.1/24'),
    InterfaceAddr(node: 'R2', iface: 'FastEthernet0/0', ipCidr: '10.0.0.2/30'),
    InterfaceAddr(node: 'R2', iface: 'FastEthernet0/1', ipCidr: '192.168.20.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.10.10/24'),
    InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.20.10/24'),
  ],
  routing: 'static',
);

DeviceCliSession session(String device) =>
    DeviceCliSession(intent: shapePlan(), deviceName: device);

void main() {
  group('Packet Tracer structural shapes', () {
    test('switch show version uses the 59-line C2960 layout', () {
      final lines = session('SW1').handle('show version').lines;
      expect(lines, hasLength(59));
      expect(
        lines.first,
        'Cisco IOS Software, C2960 Software (C2960-LANBASEK9-M), '
        'Version 15.0(2)SE4, RELEASE SOFTWARE (fc1)',
      );
      expect(lines[8], startsWith('Switch uptime is '));
      expect(lines[28], contains('cisco WS-C2960-24TT-L (PowerPC405) processor'));
      expect(lines, contains('24 FastEthernet interfaces'));
      expect(lines[37], startsWith('Base ethernet MAC Address       : '));
      expect(
        lines[53],
        'Switch Ports Model              SW Version            SW Image',
      );
      expect(
        lines[55],
        '*    1 26    WS-C2960-24TT-L    15.0(2)SE4            '
        'C2960-LANBASEK9-M',
      );
      expect(lines.last, 'Configuration register is 0xF');
    });

    test('switch show spanning-tree uses the VLAN0001 PVST layout', () {
      final lines = session('SW1').handle('show spanning-tree').lines;
      expect(lines, hasLength(16));
      expect(lines[0], 'VLAN0001');
      expect(lines[1], '  Spanning tree enabled protocol ieee');
      expect(lines[2], '  Root ID    Priority    32769');
      expect(
        lines[3],
        matches(
          RegExp(r'^             Address     [0-9A-F]{4}\.[0-9A-F]{4}\.[0-9A-F]{4}$'),
        ),
      );
      expect(lines[4], '             This bridge is the root');
      expect(
        lines[5],
        '             Hello Time  2 sec  Max Age 20 sec  Forward Delay 15 sec',
      );
      expect(
        lines[7],
        '  Bridge ID  Priority    32769  (priority 32768 sys-id-ext 1)',
      );
      expect(lines[10], '             Aging Time  20');
      expect(
        lines[12],
        'Interface        Role Sts Cost      Prio.Nbr Type',
      );
      expect(
        lines[14],
        'Fa0/1            Desg FWD 19        128.1    P2p',
      );
      expect(
        lines[15],
        'Fa0/2            Desg FWD 19        128.2    P2p',
      );
    });

    test('show cdp neighbors has the capability header and PT columns', () {
      final lines = session('SW1').handle('show cdp neighbors').lines;
      expect(lines, hasLength(4));
      expect(
        lines[0],
        'Capability Codes: R - Router, T - Trans Bridge, B - Source Route '
        'Bridge',
      );
      expect(
        lines[1],
        '                  S - Switch, H - Host, I - IGMP, r - Repeater, '
        'P - Phone',
      );
      expect(
        lines[2],
        'Device ID    Local Intrfce   Holdtme    Capability   Platform    '
        'Port ID',
      );
      expect(
        lines[3],
        matches(
          RegExp(r'^R1\s+Fas 0/1\s+140\s+R\s+C2800\s+Fas 0/0$'),
        ),
      );
      // PC hosts do not advertise CDP, so PC1 is not listed.
      expect(lines.join('\n'), isNot(contains('PC1')));

      final r1 = session('R1').handle('show cdp neighbors').lines;
      expect(r1, hasLength(5));
      // Neighbor rows are ordered by local interface: Fa0/0 before Fa0/1.
      expect(r1[3], startsWith('SW1'));
      expect(r1[3], contains('2960'));
      expect(r1[3], contains('Fas 0/1'));
      expect(r1[4], startsWith('R2'));
      expect(r1[4], contains('C2800'));
    });

    test('show interfaces sorts naturally and ends with the Vlan1 block', () {
      final lines = session('R1').handle('show interfaces').lines;
      final headers = [
        for (final l in lines)
          if (l.contains(' line protocol is ')) l,
      ];
      expect(headers, hasLength(3));
      expect(headers[0], startsWith('FastEthernet0/0 is up'));
      expect(headers[1], startsWith('FastEthernet0/1 is up'));
      expect(headers[2], 'Vlan1 is up, line protocol is down');
      // No blank spacer line between interface blocks, as in PT.
      for (final line in lines) {
        expect(line, isNot(isEmpty));
      }
      final vlanAt = lines.indexOf('Vlan1 is up, line protocol is down');
      expect(
        lines[vlanAt + 1],
        startsWith('  Hardware is CPU Interface, address is '),
      );
      expect(lines[vlanAt + 6], startsWith('  Last input '));
      expect(lines[vlanAt + 14], '     Received 0 broadcasts (0 IP multicast)');
      expect(lines.last, '     0 output buffer failures, 0 output buffers swapped out');
    });

    test('ipconfig /all uses the PT 9 connection and Bluetooth blocks', () {
      final lines = session('PC1').handle('ipconfig /all').lines;
      expect(lines, hasLength(32));
      expect(lines[0], '');
      expect(lines[1], 'FastEthernet0 Connection:(default port)');
      expect(lines[2], '');
      expect(lines[3], '   Connection-specific DNS Suffix..: ');
      expect(
        lines[4],
        matches(
          RegExp(
            r'^   Physical Address\.\.\.\.\.\.\.\.\.\.\.\.\.\.\.\.: '
            r'[0-9A-F]{4}\.[0-9A-F]{4}\.[0-9A-F]{4}$',
          ),
        ),
      );
      expect(
        lines[5],
        startsWith('   Link-local IPv6 Address.........: FE80::'),
      );
      expect(lines[6], '   IPv6 Address....................: ::');
      expect(lines[7], '   IPv4 Address....................: 192.168.10.10');
      expect(lines[8], '   Subnet Mask.....................: 255.255.255.0');
      expect(lines[9], '   Default Gateway.................: ::');
      expect(lines[11], '   DHCP Servers....................: 0.0.0.0');
      expect(lines[12], '   DHCPv6 IAID.....................: ');
      expect(lines[13], startsWith('   DHCPv6 Client DUID'));
      expect(
        lines[13],
        matches(RegExp(r': 00-01-00-01(-[0-9A-F]{2}){10}$')),
      );
      expect(lines[14], '   DNS Servers.....................: ::');
      expect(lines[16], '');
      expect(lines[17], 'Bluetooth Connection:');
      expect(lines[18], '');
      expect(lines[23], '   IPv4 Address....................: 0.0.0.0');
      expect(lines[29], lines[13]);
      expect(lines.last, '                                     0.0.0.0');
    });

    test('tracert opens with a blank line and brackets the result', () {
      final lines = session('PC1').handle('tracert PC2').lines;
      expect(lines.first, '');
      expect(
        lines[1],
        'Tracing route to 192.168.20.10 over a maximum of 30 hops: ',
      );
      expect(lines[2], '');
      expect(
        lines[3],
        matches(
          RegExp(
            r'^  1   0 ms      0 ms      0 ms      \d+\.\d+\.\d+\.\d+$',
          ),
        ),
      );
      expect(lines[lines.length - 2], '');
      expect(lines.last, 'Trace complete.');
    });
  });
}
