import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_rate_budget.dart';
import 'package:net_builder/services/beginner_remaining_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (prompt, expected) in [
    (
      'The DHCP lease pool holds 91 IPv4 addresses. 6 unique leases are set aside for desks with fixed addresses. How many leases are available now?',
      '85 pool addresses',
    ),
    (
      'Our DHCP server can assign 41 IPv4 addresses. We already reserved 9 of those with no overlap. How many remain for other workstations?',
      '32 pool addresses',
    ),
    (
      'في ٩٧ عنوان IPv4 متاح للتوزيع وحجزنا ١٦ عناوين منفصلة للأجهزة الثابتة. كم عنوان بيضل للزوار؟',
      'بقي 81 عنوان',
    ),
    (
      'The DHCP pool holds 18 IPv4 addresses. 22 distinct addresses are reserved. How many are left?',
      'exceed the 18',
    ),
    (
      '12 video cameras transmit at once. Each sends 1.25 Mbps. Sum the incoming bitrate.',
      '15 Mbps',
    ),
    (
      'بث ٧ كاميرات مع بعض، وكل وحده بتبعت ١٫٥ ميغابت بالثانية. احسب مجموع سرعة البث الوارد.',
      '10.5 ميغابت',
    ),
  ]) {
    test(prompt, () {
      final result = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'Packet Tracer',
      );
      expect(result.text, contains(expected));
      expect(result.intent, isNot('change'));
      expect(result.repairedPlan, isNull);
    });
  }
  for (final prompt in [
    'The DHCP pool holds 42 IPv4 addresses after reservations. 8 different ones are reserved. How many are left?',
    'The DHCP pool holds 42 IPv4 addresses. 8 different ones are reserved and 4 are used for printers. How many are left?',
    'The DHCP pool holds 42 IPv4 addresses. 8 leases are reserved and may overlap. How many are left?',
  ]) {
    test('No unsafe pool assumption: $prompt', () {
      expect(BeginnerRemainingBudget.answer(prompt, arabic: false), isNull);
    });
  }
  for (final prompt in [
    '12 security cameras feed 1.25 MBps each at once. Sum the incoming video rates.',
    '12 security cameras feed 1 Mbps each at once and another group of 4 feed 2 Mbps each. Sum the incoming video rates.',
    '12 security cameras feed 2 Mbps each on a round-robin schedule. Sum the incoming video rates.',
  ]) {
    test('No invented uniform bit rate: $prompt', () {
      expect(BeginnerRateBudget.answer(prompt, arabic: false), isNull);
    });
  }
}
