import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';
import 'package:net_builder/services/validator_service.dart';

/// Regressions from independent verification of the new features:
/// bus cabling, typed switch rendering on VLAN-less plans, interface
/// name canonicalisation, trailing-negated AAA, telnet resurrection,
/// typed NAT, extended-ACL gating, RIPv2 and routing trailing negation.
void main() {
  group('bus topology stays buildable', () {
    test('the head switch uplinks and the plan validates clean', () {
      final plan = NetworkIntent.parseSimple(
        'regression',
        'bus topology with 1 router 3 switches 6 pcs',
      );
      bool cabled(String a, String b) => plan.links.any(
        (l) => (l.a == a && l.b == b) || (l.a == b && l.b == a),
      );
      expect(cabled('SW1', 'SW2'), isTrue);
      expect(cabled('SW2', 'SW3'), isTrue);
      expect(
        cabled('R1', 'SW1'),
        isTrue,
        reason: 'the backbone head must reach the router',
      );
      final blocking = ValidatorService.validate(
        plan,
        target: 'packet-tracer',
      ).where((i) => i.blocks);
      expect(
        blocking,
        isEmpty,
        reason: blocking.map((i) => i.message).join(' | '),
      );
    });
  });

  group('typed switch interfaces on vlan-less plans', () {
    test('shutdown Fa0/3 on SW1 renders without crashing', () {
      final plan = NetworkIntent.parseSimple(
        'regression',
        '1 router 1 switch 2 pcs, shutdown Fa0/3 on SW1',
      );
      expect(
        plan.interfaceConfigFor('SW1', 'f0/3')?.shutdown,
        isTrue,
        reason: 'planner spelling f0/3 must meet brief spelling Fa0/3',
      );
      final rendered = CiscoAdapter.render(plan);
      expect(rendered['SW1'], contains(' shutdown'));
    });
  });

  group('negation edge cases', () {
    test('aaa is not needed provisions no AAA server', () {
      final plan = NetworkIntent.parseSimple(
        'regression',
        '1 router 1 switch 1 server, aaa is not needed',
      );
      expect(plan.security.aaa, isFalse);
      expect(plan.nodes.where((n) => n.services.contains('aaa')), isEmpty);
    });

    test('no telnet with aaa does not resurrect telnet', () {
      final plan = NetworkIntent.parseSimple(
        'regression',
        '1 router 1 switch 1 server, no telnet, use aaa with radius',
      );
      expect(plan.security.aaa, isTrue);
      expect(plan.security.telnet, isFalse);
    });

    test('use both ssh and telnet keeps both', () {
      final plan = NetworkIntent.parseSimple(
        'regression',
        '1 router 1 switch 2 pcs, use both ssh and telnet',
      );
      expect(plan.security.ssh, isTrue);
      expect(plan.security.telnet, isTrue);
    });

    test('extended acl alone still builds the acl intent', () {
      final plan = NetworkIntent.parseSimple(
        'regression',
        '1 router 1 switch 2 pcs, extended acl please',
      );
      expect(plan.security.extendedAcl, isTrue);
    });

    test('do not block branch traffic stays off', () {
      final plan = NetworkIntent.parseSimple(
        'regression',
        '1 router 1 switch 2 pcs, do not block branch traffic, no acl, '
            'use ssh',
      );
      expect(plan.security.extendedAcl, isFalse);
      expect(plan.security.ssh, isTrue);
    });
  });

  group('routing words', () {
    test('RIPv2 is rip', () {
      expect(
        NetworkIntent.resolveRouting('configure ripv2 on the routers'),
        'rip',
      );
    });

    test('trailing negation rejects the protocol it follows', () {
      expect(NetworkIntent.resolveRouting('ospf is not needed here'), isNull);
      expect(NetworkIntent.resolveRouting('no ospf needed, use rip'), 'rip');
    });
  });

  group('compound each distributions', () {
    test('a second each clause does not break the first', () {
      final plan = NetworkIntent.parseSimple(
        'regression',
        '2 sites, 3 pcs each and 1 router each',
      );
      expect(plan.nodes.where((n) => n.type == 'pc').length, 6);
      expect(plan.nodes.where((n) => n.type == 'router').length, 2);
    });
  });

  group('typed NAT rendering', () {
    NetworkIntent natPlan(List<NatRuleConfig> rules) => NetworkIntent(
      projectName: 'nat',
      nodes: const [
        NetNode(name: 'R1', type: 'router', model: '2911'),
        NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
      ],
      links: const [NetLink(a: 'R1', aIf: 'Gi0/0', b: 'PC1', bIf: 'f0')],
      addressing: const [
        InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
        InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
      ],
      natRules: rules,
      accessLists: const [
        AccessListConfig(
          device: 'R1',
          name: 'NAT_LANS',
          extended: true,
          rules: [
            AclRule(
              action: 'permit',
              protocol: 'ip',
              source: '192.168.1.0',
              destination: '255.255.255.0',
            ),
          ],
        ),
      ],
    );

    test('pat renders an overload bound through the named list', () {
      final plan = natPlan(const [
        NatRuleConfig(
          device: 'R1',
          kind: 'pat',
          inside: 'NAT_LANS',
          outside: '203.0.113.2',
          overloadInterface: 'Gi0/0',
        ),
      ]);
      expect(
        CiscoAdapter.render(plan)['R1'],
        contains('ip nat inside source list NAT_LANS interface Gi0/0 overload'),
      );
    });

    test('dynamic pool renders start=end for a single address', () {
      final plan = natPlan(const [
        NatRuleConfig(
          device: 'R1',
          kind: 'dynamic',
          inside: 'NAT_LANS',
          outside: '203.0.113.10',
          poolName: 'POOL1',
          poolNetwork: '203.0.113.10',
          poolPrefixLength: 29,
        ),
      ]);
      final rendered = CiscoAdapter.render(plan)['R1'] ?? '';
      expect(rendered, contains('ip nat pool POOL1 203.0.113.10 203.0.113.10'));
      expect(
        rendered,
        contains('ip nat inside source list NAT_LANS pool POOL1'),
      );
    });
  });
}
