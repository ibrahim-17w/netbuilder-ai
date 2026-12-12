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
    test('connected and local routes for the LAN', () {
      final s = sessionOn('R1');
      final text = joined(s.handle('show ip route'));
      expect(
        text,
        contains('Codes: L - local, C - connected, O - OSPF, S - static'),
      );
      expect(text, contains('192.168.1.0/24 is directly connected'));
      expect(text, contains('192.168.1.1/32 is directly connected'));
    });

    test('static plan adds the remote subnet via the next hop', () {
      final s = sessionOn('R1', routing: 'static');
      final lines = s.handle('show ip route').lines;
      final remote = lineContaining(lines, '192.168.2.0/24');
      expect(remote.trim(), startsWith('S'));
      expect(remote, contains('via 10.0.0.2'));
    });
  });

  group('ping', () {
    test('R1 to PC1 on the same LAN succeeds 4/4', () {
      final s = sessionOn('R1');
      final lines = s.handle('ping PC1').lines;
      final text = lines.join('\n');
      expect(text, contains('Pinging 192.168.1.10 with 32 bytes of data:'));
      expect(
        lines.where((l) => l.startsWith('Reply from 192.168.1.10:')),
        hasLength(4),
      );
      // Path R1 -> SW1 -> PC1 is 2 hops, so TTL = 255 - 2.
      expect(text, contains('TTL=253'));
      expect(
        text,
        contains('Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)'),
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
      expect(text, contains('Received = 4'));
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

      // ...and so does the next brief: addressed, manual, up.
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
    test('show running-config comes from the PT adapter', () {
      final s = sessionOn('R1');
      final text = joined(s.handle('show running-config'));
      expect(text, contains('hostname R1'));
      expect(text, contains('192.168.1.1'));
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

    test('unknown commands name the first word', () {
      final s = sessionOn('R1');
      expect(s.handle('frobnicate now').lines, [
        "% Unrecognized command: 'frobnicate'",
      ]);
    });

    test('help lists the commands for this device kind', () {
      final text = joined(sessionOn('R1').handle('help'));
      expect(text, contains('show ip route'));
      expect(text, contains('ping <ip-or-hostname>'));

      final hostText = joined(sessionOn('PC1').handle('?'));
      expect(hostText, contains('ipconfig'));
    });
  });
}
