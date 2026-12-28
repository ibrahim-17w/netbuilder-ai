import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  const samples = [
    'The swtich powers 2 cameras at 8 watts each and 2 access points at 12 watts each. It says 31 watts total. Is having spare ports enough?',
    'عندي 2 كاميرات كل وحدة 8 واط و2 نقاط وصول كل وحدة 12 واط. ميزانية السويتش 31 واط. بيكفيني إذا بقي في منافذ فاضية؟',
  ];
  for (final q in samples) {
    test(q, () {
      final a = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      expect(
        a.text,
        allOf(
          contains('40'),
          contains('31'),
          anyOf(contains('exceeds'), contains('لا تكفي')),
        ),
      );
      expect(a.repairedPlan, isNull);
    });
  }
}
