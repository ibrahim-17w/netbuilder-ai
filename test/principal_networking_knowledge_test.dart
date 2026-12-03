import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/diagnostic_playbooks.dart';
import 'package:net_builder/services/networking_calculators.dart';
import 'package:net_builder/services/networking_catalog.dart';
import 'package:net_builder/services/networking_fact_book.dart';
import 'package:net_builder/services/networking_facts.dart';
import 'package:net_builder/services/networking_intellect.dart';
import 'package:net_builder/services/networking_language.dart';
import 'package:net_builder/services/networking_playbooks.dart';

void main() {
  String ask(String question, {String? expectedTopic}) {
    final answer = NetworkingIntellect.answer(question);
    expect(answer, isNotNull, reason: 'must answer offline: $question');
    if (expectedTopic != null) {
      expect(answer!.topic, expectedTopic, reason: question);
    }
    return answer!.text.toLowerCase();
  }

  group('corpus hygiene across catalog, playbooks, and facts', () {
    test('no duplicate ids in catalog, playbooks, or reference facts', () {
      final catIds = [for (final t in networkCatalog) t.id];
      expect(catIds.toSet().length, catIds.length);
      expect(catIds.length, greaterThanOrEqualTo(150));

      final pbIds = [for (final p in diagnosticPlaybooks) p.id];
      expect(pbIds.toSet().length, pbIds.length);
      expect(pbIds.length, greaterThanOrEqualTo(115));

      final factIds = [for (final f in networkingFacts) f.id];
      expect(factIds.toSet().length, factIds.length);
      expect(factIds.length, greaterThanOrEqualTo(85));
    });

    test('every catalog entry has core engineering sections populated', () {
      for (final tech in networkCatalog) {
        expect(tech.summary.trim(), isNotEmpty, reason: tech.id);
        expect(tech.mechanism.trim(), isNotEmpty, reason: tech.id);
        expect(tech.whenToUse.trim(), isNotEmpty, reason: tech.id);
        expect(tech.tradeoffs.trim(), isNotEmpty, reason: tech.id);
      }
    });
  });

  group('37 Principal catalog topics answer by question shape', () {
    test('routing, SP/MPLS, SR, multicast, and DC fabrics', () {
      expect(
        ask('what is bgp add-path', expectedTopic: 'bgp-add-path'),
        contains('7911'),
      );
      expect(
        ask('how do i configure bgp add-path', expectedTopic: 'bgp-add-path'),
        contains('additional-paths'),
      );
      expect(
        ask(
          'what is the difference between symmetric irb and asymmetric irb',
          expectedTopic: 'bgp-evpn-irb',
        ),
        allOf(contains('l3vni'), contains('l2vni')),
      );
      expect(
        ask('what is bgp pic edge', expectedTopic: 'bgp-pic'),
        contains('hierarchical fib'),
      );
      expect(
        ask(
          'what is bgp graceful shutdown',
          expectedTopic: 'bgp-graceful-shutdown',
        ),
        contains('65535:0'),
      );
      expect(
        ask(
          'what are bgp large communities',
          expectedTopic: 'bgp-large-communities',
        ),
        contains('8092'),
      );
      expect(
        ask('what is gtsm ttl security', expectedTopic: 'bgp-session-security'),
        contains('255'),
      );
      expect(
        ask('what is a bgp confederation', expectedTopic: 'bgp-confederation'),
        contains('5065'),
      );
      expect(
        ask('how do i configure bgp multipath', expectedTopic: 'bgp-multipath'),
        contains('multipath-relax'),
      );
      expect(
        ask('what is evpn-vpws mpls l2vpn', expectedTopic: 'mpls-l2vpn'),
        contains('control word'),
      );
      expect(
        ask('explain inter-as mpls option c', expectedTopic: 'mpls-inter-as'),
        contains('bgp-lu'),
      );
      expect(
        ask('what is topology-independent lfa', expectedTopic: 'mpls-frr'),
        contains('pq node'),
      );
      expect(
        ask('what is flex-algo srgb', expectedTopic: 'sr-mpls'),
        contains('16000'),
      );
      expect(
        ask('what is spf throttling wait for bgp', expectedTopic: 'igp-tuning'),
        contains('blackholing'),
      );
      expect(
        ask('what is an ospf sham-link', expectedTopic: 'ospf-special-areas'),
        contains('intra-area'),
      );
      expect(
        ask('what is pim-ssm anycast rp', expectedTopic: 'multicast-advanced'),
        contains('232.0.0.0/8'),
      );
      expect(
        ask('explain rocev2 dcqcn ai fabric', expectedTopic: 'ai-hpc-fabric'),
        contains('4791'),
      );
      expect(
        ask('what is virtual output queue voq', expectedTopic: 'qos-hardware'),
        contains('trust boundary'),
      );
      expect(
        ask(
          'explain rfc 5549 ebgp unnumbered',
          expectedTopic: 'vxlan-underlay-overlay',
        ),
        contains('link-local'),
      );
      expect(
        ask(
          'what is evpn multi-site border gateway',
          expectedTopic: 'dc-interconnect',
        ),
        contains('bum'),
      );
      expect(
        ask(
          'how does cef fib punt path work',
          expectedTopic: 'hardware-forwarding',
        ),
        contains('alpm'),
      );
    });

    test(
      'Linux, transport, security, cloud, RF, timing, optics, campus, IPv6',
      () {
        expect(
          ask(
            'explain linux netns rp_filter xdp',
            expectedTopic: 'linux-networking',
          ),
          contains('sk_buff'),
        );
        expect(
          ask('what is tcp bbr bufferbloat', expectedTopic: 'tcp-congestion'),
          contains('fq_codel'),
        );
        expect(
          ask(
            'how does tls 1.3 ocsp stapling work',
            expectedTopic: 'tls-internals',
          ),
          contains('1-rtt'),
        );
        expect(
          ask(
            'explain dnssec rrsig rpz',
            expectedTopic: 'dns-security-architecture',
          ),
          contains('1232'),
        );
        expect(
          ask(
            'what are pros and cons of route-based vpn vti',
            expectedTopic: 'ipsec-ikev2-deep',
          ),
          allOf(contains('use it when:'), contains('trade-off:')),
        );
        expect(
          ask(
            'how does hairpin nat twice nat work',
            expectedTopic: 'firewall-architecture',
          ),
          contains('snat'),
        );
        expect(
          ask(
            'explain 802.1x monitor mode low-impact mode coa',
            expectedTopic: 'nac-8021x-deep',
          ),
          contains('3799'),
        );
        expect(
          ask(
            'how does rtbh scrubbing center ddos mitigation work',
            expectedTopic: 'ddos-mitigation',
          ),
          contains('65535:666'),
        );
        expect(
          ask(
            'how does aws gwlb geneve azure route server work',
            expectedTopic: 'aws-azure-gcp-networking',
          ),
          contains('6081'),
        );
        expect(
          ask(
            'what is direct server return dsr maglev',
            expectedTopic: 'load-balancing-deep',
          ),
          contains('arp_ignore'),
        );
        expect(
          ask(
            'explain sd-wan omp tloc application-aware routing',
            expectedTopic: 'sdwan-architecture',
          ),
          contains('brownout'),
        );
        expect(
          ask(
            'what is a netdevops containerlab batfish pipeline',
            expectedTopic: 'network-automation-pipeline',
          ),
          contains('source of truth'),
        );
        expect(
          ask(
            'explain wifi rf design minimum basic rate 802.11r',
            expectedTopic: 'wifi-rf-design',
          ),
          contains('-67 dbm'),
        );
        expect(
          ask(
            'what is a ptp boundary clock synce',
            expectedTopic: 'ntp-ptp-timing',
          ),
          contains('bmca'),
        );
        expect(
          ask(
            'explain coherent optics 400g-zr kp4 fec',
            expectedTopic: 'optical-transport',
          ),
          contains('pam4'),
        );
        expect(
          ask(
            'what is l3 routed access campus fabric mgig',
            expectedTopic: 'campus-fabric-evpn',
          ),
          contains('802.3bt'),
        );
        expect(
          ask(
            'explain ipv6 enterprise nibble boundary rfc 6164',
            expectedTopic: 'ipv6-enterprise-design',
          ),
          contains('/127'),
        );
      },
    );

    test('head-to-head comparisons compare dimensions cleanly', () {
      expect(
        ask('compare bgp add-path and bgp confederations'),
        allOf(
          contains('bgp add-path vs bgp confederations'),
          contains('7911'),
          contains('5065'),
        ),
      );
      expect(
        ask('tcp cubic vs tcp bbr'),
        allOf(contains('tcp'), contains('bbr')),
      );
      expect(
        ask('route-based vpn vs policy-based vpn'),
        allOf(contains('vti'), contains('policy')),
      );
    });
  });

  group('24 Principal diagnostic playbooks diagnose production faults', () {
    test('every Principal playbook selects cleanly and prints variants', () {
      const cases = <String, (String id, String token)>{
        'bgp neighbor stuck in opensent': ('bgp-opensent-openconfirm', '179'),
        'bgp route has next hop inaccessible missing >': (
          'bgp-next-hop-inaccessible',
          'next-hop-self',
        ),
        'ebgp route leak unexpected as path': ('bgp-route-leak-hijack', 'rpki'),
        'ospf nssa forwarding address unreachable in lsdb not in rib': (
          'ospf-nssa-fa-unreachable',
          'suppress-fa',
        ),
        'ospf preferring backdoor link ignoring mpls': (
          'ospf-sham-link-backdoor',
          'sham-link',
        ),
        'isis lsp overload bit wide metric mismatch': (
          'isis-lsp-overload-mtu',
          'metric-style wide',
        ),
        'evpn vxlan type 2 missing remote vtep unreachable': (
          'evpn-type2-mac-arp-missing',
          'send-community',
        ),
        'evpn silent host printer unreachable until ping': (
          'evpn-silent-host',
          'type-5',
        ),
        'evpn esi duplicate bum packets df election split': (
          'evpn-esi-df-duplicate-bum',
          '10-byte esi',
        ),
        'mpls l3vpn route in vrf but ping fails lsp broken': (
          'mpls-vpn-label-blackhole',
          'untagged',
        ),
        'sr-te policy down bsid unresolved': ('sr-te-policy-down', 'msd'),
        '100g qsfp link stays down with good light fec mismatch': (
          'fec-link-mismatch',
          'cl91',
        ),
        'fiber optic low rx power crc errors dom': (
          'optical-power-degradation',
          'attenuator',
        ),
        'rocev2 pfc pause storm deadlock': ('pfc-pause-storm', 'watchdog'),
        'clos spine leaf ecmp hash polarization one link saturated': (
          'ecmp-hash-polarization',
          'seed',
        ),
        'tcp retransmissions duplicate acks zero window wan': (
          'tcp-in-flight-retransmits',
          'rwnd',
        ),
        'linux nf_conntrack: table full ephemeral port exhaustion': (
          'conntrack-ephemeral-exhaustion',
          'snat',
        ),
        'dnssec servfail expired rrsig': ('dnssec-servfail', '+cd'),
        'tls handshake failure incomplete cert chain': (
          'tls-handshake-failure',
          's_client',
        ),
        'ipsec esp anti-replay error qos breaking ipsec': (
          'ipsec-anti-replay-qos',
          'window-size',
        ),
        '802.1x coa blocked 3799 stuck in quarantine vlan': (
          'dot1x-coa-reauth-fail',
          '3799',
        ),
        'ptp 1588 not locking ptp asymmetry drift': (
          'ptp-sync-drift',
          'boundary clock',
        ),
        'kubernetes pod to pod failing cni mtu networkpolicy blocking dns': (
          'k8s-cni-pod-egress',
          '53',
        ),
        'aws tgw gwlb dropping asymmetric cloud firewall appliance mode': (
          'cloud-gwlb-asymmetric',
          'appliance mode',
        ),
      };

      cases.forEach((symptom, expected) {
        final match = NetworkingPlaybooks.bestMatch(symptom);
        expect(match, isNotNull, reason: symptom);
        expect(match!.id, expected.$1, reason: symptom);
        expect(match.variants, isNotEmpty, reason: expected.$1);

        final rendered = NetworkingPlaybooks.render(match);
        expect(rendered.length, greaterThan(450), reason: expected.$1);
        expect(rendered, contains('Prove it'), reason: expected.$1);
        expect(rendered, contains('Fix:'), reason: expected.$1);
        expect(rendered, contains('Rule:'), reason: expected.$1);
        expect(rendered, contains('Other platforms:'), reason: expected.$1);

        final full = ask(symptom);
        expect(full, contains(expected.$2), reason: symptom);
      });
    });
  });

  group(
    '24 Principal reference facts answer exact lookups without stealing definitions',
    () {
      test(
        'all 24 reference facts return exact protocol/RFC/hardware numbers',
        () {
          const cases = <String, String>{
            'what are the bgp fsm states': 'openconfirm',
            'what are the ospf neighbor states': 'exstart',
            'what are the ospf network types': 'nbma',
            'what is the isis net format and wide metric': '49.0001',
            'what are the bgp well-known communities': '65535:65281',
            'what are the bgp path attribute categories':
                'well-known mandatory',
            'what are the mpls reserved labels': 'implicit null',
            'what are the tcp connection states time_wait close_wait': '2×msl',
            'what are the icmpv6 neighbor discovery types': '135',
            'what do the ipv6 ra m flag and o flag mean': 'm=1, o=1',
            'what are 10g-lr and 10g-sr optical dom rx power thresholds':
                '-14.4 dbm',
            'what are enterprise wifi snr design targets': '25 db',
            'what is the ethernet line rate pps table': '14,880,952',
            'what is the qos rfc 4594 dscp mapping table': 'cs6',
            'what dh groups and ciphers are recommended for ikev2': 'aes-gcm',
            'what do dns rcodes servfail nxdomain refused mean': 'nodata',
            'what do http 502 503 504 mean on a load balancer':
                '504 gateway timeout',
            'what ports and profiles does ieee 1588 ptp use': 'g.8275.1',
            'what is the encapsulation overhead comparison table for vxlan geneve wireguard':
                '6081',
            'what are the bgp notification error codes': 'code 4',
            'what is the ipv4 multicast mac address range 01:00:5e': '23 bits',
            'how many cgnat subscribers per public ip with 1024 ports':
                '100.64.0.0/10',
            'what are the rstp port roles and states': 'alternate port',
            'what is the tcp mss cheat sheet table for pppoe wireguard vxlan':
                '1380',
          };

          cases.forEach((question, token) {
            final fact = NetworkingFactBook.answer(question);
            expect(fact, isNotNull, reason: question);
            expect(fact!.toLowerCase(), contains(token), reason: question);
          });
        },
      );

      test(
        'bare definition questions never match Principal reference facts',
        () {
          for (final defQuestion in const [
            'what is tcp',
            'what is bgp',
            'what is ospf',
            'what is isis',
            'what is mpls',
            'what is qos',
            'what is ptp',
            'what is cgnat',
          ]) {
            expect(
              NetworkingFactBook.answer(defQuestion),
              isNull,
              reason: defQuestion,
            );
          }
        },
      );
    },
  );

  group('6 Principal deterministic engineering calculators', () {
    test('IPv6 EUI-64, subnet counts, and RFC 5952 expand/compress', () {
      final eui = NetworkingCalculators.answer(
        'compute eui-64 for mac aa:bb:cc:dd:ee:ff in 2001:db8:1::/64',
      );
      expect(eui, isNotNull);
      expect(eui!.text.toLowerCase(), contains('a8bb:ccff:fedd:eeff'));
      expect(eui.text.toLowerCase(), contains('fe80::a8bb:ccff:fedd:eeff'));
      expect(
        eui.text.toLowerCase(),
        contains('2001:db8:1:0:a8bb:ccff:fedd:eeff'),
      );
      expect(eui.text.toLowerCase(), contains('ff02::1:ffdd:eeff'));

      final sub48 = NetworkingCalculators.answer('how many /64s in a /48');
      expect(sub48, isNotNull);
      expect(sub48!.text, contains('65,536'));

      final sub56 = NetworkingCalculators.answer('how many /64 subnets in /56');
      expect(sub56, isNotNull);
      expect(sub56!.text, contains('256'));

      final exp = NetworkingCalculators.answer('expand 2001:db8::1');
      expect(exp, isNotNull);
      expect(exp!.text, contains('2001:0db8:0000:0000:0000:0000:0000:0001'));

      final cmp = NetworkingCalculators.answer(
        'compress 2001:0db8:0000:0000:0000:0000:0000:0001',
      );
      expect(cmp, isNotNull);
      expect(cmp!.text, contains('2001:db8::1'));
    });

    test('Optical link budget for SMF and MMF spans', () {
      final smf = NetworkingCalculators.answer(
        'optical link budget for 20 km smf 1310 with 4 connectors tx -2 dbm sensitivity -14 dbm',
      );
      expect(smf, isNotNull);
      expect(smf!.text, contains('7 dB'));
      expect(smf.text, contains('2 dB'));
      expect(smf.text, contains('9 dB'));
      expect(smf.text, contains('-11 dBm'));
      expect(smf.text, contains('PASS'));

      final mmf = NetworkingCalculators.answer(
        'fiber attenuation for 300 m mmf om4',
      );
      expect(mmf, isNotNull);
      expect(mmf!.text, contains('0.9 dB'));
    });

    test('RF power conversions (dBm <-> mW and EIRP)', () {
      final toMw = NetworkingCalculators.answer('convert 20 dbm to mw');
      expect(toMw, isNotNull);
      expect(toMw!.text, contains('100 mW'));

      final toDbm = NetworkingCalculators.answer('convert 100 mw to dbm');
      expect(toDbm, isNotNull);
      expect(toDbm!.text, contains('20 dBm'));

      final eirp = NetworkingCalculators.answer(
        'calculate eirp with tx 17 dbm antenna 6 dbi 3 db loss',
      );
      expect(eirp, isNotNull);
      expect(eirp!.text, contains('20 dBm'));
      expect(eirp.text, contains('100 mW'));
    });

    test('QoS token-bucket Bc/Be and serialization delay', () {
      final burst = NetworkingCalculators.answer(
        'calculate policer burst size bc be for 100 mbps',
      );
      expect(burst, isNotNull);
      expect(burst!.text, contains('18,750,000'));
      expect(burst.text, contains('37,500,000'));

      final serial = NetworkingCalculators.answer(
        'what is serialization delay for 1500 bytes on a t1 link',
      );
      expect(serial, isNotNull);
      expect(serial!.text, contains('7.77 ms'));
    });

    test('TCP Mathis throughput ceiling and Ethernet wire-rate PPS', () {
      final mathis = NetworkingCalculators.answer(
        'mathis tcp max throughput 50 ms rtt 0.1% loss',
      );
      expect(mathis, isNotNull);
      expect(mathis!.text, contains('9.01 Mbps'));

      final pps10g = NetworkingCalculators.answer(
        'wire rate pps for 10 gbps at 64 bytes',
      );
      expect(pps10g, isNotNull);
      expect(pps10g!.text, contains('14,880,952 pps'));
      expect(pps10g.text, contains('14.88 Mpps'));

      final pps100g = NetworkingCalculators.answer(
        'packets per second for 100 gbps 64 bytes',
      );
      expect(pps100g, isNotNull);
      expect(pps100g!.text, contains('148,809,524 pps'));
      expect(pps100g.text, contains('148.81 Mpps'));
    });

    test('CLOS spine-leaf oversubscription and N-1 failure math', () {
      final clos = NetworkingCalculators.answer(
        'spine leaf oversubscription with 48x25g and 6x100g uplinks',
      );
      expect(clos, isNotNull);
      expect(clos!.text, contains('1200 Gbps'));
      expect(clos.text, contains('600 Gbps'));
      expect(clos.text, contains('2.00:1'));
      expect(clos.text, contains('2.40:1'));
    });
  });

  group('Multi-vendor syslog decoding (IOS-XE, IOS-XR, NX-OS, Junos)', () {
    test('parses 1-part, 2-part IOS-XR, NX-OS, and Junos syslogs', () {
      expect(
        ask('%OSPF-4-ERRRCV: Received invalid packet: mismatch area ID'),
        contains('area'),
      );
      expect(
        ask(
          '%ROUTING-BGP-5-ADJCHANGE: neighbor 10.0.0.2 Down - Hold Timer expired',
        ),
        allOf(contains('ios-xr bgp'), contains('hold timer')),
      );
      expect(
        ask(
          '%L2-BFD-6-SESSION_STATE_DOWN: Interface Bundle-Ether1, session is down',
        ),
        contains('unidirectional'),
      );
      expect(
        ask('%VPC-2-PEER_LINK_DOWN: vPC peer-link is down'),
        contains('suspends all vpc member ports'),
      );
      expect(
        ask(
          'RPD_BGP_NEIGHBOR_STATE_CHANGED: BGP peer 198.51.100.2 changed state to Idle',
        ),
        allOf(contains('junos'), contains('show bgp neighbor')),
      );
      expect(
        ask('CHASSISD_IFDEV_DETACH_FPC: FPC 2 detached'),
        contains('show chassis fpc'),
      );
    });
  });

  group(
    'English language normalization idempotency for new Principal phrases',
    () {
      test('understand(understand(x)) == understand(x)', () {
        for (final phrase in const [
          'bgp neighbor stuck in open sent',
          'bgp neighbor open confirm',
          'bgp next hop inaccessible',
          'pfc pause storm on spine',
          'bgp route leaking routes',
          'how to configure bgp add path',
          'g shut graceful shutdown',
          'ti lfa fast reroute',
          'ospf sham link backdoor',
          'calculate eui 64 address',
          '100g rs fec mismatch',
          'ipsec anti replay errors',
          '10g packets per second wire rate',
        ]) {
          final once = NetworkingLanguage.understand(phrase);
          final twice = NetworkingLanguage.understand(once);
          expect(twice, once, reason: 'not idempotent for: $phrase');
        }
      });
    },
  );
}
