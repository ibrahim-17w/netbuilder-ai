import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/labs/lab_authoring_service.dart';
import 'package:net_builder/services/labs/lab_grading.dart';

/// The small target plan from the brief: 1 router (Gi0/0 addressed),
/// 1 switch, 2 PCs, VLANs 10 and 20, OSPF, SSH on, and a DHCP server.
NetworkIntent branchPlan() => NetworkIntent(
  projectName: 'branch-lab',
  routing: 'ospf',
  vlans: const [10, 20],
  nodes: const [
    NetNode(name: 'R1', type: 'router'),
    NetNode(name: 'SW1', type: 'switch'),
    NetNode(name: 'PC1', type: 'pc'),
    NetNode(name: 'PC2', type: 'pc'),
    NetNode(name: 'SRV1', type: 'server', services: ['dhcp']),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'f0/24'),
    NetLink(a: 'SW1', aIf: 'f0/1', b: 'PC1', bIf: 'f0'),
    NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC2', bIf: 'f0'),
    NetLink(a: 'SW1', aIf: 'f0/3', b: 'SRV1', bIf: 'f0'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.10.1/24'),
    InterfaceAddr(node: 'SRV1', iface: 'f0', ipCidr: '192.168.10.2/24'),
  ],
  security: const SecurityIntent(ssh: true),
);

List<LabObjective> ofType(AuthoredLab lab, LabRequirementType type) =>
    lab.objectives.where((objective) => objective.type == type).toList();

