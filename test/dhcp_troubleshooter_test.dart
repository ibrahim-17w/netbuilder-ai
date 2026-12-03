import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/dhcp_troubleshooter.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';

const _request = DhcpTroubleshooter(20);

String _review(LabEvidence evidence) => _request.review(
  evidence,
  fileName: 'branch.pkt',
  readAt: '2026-11-28T11:00:00Z',
);

LabEvidence _branch({
  bool excluded = false,
  bool relay = true,
  bool poolMismatch = false,
  bool showServer = true,
  bool alternatePath = false,
  bool inventoryComplete = true,
  bool serverEnabled = true,
}) => LabEvidence.fromAudit({
  'artifactHash': '123456789abcdef0',
  'inventoryComplete': inventoryComplete,
  'devices': [
    {
      'name': 'Guest-PC',
      'type': 'pc',
      'interfaces': [
        {'name': 'FastEthernet0', 'dhcp': true},
      ],
    },
    {
      'name': 'SW1',
      'type': 'switch',
      'configObserved': true,
      'config':
          'interface FastEthernet0/1\n'
          ' switchport mode access\n switchport access vlan 20\n!\n'
          'interface FastEthernet0/24\n switchport mode trunk\n'
          ' switchport trunk allowed vlan ${excluded ? '10' : '10,20'}\n!\n',
    },
    {
      'name': 'SW2',
      'type': 'switch',
      'configObserved': true,
      'config':
          'interface FastEthernet0/24\n switchport mode trunk\n!\n'
          'interface GigabitEthernet0/1\n switchport mode trunk\n!\n',
    },
    {
      'name': 'Branch-R1',
      'type': 'router',
      'configObserved': true,
      'config':
          'interface GigabitEthernet0/0.20\n encapsulation dot1Q 20\n'
          ' ip address 192.168.20.1 255.255.255.0\n'
          '${relay ? ' ip helper-address 10.0.0.2\n' : ''}!\n',
    },
    if (showServer)
      {
        'name': 'DHCP-SRV',
        'type': 'server',
        'interfaces': [
          {'name': 'FastEthernet0', 'ip': '10.0.0.2'},
        ],
        'dhcpPools': [
          {
            'network': poolMismatch ? '192.168.21.0' : '192.168.20.0',
            'mask': '255.255.255.0',
            'gateway': '192.168.20.1',
            'enabled': serverEnabled,
          },
        ],
      },
    if (alternatePath) {'name': 'SW3', 'type': 'switch'},
  ],
  'links': [
    {
      'a': 'Guest-PC',
      'aIf': 'FastEthernet0',
      'b': 'SW1',
      'bIf': 'FastEthernet0/1',
    },
    {
      'a': 'SW1',
      'aIf': 'FastEthernet0/24',
      'b': 'SW2',
      'bIf': 'FastEthernet0/24',
    },
    {
      'a': 'SW2',
      'aIf': 'GigabitEthernet0/1',
      'b': 'Branch-R1',
      'bIf': 'GigabitEthernet0/0',
    },
    if (alternatePath) ...[
      {'a': 'SW1', 'aIf': 'Fa0/23', 'b': 'SW3', 'bIf': 'Fa0/23'},
      {'a': 'SW3', 'aIf': 'Fa0/24', 'b': 'SW2', 'bIf': 'Fa0/23'},
    ],
  ],
});

