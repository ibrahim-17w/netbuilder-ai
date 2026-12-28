import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';

void main() {
  test(
    'offline chat async planner uses shared hardware, not employee count',
    () async {
      const prompt =
          'Small clinic: 40 employees on two shifts use the same '
          '20 wired PCs. Add 2 wired printers. Everybody in one network and export it.';
      final plan = await NetworkIntent.parseSimpleAsync('offline-chat', prompt);
      expect(plan.nodes.where((n) => n.type == 'pc'), hasLength(20));
      expect(plan.nodes.where((n) => n.type == 'printer'), hasLength(2));
      expect(plan.prompts.any((p) => p.id.startsWith('headcount:')), isFalse);
    },
  );
}
