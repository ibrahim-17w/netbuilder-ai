import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/networking_playbooks.dart';

void main() {
  group('fault selection', () {
    test('the symptom picks the technology, not a generic answer', () {
      const cases = <String, String>{
        'bgp neighbor stuck in active': 'bgp-active',
        'bgp neighbor stuck in idle': 'bgp-idle',
        'ospf stuck in exstart': 'ospf-exstart',
        'ospf neighbor stuck in init': 'ospf-init',
        'eigrp stuck in active': 'eigrp-sia',
        'isis adjacency not coming up': 'isis-adjacency',
        'mac address flapping': 'mac-flap',
        'broadcast storm': 'layer2-loop',
        'vpc peer link down': 'vpc-mlag',
        '802.1x authentication failing': 'dot1x-failing',
        'multicast not reaching receivers': 'multicast-failing',
        'large pings fail but small pings work': 'mtu-black-hole',
        'traffic works one way only': 'asymmetric-routing',
        'port is err-disabled': 'err-disabled',
        'dhcp not giving ip addresses': 'dhcp-client-no-ip',
        'ntp not syncing': 'ntp-not-sync',
        'hsrp both active': 'fhrp-failover',
        'vxlan not passing traffic': 'vxlan-dataplane',
      };
      cases.forEach((question, id) {
        final match = NetworkingPlaybooks.bestMatch(question);
        expect(match, isNotNull, reason: question);
        expect(match!.id, id, reason: question);
      });
    });

    test('a longer symptom wins over a generic one', () {
      final match = NetworkingPlaybooks.bestMatch('ospf stuck in exstart');
      expect(match!.id, 'ospf-exstart');
    });

    test('a definition is not a fault', () {
      for (final question in const [
        'what is bgp',
        'what is ospf',
        'what is a vlan',
        'what is mtu',
        'what mtu for vxlan',
        'how much poe budget for 40 access points',
        'what is a peer-link',
        'how does lacp work',
      ]) {
        expect(
          NetworkingPlaybooks.bestMatch(question),
          isNull,
          reason: question,
        );
      }
    });

    test('excludes keep a symptom with another technology', () {
      final match = NetworkingPlaybooks.bestMatch('hsrp standby is active');
      expect(match?.id, isNot('bgp-active'));
    });
  });

  group('rendering', () {
    test('every playbook renders meaning, causes, checks, fix and rule', () {
      for (final id in NetworkingPlaybooks.ids) {
        final playbook = NetworkingPlaybooks.byId(id);
        expect(playbook, isNotNull, reason: id);
        final text = NetworkingPlaybooks.render(playbook!);
        expect(text.length, greaterThan(400), reason: id);
        expect(text, contains('Prove it'), reason: id);
        expect(text, contains('Fix'), reason: id);
        expect(text, contains('Rule'), reason: id);
      }
    });

    test('checks are read-only commands, never a fix', () {
      final text = NetworkingPlaybooks.render(
        NetworkingPlaybooks.byId('bgp-active')!,
      );
      expect(text, contains('show ip bgp summary'));
      expect(text, contains('179'));
    });
  });
}