void main() {
  test('routes symptoms and explicit requests without taking design turns', () {
    expect(
      DhcpTroubleshooter.read('Guest PCs aren’t getting IP addresses'),
      isNotNull,
    );
    final arabic = DhcpTroubleshooter.read('شخّص DHCP على VLAN ٢٠');
    expect(arabic?.vlan, 20);
    expect(arabic?.arabic, isTrue);
    expect(DhcpTroubleshooter.read('What is DHCP?'), isNull);
    expect(
      DhcpTroubleshooter.read('Build two switches with a DHCP server'),
      isNull,
    );
  });

  test(
    'distinguishes VLAN pruning, a missing relay, and a mismatched pool',
    () {
      final trunk = _review(_branch(excluded: true));
      expect(trunk, contains('The saved trunk path blocks VLAN 20'));
      expect(trunk, contains('`SW1` `FastEthernet0/24`'));
      final relay = _review(_branch(relay: false));
      expect(relay, contains('The saved gateway has no DHCP relay'));
      expect(
        relay,
        contains('`DHCP-SRV` sits outside this subnet at `10.0.0.2`'),
      );
      final pool = _review(_branch(poolMismatch: true));
      expect(pool, contains('DHCP pool does not match the client subnet'));
      expect(pool, contains('`192.168.21.0/24`'));
      for (final reply in [trunk, relay, pool]) {
        expect(reply, contains('`branch.pkt`'));
        expect(reply, contains('SHA-256 123456789abc'));
        expect(reply, contains('Live DHCP lease: not checked.'));
      }
    },
  );

  test(
    'an unreadable alternate path does not prove the trunk caused the symptom',
    () {
      final reply = _review(_branch(excluded: true, alternatePath: true));
      expect(reply, startsWith('**More DHCP evidence is needed'));
    },
  );

  test(
    'incomplete evidence prompts for the server rather than inferring relay',
    () {
      final reply = _review(_branch(relay: false, showServer: false));
      expect(reply, contains('Share the intended DHCP server address'));
      for (final evidence in [
        _branch(relay: false, inventoryComplete: false),
        _branch(relay: false, serverEnabled: false),
      ]) {
        expect(_review(evidence), isNot(contains('has no DHCP relay')));
      }
    },
  );

  test('configured path and pool still require a lease check', () {
    final reply = _review(_branch());
    expect(reply, contains('The saved path and pool match VLAN 20'));
    expect(reply, contains('Live DHCP lease: not checked.'));
  });

  test(
    'pasted trunk configuration and show output are read as local evidence',
    () {
      final config = DhcpTroubleshooter.read('''
Troubleshoot DHCP on VLAN 20
SW1#show running-config
hostname SW1
!
interface FastEthernet0/24
 switchport mode trunk
 switchport trunk allowed vlan 10
!
''')!;
      expect(
        config.reviewPaste(),
        contains('`SW1` excludes VLAN 20 on `FastEthernet0/24`'),
      );
      final output = DhcpTroubleshooter.read('''
Troubleshoot DHCP on VLAN 20
SW1#show interfaces trunk
Port        Vlans allowed on trunk
Fa0/24      10
Gi0/1       10-25

Port        Vlans allowed and active in management domain
Fa0/24      10
''')!;
      expect(output.reviewPaste(), contains('VLAN 20 is excluded on `Fa0/24`'));
      expect(output.reviewPaste(), contains('VLAN 20 is allowed on `Gi0/1`'));
    },
  );

  test(
    'recognizes a reported lease without mixing adapters or static addresses',
    () {
      const output = r'''
Troubleshoot DHCP on VLAN 20
C:\>ipconfig /all

Ethernet adapter Ethernet:
   DHCP Enabled. . . . . . . . . . . : Yes
   IPv4 Address. . . . . . . . . . . : 192.168.20.42(Preferred)
   DHCP Server . . . . . . . . . . . : 10.0.0.2
''';
      final result = DhcpTroubleshooter.read(output)!.reviewPaste();
      expect(result, contains('DHCP lease reported by the client'));
      expect(result, contains('`192.168.20.42`'));
      expect(result, contains('`10.0.0.2`'));
      expect(
        DhcpTroubleshooter.read(
          output.replaceFirst(': Yes', ': No'),
        )!.reviewPaste(),
        isNot(contains('DHCP lease reported by the client')),
      );
    },
  );

  test('L2-only topology reports missing router/DHCP server upfront', () {
    final l2Only = LabEvidence.fromAudit({
      'artifactHash': 'dc2d5b8334da2465e0fd9ed015437730',
      'inventoryComplete': true,
      'devices': [
        {
          'name': 'SW1',
          'type': 'Switch',
          'configObserved': true,
          'config': 'hostname SW1\n!',
        },
        {
          'name': 'SW2',
          'type': 'Switch',
          'configObserved': true,
          'config': 'hostname SW2\n!',
        },
        {'name': 'PC-STAFF-1', 'type': 'Pc', 'interfaces': []},
        {'name': 'PC-GUEST-1', 'type': 'Pc', 'interfaces': []},
      ],
      'links': [
        {
          'a': 'SW1',
          'aIf': 'FastEthernet0/24',
          'b': 'SW2',
          'bIf': 'FastEthernet0/24',
        },
      ],
    });
    final reply = const DhcpTroubleshooter(null).review(
      l2Only,
      fileName: 'labs-campus-vlan-build-topology.pkt',
      readAt: '2026-12-03T00:38:59Z',
    );
    expect(reply, contains('No DHCP server or Layer-3 gateway found'));
    expect(reply, contains('2 switches, 2 hosts'));
    expect(reply, isNot(contains('Which VLAN is affected?')));
  });
}
