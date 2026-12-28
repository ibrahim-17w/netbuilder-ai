import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/hard_plan_feasibility.dart';

void main() {
  String q(int n) =>
      "Draft a fictional Packet Tracer line of three routers connected by serial links. Left site has $n clients, middle 10, right 8, all Ethernet access with one switch at each. Use distinct /30 networks from 10.40.240.0/24, RIPv2 with no auto-summary, and a clock only at each serial DCE endpoint.";
  test('does not block small feasible port bounds', () {
    expect(
      HardPlanFeasibility.serialAccessCapacity(q(6), arabic: false),
      isNull,
    );
  });
  test('shows the exact port demand and preserves serial requirements', () {
    final x = HardPlanFeasibility.serialAccessCapacity(q(57), arabic: false);
    expect(
      x,
      allOf(
        contains('58 / 11 / 9'),
        contains('DCE'),
        contains('RIPv2'),
        contains('no auto-summary'),
      ),
    );
  });
  test(
    'explicitly permitting multiple switches does not conflict with one-switch check',
    () {
      expect(
        HardPlanFeasibility.serialAccessCapacity(
          '${q(57)} If needed you may use multiple switches.',
          arabic: false,
        ),
        isNull,
      );
    },
  );
}
