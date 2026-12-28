import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_rate_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (prompt, expected) in [
    (
      'At the library, 19 students at wired workstations are expected to grow by 12.5% more at peak. How many seats should we allow for, rounding up?',
      '22 wired users',
    ),
    (
      'Desk count: 80 cabled seats. We expect 25% more people. What number of seats should I round up to?',
      '100 wired users',
    ),
    (
      'Our shop uses 9 wired seats and expects 0.1% growth. How many simultaneous wired seats do we need, rounding up?',
      '10 wired users',
    ),
    (
      'في ١٧ شخص على كمبوترات موصولة بكابل. العدد بيرتفع ١٢٫٥ بالمية بوقت الذروة. قديش مقعد سلكي مع التقريب للأعلى؟',
      'حضّر 20 أماكن',
    ),
  ]) {
    test(prompt, () {
      final r = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'Packet Tracer',
      );
      expect(r.text, contains(expected));
      expect(r.repairedPlan, isNull);
      expect(r.intent, isNot('change'));
    });
  }
  for (final (prompt, ar) in [
    (
      'Our office seats 17 people using Wi-Fi. We expect 13% more people. How many wired seats, rounding up?',
      false,
    ),
    (
      'Our office seats 17 people using wired computers. We expect 13% more power. How many wired seats, rounding up?',
      false,
    ),
    (
      'Our office seats 17 people using wired computers. We expect 13% fewer users. How many seats, rounding up?',
      false,
    ),
    (
      'Our office seats 17 people using wired computers. We expect 13% growth after discounts. How many seats, rounding up?',
      false,
    ),
    (
      'Our office expects 13% more people at peak. How many wired seats should we allow for, rounding up?',
      false,
    ),
    (
      'We have 17 wired users at one site and 26 at another. We expect 13% more users. How many seats, rounding up?',
      false,
    ),
    (
      'Build a network for 17 wired users and expect 13% more. How many seats, rounding up?',
      false,
    ),
    (
      'عنا ٤١ شخص على كمبيوترات واي فاي، العدد يزيد ٢٠ بالمية. قديش مقعد سلكي مع التقريب لفوق؟',
      true,
    ),
    (
      'عنا ٤١ مستخدم بكبل، العدد يزيد ٢٠ بالمية لكل وردية. قديش مقعد مع التقريب لفوق؟',
      true,
    ),
  ]) {
    test('No invented occupancy: $prompt', () {
      expect(BeginnerRateBudget.answer(prompt, arabic: ar), isNull);
    });
  }
}
