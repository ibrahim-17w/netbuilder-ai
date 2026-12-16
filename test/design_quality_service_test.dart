// Pins the design-quality graph maths: who is a single point of failure,
// what removing each device does to the rest, how full ports/subnets are,
// and what the bill of materials contains. Plans are built inline, the
// way the rest of the suite builds them.
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/design_quality_service.dart';

NetworkIntent _linePlan() => const NetworkIntent(
  projectName: 'line',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: [
    NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/1'),
    NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC1', bIf: 'f0'),
  ],
);

NetworkIntent _ringPlan() => const NetworkIntent(
  projectName: 'ring',
  nodes: [
    NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'SW2', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'SW3', type: 'switch', model: '2960-24TT'),
  ],
  links: [
    NetLink(a: 'SW1', aIf: 'f0/1', b: 'SW2', bIf: 'f0/1'),
    NetLink(a: 'SW2', aIf: 'f0/2', b: 'SW3', bIf: 'f0/1'),
    NetLink(a: 'SW3', aIf: 'f0/2', b: 'SW1', bIf: 'f0/2'),
  ],
);

BlastRadiusEntry _blastFor(DesignQualityReport report, String device) =>
    report.blastRadius.firstWhere((e) => e.removedDevice == device);

CapacityLine _capacityFor(DesignQualityReport report, String subject) =>
    report.capacity.firstWhere((l) => l.subject == subject);

