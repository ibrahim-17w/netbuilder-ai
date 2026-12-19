// Pins the typed-configuration design review checks, their auto-fixes, and
// the faster blast-radius maths on large plans.
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/design_quality_service.dart';
import 'package:net_builder/services/design_review.dart';

NetworkIntent lab() => const NetworkIntent(
  projectName: 'typed-review',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'R2', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
    NetNode(name: 'PC2', type: 'pc', model: 'PC-PT'),
  ],
  links: [
    NetLink(a: 'PC1', aIf: 'f0', b: 'SW1', bIf: 'Fa0/2'),
    NetLink(a: 'SW1', aIf: 'Fa0/1', b: 'R1', bIf: 'Gi0/0'),
    NetLink(a: 'R1', aIf: 'Gi0/1', b: 'R2', bIf: 'Gi0/1'),
    NetLink(a: 'R2', aIf: 'Gi0/0', b: 'PC2', bIf: 'f0'),
  ],
  addressing: [
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.0.0.1/30'),
    InterfaceAddr(node: 'R2', iface: 'Gi0/1', ipCidr: '10.0.0.2/30'),
    InterfaceAddr(node: 'R2', iface: 'Gi0/0', ipCidr: '192.168.2.1/24'),
    InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.2.10/24'),
  ],
  routing: 'static',
  vlans: [10],
);

DesignFinding? findingWithCode(DesignReview review, String prefix) {
  for (final f in review.findings) {
    if (f.code?.startsWith(prefix) ?? false) return f;
  }
  return null;
}

