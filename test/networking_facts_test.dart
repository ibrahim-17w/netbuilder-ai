import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/networking_fact_book.dart';

void main() {
  group('numbers a senior engineer knows cold', () {
    test('timers', () {
      const cases = <String, String>{
        'what is the default ospf hello timer': '10',
        'what is the default bgp keepalive timer': '60',
        'what is the default eigrp hello timer': '5',
        'what is the default hsrp hello timer': '3',
        'what is the default stp hello time': '2',
        'what is the stp max age timer': '20',
      };
      cases.forEach((question, token) {
        final answer = NetworkingFactBook.answer(question);
        expect(answer, isNotNull, reason: question);
        expect(answer!.toLowerCase(), contains(token), reason: question);
      });
    });

    test('distances, ranges and values', () {
      const cases = <String, String>{
        'what is the administrative distance of ospf': '110',
        'how many vlans are there': '4094',
        'what is the dscp for ef': '46',
        'what is the cos for voice': '5',
        'what is the vrrp virtual mac': '0000.5e00.01',
      };
      cases.forEach((question, token) {
        final answer = NetworkingFactBook.answer(question);
        expect(answer, isNotNull, reason: question);
        expect(answer!.toLowerCase(), contains(token), reason: question);
      });
    });

    test('capacity is a range with a reason, not a fixed number', () {
      const cases = <String, String>{
        'how many routes can a router hold': 'three separate limits',
        'what is the best routing protocol': 'no routing protocol is best',
        'how many mac addresses can a switch learn': '8k to 32k',
        'what mtu for vxlan': '1550',
        'what is the throughput of a t1': '1.544',
        'what is the latency budget for voice': '30 ms',
        'how many power outlets for a rack': 'two independent circuits',
        'how many ntp servers': 'four is the design number',
      };
      cases.forEach((question, token) {
        final answer = NetworkingFactBook.answer(question);
        expect(answer, isNotNull, reason: question);
        expect(answer!.toLowerCase(), contains(token), reason: question);
      });
    });

    test('ports and protocol numbers', () {
      const cases = <String, String>{
        'what port does bgp use': '179',
        'what port does ntp use': '123',
        'what radius port': '1812',
        'what tacacs port': '49',
        'what is the ip protocol number for gre': '47',
      };
      cases.forEach((question, token) {
        final answer = NetworkingFactBook.answer(question);
        expect(answer, isNotNull, reason: question);
        expect(answer!.toLowerCase(), contains(token), reason: question);
      });
    });

    test('overhead and multicast', () {
      const cases = <String, String>{
        'how much overhead does vxlan add': '50',
        'how much overhead does gre add': '24',
        'what is the ipv6 link local prefix': 'fe80',
        'what is the ospf multicast address': '224.0.0.5',
        'what is the eigrp multicast address': '224.0.0.10',
        'what is the bgp best path order': 'weight',
      };
      cases.forEach((question, token) {
        final answer = NetworkingFactBook.answer(question);
        expect(answer, isNotNull, reason: question);
        expect(answer!.toLowerCase(), contains(token), reason: question);
      });
    });
  });

  group('the book stays out of definitions', () {
    test('a definition is not a number question', () {
      for (final question in const [
        'what is mtu',
        'what is bgp',
        'what is ospf',
        'what is a vlan',
        'how do I configure ospf',
        'which ports need portfast with bpduguard',
      ]) {
        expect(NetworkingFactBook.answer(question), isNull, reason: question);
      }
    });
  });
}
