import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/request_coverage.dart';
import 'package:net_builder/models/request_requirement.dart';
import 'package:net_builder/services/request_understanding/coverage_checker.dart';

Requirement _requirement(
  String id,
  String subject,
  String property,
  Object? value, {
  RequirementComparator comparator = RequirementComparator.equals,
  RequirementScope? scope,
  QuantityRole quantityRole = QuantityRole.unspecified,
  RequirementPhase phase = RequirementPhase.planning,
}) => Requirement(
  id: id,
  subject: subject,
  property: property,
  value: value,
  comparator: comparator,
  scope: scope ?? RequirementScope.project('P1'),
  quantityRole: quantityRole,
  phase: phase,
);

NetworkIntent _plan({
  String routing = 'static',
  List<int> vlans = const [],
  List<NetNode> nodes = const [
    NetNode(name: 'R1', type: 'router'),
    NetNode(name: 'PC1', type: 'pc'),
    NetNode(name: 'PC2', type: 'pc'),
    NetNode(name: 'SRV1', type: 'server', services: ['dns', 'dhcp']),
  ],
  List<InterfaceAddr> addressing = const [
    InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
    InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.1.11/24'),
    InterfaceAddr(node: 'SRV1', iface: 'f0', ipCidr: '192.168.1.20/24'),
  ],
}) => NetworkIntent(
  projectName: 'coverage',
  nodes: nodes,
  addressing: addressing,
  vlans: vlans,
  routing: routing,
);

void main() {
  test('a device count is measured against the plan', () {
    final report = CoverageChecker.check(
      plan: _plan(),
      target: 'packet-tracer',
      requirements: [
        _requirement('pc-2', 'pc', 'devicecount', 2),
        _requirement('pc-3', 'pc', 'devicecount', 3),
      ],
    );
    expect(report.forRequirement('pc-2')!.planning, PlanningStatus.satisfied);
    expect(report.forRequirement('pc-3')!.planning, PlanningStatus.violated);
    expect(
      report.forRequirement('pc-2')!.delivery,
      DeliveryStatus.notRequested,
      reason: 'a planning-phase requirement asks for no artifact delivery',
    );
  });

  test('artifact-phase requirements stay pending until evidence arrives', () {
    final report = CoverageChecker.check(
      plan: _plan(),
      target: 'packet-tracer',
      requirements: [
        _requirement(
          'pc-2',
          'pc',
          'devicecount',
          2,
          phase: RequirementPhase.artifact,
        ),
      ],
    );
    expect(report.forRequirement('pc-2')!.delivery, DeliveryStatus.pending);
  });

  test('routing is checked against the plan and the router count', () {
    final ospf = CoverageChecker.check(
      plan: _plan(routing: 'ospf'),
      target: 'packet-tracer',
      requirements: [_requirement('routing', 'network', 'routing', 'ospf')],
    );
    expect(ospf.forRequirement('routing')!.planning, PlanningStatus.satisfied);

    final wrong = CoverageChecker.check(
      plan: _plan(routing: 'static'),
      target: 'packet-tracer',
      requirements: [_requirement('routing', 'network', 'routing', 'ospf')],
    );
    expect(wrong.forRequirement('routing')!.planning, PlanningStatus.violated);
  });

  test('service presence and exclusion read the modeled service rules', () {
    final report = CoverageChecker.check(
      plan: _plan(),
      target: 'packet-tracer',
      requirements: [
        _requirement('dns-on', 'dns', 'servicerole', {'enabled': true}),
        _requirement('dns-off', 'dns', 'dnsexcluded', true),
      ],
    );
    expect(report.forRequirement('dns-on')!.planning, PlanningStatus.satisfied);
    expect(report.forRequirement('dns-off')!.planning, PlanningStatus.violated);
  });

  test('VLAN membership compares the complete requested list', () {
    final report = CoverageChecker.check(
      plan: _plan(vlans: [10, 20]),
      target: 'packet-tracer',
      requirements: [
        _requirement('vlans', 'network', 'vlan', [10, 20]),
        _requirement('vlan-30', 'network', 'vlan', [10, 30]),
      ],
    );
    expect(report.forRequirement('vlans')!.planning, PlanningStatus.satisfied);
    expect(report.forRequirement('vlan-30')!.planning, PlanningStatus.violated);
  });

  test('a user load is not device inventory', () {
    final report = CoverageChecker.check(
      plan: _plan(),
      target: 'packet-tracer',
      requirements: [
        _requirement(
          'users',
          'pc',
          'devicecount',
          40,
          quantityRole: QuantityRole.userLoad,
        ),
      ],
    );
    expect(report.forRequirement('users')!.planning, PlanningStatus.unresolved);
    expect(
      report.forRequirement('users')!.explanation,
      contains('not device inventory'),
    );
  });

  test('preservation compares the candidate with the bound base snapshot', () {
    final base = _plan();
    final unchanged = CoverageChecker.check(
      plan: base,
      base: base,
      target: 'packet-tracer',
      requirements: [
        _requirement(
          'keep-addresses',
          'network',
          'addressing',
          true,
          comparator: RequirementComparator.preserve,
        ),
      ],
    );
    expect(
      unchanged.forRequirement('keep-addresses')!.planning,
      PlanningStatus.satisfied,
    );

    final edited = base.copyWith(
      addressing: [
        ...base.addressing,
        const InterfaceAddr(node: 'PC1', iface: 'f1', ipCidr: '10.0.0.5/24'),
      ],
    );
    final changed = CoverageChecker.check(
      plan: edited,
      base: base,
      target: 'packet-tracer',
      requirements: [
        _requirement(
          'keep-addresses',
          'network',
          'addressing',
          true,
          comparator: RequirementComparator.preserve,
        ),
      ],
    );
    expect(
      changed.forRequirement('keep-addresses')!.planning,
      PlanningStatus.violated,
    );
  });

  test('an unmodeled policy is unsupported, not silently satisfied', () {
    final report = CoverageChecker.check(
      plan: _plan(),
      target: 'packet-tracer',
      requirements: [
        _requirement('guests', 'network', 'isolationpolicy', 'guests-staff'),
      ],
    );
    expect(
      report.forRequirement('guests')!.planning,
      PlanningStatus.unsupported,
    );
    expect(report.forRequirement('guests')!.explanation, contains('not proof'));
  });

  test('an uncheckable property stays unresolved and keeps its constraint', () {
    final report = CoverageChecker.check(
      plan: _plan(),
      target: 'packet-tracer',
      requirements: [
        _requirement('mystery', 'network', 'quantum-entanglement', true),
      ],
    );
    final row = report.forRequirement('mystery')!;
    expect(row.planning, PlanningStatus.unresolved);
    expect(row.explanation, contains('not been satisfied or discarded'));
  });

  test('superseded requirements are history, not failures', () {
    final report = CoverageChecker.check(
      plan: _plan(),
      target: 'packet-tracer',
      requirements: [
        Requirement(
          id: 'old',
          subject: 'pc',
          property: 'devicecount',
          value: 99,
          scope: RequirementScope.project('P1'),
          state: RequirementState.superseded,
        ),
      ],
    );
    final row = report.forRequirement('old')!;
    expect(row.planning, PlanningStatus.superseded);
    expect(row.delivery, DeliveryStatus.notRequested);
  });
}
