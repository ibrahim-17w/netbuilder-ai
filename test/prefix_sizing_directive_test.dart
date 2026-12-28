import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_remaining_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (prompt, expected, next) in [
    (
      'A single office LAN needs 34 usable IPv4 addresses including the gateway. Determine the tightest ordinary prefix and explain the next smaller block.',
      '/26',
      '/27 has only 30',
    ),
    (
      'Our classroom needs 62 assignable IPv4 addresses with the router included. Pick the smallest ordinary subnet prefix.',
      '/26',
      '/27 has only 30',
    ),
    (
      'لدينا ٦٣ عنوان IPv4 صالح على شبكة وحدة والبوابة محسوبة. حدد أضيق بادئة لشبكة عادية.',
      '/25',
      '/26 الأصغر فيها 62',
    ),
    (
      'We need 2 usable IPv4 addresses for an ordinary LAN. Pick the smallest prefix and explain why.',
      '/30',
      '/31 is for point-to-point links',
    ),
  ]) {
    test(prompt, () {
      final r = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'Packet Tracer',
      );
      expect(r.text, allOf(contains(expected), contains(next)));
      expect(r.repairedPlan, isNull);
      expect(r.intent, isNot('change'));
    });
  }
  for (final q in [
    'We need 33 usable IPv4 addresses. Pick the tightest ordinary prefix and then configure the switch.',
    'We need 33 usable IPv4 addresses, gateway excluded. Pick the tightest ordinary prefix.',
    'We need 33 usable IPv4 addresses for each of several LANs. Pick the tightest ordinary prefix.',
    'We need 33 usable IPv4 addresses. Pick the tightest ordinary prefix and set the network mask.',
    'Pick the tightest IPv4 prefix: 33 usable IPv4 addresses today with 20% more reserved.',
    'We need 2 usable IPv4 addresses on a point-to-point link. Pick the tightest ordinary prefix.',
  ]) {
    test('Validity guards for $q', () {
      expect(
        BeginnerRemainingBudget.answer(q, arabic: false, prefixOnly: true),
        isNull,
      );
    });
  }
}