void main() {
  group('single points of failure and blast radius', () {
    test('in a line R1-SW1-PC1, SW1 is the single point of failure', () {
      final report = DesignQualityService.analyze(_linePlan());

      expect(report.singlePointsOfFailure, contains('SW1'));
      expect(report.singlePointsOfFailure, isNot(contains('R1')));
      expect(report.singlePointsOfFailure, isNot(contains('PC1')));

      final sw1 = _blastFor(report, 'SW1');
      expect(sw1.disconnectedDevices, greaterThanOrEqualTo(1));
      expect(sw1.unreachablePairs, greaterThanOrEqualTo(1));

      // Removing a leaf device disconnects nobody else.
      expect(_blastFor(report, 'R1').disconnectedDevices, 0);
      expect(_blastFor(report, 'R1').unreachablePairs, 0);
      expect(_blastFor(report, 'PC1').disconnectedDevices, 0);
      expect(_blastFor(report, 'PC1').unreachablePairs, 0);

      // One entry per device, worst first.
      expect(report.blastRadius, hasLength(3));
      expect(report.blastRadius.first.removedDevice, 'SW1');
    });

    test('in a ring of three switches, no switch is a single point', () {
      final report = DesignQualityService.analyze(_ringPlan());

      expect(report.singlePointsOfFailure, isEmpty);
      expect(report.blastRadius, hasLength(3));
      for (final entry in report.blastRadius) {
        expect(entry.disconnectedDevices, 0, reason: entry.removedDevice);
        expect(entry.unreachablePairs, 0, reason: entry.removedDevice);
      }
      expect(
        report.findings.any((f) => f.contains('No single point of failure')),
        isTrue,
      );
    });

    test('findings are honest about being graph analysis, not proof', () {
      final report = DesignQualityService.analyze(_linePlan());
      expect(report.findings, isNotEmpty);
      final joined = report.findings.join('\n');
      expect(joined, contains('topology-graph'));
      expect(joined, contains('not protocol proof'));
      expect(joined, contains('routing'));
      expect(joined, contains('VLAN'));
      expect(
        report.findings.any(
          (f) => f.contains('SW1') && f.contains('single point of failure'),
        ),
        isTrue,
      );
    });

    test('an already-isolated device is reported, not hidden', () {
      const plan = NetworkIntent(
        projectName: 'stranded',
        nodes: [
          NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
          NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
          NetNode(name: 'PC2', type: 'pc', model: 'PC-PT'),
        ],
        links: [NetLink(a: 'SW1', aIf: 'f0/1', b: 'PC1', bIf: 'f0')],
      );
      final report = DesignQualityService.analyze(plan);
      expect(
        report.findings.any((f) => f.contains('PC2') && f.contains('no cable')),
        isTrue,
      );
      // PC2 was never connected, so removing SW1/PC1 must not be blamed
      // for disconnecting it: only PC1/SW1 can affect each other, and
      // neither is a cut vertex of a two-device group.
      expect(_blastFor(report, 'PC2').disconnectedDevices, 0);
    });
  });

  group('capacity', () {
    test('a /30 subnet with two addressed hosts is fully utilised', () {
      const plan = NetworkIntent(
        projectName: 'wan',
        nodes: [
          NetNode(name: 'R1', type: 'router', model: '2911'),
          NetNode(name: 'R2', type: 'router', model: '2911'),
        ],
        links: [NetLink(a: 'R1', aIf: 's0/0/0', b: 'R2', bIf: 's0/0/0')],
        addressing: [
          InterfaceAddr(node: 'R1', iface: 's0/0/0', ipCidr: '10.0.0.1/30'),
          InterfaceAddr(node: 'R2', iface: 's0/0/0', ipCidr: '10.0.0.2/30'),
        ],
      );
      final report = DesignQualityService.analyze(plan);

      final subnet = _capacityFor(report, '10.0.0.0/30');
      expect(subnet.utilization, closeTo(1.0, 1e-9));
      expect(subnet.detail, contains('2 of 2 usable addresses'));
    });

    test('/31 and /32 subnets are guarded sensibly', () {
      const plan = NetworkIntent(
        projectName: 'guards',
        nodes: [
          NetNode(name: 'R1', type: 'router', model: '2911'),
          NetNode(name: 'R2', type: 'router', model: '2911'),
          NetNode(name: 'SRV1', type: 'server', model: 'Server-PT'),
        ],
        addressing: [
          InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '10.0.0.1/31'),
          InterfaceAddr(node: 'R2', iface: 'g0/0', ipCidr: '10.0.0.0/31'),
          InterfaceAddr(node: 'SRV1', iface: 'f0', ipCidr: '10.9.9.9/32'),
        ],
      );
      final report = DesignQualityService.analyze(plan);

      expect(
        _capacityFor(report, '10.0.0.0/31').utilization,
        closeTo(1.0, 1e-9),
      );
      expect(
        _capacityFor(report, '10.9.9.9/32').utilization,
        closeTo(1.0, 1e-9),
      );
    });

    test('switch and router port utilisation reuses the app capacities', () {
      final report = DesignQualityService.analyze(_linePlan());

      final sw1 = _capacityFor(report, 'SW1');
      expect(
        sw1.utilization,
        closeTo(2 / NetworkIntent.switchPortCapacity('2960-24TT'), 1e-9),
      );
      expect(sw1.detail, contains('24'));

      final r1 = _capacityFor(report, 'R1');
      expect(
        r1.utilization,
        closeTo(1 / NetworkIntent.routerPortCapacity('2911'), 1e-9),
      );
    });

    test('an over-committed subnet reports a ratio above 1, unclamped', () {
      const plan = NetworkIntent(
        projectName: 'over',
        nodes: [NetNode(name: 'R1', type: 'router', model: '2911')],
        addressing: [
          InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '10.0.0.0/30'),
          InterfaceAddr(node: 'R1', iface: 'g0/1', ipCidr: '10.0.0.1/30'),
          InterfaceAddr(node: 'R1', iface: 's0/0/0', ipCidr: '10.0.0.2/30'),
          InterfaceAddr(node: 'R1', iface: 's0/0/1', ipCidr: '10.0.0.3/30'),
        ],
      );
      final report = DesignQualityService.analyze(plan);
      expect(
        _capacityFor(report, '10.0.0.0/30').utilization,
        closeTo(2.0, 1e-9),
      );
    });

    test('malformed addressing rows are skipped, not fatal', () {
      const plan = NetworkIntent(
        projectName: 'broken-rows',
        nodes: [NetNode(name: 'PC1', type: 'pc', model: 'PC-PT')],
        addressing: [
          InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: 'not-an-ip'),
          InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '999.1.1.1/24'),
          InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '10.0.0.1/99'),
        ],
      );
      final report = DesignQualityService.analyze(plan);
      expect(report.capacity, isEmpty);
    });
  });

  group('bill of materials', () {
    test('nodes are grouped and counted by type and model', () {
      const plan = NetworkIntent(
        projectName: 'bom',
        nodes: [
          NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
          NetNode(name: 'PC2', type: 'pc', model: 'PC-PT'),
          NetNode(name: 'LT1', type: 'pc', model: 'Laptop-PT'),
          NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
          NetNode(name: 'SW2', type: 'switch', model: '2960-24TT'),
          NetNode(name: 'R1', type: 'router', model: '2911'),
          NetNode(name: 'SRV1', type: 'server'),
          NetNode(name: 'SRV2', type: 'server'),
        ],
      );
      final report = DesignQualityService.analyze(plan);

      expect(
        report.billOfMaterials,
        contains(const BomLine(type: 'pc', model: 'PC-PT', count: 2)),
      );
      expect(
        report.billOfMaterials,
        contains(const BomLine(type: 'switch', model: '2960-24TT', count: 2)),
      );
      // A missing model groups under null, not under the string "null".
      expect(
        report.billOfMaterials,
        contains(const BomLine(type: 'server', count: 2)),
      );
      expect(
        report.billOfMaterials,
        contains(const BomLine(type: 'pc', model: 'Laptop-PT', count: 1)),
      );

      // Sorted by count descending, then type ascending.
      expect(report.billOfMaterials.first.count, 2);
      final counts = report.billOfMaterials.map((l) => l.count).toList();
      final sortedCounts = [...counts]..sort((a, b) => b.compareTo(a));
      expect(counts, sortedCounts);
      final countTwoTypes = report.billOfMaterials
          .where((l) => l.count == 2)
          .map((l) => l.type)
          .toList();
      expect(countTwoTypes, ['pc', 'server', 'switch']);
    });
  });

  group('degenerate plans never throw', () {
    test('an empty plan returns empty data fields', () {
      const empty = NetworkIntent(projectName: 'empty');
      final report = DesignQualityService.analyze(empty);

      expect(report.singlePointsOfFailure, isEmpty);
      expect(report.blastRadius, isEmpty);
      expect(report.capacity, isEmpty);
      expect(report.billOfMaterials, isEmpty);
      // The scope disclaimer still applies, even with nothing to analyse.
      expect(report.findings.join('\n'), contains('not protocol proof'));
      expect(report.findings.join('\n'), contains('no devices'));
    });

    test('a single-device plan has no single point of failure', () {
      const plan = NetworkIntent(
        projectName: 'solo',
        nodes: [NetNode(name: 'PC1', type: 'pc', model: 'PC-PT')],
      );
      final report = DesignQualityService.analyze(plan);

      expect(report.singlePointsOfFailure, isEmpty);
      expect(
        report.blastRadius,
        equals([
          const BlastRadiusEntry(
            removedDevice: 'PC1',
            disconnectedDevices: 0,
            unreachablePairs: 0,
          ),
        ]),
      );
      expect(
        report.billOfMaterials,
        equals([const BomLine(type: 'pc', model: 'PC-PT', count: 1)]),
      );
    });

    test('links naming unknown devices do not throw', () {
      const plan = NetworkIntent(
        projectName: 'dangling',
        nodes: [NetNode(name: 'PC1', type: 'pc', model: 'PC-PT')],
        links: [NetLink(a: 'PC1', aIf: 'f0', b: 'GHOST', bIf: 'f0')],
      );
      final report = DesignQualityService.analyze(plan);
      expect(report.blastRadius, hasLength(1));
      expect(report.singlePointsOfFailure, isEmpty);
    });
  });
}
