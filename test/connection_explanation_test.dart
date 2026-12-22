import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/plan_health_review.dart';
import 'topology_reasoner_protocol_test.dart' show lab, walk;

void main() {
  test('missing source gateway names the source host', () {
    final base = lab();
    final verdict = walk(
      base.copyWith(
        addressing: [
          for (final row in base.addressing)
            if (row.node != 'R1' || row.iface != 'Gi0/0') row,
        ],
      ),
    );
    expect(verdict.reachable, isFalse);
    expect(verdict.ladder.last.check, 'Gateway');
    expect(verdict.ladder.last.atDevice, 'PC1');
  });

  test('a missing static route names its owner and inspection command', () {
    final verdict = walk(
      lab().copyWith(
        routingInstances: const [
          RoutingInstanceConfig(
            device: 'R1',
            protocol: 'static',
            staticRoutes: [
              StaticRouteConfig(
                prefix: '172.16.0.0',
                prefixLength: 24,
                nextHop: '10.0.0.2',
              ),
            ],
          ),
        ],
      ),
    );
    expect(verdict.reachable, isFalse);
    expect(verdict.ladder.last.atDevice, 'R1');
    expect(verdict.ladder.last.command, 'show ip route');
  });

  NetworkIntent pair({required bool cabled}) => NetworkIntent(
    projectName: 'Link test',
    nodes: const [
      NetNode(name: 'PC1', type: 'pc'),
      NetNode(name: 'PC2', type: 'pc'),
    ],
    links: [
      if (cabled) const NetLink(a: 'PC1', aIf: 'f0', b: 'PC2', bIf: 'f0'),
    ],
    addressing: const [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.2/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.1.3/24'),
    ],
  );
  for (final cabled in [false, true]) {
    testWidgets(
      'connectivity review explains a ${cabled ? 'working' : 'missing'} link',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: PlanHealthReview(plan: pair(cabled: cabled)),
          ),
        );
        await tester.pumpAndSettle();
        final button = find.text('Explain IPv4 ping');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('PC1 → PC2'), findsOneWidget);
        if (cabled) {
          expect(find.text('Model checks passed'), findsOneWidget);
          expect(find.text('ping 192.168.1.3'), findsOneWidget);
        } else {
          expect(find.text('First failed check: Link'), findsOneWidget);
          expect(find.textContaining('not cabled'), findsOneWidget);
          expect(find.text('Device: PC1'), findsOneWidget);
        }
      },
    );
  }
}
