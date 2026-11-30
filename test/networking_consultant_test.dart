import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/networking_consultant.dart';
import 'package:net_builder/services/networking_intellect.dart';

/// The capacity and architecture layer is judged on arithmetic, not prose:
/// each answer must contain the computed number, the assumption it used and
/// the rule behind it.
void main() {
  ConsultantAnswer? ask(String question) =>
      NetworkingConsultant.answer(question);

  void expectAnswer(String question, List<String> tokens) {
    final answer = ask(question);
    expect(answer, isNotNull, reason: question);
    final text = answer!.text.toLowerCase();
    for (final token in tokens) {
      expect(text, contains(token.toLowerCase()), reason: question);
    }
  }

  group('voice capacity', () {
    test('G.711 on a 10 Mbps link is 91 calls, with the arithmetic shown', () {
      expectAnswer('how many concurrent g711 calls fit on a 10 mbps link', [
        '91 concurrent calls',
        '87.2',
        '80%',
      ]);
    });

    test('G.729 on 2 Mbps uses the on-the-wire rate, not the payload', () {
      expectAnswer('how many concurrent calls on a 2 mbps link with g729', [
        '51 concurrent calls',
        '31.2',
        'g.729',
      ]);
    });

    test('a user count becomes concurrency, bandwidth and a link ceiling', () {
      expectAnswer('how many voip calls for 200 users at 10%', [
        '20 concurrent calls',
        '1.74 mbps',
        '200 users',
      ]);
    });

    test('a busy-hour user count uses Erlang B instead of a flat 10%', () {
      final answer = ask('how many voip calls for 200 users busy hour');
      expect(answer, isNotNull);
      expect(answer!.text.toLowerCase(), contains('erlangs'));
      expect(answer.text.toLowerCase(), contains('circuits'));
    });

    test('a bare codec question still gives the per-call budget', () {
      expectAnswer('how much bandwidth does a g729 call need', [
        '31.2 kbps',
        'per direction',
      ]);
    });

    test('a quality complaint is left to the fault playbook', () {
      expect(ask('why are my voip calls choppy'), isNull);
    });
  });

  group('access uplink sizing', () {
    test('48 x 1G at 20:1 recommends a protected 2 x 10G bundle', () {
      expectAnswer(
        'size the uplink for a 48 port 1g access switch at 20:1 oversubscription',
        ['3.6 gbps', '2 x 10 gbps', '20:1', 'lag'],
      );
    });

    test('a 48 x 10G closet needs more than a 10G bundle', () {
      expectAnswer('what uplink for 48 ports of 10g at 20:1', [
        '2 x 25 gbps',
        '36 gbps',
      ]);
    });

    test('a 2.5G access port is parsed as a decimal, not as 5G', () {
      expectAnswer('uplink for 48 2.5g ports at 20:1', [
        '48 x 2.5g',
        '2 x 10 gbps',
      ]);
    });

    test('a question that is not about an uplink is not an uplink answer', () {
      expect(ask('how many access switches per closet'), isNull);
    });
  });

  group('DHCP and addressing', () {
    test('office pool is 1.5x the device count and picks the right prefix', () {
      expectAnswer('how big should the dhcp pool be for 300 office devices', [
        '450',
        '/23',
        '8 hours',
      ]);
    });

    test('guest churn is sized at 3x', () {
      expectAnswer('dhcp pool for 300 guest devices', ['900', '/22']);
    });

    test('a prefix question reports usable addresses', () {
      expectAnswer('is a /24 enough for a dhcp pool', ['254 usable']);
    });

    test('the reserved infrastructure addresses change the prefix', () {
      expectAnswer('dhcp pool for 160 office devices', [
        '240 leaseable',
        '/23 (510 usable)',
      ]);
    });

    test('a DHCP fault belongs to the relay playbook', () {
      expect(ask('dhcp relay not working'), isNull);
    });

    test('server redundancy is answered as redundancy, not pool sizing', () {
      expectAnswer('how many dhcp servers do i need', [
        'two dhcp servers',
        'split scope',
        'failover',
      ]);
    });

    test('multi-site DHCP names the WAN-outage trade-off', () {
      expectAnswer('dhcp server redundancy for 3 sites', [
        '3 sites',
        'wan outage',
        'local server',
      ]);
    });
  });

  group('routing scale', () {
    test('BGP memory and max-prefix are computed from the route count', () {
      expectAnswer('how many routes can 500000 bgp prefixes fit', [
        '0.25 to 0.5 gb',
        '551,000',
        'max-prefix',
      ]);
    });

    test('a memory figure becomes a path estimate and a warning', () {
      expectAnswer('how many bgp routes fit in 4 gb of memory', [
        '1,000,000 to 2,000,000',
        'tcam',
      ]);
    });

    test('OSPF area size names the practical limit and the LSA cause', () {
      expectAnswer('how many ospf routers in one area', [
        '50 routers',
        'few thousand lsas',
        'type 5',
      ]);
      expectAnswer('how many ospf routers for 40 routers', ['160']);
    });

    test('a BGP fault is not a scale answer', () {
      expect(ask('bgp neighbor stuck in active'), isNull);
    });
  });

  group('layer 2 and IPv6 planning', () {
    test('a layer-2 diameter answer separates protocol from practice', () {
      expectAnswer('how many switches can be in one layer 2 domain', [
        'seven',
        'four to seven',
        'root',
      ]);
      expectAnswer('how many switches in a layer 2 domain for 12 switches', [
        'over the practical limit',
      ]);
    });

    test('IPv6 plan uses /48 sites, /56 buildings and /64 VLANs', () {
      expectAnswer('ipv6 plan for 40 sites and 200 vlans', [
        '/48',
        '/56',
        '/64',
        '/40',
        '200 /64s',
      ]);
    });

    test('the prefix arithmetic is stated, not implied', () {
      expectAnswer('how many /64 in a /48', ['65,536', '/56', '256']);
    });

    test('a raw IPv6 address count is not an address plan', () {
      expectAnswer('how many ips in ipv6', [
        '2^128',
        '18.4 quintillion',
        'one /48',
      ]);
    });

    test('a large site count changes the aggregate, not just the prose', () {
      expectAnswer('ipv6 plan for 300 sites', [
        'at least a /39',
        'plan a /36',
        '4,096',
      ]);
      expectAnswer('ipv6 plan for 70000 sites', ['more than a /32 holds']);
    });

    test('a VLAN host-count question gets a prefix, not a definition', () {
      expectAnswer('how many hosts per vlan', ['500', '/24']);
      expectAnswer('how many hosts in a vlan for 400 hosts', ['/23']);
    });

    test('growth is included before the prefix is chosen', () {
      expectAnswer('how big should a vlan be for 250 hosts', [
        'plan 313',
        '/23',
        '510',
      ]);
    });

    test('600 hosts are split instead of stretched into one /22', () {
      expectAnswer('how many hosts per vlan for 600 devices', [
        '2 vlans',
        '/23',
        'do not put them in one /22',
      ]);
    });
  });

  group('wireless and campus', () {
    test('channel width is a reuse decision', () {
      expectAnswer('what channel width for 5ghz', ['20 mhz', '160 mhz', 'dfs']);
    });

    test('SSID count is policy, not one per department', () {
      expectAnswer('how many ssids should i have', [
        'two to four',
        'guest',
        'beacon',
      ]);
    });

    test('a per-floor AP question gives the rules, not a guess', () {
      expectAnswer('how many aps per floor', ['100-150', '30-40', 'survey']);
    });

    test('core is a pair and distribution is a pair per building', () {
      expectAnswer('how many core switches do i need', [
        'two switches',
        'pair',
      ]);
      expectAnswer('how many distribution switches for 3 buildings', [
        '6 distribution switches',
        'pair per building',
      ]);
    });

    test('a DMZ is a policy zone with no path inside', () {
      expectAnswer('how do i design a dmz', [
        'policy zone',
        'default deny',
        'dmz to inside is denied',
        'reverse proxy',
        'no domain controller',
      ]);
    });

    test('three buildings get a campus LAN, not a WAN', () {
      expectAnswer('design a network for 3 buildings', [
        'campus lan',
        '6 distribution switches',
        'single-mode fiber',
        'dual-home',
      ]);
    });
  });

  group('DNS redundancy', () {
    test('two resolvers on separate hosts is the minimum', () {
      expectAnswer('how many dns servers should i have', [
        'two resolvers',
        'separate hosts',
        'shut one down',
      ]);
    });

    test('a multi-site design names the WAN dependency', () {
      expectAnswer('dns server redundancy for 3 sites', [
        'local resolver',
        'wan outage',
      ]);
    });
  });

  group('firewall sizing', () {
    test('a WAN rate becomes aggregate inspected throughput', () {
      expectAnswer('firewall throughput for 500 users and 1 gbps wan', [
        '3 gbps',
        'active/standby',
        '25,000 to 100,000',
      ]);
    });

    test('a firewall fault is not a sizing answer', () {
      expect(ask('firewall failover failed'), isNull);
    });
  });

  group('multi-site architecture', () {
    test('a growing estate with voice and redundancy picks SD-WAN', () {
      expectAnswer(
        'design a wan for 12 sites with 100 mbps each, voice and redundant links',
        ['sd-wan', 'runner-up: mpls', 'two internet providers', 'qos'],
      );
    });

    test('three small sites without real-time traffic get the simpler VPN', () {
      expectAnswer('connect 3 branch sites with 50 mbps each and failover', [
        'internet vpn',
        'hub and spoke',
        'sd-wan',
      ]);
    });

    test('a build brief with no WAN requirement is not architecture', () {
      expect(ask('build a network for 3 sites'), isNull);
    });
  });

  group('migration and cutover', () {
    test('routing migration runs both protocols and names the rollback', () {
      expectAnswer('how do i migrate from ospf to eigrp without downtime', [
        'routing-protocol migration',
        'baseline',
        'rollback',
        'distance',
      ]);
    });

    test('firewall replacement keeps the old pair for the window', () {
      expectAnswer('replace the firewall without downtime', [
        'firewall replacement',
        'rule-by-rule',
        'rollback',
      ]);
    });

    test('provider migration proves the new circuit with a test prefix', () {
      expectAnswer('migrate to a new isp with no downtime', [
        'provider or wan migration',
        'looking glass',
        'local preference',
      ]);
    });

    test(
      'IPv6 migration is a dual-stack sequence with an exit at each step',
      () {
        expectAnswer('how do i migrate to ipv6 without downtime', [
          'dual stack',
          'aaaa',
          'icmpv6',
          'rollback',
        ]);
      },
    );

    test('SD-WAN migration fixes the underlay before the overlay', () {
      expectAnswer('migrate from dmvpn to sd-wan', [
        'sd-wan migration',
        'underlay',
        'controller',
        'bfd',
        'rollback',
      ]);
    });

    test(
      'core refresh baselines STP, LACP and gateways before moving links',
      () {
        expectAnswer('replace the core switch without downtime', [
          'core or distribution switch refresh',
          'baseline',
          'stp root',
          'lacp',
          'rollback',
        ]);
      },
    );
  });

  group('address planning and WAN sizing', () {
    test('a site count produces the reserved block and the site formula', () {
      expectAnswer('how do i plan ip addresses for 40 branches', [
        '10.20.0.0/16',
        '10.20.39.0/24',
        '216',
        '/31',
      ]);
    });

    test('more sites than one /16 banks the space instead of overflowing', () {
      expectAnswer('how should i allocate addresses for 300 sites', [
        '300 sites',
        '10.<20 + bank>',
        '128 /31s',
      ]);
      expectAnswer('how do i plan addresses for 300 sites', ['10.21.43.0/24']);
    });

    test('a capacity question returns a block, not a range', () {
      final answer = NetworkingIntellect.answer(
        'how many ip addresses do i need for 500 users',
      );
      expect(answer, isNotNull);
      expect(answer!.text, contains('/22'));
      expect(answer.text, contains('1022'));
    });

    test('WAN sizing is busy-hour arithmetic, not a per-user slogan', () {
      expectAnswer('how do i size the wan link for 200 users', [
        '40 mbps',
        '52 mbps',
        '87 kbps',
      ]);
    });

    test('a video-heavy site is sized differently from an office', () {
      expectAnswer(
        'how much bandwidth do i need on the wan for 100 users with video',
        ['100 mbps', '130 mbps'],
      );
    });
  });

  group('boundaries', () {
    test(
      'definitions, device counts and purchase questions are not claimed',
      () {
        for (final question in const [
          'what is a vlan',
          'how do i connect 3 routers',
          'how many access points for 50 users',
          'how much bandwidth do i need for 50 users',
          'what is the default bgp keepalive timer',
          'what is an uplink',
          'how many vlans on a trunk',
          'what is a bgp session',
          'what is an ospf area',
          'what is a broadcast domain',
          'how many ips do i need for 90 devices',
          'what is a firewall ha pair',
        ]) {
          expect(ask(question), isNull, reason: question);
        }
      },
    );

    test('a build brief with counted devices stays with the planner', () {
      expect(
        ask('build a network with 10 pcs, 2 switches and 1 dhcp server'),
        isNull,
      );
    });

    test('the layer is wired into the intellect before topic matching', () {
      final answer = NetworkingIntellect.answer(
        'how many concurrent g711 calls fit on a 10 mbps link',
      );
      expect(answer, isNotNull);
      expect(answer!.text.toLowerCase(), contains('91 concurrent calls'));
    });
  });
}
