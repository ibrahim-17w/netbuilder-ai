import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_port_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const prompt =
    "Two 24-port switches each use one of their 24 ports to link to the other. One more port on either switch goes to the router. How many desk ports are left?";
void main() {
  test('counts physical switch ports rather than listing protocol ports', () {
    for (final row in [(prompt, 45), (prompt.replaceAll('24', '48'), 93)]) {
      final r = OfflineAssistantService.reply(
        rawText: row.$1,
        normalized: CasualEnglish.normalize(row.$1),
        target: 'packet-tracer',
      );
      expect(r.text, contains('${row.$2} physical desk ports remain'));
      expect(r.text, isNot(contains('22 SSH')));
      expect(r.repairedPlan, isNull);
    }
  });
  test('does not guess on dedicated stacking or inconsistent counts', () {
    expect(
      BeginnerPortBudget.linkedPair(
        prompt.replaceFirst('one of', 'one dedicated stacking port instead of'),
      ),
      isNull,
    );
    expect(
      BeginnerPortBudget.linkedPair(
        prompt.replaceFirst('their 24', 'their 48'),
      ),
      isNull,
    );
  });
}