void main() {
  group('authoring from a full target plan', () {
    final plan = branchPlan();
    final lab = LabAuthoringService.author(plan);

    test('keeps the target plan and defaults the title to its name', () {
      expect(lab.targetPlan, same(plan));
      expect(lab.title, 'branch-lab');
      expect(LabAuthoringService.author(plan, title: 'My lab').title, 'My lab');
    });

    test('devicesOfType objectives cover every planned type', () {
      final devices = ofType(lab, LabRequirementType.devicesOfType);
      expect(devices, hasLength(4));
      expect(devices.map((o) => o.params['type']), [
        'router',
        'switch',
        'pc',
        'server',
      ]);
      expect(devices.map((o) => o.params['minimum']), [1, 1, 2, 1]);
    });

    test('vlanDefined objectives cover VLANs 10 and 20', () {
      final vlans = ofType(lab, LabRequirementType.vlanDefined);
      expect(vlans.map((o) => o.params['vlan']), [10, 20]);
      // One switch in the plan, so the VLAN must exist on one switch.
      expect(vlans.every((o) => o.params['minimum'] == 1), isTrue);
    });

    test('interfaceAddress covers the addressed router interface only', () {
      final addresses = ofType(lab, LabRequirementType.interfaceAddress);
      expect(addresses, hasLength(1));
      final objective = addresses.single;
      expect(objective.params['address'], '192.168.10.1/24');
      expect(objective.params['deviceType'], 'router');
      expect(objective.params['node'], 'R1');
      expect(objective.params['iface'], 'Gi0/0');
      // The server's own address is not a router interface.
      expect(objective.params['address'], isNot('192.168.10.2/24'));
    });

    test(
      'OSPF, SSH and DHCP objectives are present with plan-derived params',
      () {
        final ospf = ofType(lab, LabRequirementType.ospfAllInArea);
        expect(ospf, hasLength(1));
        expect(ospf.single.params['area'], 0);

        expect(ofType(lab, LabRequirementType.sshConfigured), hasLength(1));
        expect(ofType(lab, LabRequirementType.portSecurity), isEmpty);

        final dhcp = ofType(lab, LabRequirementType.dhcpPool);
        expect(dhcp, hasLength(1));
        expect(dhcp.single.params['subnet'], '192.168.10.0/24');
        expect(dhcp.single.params['gateway'], '192.168.10.1');
        expect(dhcp.single.params['serverAddress'], '192.168.10.2');
      },
    );

    test('points sum to objectives times pointsPerObjective', () {
      expect(lab.totalPoints, lab.objectives.length * 10);
      expect(
        lab.objectives.fold(0, (sum, o) => sum + o.points),
        lab.objectives.length * 10,
      );

      final cheap = LabAuthoringService.author(plan, pointsPerObjective: 5);
      expect(cheap.objectives.length, lab.objectives.length);
      expect(cheap.totalPoints, cheap.objectives.length * 5);
      expect(cheap.objectives.every((o) => o.points == 5), isTrue);
    });

    test('ids are stable and ordered devices, vlans, addressing, routing, '
        'security, services', () {
      expect(lab.objectives.map((o) => o.id).toList(), [
        for (var i = 1; i <= lab.objectives.length; i++) 'authored-$i',
      ]);
      int indexOf(LabRequirementType type) =>
          lab.objectives.indexWhere((o) => o.type == type);
      expect(indexOf(LabRequirementType.devicesOfType), 0);
      expect(
        indexOf(LabRequirementType.vlanDefined),
        greaterThan(indexOf(LabRequirementType.devicesOfType)),
      );
      expect(
        indexOf(LabRequirementType.interfaceAddress),
        greaterThan(indexOf(LabRequirementType.vlanDefined)),
      );
      expect(
        indexOf(LabRequirementType.ospfAllInArea),
        greaterThan(indexOf(LabRequirementType.interfaceAddress)),
      );
      expect(
        indexOf(LabRequirementType.sshConfigured),
        greaterThan(indexOf(LabRequirementType.ospfAllInArea)),
      );
      expect(
        indexOf(LabRequirementType.dhcpPool),
        greaterThan(indexOf(LabRequirementType.sshConfigured)),
      );
    });

    test('every objective carries English and Arabic rubric text', () {
      for (final objective in lab.objectives) {
        expect(objective.title, isNotEmpty, reason: objective.id);
        expect(objective.expected, isNotEmpty, reason: objective.id);
        expect(objective.lookHere, isNotEmpty, reason: objective.id);
        expect(objective.titleAr, isNotEmpty, reason: objective.id);
        expect(objective.expectedAr, isNotEmpty, reason: objective.id);
        expect(objective.lookHereAr, isNotEmpty, reason: objective.id);
      }
    });

    test('instructions are a numbered brief mentioning the devices', () {
      expect(lab.instructions, contains('Build the topology below'));
      expect(lab.instructions.toLowerCase(), contains('1 router'));
      expect(lab.instructions.toLowerCase(), contains('1 switch'));
      expect(lab.instructions.toLowerCase(), contains('2 pcs'));
      expect(lab.instructions.toLowerCase(), contains('1 server'));
      expect(lab.instructions, contains('1. '));
      expect(lab.instructions, contains('${lab.objectives.length}. '));
      expect(lab.instructions, contains('OSPF'));
      expect(lab.instructions, contains('SSH'));
      expect(lab.instructions, contains('DHCP'));
    });
  });

  test('an empty plan authors no objectives and explains itself', () {
    final lab = LabAuthoringService.author(
      const NetworkIntent(projectName: 'empty'),
    );
    expect(lab.objectives, isEmpty);
    expect(lab.totalPoints, 0);
    expect(lab.instructions.toLowerCase(), contains('no devices'));
  });

  test(
    'a flat plan emits no VLAN, routing, security or service objectives',
    () {
      final lab = LabAuthoringService.author(
        const NetworkIntent(
          projectName: 'flat',
          nodes: [
            NetNode(name: 'SW1', type: 'switch'),
            NetNode(name: 'PC1', type: 'pc'),
          ],
        ),
      );
      expect(ofType(lab, LabRequirementType.devicesOfType), hasLength(2));
      expect(lab.objectives, hasLength(2));
      expect(ofType(lab, LabRequirementType.vlanDefined), isEmpty);
      expect(ofType(lab, LabRequirementType.ospfAllInArea), isEmpty);
      expect(ofType(lab, LabRequirementType.interfaceAddress), isEmpty);
      expect(ofType(lab, LabRequirementType.sshConfigured), isEmpty);
      expect(ofType(lab, LabRequirementType.portSecurity), isEmpty);
      expect(ofType(lab, LabRequirementType.dhcpPool), isEmpty);
    },
  );

  test('port security is emitted only when the plan requests it', () {
    final lab = LabAuthoringService.author(
      const NetworkIntent(
        projectName: 'hardened',
        nodes: [NetNode(name: 'SW1', type: 'switch')],
        security: SecurityIntent(portSecurity: true),
      ),
    );
    expect(ofType(lab, LabRequirementType.portSecurity), hasLength(1));
    expect(ofType(lab, LabRequirementType.sshConfigured), isEmpty);
  });

  test('a VLAN on a two-switch plan must exist on both switches', () {
    final lab = LabAuthoringService.author(
      const NetworkIntent(
        projectName: 'two-switch',
        vlans: [10],
        nodes: [
          NetNode(name: 'SW1', type: 'switch'),
          NetNode(name: 'SW2', type: 'switch'),
        ],
      ),
    );
    final vlans = ofType(lab, LabRequirementType.vlanDefined);
    expect(vlans, hasLength(1));
    expect(vlans.single.params['minimum'], 2);
  });

  test('a DHCP server without its own address still yields a pool objective '
      'from the router subnet', () {
    final lab = LabAuthoringService.author(
      const NetworkIntent(
        projectName: 'dhcp-unaddressed-server',
        nodes: [
          NetNode(name: 'R1', type: 'router'),
          NetNode(name: 'SRV1', type: 'server', services: ['dhcp']),
        ],
        addressing: [
          InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '10.0.0.1/24'),
        ],
      ),
    );
    final dhcp = ofType(lab, LabRequirementType.dhcpPool);
    expect(dhcp, hasLength(1));
    expect(dhcp.single.params['subnet'], '10.0.0.0/24');
    expect(dhcp.single.params['gateway'], '10.0.0.1');
    expect(dhcp.single.params.containsKey('serverAddress'), isFalse);
  });

  test('a DHCP server with no addressing anywhere invents no subnet', () {
    final lab = LabAuthoringService.author(
      const NetworkIntent(
        projectName: 'dhcp-no-addressing',
        nodes: [
          NetNode(name: 'SRV1', type: 'server', services: ['DHCP']),
        ],
      ),
    );
    final dhcp = ofType(lab, LabRequirementType.dhcpPool);
    expect(dhcp, hasLength(1));
    expect(dhcp.single.params['subnet'], '');
    expect(dhcp.single.params.containsKey('gateway'), isFalse);
    expect(dhcp.single.params.containsKey('serverAddress'), isFalse);
  });
}