void main() {
  test('shutdown on a cabled interface is a fault and the fix clears it', () {
    final plan = lab().copyWith(
      interfaces: const [
        InterfaceConfig(device: 'R1', iface: 'Gi0/1', shutdown: true),
      ],
    );
    final review = DesignReviewer.review(plan);
    final finding = findingWithCode(review, 'shutdown:');
    expect(finding, isNotNull);
    expect(finding!.severity, DesignSeverity.fault);
    expect(finding.message, contains('R1 Gi0/1'));

    final fixed = DesignReviewer.applyFix(plan, finding);
    expect(fixed, isNotNull);
    expect(
      findingWithCode(DesignReviewer.review(fixed!.plan), 'shutdown:'),
      isNull,
    );
    expect(fixed.summary, contains('Removed shutdown'));
  });

  test('an access VLAN missing from plan.vlans is flagged and added', () {
    final plan = lab().copyWith(
      interfaces: const [
        InterfaceConfig(
          device: 'SW1',
          iface: 'Fa0/2',
          mode: 'access',
          accessVlan: 30,
        ),
      ],
    );
    final review = DesignReviewer.review(plan);
    final finding = findingWithCode(review, 'vlan-missing:');
    expect(finding, isNotNull);
    expect(finding!.message, contains('VLAN 30'));

    final fixed = DesignReviewer.applyFix(plan, finding)!;
    expect(fixed.plan.vlans, contains(30));
    expect(
      findingWithCode(DesignReviewer.review(fixed.plan), 'vlan-missing:'),
      isNull,
    );
  });

  test(
    'a trunk that omits an access VLAN is a fault and the fix allows it',
    () {
      final plan = lab().copyWith(
        vlans: [10, 20],
        interfaces: const [
          InterfaceConfig(
            device: 'SW1',
            iface: 'Fa0/2',
            mode: 'access',
            accessVlan: 10,
          ),
          InterfaceConfig(
            device: 'SW1',
            iface: 'Fa0/1',
            mode: 'trunk',
            trunkAllowedVlans: [20],
          ),
        ],
      );
      final review = DesignReviewer.review(plan);
      final finding = findingWithCode(review, 'trunk-add:');
      expect(finding, isNotNull);
      expect(finding!.fix, contains('allowed vlan add 10'));

      final fixed = DesignReviewer.applyFix(plan, finding)!;
      final sw1 = fixed.plan.interfaceConfigFor('SW1', 'Fa0/1')!;
      expect(sw1.trunkAllowedVlans, [10, 20]);
      expect(
        findingWithCode(DesignReviewer.review(fixed.plan), 'trunk-add:'),
        isNull,
      );
    },
  );

  test('a native VLAN mismatch is a fault and the fix aligns both ends', () {
    final plan = lab().copyWith(
      interfaces: const [
        InterfaceConfig(
          device: 'SW1',
          iface: 'Fa0/1',
          mode: 'trunk',
          nativeVlan: 1,
        ),
        InterfaceConfig(
          device: 'R1',
          iface: 'Gi0/0',
          mode: 'trunk',
          nativeVlan: 99,
        ),
      ],
    );
    final review = DesignReviewer.review(plan);
    final finding = findingWithCode(review, 'native:');
    expect(finding, isNotNull);
    expect(finding!.message, contains('native VLAN mismatch'));

    final fixed = DesignReviewer.applyFix(plan, finding)!;
    expect(fixed.plan.interfaceConfigFor('SW1', 'Fa0/1')!.nativeVlan, 1);
    expect(fixed.plan.interfaceConfigFor('R1', 'Gi0/0')!.nativeVlan, 1);
    expect(
      findingWithCode(DesignReviewer.review(fixed.plan), 'native:'),
      isNull,
    );
  });

  test('a static router missing a remote subnet is flagged and fixed', () {
    final plan = lab().copyWith(
      routingInstances: const [
        RoutingInstanceConfig(
          device: 'R1',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(
              prefix: '192.168.2.0',
              prefixLength: 24,
              nextHop: '10.0.0.2',
            ),
          ],
        ),
        RoutingInstanceConfig(
          device: 'R2',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(
              prefix: '172.16.0.0',
              prefixLength: 16,
              nextHop: '10.0.0.1',
            ),
          ],
        ),
      ],
    );
    final review = DesignReviewer.review(plan);
    final finding = findingWithCode(review, 'route-add:');
    expect(finding, isNotNull);
    expect(finding!.message, contains('R2'));
    expect(
      finding.fix,
      contains('ip route 192.168.1.0 255.255.255.0 10.0.0.1'),
    );

    final fixed = DesignReviewer.applyFix(plan, finding)!;
    final r2 = fixed.plan.routingInstanceFor('R2')!;
    expect(r2.staticRoutes.any((r) => r.prefix == '192.168.1.0'), isTrue);
    expect(
      findingWithCode(DesignReviewer.review(fixed.plan), 'route-add:'),
      isNull,
    );
  });

  test('DHCP-configured hosts without a DHCP service get a gap', () {
    final base = lab();
    final plan = base.copyWith(
      nodes: [
        for (final n in base.nodes)
          if (n.name == 'PC1')
            const NetNode(
              name: 'PC1',
              type: 'pc',
              model: 'PC-PT',
              serviceRules: {
                'addressing': {'mode': 'dhcp'},
              },
            )
          else
            n,
      ],
    );
    final review = DesignReviewer.review(plan);
    expect(
      review.findings.any(
        (f) =>
            f.area == 'services' &&
            f.severity == DesignSeverity.gap &&
            f.message.contains('obtain an address by DHCP'),
      ),
      isTrue,
    );
  });

  test('typed HSRP, NAT and ACL configurations show up as strengths', () {
    final plan = lab().copyWith(
      interfaces: const [
        InterfaceConfig(
          device: 'R1',
          iface: 'Gi0/0',
          standbyGroup: 1,
          standbyVirtualIp: '192.168.1.254',
          natSide: 'inside',
          aclIn: 'EDGE',
        ),
      ],
      accessLists: const [
        AccessListConfig(device: 'R1', name: 'EDGE', extended: true),
      ],
    );
    final review = DesignReviewer.review(plan);
    expect(review.strengths.join(' '), contains('HSRP'));
    expect(review.strengths.join(' '), contains('NAT'));
    expect(review.strengths.join(' '), contains('Access lists'));
  });

  test('blast radius on a long chain is exact and fast', () {
    const count = 1200;
    final nodes = [
      for (var i = 0; i < count; i++)
        NetNode(name: 'N$i', type: i == 0 ? 'router' : 'pc', model: 'PC-PT'),
    ];
    final links = [
      for (var i = 0; i < count - 1; i++)
        NetLink(a: 'N$i', aIf: 'f0', b: 'N${i + 1}', bIf: 'f1'),
    ];
    final plan = NetworkIntent(
      projectName: 'chain',
      nodes: nodes,
      links: links,
    );
    // Warm up the JIT, then take the best of three runs.
    DesignQualityService.analyze(plan);
    var best = Duration(days: 1);
    DesignQualityReport? report;
    for (var i = 0; i < 3; i++) {
      final sw = Stopwatch()..start();
      report = DesignQualityService.analyze(plan);
      sw.stop();
      if (sw.elapsed < best) best = sw.elapsed;
    }
    final middle = report!.blastRadius.firstWhere(
      (e) => e.removedDevice == 'N600',
    );
    // Removing N600 leaves 600 devices on one side and 599 on the other.
    expect(middle.disconnectedDevices, 599);
    const survivors = count - 1;
    expect(
      middle.unreachablePairs,
      survivors * (survivors - 1) ~/ 2 - 600 * 599 ~/ 2 - 599 * 598 ~/ 2,
    );
    expect(
      best.inMilliseconds,
      lessThan(250),
      reason: 'blast radius should be linear, not per-device BFS',
    );
  });
}
