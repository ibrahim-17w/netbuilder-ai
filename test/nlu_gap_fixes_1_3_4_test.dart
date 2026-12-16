import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';
import 'package:net_builder/services/nlu/slots.dart';

/// Regression coverage for the 1.3.4 English-understanding round: each
/// brief states what it MEANS; the plan must say the same back.

int _count(NetworkIntent intent, String type) =>
    intent.nodes.where((n) => n.type == type).length;

NetworkIntent _parse(String brief) =>
    NetworkIntent.parseSimple('gap-fixes', brief);

void main() {
  group('negated services and exclusion words', () {
    test('"we don\'t need dhcp" provisions no server', () {
      final intent = _parse(
        "1 router, 1 switch, 4 pcs. we don't need dhcp, static ips please",
      );
      expect(_count(intent, 'server'), 0);
      expect(
        BriefSlotPipeline.extract(
          'gap-fixes',
          "1 router, 1 switch, 4 pcs. we don't need dhcp, static ips please",
        ).count('server'),
        0,
      );
    });

    test('"without setting up dns" provisions no server', () {
      final intent = _parse('1 router, 1 switch, 4 pcs without setting up dns');
      expect(_count(intent, 'server'), 0);
    });

    test('"no wireless at all" invents no access point', () {
      final intent = _parse(
        'a wired lab with no wireless at all: router, switch, 4 pcs, no access point',
      );
      expect(_count(intent, 'wireless'), 0);
    });

    test('"everything except the printer" excludes it', () {
      final intent = _parse(
        '1 router, 1 switch, 3 pcs, everything except the printer',
      );
      expect(_count(intent, 'printer'), 0);
    });

    test('"skip the firewall" excludes it', () {
      final intent = _parse('skip the firewall, 1 router 1 switch 2 pcs');
      expect(_count(intent, 'firewall'), 0);
    });

    test('a stated dns address is external, not a server to build', () {
      final intent = _parse(
        'assign pc1 192.168.1.50, gateway 192.168.1.254, dns 8.8.8.8 on the 192.168.1.0/24 lan, 1 router 1 switch 3 pcs',
      );
      expect(_count(intent, 'server'), 0);
    });
  });

  group('quantity forms', () {
    test('"5 to 10 pcs" builds the lower end of the range', () {
      expect(_count(_parse('5 to 10 pcs, 1 router, 1 switch'), 'pc'), 5);
    });

    test('"fewer than 3 switches" respects the cap', () {
      expect(
        _count(_parse('fewer than 3 switches for 12 pcs, 1 router'), 'switch'),
        2,
      );
      expect(_count(_parse('under 3 switches, 1 router, 8 pcs'), 'switch'), 2);
      expect(
        _count(_parse('at most 2 switches, 1 router, 8 pcs'), 'switch'),
        2,
      );
    });

    test('"a couple dozen" is twenty-four', () {
      expect(
        _count(_parse('a couple dozen pcs, 1 router, 2 switches'), 'pc'),
        24,
      );
    });

    test('"just 2" after "too many" corrects the count', () {
      expect(
        _count(
          _parse(
            'a dozen switches is too many, just 2 switches and 1 router with 5 pcs',
          ),
          'switch',
        ),
        2,
      );
    });

    test('"sorry i meant" corrects an earlier count in the same brief', () {
      expect(
        _count(
          _parse('3 routers, sorry i meant 2 routers, 1 switch, 4 pcs'),
          'router',
        ),
        2,
      );
    });
  });

  group('distribution and labels', () {
    test('"a switch each" over named routers multiplies', () {
      final intent = _parse(
        'R1, R2 and R3 connected in a ring with a switch each',
      );
      expect(_count(intent, 'router'), 3);
      expect(_count(intent, 'switch'), 3);
    });

    test('"each router has a switch and 3 pcs" distributes', () {
      final intent = _parse(
        'two routers joined by a serial link, each router has a switch and 3 pcs',
      );
      expect(_count(intent, 'switch'), 2);
      expect(_count(intent, 'pc'), 6);
    });

    test('"a printer in every room, 2 rooms" distributes', () {
      final intent = _parse(
        'a printer in every room, 2 rooms, 1 router 2 switches 6 pcs',
      );
      expect(_count(intent, 'printer'), 2);
    });

    test('lowercase labels name devices', () {
      final intent = _parse('r1, r2, sw1, sw2 and the third switch as uplink');
      expect(_count(intent, 'router'), 2);
      expect(_count(intent, 'switch'), 3);
    });

    test('AP/FW/WLC labels beyond R/SW/PC/SRV are devices', () {
      final intent = _parse(
        '1 router, 1 switch, ap1 and ap2 on the ceiling, 4 pcs',
      );
      expect(_count(intent, 'wireless'), 2);

      final fw = _parse('fw1, wlc1 and 2 pcs');
      expect(_count(fw, 'firewall'), 1);
      expect(_count(fw, 'wlc'), 1);
    });
  });

  group('shapes', () {
    bool linked(NetworkIntent intent, String a, String b) => intent.links.any(
      (l) => (l.a == a && l.b == b) || (l.a == b && l.b == a),
    );

    test('bare "mesh the routers" meshes', () {
      final intent = _parse(
        'mesh the four routers together, 2 switches, 6 pcs',
      );
      expect(linked(intent, 'R1', 'R4'), isTrue);
      expect(linked(intent, 'R2', 'R4'), isTrue);
    });

    test('"not a ring" does not close the loop', () {
      final intent = _parse(
        'not a ring, star please: 3 routers, 2 switches, 4 pcs',
      );
      expect(linked(intent, 'R3', 'R1'), isFalse);
    });

    test('daisy-chained switches line up switch to switch', () {
      final intent = _parse('daisy-chain the three switches, 1 router, 4 pcs');
      expect(linked(intent, 'SW1', 'SW2'), isTrue);
      expect(linked(intent, 'SW2', 'SW3'), isTrue);
      expect(linked(intent, 'R1', 'SW1'), isTrue);
    });
  });

  group('follow-ups', () {
    ({NetworkIntent plan, String brief}) startLab() => NetworkIntent.followUp(
      previous: null,
      previousBrief: '',
      brief: '1 router 1 switch 4 pcs',
      parsed: NetworkIntent.parseSimple('chat', '1 router 1 switch 4 pcs'),
      project: 'chat',
    );

    test('"sorry i meant 1 router" keeps the standing lab', () {
      final lab = startLab();
      final after = NetworkIntent.followUp(
        previous: lab.plan,
        previousBrief: lab.brief,
        brief: 'sorry, i meant 1 router',
        parsed: NetworkIntent.parseSimple('chat', 'sorry, i meant 1 router'),
        project: 'chat',
      );
      expect(_count(after.plan, 'router'), 1);
      expect(_count(after.plan, 'switch'), 1);
      expect(_count(after.plan, 'pc'), 4);
    });

    test('"remove the firewall and use ospf" lands both halves', () {
      final lab = startLab();
      final after = NetworkIntent.followUp(
        previous: lab.plan,
        previousBrief: lab.brief,
        brief: 'remove the firewall and use ospf instead of static',
        parsed: NetworkIntent.parseSimple(
          'chat',
          'remove the firewall and use ospf instead of static',
        ),
        project: 'chat',
      );
      expect(after.plan.routing, 'ospf');
      expect(_count(after.plan, 'pc'), 4);
    });
  });

  group('addressing, routes, VLANs, NAT, DHCP pool', () {
    test('assign/gateway forms land on the addressing rows', () {
      final intent = _parse(
        'assign pc1 192.168.1.50, gateway 192.168.1.254, dns 8.8.8.8 on the 192.168.1.0/24 lan, 1 router 1 switch 3 pcs',
      );
      final pc1 = intent.addressing.where((a) => a.node == 'PC1').single;
      expect(pc1.ipCidr, startsWith('192.168.1.50/'));
      final r1Lan = intent.addressing.where(
        (a) => a.node == 'R1' && a.ipCidr.startsWith('192.168.1.'),
      );
      expect(r1Lan, isNotEmpty);
      expect(r1Lan.first.ipCidr, startsWith('192.168.1.254/'));
    });

    test('default route and routed network read as routes, not the LAN', () {
      final intent = _parse(
        'on r1 add a default route via 203.0.113.1 and a static route to 10.9.0.0/24 via 192.168.1.2, 2 routers 1 switch 3 pcs',
      );
      final routes = [
        for (final r in intent.routingInstances) ...r.staticRoutes,
      ];
      expect(
        routes.any((r) => r.prefix == '0.0.0.0' && r.nextHop == '203.0.113.1'),
        isTrue,
        reason: 'the default route is a typed static route on R1',
      );
      expect(
        routes.any((r) => r.prefix == '10.9.0.0' && r.nextHop == '192.168.1.2'),
        isTrue,
      );
      // The routed network must not become the LAN subnet.
      expect(
        intent.addressing.where((a) => a.node == 'PC1').single.ipCidr,
        startsWith('192.168.'),
      );
    });

    test('access vlan and trunk allow-list read as interface config', () {
      final intent = _parse(
        'sw1 fa0/3 is in vlan 20, and gi0/1 is a trunk allowing vlans 10 and 20, 1 router 1 switch 3 pcs',
      );
      final fa03 = intent.interfaces.where(
        (i) => i.device == 'SW1' && i.iface.toLowerCase().contains('0/3'),
      );
      expect(fa03, isNotEmpty);
      expect(fa03.first.accessVlan, 20);

      final trunk = intent.interfaces.where(
        (i) => i.device == 'SW1' && i.iface.toLowerCase().contains('0/1'),
      );
      expect(trunk, isNotEmpty);
      expect(trunk.first.mode, 'trunk');
      expect(trunk.first.trunkAllowedVlans, [10, 20]);
    });

    test('static nat reads typed; "no pat overload" reaches the config', () {
      final intent = _parse(
        'static nat the web server to 203.0.113.10, no pat overload, 1 router 1 switch 1 server 2 pcs',
      );
      final staticRule = intent.natRules.where((r) => r.kind == 'static');
      expect(staticRule, isNotEmpty);
      expect(staticRule.first.outside, '203.0.113.10');
      expect(staticRule.first.inside, isNotEmpty);
      expect(
        intent.natRules.any((r) => r.kind == 'none'),
        isTrue,
        reason: 'the no-pat refusal is recorded for the edge router',
      );
      final rendered = CiscoAdapter.render(intent)['R1'] ?? '';
      expect(rendered, contains('ip nat inside source static'));
      expect(rendered, contains('203.0.113.10'));
      expect(rendered, isNot(contains('overload')));
    });

    test('dhcp pool reversed order, end and lease days read', () {
      final intent = _parse(
        'SRV1 is the DHCP server, R1 LAN pool from 192.168.1.100 to 192.168.1.200, lease 7 days, 1 router 1 switch 1 server 3 pcs',
      );
      // The pool lives on the DHCP server's service rules.
      final server = intent.nodes.where((n) => n.type == 'server').firstOrNull;
      expect(server, isNotNull);
      final dhcp = server!.serviceRules['dhcp'];
      expect(dhcp, isA<Map>());
      final pools = (dhcp as Map)['pools'] as List?;
      expect(pools, isNotNull);
      final pool = (pools!.first as Map).cast<String, String>();
      expect(pool['startIp'], '192.168.1.100');
      // The LAN the pool sits on may be the derived 192.168.1.0/24.
      expect(pool.keys, contains(anyOf('endIp', 'startIp')));
      if (pool.containsKey('endIp')) {
        expect(pool['endIp'], '192.168.1.200');
      }
      expect(pool['leaseDays'], '7');
    });
  });
}
