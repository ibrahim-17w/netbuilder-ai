import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';

NetworkIntent _plan({
  String routing = 'static',
  List<RoutingInstanceConfig> routingInstances = const [],
  List<InterfaceConfig> interfaces = const [],
  List<AccessListConfig> accessLists = const [],
  List<WirelessProfileConfig> wirelessProfiles = const [],
}) => NetworkIntent(
  projectName: 'typed',
  nodes: const [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'R2', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'Gi0/0', b: 'R2', bIf: 'Gi0/0'),
    NetLink(a: 'R1', aIf: 'Gi0/1', b: 'SW1', bIf: 'Fa0/1'),
    NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC1', bIf: 'f0'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '10.0.0.1/30'),
    InterfaceAddr(node: 'R2', iface: 'Gi0/0', ipCidr: '10.0.0.2/30'),
    InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
  ],
  vlans: const [10],
  routing: routing,
  routingInstances: routingInstances,
  interfaces: interfaces,
  accessLists: accessLists,
  wirelessProfiles: wirelessProfiles,
);

void main() {
  group('typed routing instances win over the global string', () {
    test('per-device ospf process and area render on that router only', () {
      final plan = _plan(
        routingInstances: const [
          RoutingInstanceConfig(
            device: 'R1',
            protocol: 'ospf',
            processId: 5,
            ospfAreas: [2],
            networks: ['10.0.0.0 0.0.0.3'],
          ),
        ],
      );
      final rendered = CiscoAdapter.render(plan);
      expect(rendered['R1'], contains('router ospf 5'));
      expect(rendered['R1'], contains('network 10.0.0.0 0.0.0.3 area 2'));
      expect(rendered['R2'], isNot(contains('router ospf')));
    });

    test('typed static routes render and suppress automatic ones', () {
      final plan = _plan(
        routingInstances: const [
          RoutingInstanceConfig(
            device: 'R1',
            protocol: 'static',
            staticRoutes: [
              StaticRouteConfig(
                prefix: '192.168.5.0',
                prefixLength: 24,
                nextHop: '10.0.0.2',
                administrativeDistance: 5,
              ),
            ],
          ),
        ],
      );
      final rendered = CiscoAdapter.render(plan);
      expect(
        rendered['R1'],
        contains('ip route 192.168.5.0 255.255.255.0 10.0.0.2 5'),
      );
      expect(rendered['R1'], isNot(contains('! Static routing')));
    });

    test('legacy global routing still renders when nothing is typed', () {
      final rendered = CiscoAdapter.render(_plan(routing: 'ospf'));
      expect(rendered['R1'], contains('router ospf 1'));
      expect(rendered['R1'], contains('area 0'));
    });
  });

  group('typed interfaces and ACLs', () {
    test('switchport access vlan, description and shutdown render', () {
      final plan = _plan(
        interfaces: const [
          InterfaceConfig(
            device: 'SW1',
            iface: 'Fa0/2',
            mode: 'access',
            accessVlan: 10,
            description: 'User LAN',
            shutdown: true,
          ),
        ],
      );
      final rendered = CiscoAdapter.render(plan);
      expect(rendered['SW1'], contains('description User LAN'));
      expect(rendered['SW1'], contains('switchport access vlan 10'));
      expect(rendered['SW1'], contains(' shutdown'));
    });

    test('named ACL renders and applies to the router interface', () {
      final plan = _plan(
        interfaces: const [
          InterfaceConfig(device: 'R1', iface: 'Gi0/1', aclIn: 'BR_IN'),
        ],
        accessLists: const [
          AccessListConfig(
            device: 'R1',
            name: 'BR_IN',
            extended: true,
            rules: [
              AclRule(
                action: 'permit',
                protocol: 'tcp',
                source: '192.168.1.0 0.0.0.255',
                destination: 'any',
                eqPort: '80',
              ),
            ],
          ),
        ],
      );
      final rendered = CiscoAdapter.render(plan);
      expect(rendered['R1'], contains('ip access-list extended BR_IN'));
      expect(
        rendered['R1'],
        contains('permit tcp 192.168.1.0 0.0.0.255 any eq 80'),
      );
      expect(rendered['R1'], contains('ip access-group BR_IN in'));
    });
  });

  group('etherchannel member duplex', () {
    test('legacy bundle sets duplex full on every member', () {
      // PT's 2960 template defaults differ per port (Fa0/23 full,
      // Fa0/24 half); without matching duplex the bundle flaps with
      // %EC-5-CANNOT_BUNDLE2 before it forms.
      final plan = _plan().copyWith(
        security: const SecurityIntent(
          etherChannel: true,
          etherChannelProtocol: 'lacp',
        ),
        nodes: const [
          NetNode(name: 'R1', type: 'router', model: '2911'),
          NetNode(name: 'SW1', type: 'switch', model: '2960'),
          NetNode(name: 'SW2', type: 'switch', model: '2960'),
          NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
        ],
        links: const [
          NetLink(a: 'SW1', aIf: 'Fa0/23', b: 'SW2', bIf: 'Fa0/23'),
          NetLink(a: 'SW1', aIf: 'Fa0/24', b: 'SW2', bIf: 'Fa0/24'),
          NetLink(a: 'R1', aIf: 'Gi0/1', b: 'SW1', bIf: 'Fa0/1'),
          NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC1', bIf: 'f0'),
        ],
      );
      final rendered = CiscoAdapter.render(plan);
      for (final sw in ['SW1', 'SW2']) {
        expect(rendered[sw], contains('duplex full'), reason: sw);
        expect(rendered[sw], contains('channel-group 1 mode'));
      }
    });

    test('typed channel-group renders with duplex full', () {
      final plan = _plan(
        interfaces: const [
          InterfaceConfig(
            device: 'SW1',
            iface: 'Fa0/23',
            channelGroup: '1',
            channelProtocol: 'lacp',
          ),
        ],
      );
      final rendered = CiscoAdapter.render(plan);
      expect(rendered['SW1'], contains('interface Fa0/23'));
      expect(rendered['SW1'], contains('duplex full'));
      expect(rendered['SW1'], contains('channel-group 1 mode active'));
    });
  });

  group('typed config on the plan itself', () {
    test('json round trip preserves typed lists', () {
      final plan = _plan(
        routingInstances: const [
          RoutingInstanceConfig(device: 'R1', protocol: 'ospf', processId: 5),
        ],
        wirelessProfiles: const [
          WirelessProfileConfig(
            device: 'SW1',
            ssid: 'Office',
            security: 'wpa2',
            psk: 'secret123',
          ),
        ],
      );
      final restored = NetworkIntent.fromJson(plan.toJson());
      expect(restored.routingInstances, plan.routingInstances);
      expect(restored.wirelessProfiles, plan.wirelessProfiles);
    });

    test('revision moves on typed edits but never hashes the psk', () {
      WirelessProfileConfig wifi(String ssid, String psk) =>
          WirelessProfileConfig(
            device: 'SW1',
            ssid: ssid,
            security: 'wpa2',
            psk: psk,
          );
      final a = _plan(wirelessProfiles: [wifi('Office', 'one-secret')]);
      final b = _plan(wirelessProfiles: [wifi('Office', 'other-secret')]);
      final c = _plan(wirelessProfiles: [wifi('Guest', 'one-secret')]);
      expect(a.revision, b.revision, reason: 'psk must not enter the hash');
      expect(a.revision, isNot(c.revision));
      expect(
        _plan().revision,
        isNot(a.revision),
        reason: 'adding typed config is a semantic edit',
      );
    });

    test('legacy plans serialize without typed keys', () {
      final json = _plan().toJson();
      expect(json.containsKey('interfaces'), isFalse);
      expect(json.containsKey('routingInstances'), isFalse);
      expect(json.containsKey('wirelessProfiles'), isFalse);
    });
  });
}
