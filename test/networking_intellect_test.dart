import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/networking_intellect.dart';
import 'package:net_builder/services/offline_knowledge.dart';

/// The senior layer is deterministic, so every claim here is a fixed string or
/// a fixed number. These tests pin the four things that make it useful:
/// computed answers are computed, comparisons compare, deep topics answer the
/// shape that was asked, and nothing that belongs to the advisor or the
/// planner is stolen.
void main() {
  String ask(String text) {
    final answer = NetworkingIntellect.answer(text);
    expect(answer, isNotNull, reason: 'must answer offline: $text');
    return answer!.text.toLowerCase();
  }

  group('computed answers', () {
    test('longest prefix match beats administrative distance', () {
      final a = ask('which route wins 10.1.0.0/16 ospf or 10.0.0.0/8 static');
      expect(a, contains('10.1.0.0/16 wins'));
      expect(a, contains('longest prefix'));
    });

    test('same prefix falls through to administrative distance', () {
      final a = ask(
        'which route is installed 10.0.0.0/24 ospf or 10.0.0.0/24 '
        'static',
      );
      expect(a, contains('static'));
      expect(a, contains('distance 1'));
    });

    test('split into equal subnets lists the blocks', () {
      final a = ask('split 10.0.0.0/22 into /24s');
      expect(a, contains('10.0.0.0/24'));
      expect(a, contains('10.0.3.0/24'));
      expect(a, contains('4 /24'));
    });

    test('membership is computed, not guessed', () {
      final yes = ask('is 10.1.2.3 in 10.1.0.0/16');
      expect(yes, contains('yes'));
      expect(yes, contains('10.1.255.255'));

      final no = ask('is 10.2.2.3 in 10.1.0.0/16');
      expect(no, contains('no'));
      expect(no, contains('10.2.0.0/16'));
    });

    test('vlsm allocates largest first', () {
      final a = ask(
        'I need 5 subnets with 100, 50, 20, 10 and 2 hosts from '
        '192.168.1.0/24',
      );
      expect(a, contains('192.168.1.0/25'));
      expect(a, contains('192.168.1.128/26'));
      expect(a, contains('192.168.1.240/30'));
    });

    test('wildcard mask is the inverse of the mask', () {
      final a = ask('what is the wildcard mask for /27');
      expect(a, contains('0.0.0.31'));
      expect(a, contains('255.255.255.224'));
    });

    test('a prefix is chosen for a host count', () {
      final a = ask('what prefix do I need for 500 hosts');
      expect(a, contains('/23'));
      expect(a, contains('510 usable'));
    });

    test('mss follows from mtu and tunnel overhead', () {
      expect(ask('what mss for an mtu of 1400'), contains('1360'));
      final gre = ask('what is the mss inside a gre tunnel');
      expect(gre, contains('24 bytes'));
      expect(gre, contains('1436'));
    });

    test('bandwidth-delay product explains a slow fast link', () {
      final a = ask('what is the bdp for 100 mbps with 50 ms rtt');
      expect(a, contains('625000'));
      expect(a, contains('window'));
    });

    test('address scope is named', () {
      expect(ask('is 100.64.0.1 private'), contains('carrier nat'));
      expect(ask('is 8.8.8.8 routable'), contains('public'));
      expect(ask('is 169.254.10.5 private'), contains('link-local'));
    });

    test('summarization merges adjacent blocks', () {
      final a = ask('summarize 10.0.0.0/24 and 10.0.1.0/24');
      expect(a, contains('10.0.0.0/23'));
    });
  });

  group('comparisons', () {
    test('ospf and eigrp are compared on the same dimensions', () {
      final a = ask('what is the difference between ospf and eigrp');
      expect(a, contains('dijkstra'));
      expect(a, contains('dual'));
      expect(a, contains('choose it when'));
      expect(a, contains('the cost you accept'));
    });

    test('physical media compare with reach and cost', () {
      final a = ask('single mode vs multimode fiber');
      expect(a, contains('9-micron'));
      expect(a, contains('om3'));
    });

    test('a technical either/or is a comparison, not a purchase', () {
      final a = ask('should i use ospf or eigrp');
      expect(a, contains('dijkstra'));
      expect(a, contains('dual'));
    });

    test('copper categories compare at 10g distance', () {
      final a = ask('what is the difference between cat6 and cat6a');
      expect(a, contains('55 m'));
      expect(a, contains('100 m'));
    });

    test('aaa protocols compare on transport and scope', () {
      final a = ask('radius vs tacacs+');
      expect(a, contains('udp'));
      expect(a, contains('tcp 49'));
    });
  });

  group('deep topics answer the shape that was asked', () {
    test('a named aspect reaches the real mechanism', () {
      final a = ask('explain bgp path selection');
      expect(a, contains('local preference'));
      expect(a, contains('as_path'));
      expect(a, isNot(contains('port address translation')));
    });

    test('a configuration question gets commands and verification', () {
      final a = ask('how do I configure 802.1X port authentication');
      expect(a, contains('authentication port-control auto'));
      expect(a, contains('show authentication sessions'));
    });

    test('a design question gets when and what it costs', () {
      final a = ask('when should I use vxlan');
      expect(a, contains('vni'));
      expect(a, contains('trade-off'));
    });

    test('a diagnosis question gets failure modes and first checks', () {
      final a = ask('why is my ipsec tunnel not working');
      expect(a, contains('how it fails'));
      expect(a, contains('show crypto ipsec sa'));
    });

    test('zero trust and sd-wan are answerable without a model', () {
      expect(ask('what is zero trust'), contains('least privilege'));
      expect(ask('what is sd-wan'), contains('ipsec'));
    });

    test('overlay, fabric and telemetry topics are covered', () {
      expect(ask('what is a vrf'), contains('routing table'));
      expect(ask('what is netflow'), contains('flow'));
      expect(ask('what is multicast'), contains('igmp'));
      expect(ask('what is a spine leaf fabric'), contains('clos'));
      expect(ask('what is a vpc'), contains('route table'));
    });
  });

  group('stays out of the planner and the advisor', () {
    test('purchase questions are not answered here', () {
      expect(NetworkingIntellect.answer('is a poe switch worth it?'), isNull);
      expect(
        NetworkingIntellect.answer('do i need a poe switch for 6 cameras?'),
        isNull,
      );
      expect(
        NetworkingIntellect.answer('which is better, fiber or copper?'),
        isNull,
      );
      expect(
        NetworkingIntellect.answer(
          'should i use a layer 3 switch or a '
          'router-on-a-stick?',
        ),
        isNull,
      );
    });

    test('build briefs are left to the planner', () {
      expect(
        NetworkingIntellect.answer('build a 2 router lab with ospf'),
        isNull,
      );
    });

    test('a concept-owned topic without an aspect is not claimed', () {
      expect(NetworkingIntellect.answer('how does bgp work'), isNull);
      expect(NetworkingIntellect.answer('what is ospf'), isNull);
      expect(NetworkingIntellect.answer('what is mtu'), isNull);
    });

    test('app actions belong to the capabilities, not this layer', () {
      expect(NetworkingIntellect.answer('any duplicate ips?'), isNull);
      expect(NetworkingIntellect.answer('validate the plan'), isNull);
    });

    test('unrelated and empty input is ignored', () {
      expect(NetworkingIntellect.answer(''), isNull);
      expect(NetworkingIntellect.answer('hello there'), isNull);
      // A concept question about the devices themselves has a foundation
      // entry now; the purchase-shaped comparison is still the advisor's.
      expect(
        NetworkingIntellect.answer('do i need a router or a switch for 4 pcs?'),
        isNull,
      );
    });
  });

  group('wired into the offline knowledge table', () {
    test('a deep topic the table did not cover is answered', () {
      final a = OfflineKnowledge.answerFor('what is a route reflector');
      expect(a, isNotNull);
      expect(a!.toLowerCase(), contains('ibgp'));
    });

    test('the computed wildcard answer is unchanged', () {
      final a = OfflineKnowledge.answerFor('what is the wildcard mask for /27');
      expect(a, contains('0.0.0.31'));
    });

    test('the pinned bare-bgp null still holds', () {
      expect(
        OfflineKnowledge.answerFor('how does the border gateway protocol work'),
        isNull,
      );
    });
  });
}
