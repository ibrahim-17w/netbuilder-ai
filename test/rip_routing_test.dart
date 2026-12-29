import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';
import 'package:net_builder/services/clarification_service.dart';
import 'package:net_builder/services/misparse_ledger.dart';

NetworkIntent _plan(String routing) => NetworkIntent(
  projectName: 'rip-test',
  nodes: const [
    NetNode(name: 'R1', type: 'router'),
    NetNode(name: 'R2', type: 'router'),
    NetNode(name: 'SW1', type: 'switch'),
    NetNode(name: 'SW2', type: 'switch'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'g0/1', b: 'R2', bIf: 'g0/1'),
    NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/1'),
    NetLink(a: 'R2', aIf: 'g0/0', b: 'SW2', bIf: 'f0/1'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'g0/1', ipCidr: '10.0.0.1/30'),
    InterfaceAddr(node: 'R2', iface: 'g0/1', ipCidr: '10.0.0.2/30'),
    InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'R2', iface: 'g0/0', ipCidr: '192.168.2.1/24'),
  ],
  routing: routing,
);

void main() {
  group('RIP is recognized as a routing protocol', () {
    test('(a) configure rip resolves to rip', () {
      expect(
        NetworkIntent.parseSimple(
          'x',
          'configure rip, 2 routers 1 switch',
        ).routing,
        'rip',
      );
    });

    test('static NAT does not hijack the routing protocol', () {
      // "static" in "static nat" is a NAT flavor, not static routing:
      // it must not override the OSPF the brief actually asked for.
      expect(
        NetworkIntent.resolveRouting('static nat on R1, run ospf'),
        'ospf',
      );
      expect(
        NetworkIntent.parseSimple(
          'x',
          '2 routers 1 switch, ospf between them, static nat for the server',
        ).routing,
        'ospf',
      );
      // ...while a real static-routing ask still resolves static.
      expect(
        NetworkIntent.resolveRouting('use static routes between sites'),
        'static',
      );
    });

    test('(b) rip for a simple lab resolves to rip', () {
      expect(
        NetworkIntent.parseSimple('x', 'rip for a simple lab').routing,
        'rip',
      );
    });

    test('(c) negation still works', () {
      expect(
        NetworkIntent.parseSimple(
          'x',
          '2 routers 1 switch, no rip, use ospf',
        ).routing,
        'ospf',
      );
      expect(NetworkIntent.resolveRouting('no rip, use ospf'), 'ospf');
      expect(
        NetworkIntent.parseSimple(
          'x',
          '2 routers 1 switch, do not use rip',
        ).routing,
        isNot('rip'),
      );
      expect(NetworkIntent.resolveRouting('do not use rip'), isNull);
      expect(NetworkIntent.resolveRouting('use rip instead of static'), 'rip');
      expect(NetworkIntent.resolveRouting('replace static with rip'), 'rip');
    });
  });

  group('CiscoAdapter renders router rip', () {
    test('(d) rip block carries version 2, no auto-summary and networks', () {
      final rendered = CiscoAdapter.render(_plan('rip'));
      final r1 = rendered['R1']!;
      final r2 = rendered['R2']!;

      for (final cfg in [r1, r2]) {
        expect(cfg, contains('router rip'));
        expect(cfg, contains('version 2'));
        expect(cfg, contains('no auto-summary'));
        expect(cfg.split('\n'), contains(' network 10.0.0.0'));
        expect(cfg, isNot(contains('network 10.0.0.0 0.0.0.3')));
        expect(cfg, isNot(contains('router ospf')));
      }
      expect(r1.split('\n'), contains(' network 192.168.1.0'));
      expect(r2.split('\n'), contains(' network 192.168.2.0'));
      // Switches never speak RIP.
      expect(rendered['SW1'], isNot(contains('router rip')));
    });

    test('(e) static/ospf/eigrp renders are unchanged', () {
      final ospf = CiscoAdapter.render(_plan('ospf'))['R1']!;
      expect(ospf, contains('router ospf 1'));
      expect(ospf, contains('network 192.168.1.0 0.0.0.255 area 0'));
      expect(ospf, isNot(contains('router rip')));

      final eigrp = CiscoAdapter.render(_plan('eigrp'))['R1']!;
      expect(eigrp, contains('router eigrp 10'));
      expect(eigrp, isNot(contains('router rip')));

      final staticCfg = CiscoAdapter.render(_plan('static'))['R1']!;
      expect(staticCfg, isNot(contains('router rip')));
      expect(staticCfg, isNot(contains('router ospf')));
      expect(staticCfg, contains('ip route 192.168.2.0 255.255.255.0'));
    });
  });

  group('RIP is not contradicted downstream', () {
    test('misparse ledger correctedBrief accepts rip', () {
      final fixed = MisparseLedger.correctedBrief(
        original: '2 routers',
        slot: 'routing',
        value: 'rip',
        current: _plan('static'),
      );
      expect(fixed, contains('routing rip'));
    });

    test('clarification resolves replace-static-with-rip answers', () {
      final fact = ClarificationService.resolveAnswer(
        ClarificationService.routingQuestion,
        'replace static with rip',
      );
      expect(fact?.value, 'rip');
    });
  });
}
