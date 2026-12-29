import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/nlu/slots.dart';

void main() {
  test(
    'explicit leading four-digit quantities and colon counts remain whole',
    () {
      Map<String, int> slots(String text) =>
          BriefSlotPipeline.extractCounts(text, text);
      expect(
        slots('1024 pcs, 1025 routers, 1026 switches, 1027 servers')['pc'],
        1024,
      );
      expect(
        slots('1024 pcs, 1025 routers, 1026 switches, 1027 servers')['router'],
        1025,
      );
      expect(
        slots('1024 pcs, 1025 routers, 1026 switches, 1027 servers')['switch'],
        1026,
      );
      expect(
        slots('1024 pcs, 1025 routers, 1026 switches, 1027 servers')['server'],
        1027,
      );
      expect(slots('1028 laptops')['laptop'], 1028);
      expect(slots('routers: 1050')['router'], 1050);
      expect(slots('switch 2960')['switch'], isNot(2960));
    },
  );

  test(
    'pre-allocation refusal preserves full requested count and creates no partial plan',
    () {
      for (final request in [
        'Build 950000 switches',
        'Create a new Packet Tracer network with 950000 switches',
        'PCs: 1234567890123456789012345',
      ]) {
        final plan = NetworkIntent.parseSimple('budget guard', request);
        expect(plan.nodes, isEmpty);
        expect(plan.planningSource, 'working-data-budget');
        final number = RegExp(r'\d+').firstMatch(request)![0]!;
        expect(plan.assumptions.single, contains(number));
        expect(
          plan.assumptions.single,
          contains('no topology was created or reduced'),
        );
      }
    },
  );

  test(
    'explicit 1001 hosts stays intact when materialized by the local parser',
    () {
      final plan = NetworkIntent.parseSimple(
        'four-digit lab',
        '1 router, 50 switches, 1001 PCs',
      );
      expect(plan.nodes.where((n) => n.type == 'pc'), hasLength(1001));
      expect(plan.nodes.where((n) => n.type == 'switch'), hasLength(50));
    },
  );
}
