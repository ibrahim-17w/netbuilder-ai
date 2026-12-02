part of 'graded_lab_catalog.dart';

/// Original English-language troubleshooting starters with fixed equipment.
class FieldLabScenario {
  final GradedLab lab;
  final NetworkIntent topology;
  final Map<String, String> correctedConfigs;
  final String faultyDevice;
  final String faultyLine;
  final String replacement;

  const FieldLabScenario({
    required this.lab,
    required this.topology,
    required this.correctedConfigs,
    required this.faultyDevice,
    required this.faultyLine,
    this.replacement = '',
  });

  static FieldLabScenario? byId(String id) =>
      all.where((scenario) => scenario.lab.id == id).firstOrNull;

  Map<String, String> configs({required bool repaired}) => {
    ...correctedConfigs,
    if (!repaired)
      faultyDevice: correctedConfigs[faultyDevice]!.replaceFirst(
        faultyLine,
        replacement,
      ),
  };

  static const _edge = NetworkIntent(
    projectName: 'edge-troubleshooting',
    nodes: [
      NetNode(name: 'EDGE', type: 'router', model: '2911'),
      NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
      NetNode(name: 'PC1', type: 'pc'),
      NetNode(name: 'PC2', type: 'pc'),
      NetNode(name: 'WEB1', type: 'server'),
    ],
    links: [
      NetLink(a: 'EDGE', aIf: 'g0/0', b: 'SW1', bIf: 'f0/24'),
      NetLink(a: 'SW1', aIf: 'f0/1', b: 'PC1', bIf: 'f0'),
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC2', bIf: 'f0'),
      NetLink(a: 'EDGE', aIf: 'g0/1', b: 'WEB1', bIf: 'f0'),
    ],
    addressing: [
      InterfaceAddr(node: 'EDGE', iface: 'g0/0', ipCidr: '192.0.2.1/24'),
      InterfaceAddr(node: 'EDGE', iface: 'g0/1', ipCidr: '198.51.100.1/24'),
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.0.2.10/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.0.2.20/24'),
      InterfaceAddr(node: 'WEB1', iface: 'f0', ipCidr: '198.51.100.10/24'),
    ],
  );

  static const _switches = NetworkIntent(
    projectName: 'lacp-troubleshooting',
    nodes: [
      NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
      NetNode(name: 'SW2', type: 'switch', model: '2960-24TT'),
      NetNode(name: 'PC1', type: 'pc'),
      NetNode(name: 'PC2', type: 'pc'),
    ],
    links: [
      NetLink(a: 'SW1', aIf: 'f0/23', b: 'SW2', bIf: 'f0/23'),
      NetLink(a: 'SW1', aIf: 'f0/24', b: 'SW2', bIf: 'f0/24'),
      NetLink(a: 'SW1', aIf: 'f0/1', b: 'PC1', bIf: 'f0'),
      NetLink(a: 'SW2', aIf: 'f0/1', b: 'PC2', bIf: 'f0'),
    ],
    addressing: [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.0.2.10/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.0.2.20/24'),
    ],
  );

  static const _natConfig = '''
hostname EDGE
!
interface GigabitEthernet0/0
 ip address 192.0.2.1 255.255.255.0
 ip nat inside
 no shutdown
 exit
!
interface GigabitEthernet0/1
 ip address 198.51.100.1 255.255.255.0
 ip nat outside
 no shutdown
 exit
!
access-list 1 permit 192.0.2.0 0.0.0.255
ip nat inside source list 1 interface GigabitEthernet0/1 overload
end
''';

  static const _aclConfig = '''
hostname EDGE
!
interface GigabitEthernet0/0
 ip address 192.0.2.1 255.255.255.0
 ip access-group 110 in
 no shutdown
 exit
!
interface GigabitEthernet0/1
 ip address 198.51.100.1 255.255.255.0
 no shutdown
 exit
!
access-list 110 permit icmp host 192.0.2.10 host 198.51.100.10
access-list 110 deny icmp 192.0.2.0 0.0.0.255 host 198.51.100.10
access-list 110 permit ip any any
end
''';

  static String _lacpConfig(String name, String mode) =>
      '''
hostname $name
!
interface FastEthernet0/23
 switchport mode access
 speed 100
 duplex full
 channel-group 1 mode $mode
 no shutdown
 exit
!
interface FastEthernet0/24
 switchport mode access
 speed 100
 duplex full
 channel-group 1 mode $mode
 no shutdown
 exit
!
interface Port-channel1
 switchport mode access
 exit
end
''';

