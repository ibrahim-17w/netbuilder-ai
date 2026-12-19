import 'package:flutter/material.dart' show Size;
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/config_drift_service.dart';
import 'package:net_builder/services/context_budget.dart';
import 'package:net_builder/services/design_quality_service.dart';
import 'package:net_builder/services/design_review.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

/// Coarse budgets, not micro-benchmarks: generous enough to never flake on a
/// loaded CI machine, tight enough to catch an order-of-magnitude regression.
/// The measured numbers are printed so a real slowdown is visible in the log.
void main() {
  test('planning a brief stays interactive', () {
    const brief =
        '2 routers, 4 switches, 20 PCs, 2 servers with OSPF and VLAN 10, 20';
    final watch = Stopwatch()..start();
    for (var i = 0; i < 40; i++) {
      NetworkIntent.parseSimple('bench', brief);
    }
    watch.stop();
    // ignore: avoid_print
    print(
      'parseSimple x40: ${watch.elapsedMilliseconds}ms '
      '(${watch.elapsedMilliseconds / 40}ms each)',
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 40)));
  });

  test('laying out a large lab stays interactive', () {
    final intent = NetworkIntent(
      projectName: 'bench',
      nodes: [
        for (var i = 0; i < 500; i++)
          NetNode(name: 'D$i', type: i % 7 == 0 ? 'router' : 'pc'),
      ],
    );
    final watch = Stopwatch()..start();
    final positions = layoutPlan(intent, const Size(1200, 800));
    watch.stop();
    // ignore: avoid_print
    print(
      'layoutPlan 500 devices: ${watch.elapsedMilliseconds}ms, '
      '${positions.length} placed',
    );
    expect(positions, hasLength(500));
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('budgeting a long conversation stays fast', () {
    final history = [
      for (var i = 0; i < 400; i++)
        ChatMessage(
          role: i.isEven ? 'user' : 'model',
          text: 'turn $i ${'word ' * 120}',
        ),
    ];
    final watch = Stopwatch()..start();
    final plan = ContextBudget.plan(
      history: history,
      systemContext: 'you are a network engineer',
      pendingText: 'what did we decide?',
      budgetTokens: 32000,
    );
    watch.stop();
    // ignore: avoid_print
    print(
      'context plan 400 turns: ${watch.elapsedMilliseconds}ms, '
      '${plan.recentTurns.length} kept, ${plan.turnsSummarized} summarized',
    );
    expect(plan.recentTurns, isNotEmpty);
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
  });

  test('reviewing and scoring a 150-device design stays interactive', () {
    final nodes = [
      for (var i = 0; i < 150; i++)
        NetNode(name: 'D$i', type: i % 3 == 0 ? 'router' : 'switch'),
    ];
    final links = [
      for (var i = 0; i < 150; i++)
        NetLink(a: 'D$i', aIf: 'g0/0', b: 'D${(i + 1) % 150}', bIf: 'g0/1'),
    ];
    final plan = NetworkIntent(
      projectName: 'bench-review',
      nodes: nodes,
      links: links,
      vlans: const [10, 20, 30],
      routing: 'ospf',
    );
    final watch = Stopwatch()..start();
    final review = DesignReviewer.review(plan);
    final quality = DesignQualityService.analyze(plan);
    watch.stop();
    // ignore: avoid_print
    print(
      'review + quality 150 devices: ${watch.elapsedMilliseconds}ms, '
      'score ${review.score}, ${quality.blastRadius.length} blast rows',
    );
    expect(review.findings, isNotEmpty);
    expect(quality.blastRadius, hasLength(150));
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('comparing a long pasted config stays instant', () {
    const count = 40;
    final plan = NetworkIntent(
      projectName: 'bench-drift',
      nodes: const [NetNode(name: 'R1', type: 'router')],
      addressing: [
        for (var i = 0; i < count; i++)
          InterfaceAddr(
            node: 'R1',
            iface: 'Gi0/$i',
            ipCidr: '10.0.${i ~/ 250}.${i % 250 + 1}/24',
          ),
      ],
      routingInstances: [
        RoutingInstanceConfig(
          device: 'R1',
          protocol: 'static',
          staticRoutes: [
            for (var i = 1; i <= 60; i++)
              StaticRouteConfig(
                prefix: '172.16.$i.0',
                prefixLength: 24,
                nextHop: '10.0.0.1',
              ),
          ],
        ),
      ],
    );
    final config = StringBuffer('hostname R1\n');
    for (var i = 0; i < count; i++) {
      config
        ..writeln('interface GigabitEthernet0/$i')
        ..writeln(' ip address 10.0.${i ~/ 250}.${i % 250 + 1} 255.255.255.0')
        ..writeln('!');
    }
    for (var i = 1; i <= 60; i++) {
      config.writeln('ip route 172.16.$i.0 255.255.255.0 10.0.0.1');
    }
    final watch = Stopwatch()..start();
    final report = ConfigDriftService.compare(
      plan,
      deviceName: 'R1',
      pastedConfig: config.toString(),
    );
    watch.stop();
    // ignore: avoid_print
    print(
      'config drift 40 interfaces + 60 routes: '
      '${watch.elapsedMilliseconds}ms, ${report.driftCount} findings',
    );
    expect(report.inSync, isTrue, reason: report.findings.join('\n'));
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });
}
