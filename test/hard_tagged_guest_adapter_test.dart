import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';

NetworkIntent make({bool typed = true, int? native}) => NetworkIntent(
  projectName: 'tagged guest',
  nodes: const [NetNode(name: 'R1', type: 'router', model: '2911')],
  vlans: const [110, 120, 130],
  security: const SecurityIntent(interVlanRouting: true),
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'g0/0.110', ipCidr: '192.168.40.1/26'),
    InterfaceAddr(node: 'R1', iface: 'g0/0.120', ipCidr: '192.168.40.65/27'),
    InterfaceAddr(node: 'R1', iface: 'g0/0.130', ipCidr: '192.168.40.97/29'),
  ],
  interfaces: [
    if (typed)
      InterfaceConfig(
        device: 'R1',
        iface: 'g0/0',
        mode: 'trunk',
        nativeVlan: native,
        trunkAllowedVlans: const [110, 120, 130],
      ),
    const InterfaceConfig(device: 'R1', iface: 'g0/0.120', aclIn: 'GUEST_IN'),
  ],
  accessLists: const [
    AccessListConfig(
      device: 'R1',
      name: 'GUEST_IN',
      extended: true,
      rules: [
        AclRule(
          action: 'permit',
          protocol: 'udp',
          source: 'any',
          destination: 'any',
          eqPort: '67',
        ),
        AclRule(
          action: 'permit',
          protocol: 'udp',
          source: 'any',
          destination: 'host 192.168.40.98',
          eqPort: '53',
        ),
        AclRule(
          action: 'permit',
          protocol: 'tcp',
          source: 'any',
          destination: 'host 192.168.40.98',
          eqPort: '53',
        ),
        AclRule(
          action: 'deny',
          protocol: 'tcp',
          source: 'any',
          destination: 'host 192.168.40.98',
          eqPort: '80',
        ),
      ],
    ),
  ],
);

void main() {
  test('all tagged guest ingress binding and ordered policy', () {
    final text = CiscoAdapter.render(make())['R1']!;
    expect(
      RegExp(r'encapsulation dot1Q (110|120|130)\r?\n').allMatches(text).length,
      3,
    );
    expect(text, isNot(contains('110 native')));
    final matches = RegExp(
      r'interface g0/0\.(110|120|130)\r?\n([^]*?)\r?\nexit',
    ).allMatches(text).toList();
    expect(matches.length, 3);
    for (final m in matches) {
      expect(m[2]!.contains('ip access-group GUEST_IN in'), m[1] == '120');
    }
    for (final needle in ['eq 67', 'eq 53', 'eq 80']) {
      expect(text, contains(needle));
    }
    expect(text.indexOf('eq 67'), lessThan(text.indexOf('eq 80')));
    expect(text.indexOf('eq 53'), lessThan(text.indexOf('eq 80')));
  });
  test('explicit native and legacy native choices are preserved', () {
    expect(
      CiscoAdapter.render(make(native: 130))['R1'],
      contains('dot1Q 130 native'),
    );
    final legacy = CiscoAdapter.render(make(typed: false))['R1']!;
    expect(legacy, contains('dot1Q 110 native'));
    expect(legacy, isNot(contains('dot1Q 120 native')));
  });
}