  static final all = <FieldLabScenario>[
    FieldLabScenario(
      lab: _assignment(
        id: 'labs-pat-repair',
        title: 'Restore interface PAT',
        brief:
            'Inside PC1 must use EDGE’s outside interface address to '
            'reach WEB1. Keep the existing addresses and access list. '
            'Use GigabitEthernet0/0 as inside and GigabitEthernet0/1 as outside.',
        check:
            'From PC1 ping WEB1, then check show ip nat translations and '
            'show ip nat statistics on EDGE for an active translation.',
        objectives: [
          _saved(
            'pat-inside',
            'Inside interface role',
            25,
            'EDGE',
            'GigabitEthernet0/0',
            ['ip nat inside'],
          ),
          _saved(
            'pat-outside',
            'Outside interface role',
            25,
            'EDGE',
            'GigabitEthernet0/1',
            ['ip nat outside'],
          ),
          _saved('pat-acl', 'Inside subnet match', 25, 'EDGE', null, [
            'access-list 1 permit 192.0.2.0 0.0.0.255',
          ], prefix: 'access-list 1 '),
          _saved(
            'pat-overload',
            'Overload on outside interface',
            25,
            'EDGE',
            null,
            [
              'ip nat inside source list 1 interface GigabitEthernet0/1 overload',
            ],
          ),
        ],
      ),
      topology: _edge,
      correctedConfigs: const {'EDGE': _natConfig},
      faultyDevice: 'EDGE',
      faultyLine: ' ip nat outside\n',
    ),
    FieldLabScenario(
      lab: _assignment(
        id: 'labs-acl-repair',
        title: 'Repair ACL direction',
        brief:
            'ACL 110 permits PC1 to ping WEB1, denies other insiders the '
            'same ICMP path, and permits other IP traffic. Keep the policy in '
            'that order and apply it inbound on EDGE GigabitEthernet0/0.',
        check:
            'Run show ip interface GigabitEthernet0/0 and show access-lists '
            '110. Test PC1 and another inside source separately in Packet Tracer.',
        objectives: [
          _saved(
            'acl-order',
            'ACL 110 policy and order',
            50,
            'EDGE',
            null,
            [
              'access-list 110 permit icmp host 192.0.2.10 host 198.51.100.10',
              'access-list 110 deny icmp 192.0.2.0 0.0.0.255 host 198.51.100.10',
              'access-list 110 permit ip any any',
            ],
            prefix: 'access-list 110 ',
          ),
          _saved(
            'acl-binding',
            'Inbound binding on inside interface',
            50,
            'EDGE',
            'GigabitEthernet0/0',
            ['ip access-group 110 in'],
          ),
        ],
      ),
      topology: _edge,
      correctedConfigs: const {'EDGE': _aclConfig},
      faultyDevice: 'EDGE',
      faultyLine: ' ip access-group 110 in',
      replacement: ' ip access-group 110 out',
    ),
    FieldLabScenario(
      lab: _assignment(
        id: 'labs-lacp-repair',
        title: 'Restore a missing LACP member',
        brief:
            'Bundle FastEthernet0/23 and FastEthernet0/24 into channel group '
            '1 on both switches. Keep SW1 active and SW2 passive, with both '
            'member ports set to 100 Mb/s full duplex.',
        check:
            'Run show etherchannel summary at both ends. Both member ports '
            'should be bundled and the port-channel should be in use.',
        objectives: [
          for (final (device, mode) in [('SW1', 'active'), ('SW2', 'passive')])
            for (final port in [23, 24])
              _saved(
                'lacp-$device-$port',
                '$device Fa0/$port membership',
                25,
                device,
                'FastEthernet0/$port',
                ['speed 100', 'duplex full', 'channel-group 1 mode $mode'],
              ),
        ],
      ),
      topology: _switches,
      correctedConfigs: {
        'SW1': _lacpConfig('SW1', 'active'),
        'SW2': _lacpConfig('SW2', 'passive'),
      },
      faultyDevice: 'SW2',
      faultyLine:
          'interface FastEthernet0/24\n switchport mode access\n'
          ' speed 100\n duplex full\n'
          ' channel-group 1 mode passive',
      replacement:
          'interface FastEthernet0/24\n switchport mode access\n'
          ' speed 100\n duplex full',
    ),
  ];

  static LabObjective _saved(
    String id,
    String title,
    int points,
    String device,
    String? interface,
    List<String> commands, {
    String? prefix,
  }) => LabObjective(
    id: id,
    title: title,
    titleAr: title,
    points: points,
    type: LabRequirementType.savedCommands,
    params: {
      'device': device,
      'interface': ?interface,
      'commands': commands,
      'prefix': ?prefix,
    },
    expected: title,
    expectedAr: title,
    lookHere: 'Review the saved configuration on $device.',
    lookHereAr: 'Review the saved configuration on $device.',
  );

  static GradedLab _assignment({
    required String id,
    required String title,
    required String brief,
    required String check,
    required List<LabObjective> objectives,
  }) => GradedLab(
    id: id,
    title: title,
    titleAr: title,
    level: 'CCNA',
    levelAr: 'CCNA',
    estimate: '15 min',
    summary: 'Troubleshoot a fault in a supplied Packet Tracer starter.',
    summaryAr: 'Troubleshoot a fault in a supplied Packet Tracer starter.',
    briefEn: brief,
    briefAr: brief,
    outcomesEn: [for (final objective in objectives) objective.title],
    outcomesAr: [for (final objective in objectives) objective.title],
    flexibleEn: [check],
    flexibleAr: [check],
    notGradedEn: const ['Traffic and protocol state in Packet Tracer.'],
    notGradedAr: const ['Traffic and protocol state in Packet Tracer.'],
    objectives: objectives,
    rubricVersion: 1,
  );
}
