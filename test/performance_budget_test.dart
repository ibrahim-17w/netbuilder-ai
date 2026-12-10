import 'package:flutter/material.dart' show Size;
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/context_budget.dart';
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
}
