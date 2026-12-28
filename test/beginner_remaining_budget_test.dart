import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_remaining_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  test('Arabic IPv4 ranges preserve disjoint inclusive exclusions', () {
    const text =
        'الشبكة 192.168.7.0/24، مجال التوزيع من 192.168.7.10 إلى 192.168.7.30. '
        'استبعد 192.168.7.12 إلى 192.168.7.14 و192.168.7.20 إلى 192.168.7.25. '
        'كم عنوان بقي لباقي الأجهزة؟';
    final answer = OfflineAssistantService.reply(
      rawText: text,
      normalized: text,
      target: 'Packet Tracer',
    );
    expect(answer.text, contains('بقي 12 عنوان'));
    expect(answer.repairedPlan, isNull);
  });
  for (final (text, ar, expectation) in [
    (
      "My switch power budget is 63.5 W. I already run 5 cameras drawing 7.5 W each. How many watts remain?",
      false,
      "26 W remain",
    ),
    (
      "ميزانية السويتش ٣٠ واط. مركب ٤ كاميرات وكل كاميرا بتسحب ٨ واط. قديش بقي واط؟",
      true,
      "بيتجاوز الميزانية 30 واط بمقدار 2",
    ),
    (
      "My switch can deliver 45 W. Existing load draws 45 W. How many watts are left?",
      false,
      "0 W remain",
    ),
    (
      "There are 25 usable addresses in our pool. I'm reserving 5 addresses for printers, no overlap. How many addresses remain?",
      false,
      "20 pool addresses remain",
    ),
    (
      "عندي ٢٠ عنوان صالح ضمن مجال التوزيع، إذا حجزت ٢ منهن للطابعة بدون تداخل كم عنوان بقي لباقي الأجهزة؟",
      true,
      "بقي 18 عنوان",
    ),
    (
      "In 192.168.7.0/24, the pool runs from 192.168.7.10 to 192.168.7.30. Exclude 192.168.7.12 to 192.168.7.14 and 192.168.7.20 to 192.168.7.25. How many addresses remain?",
      false,
      "12 pool addresses remain",
    ),
    (
      "In 192.168.7.0/24, the pool runs from 192.168.7.10 to 192.168.7.30. Exclude 192.168.7.12 to 192.168.7.20 and 192.168.7.17 to 192.168.7.23. How many addresses remain?",
      false,
      "exclusions overlap",
    ),
    (
      "In 192.168.7.0/24, the pool runs from 192.168.7.10 to 192.168.7.30. Exclude 192.168.7.28 to 192.168.8.12. How many addresses remain?",
      false,
      "outside the pool",
    ),
    (
      "In 192.168.7.0/24, the pool runs from 192.168.7.0 to 192.168.7.30. Exclude 192.168.7.12 to 192.168.7.14. How many addresses remain?",
      false,
      "network and broadcast boundaries",
    ),
    (
      "My switch can supply 120 W. I already have 2 cameras drawing 3 W each and 5 W of extra load. How many watts are left?",
      false,
      null,
    ),
    (
      "My switch can supply 120 W. I already have 2 cameras drawing 3 W each. How many more cameras can I run?",
      false,
      null,
    ),
    (
      "I have 30 usable addresses in my pool. I'm setting aside 5 of those for printers, but they may overlap. How many addresses remain?",
      false,
      null,
    ),
    (
      "My pool runs from 192.168.7.10 to 192.168.7.30. Exclude 192.168.7.12 to 192.168.7.14. How many addresses remain?",
      false,
      null,
    ),
  ]) {
    test(text, () {
      if (expectation == null) {
        expect(BeginnerRemainingBudget.answer(text, arabic: ar), isNull);
        return;
      }
      final result = OfflineAssistantService.reply(
        rawText: text,
        normalized: CasualEnglish.normalize(text),
        target: 'Packet Tracer',
      );
      expect(result.text, contains(expectation));
      expect(result.repairedPlan, isNull);
    });
  }
}
