import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/typed_plan_config.dart';

void main() {
  group('InterfaceConfig', () {
    test('round-trips a fully populated trunk with HSRP, NAT and ACLs', () {
      const value = InterfaceConfig(
        device: 'SW1',
        iface: 'GigabitEthernet0/1',
        mode: 'trunk',
        nativeVlan: 99,
        trunkAllowedVlans: [10, 20, 99],
        shutdown: false,
        description: 'uplink to R1',
        channelGroup: '1',
        channelProtocol: 'lacp',
        standbyGroup: 1,
        standbyPriority: 110,
        standbyVirtualIp: '192.168.1.254',
        natSide: 'inside',
        aclIn: 'LAN_IN',
        aclOut: 'LAN_OUT',
      );

      expect(InterfaceConfig.fromJson(value.toJson()), value);
      // A JSON text round-trip too: the stored form must survive encoding.
      final decoded =
          jsonDecode(jsonEncode(value.toJson())) as Map<String, dynamic>;
      expect(InterfaceConfig.fromJson(decoded), value);
      expect(value.toJson()['mode'], 'trunk');
      expect(value.toJson()['trunkAllowedVlans'], [10, 20, 99]);
    });

    test('round-trips the minimal form with empty optional lists', () {
      const value = InterfaceConfig(
        device: 'SW1',
        iface: 'f0/2',
        mode: 'access',
      );
      final json = value.toJson();

      expect(InterfaceConfig.fromJson(json), value);
      // Unstated fields are omitted, like NetNode omits a null model.
      expect(json.containsKey('trunkAllowedVlans'), isFalse);
      expect(json.containsKey('accessVlan'), isFalse);
      expect(json.containsKey('shutdown'), isFalse);
    });

    test('lenient fromJson: missing keys default, extra keys ignored', () {
      final value = InterfaceConfig.fromJson({
        'device': 'SW1',
        'iface': 'f0/2',
        'mode': 'access',
        'accessVlan': 10,
        'someLegacyKey': 'ignored',
      });

      expect(
        value,
        const InterfaceConfig(
          device: 'SW1',
          iface: 'f0/2',
          mode: 'access',
          accessVlan: 10,
        ),
      );
      expect(
        InterfaceConfig.fromJson(const {}),
        const InterfaceConfig(device: '', iface: ''),
      );
    });
  });

  group('StaticRouteConfig', () {
    test('round-trips with and without an administrative distance', () {
      const withDistance = StaticRouteConfig(
        prefix: '0.0.0.0',
        prefixLength: 0,
        nextHop: '203.0.113.1',
        administrativeDistance: 10,
      );
      const without = StaticRouteConfig(
        prefix: '192.168.2.0',
        nextHop: '10.1.1.2',
      );

      expect(StaticRouteConfig.fromJson(withDistance.toJson()), withDistance);
      expect(StaticRouteConfig.fromJson(without.toJson()), without);
      expect(without.toJson().containsKey('administrativeDistance'), isFalse);
    });

    test('lenient fromJson defaults the prefix length to 24', () {
      expect(
        StaticRouteConfig.fromJson({
          'prefix': '192.168.2.0',
          'nextHop': '10.1.1.2',
          'extra': true,
        }),
        const StaticRouteConfig(prefix: '192.168.2.0', nextHop: '10.1.1.2'),
      );
      expect(
        StaticRouteConfig.fromJson(const {}),
        const StaticRouteConfig(prefix: '', nextHop: ''),
      );
    });
  });

  group('RoutingInstanceConfig', () {
    test('round-trips an OSPF instance with nested static routes', () {
      const value = RoutingInstanceConfig(
        device: 'R1',
        protocol: 'ospf',
        processId: 1,
        ospfAreas: [0, 1],
        networks: ['192.168.1.0 0.0.0.255', '10.1.1.0 0.0.0.3'],
        staticRoutes: [
          StaticRouteConfig(
            prefix: '198.51.100.0',
            prefixLength: 24,
            nextHop: '10.1.1.2',
          ),
        ],
        neighbors: ['10.1.1.2'],
      );

      expect(RoutingInstanceConfig.fromJson(value.toJson()), value);
    });

    test('round-trips a BGP instance and the empty static default', () {
      const bgp = RoutingInstanceConfig(
        device: 'R2',
        protocol: 'bgp',
        autonomousSystem: 65001,
        neighbors: ['10.1.1.1'],
      );
      const staticDefault = RoutingInstanceConfig(device: 'R3');

      expect(RoutingInstanceConfig.fromJson(bgp.toJson()), bgp);
      expect(
        RoutingInstanceConfig.fromJson(staticDefault.toJson()),
        staticDefault,
      );
      expect(staticDefault.protocol, 'static');
      expect(staticDefault.toJson().containsKey('staticRoutes'), isFalse);
      expect(staticDefault.toJson().containsKey('neighbors'), isFalse);
    });

    test('lenient fromJson: missing keys default, extra keys ignored', () {
      expect(
        RoutingInstanceConfig.fromJson({'device': 'R1', 'future': 1}),
        const RoutingInstanceConfig(device: 'R1'),
      );
      expect(
        RoutingInstanceConfig.fromJson(const {}),
        const RoutingInstanceConfig(device: ''),
      );
    });
  });

  group('AclRule and AccessListConfig', () {
    test('round-trips rules with protocol, eq port and bare forms', () {
      const list = AccessListConfig(
        device: 'BR_Router',
        name: 'BRANCH_TO_HQ',
        extended: true,
        rules: [
          AclRule(
            action: 'permit',
            protocol: 'tcp',
            source: '192.168.2.0 0.0.0.255',
            destination: 'host 192.168.1.102',
            eqPort: '80',
          ),
          AclRule(
            action: 'deny',
            protocol: 'ip',
            source: '192.168.2.0 0.0.0.255',
            destination: 'host 192.168.1.100',
          ),
          AclRule(action: 'permit', source: 'any', destination: 'any'),
        ],
      );

      expect(AccessListConfig.fromJson(list.toJson()), list);
      expect(AclRule.fromJson(list.rules.first.toJson()), list.rules.first);
    });

    test('round-trips an empty standard list', () {
      const list = AccessListConfig(device: 'R1', name: 'VTY_MANAGER_ONLY');

      expect(AccessListConfig.fromJson(list.toJson()), list);
      expect(list.toJson()['extended'], isFalse);
      expect(list.toJson().containsKey('rules'), isFalse);
    });

    test('lenient fromJson ignores extra keys and missing rules', () {
      expect(
        AccessListConfig.fromJson({
          'device': 'R1',
          'name': 'MIXED',
          'extended': true,
          'rules': [
            {'action': 'deny', 'source': 'any', 'destination': 'any', 'x': 1},
          ],
          'unknown': 'ignored',
        }),
        const AccessListConfig(
          device: 'R1',
          name: 'MIXED',
          extended: true,
          rules: [AclRule(action: 'deny', source: 'any', destination: 'any')],
        ),
      );
      expect(
        AccessListConfig.fromJson(const {}),
        const AccessListConfig(device: '', name: ''),
      );
    });
  });

  group('NatRuleConfig', () {
    test('round-trips PAT, dynamic pool and static kinds', () {
      const pat = NatRuleConfig(
        device: 'R1',
        kind: 'pat',
        inside: 'GigabitEthernet0/0',
        outside: 'GigabitEthernet0/1',
        overloadInterface: 'GigabitEthernet0/1',
      );
      const dynamicPool = NatRuleConfig(
        device: 'R1',
        kind: 'dynamic',
        inside: 'GigabitEthernet0/0',
        outside: 'GigabitEthernet0/1',
        poolName: 'ISP_POOL',
        poolNetwork: '203.0.113.16',
        poolPrefixLength: 28,
      );
      const staticRule = NatRuleConfig(
        device: 'R1',
        kind: 'static',
        inside: '192.168.1.10',
        outside: '203.0.113.10',
      );

      for (final value in [pat, dynamicPool, staticRule]) {
        expect(NatRuleConfig.fromJson(value.toJson()), value);
      }
      expect(staticRule.toJson().containsKey('poolName'), isFalse);
    });

    test('lenient fromJson defaults missing keys', () {
      expect(
        NatRuleConfig.fromJson({'device': 'R1', 'kind': 'pat', 'extra': 1}),
        const NatRuleConfig(device: 'R1', kind: 'pat', inside: '', outside: ''),
      );
    });
  });

  group('WirelessProfileConfig', () {
    test(
      'round-trips a WPA2 profile including its psk when secrets allowed',
      () {
        const value = WirelessProfileConfig(
          device: 'AP1',
          ssid: 'Office WiFi',
          security: 'wpa2',
          psk: 'correct-horse-battery',
          vlan: 40,
        );

        expect(WirelessProfileConfig.fromJson(value.toJson()), value);
        expect(
          WirelessProfileConfig.fromJson(value.toJson(includeSecrets: true)),
          value,
        );
      },
    );

    test('redacts the psk when includeSecrets is false', () {
      const value = WirelessProfileConfig(
        device: 'AP1',
        ssid: 'Office WiFi',
        security: 'wpa3',
        psk: 'correct-horse-battery',
        vlan: 40,
        broadcast: false,
      );

      final redacted = value.toJson(includeSecrets: false);

      expect(redacted.containsKey('psk'), isFalse);
      expect(jsonEncode(redacted), isNot(contains('correct-horse-battery')));
      // The redacted form reads back as the same profile minus the secret.
      expect(
        WirelessProfileConfig.fromJson(redacted),
        const WirelessProfileConfig(
          device: 'AP1',
          ssid: 'Office WiFi',
          security: 'wpa3',
          vlan: 40,
          broadcast: false,
        ),
      );
    });

    test('round-trips an open profile with no optional values', () {
      const value = WirelessProfileConfig(device: 'AP1', ssid: 'Guest');

      expect(WirelessProfileConfig.fromJson(value.toJson()), value);
      expect(value.security, 'open');
      expect(value.broadcast, isTrue);
    });

    test(
      'lenient fromJson defaults security to open and broadcast to true',
      () {
        expect(
          WirelessProfileConfig.fromJson({
            'device': 'AP1',
            'ssid': 'Guest',
            'x': 1,
          }),
          const WirelessProfileConfig(device: 'AP1', ssid: 'Guest'),
        );
        expect(
          WirelessProfileConfig.fromJson(const {}),
          const WirelessProfileConfig(device: '', ssid: ''),
        );
      },
    );
  });

  group('isSecretKey', () {
    test('matches the credential keys _copyServiceValue strips', () {
      for (final key in [
        'psk',
        'PSK',
        'password',
        'aaaPassword',
        'secret',
        'token',
      ]) {
        expect(isSecretKey(key), isTrue, reason: key);
      }
      for (final key in ['ssid', 'security', 'vlan', 'broadcast']) {
        expect(isSecretKey(key), isFalse, reason: key);
      }
    });
  });

  group('equality and hashCode', () {
    test('const instances are canonicalized and equal values hash alike', () {
      const a = InterfaceConfig(
        device: 'SW1',
        iface: 'f0/1',
        mode: 'trunk',
        trunkAllowedVlans: [10, 20],
      );
      const b = InterfaceConfig(
        device: 'SW1',
        iface: 'f0/1',
        mode: 'trunk',
        trunkAllowedVlans: [10, 20],
      );

      expect(identical(a, b), isTrue);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('list order and every field participate in equality', () {
      const a = RoutingInstanceConfig(
        device: 'R1',
        protocol: 'ospf',
        networks: ['10.0.0.0 0.255.255.255', '192.168.1.0 0.0.0.255'],
      );
      const reordered = RoutingInstanceConfig(
        device: 'R1',
        protocol: 'ospf',
        networks: ['192.168.1.0 0.0.0.255', '10.0.0.0 0.255.255.255'],
      );
      const differentField = RoutingInstanceConfig(
        device: 'R1',
        protocol: 'eigrp',
        networks: ['10.0.0.0 0.255.255.255', '192.168.1.0 0.0.0.255'],
      );

      expect(a, isNot(reordered));
      expect(a, isNot(differentField));
      expect(a.hashCode, isNot(reordered.hashCode));
    });

    test('copyWith replaces the named field and keeps the rest', () {
      const value = WirelessProfileConfig(
        device: 'AP1',
        ssid: 'Guest',
        vlan: 40,
      );

      expect(
        value.copyWith(ssid: 'Staff', broadcast: false),
        const WirelessProfileConfig(
          device: 'AP1',
          ssid: 'Staff',
          vlan: 40,
          broadcast: false,
        ),
      );
    });
  });
}
