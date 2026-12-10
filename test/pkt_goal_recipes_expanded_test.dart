import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/pkt/pkt_goal_recipes.dart';

void main() {
  final sampleAnalysis = <String, dynamic>{
    'devices': [
      {'name': 'R1', 'type': 'router'},
      {'name': 'R2', 'type': 'router'},
      {'name': 'SW1', 'type': 'switch', 'model': '3560-24PS'},
      {'name': 'SW2', 'type': 'switch', 'model': '2960-24TT'},
      {'name': 'SRV1', 'type': 'server'},
      {'name': 'PC1', 'type': 'pc'},
    ],
    'interfaces': [
      {
        'device': 'R1',
        'name': 'GigabitEthernet0/0',
        'ip': '10.1.0.2',
        'mask': '255.255.255.0',
      },
      {
        'device': 'R1',
        'name': 'GigabitEthernet0/1',
        'ip': '192.168.1.1',
        'mask': '255.255.255.0',
      },
      {
        'device': 'R2',
        'name': 'GigabitEthernet0/0',
        'ip': '10.1.0.3',
        'mask': '255.255.255.0',
      },
      {
        'device': 'R2',
        'name': 'GigabitEthernet0/1',
        'ip': '192.168.2.1',
        'mask': '255.255.255.0',
      },
      {
        'device': 'SRV1',
        'name': 'FastEthernet0',
        'ip': '192.168.1.50',
        'mask': '255.255.255.0',
      },
    ],
    'links': [
      {
        'a': 'R1',
        'aPort': 'GigabitEthernet0/1',
        'b': 'SW1',
        'bPort': 'GigabitEthernet0/1',
      },
      {
        'a': 'SW1',
        'aPort': 'GigabitEthernet0/2',
        'b': 'SW2',
        'bPort': 'GigabitEthernet0/1',
      },
      {
        'a': 'SW1',
        'aPort': 'GigabitEthernet0/3',
        'b': 'SW2',
        'bPort': 'GigabitEthernet0/2',
      },
    ],
  };

  test(
    '1. _planOspfAdvanced generates multi-area, passive-interface, and default-information originate',
    () {
      final plan = PktGoalRecipes.plan(
        'configure multi-area ospf area 20 with passive-interface and default-information originate',
        sampleAnalysis,
      );
      expect(plan, isNotNull);
      expect(plan!.fixes, isNotEmpty);
      final allCli = plan.fixes
          .expand((f) => (f['fix_cli'] as List).cast<String>())
          .join('\n');
      expect(allCli, contains('router ospf 1'));
      expect(allCli, contains('area 20'));
      expect(allCli, contains('passive-interface'));
      expect(allCli, contains('default-information originate'));
    },
  );

  test('2. _planEtherChannelLacp bundles parallel links between switches', () {
    final plan = PktGoalRecipes.plan(
      'configure lacp etherchannel between sw1 and sw2',
      sampleAnalysis,
    );
    expect(plan, isNotNull);
    expect(plan!.fixes, hasLength(2));
    final cli = plan.fixes
        .expand((f) => (f['fix_cli'] as List).cast<String>())
        .join('\n');
    expect(cli, contains('channel-group 1 mode active'));
    expect(cli, contains('interface Port-channel1'));
    expect(cli, contains('switchport mode trunk'));
  });

  test(
    '3. _planHsrp configures active/standby priorities and VIP on shared LAN subnet',
    () {
      final plan = PktGoalRecipes.plan(
        'configure hsrp gateway redundancy',
        sampleAnalysis,
      );
      expect(plan, isNotNull);
      expect(plan!.fixes, hasLength(2));
      final r1Cli = (plan.fixes[0]['fix_cli'] as List).cast<String>().join(
        '\n',
      );
      final r2Cli = (plan.fixes[1]['fix_cli'] as List).cast<String>().join(
        '\n',
      );
      expect(r1Cli, contains('standby 10 ip 10.1.0.1'));
      expect(r1Cli, contains('standby 10 priority 110'));
      expect(r1Cli, contains('standby 10 preempt'));
      expect(r2Cli, contains('standby 10 priority 90'));
    },
  );

  test(
    '4. _planL3SwitchSvi enables ip routing and SVI interface on L3 switch',
    () {
      final plan = PktGoalRecipes.plan(
        'configure layer 3 switch svi vlan 20 192.168.20.1/24',
        sampleAnalysis,
      );
      expect(plan, isNotNull);
      expect(plan!.fixes, isNotEmpty);
      final cli = (plan.fixes.first['fix_cli'] as List).cast<String>().join(
        '\n',
      );
      expect(cli, contains('ip routing'));
      expect(cli, contains('interface Vlan20'));
      expect(cli, contains('ip address 192.168.20.1 255.255.255.0'));
    },
  );

  test('5. _planDhcpRelay adds ip helper-address on remote router subnets', () {
    final plan = PktGoalRecipes.plan(
      'configure dhcp relay to 192.168.1.50',
      sampleAnalysis,
    );
    expect(plan, isNotNull);
    expect(plan!.fixes, isNotEmpty);
    final allCli = plan.fixes
        .expand((f) => (f['fix_cli'] as List).cast<String>())
        .join('\n');
    expect(allCli, contains('ip helper-address 192.168.1.50'));
  });

  test(
    '6. _planGreIpsecVpn NEVER invents PSK when omitted, and succeeds when supplied or GRE-only',
    () {
      final missingPsk = PktGoalRecipes.plan(
        'configure site-to-site ipsec vpn tunnel between r1 and r2',
        sampleAnalysis,
      );
      expect(missingPsk, isNotNull);
      expect(missingPsk!.fixes, isEmpty);
      expect(missingPsk.clarificationQuestion, isNotNull);
      expect(
        missingPsk.clarificationQuestion!.toLowerCase(),
        contains('pre-shared key'),
      );

      final greOnly = PktGoalRecipes.plan(
        'configure gre tunnel between r1 and r2',
        sampleAnalysis,
      );
      expect(greOnly, isNotNull);
      expect(greOnly!.fixes, hasLength(2));
      expect(
        (greOnly.fixes.first['fix_cli'] as List).join('\n'),
        contains('interface Tunnel0'),
      );

      final withPsk = PktGoalRecipes.plan(
        'configure site-to-site ipsec vpn with psk LabTunnelKey99',
        sampleAnalysis,
      );
      expect(withPsk, isNotNull);
      expect(withPsk!.fixes, hasLength(2));
      expect(
        (withPsk.fixes.first['fix_cli'] as List).join('\n'),
        contains('crypto isakmp key LabTunnelKey99 address 10.1.0.3'),
      );
    },
  );

  test(
    '7. _planIpv6Ospfv3 configures IPv6 unicast routing and OSPFv3 across routers',
    () {
      final plan = PktGoalRecipes.plan(
        'enable ipv6 ospfv3 routing across routers',
        sampleAnalysis,
      );
      expect(plan, isNotNull);
      expect(plan!.fixes, hasLength(2));
      final cli = (plan.fixes.first['fix_cli'] as List).cast<String>().join(
        '\n',
      );
      expect(cli, contains('ipv6 unicast-routing'));
      expect(cli, contains('ipv6 router ospf 1'));
      expect(cli, contains('ipv6 ospf 1 area 0'));
    },
  );
}
