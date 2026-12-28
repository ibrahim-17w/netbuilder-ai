import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_remaining_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/contextual_quantitative.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (prompt, tokens) in [
    (
      'My new lab needs 126 assignable addresses on one IPv4 LAN. What is the tightest subnet prefix?',
      ['/25', '126 usable', '/26 has only 62'],
    ),
    (
      'We need 127 usable IPv4 addresses including the gateway. What is the smallest subnet?',
      ['/24', '254 usable', '/25 has only 126'],
    ),
    (
      'I need 2 usable addresses for an ordinary IPv4 LAN. What is the smallest subnet?',
      ['/30', '2 usable', '/31 is for point-to-point'],
    ),
    (
      'بدنا ٣١ عنون IPv٤ قابل للاستخدام والرواتر محسوب. شو أصغر شبكة؟',
      ['/26', '62 للأجهزة', '/27', '30 عنوان صالح'],
    ),
    (
      'My swtich powers 4 camras at 9 watts each and 2 access points at 14 watts each. It says 55 watts total. Is that enough?',
      ['64 W', '55 W', 'by 9 W', 'per-port'],
    ),
    (
      'عندي ٤ كاميرات كل وحده ٧ وات و٣ نقاط وصول كل وحدة ٩ واط. ميزانية السوتش ٦٠ واط. بكفي؟',
      ['55 واط', '60 واط', '5 واط', 'قدرة كل منفذ'],
    ),
  ]) {
    test(prompt, () {
      final result = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'Packet Tracer',
      );
      for (final token in tokens) {
        expect(result.text, contains(token));
      }
      expect(result.repairedPlan, isNull);
    });
  }

  for (final prompt in [
    'We need 25 or 40 usable addresses in IPv4. What is the smallest subnet?',
    'We need 25 usable addresses on IPv4 and a router. What is the smallest subnet?',
    'Need 2 usable addresses on a point-to-point IPv4 link. What is the smallest subnet?',
    'Build an IPv4 LAN with 81 usable addresses. What is the smallest subnet?',
  ]) {
    test('No single ordinary IPv4 capacity assumption: $prompt', () {
      expect(BeginnerRemainingBudget.answer(prompt, arabic: false), isNull);
    });
  }

  test('Do not miscount an additional 7-watt device or silently round decimals', () {
    const stem =
        'The switch powers 4 cameras at 9 watts each and 2 access points at 14 watts each';
    expect(
      ContextualQuantitative.statedPoeBudget(
        '$stem and 1 doorbell at 7 watts. It says 65 watts total. Is that enough?',
        arabic: false,
      ),
      isNull,
    );
    expect(
      ContextualQuantitative.statedPoeBudget(
        'The switch powers 4 cameras at 9.5 watts each and 2 access points at 14 watts each. It says 65 watts total. Is that enough?',
        arabic: false,
      ),
      isNull,
    );
  });
}
