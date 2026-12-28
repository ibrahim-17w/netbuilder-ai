import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_rate_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (text, arabic, expected) in [
    (
      "Four monitors aside, 4 cameras stream simultaneously to a recorder at 2.5 Mbps each. What total bitrate should the recorder handle?",
      false,
      "10 Mbps",
    ),
    (
      "عندي ٤ كاميرات شغالة بنفس الوقت وكل كاميرا ٢٫٥ ميغابت بالثانية. كم ميغابت بدخل ع المسجل؟",
      true,
      "10 ميغابت",
    ),
    (
      "On an ideal link at 25.5 megabits per second for 12 seconds, how many decimal megabytes go across? Ignore overhead.",
      false,
      "38.25 decimal MB",
    ),
    (
      "بتجربة مثالية بسرعة ٢٤ ميغابت بالثانية لمدة ٧ ثانية، كم ميغابايت بينتقل من دون حمل إضافي؟",
      true,
      "21 ميغابايت",
    ),
    (
      "I have 41 wired users and expect 12.5% more. Round up to a whole number: how many wired places do I need?",
      false,
      "47 wired users",
    ),
    (
      "عندي ٨٠ مستخدم بكبل ومتوقع يزيدوا ٢٥ بالمية. قرب لفوق، قديش المجموع؟",
      true,
      "100 أماكن",
    ),
    (
      "On an ideal link at 25.5 MB/s for 12 seconds, how many decimal megabytes go across?",
      false,
      null,
    ),
    (
      "On an ideal link at 25.5 megabits per second and 50 megabits per second for 12 seconds, how many megabytes?",
      false,
      null,
    ),
    (
      "Four cameras stream one after another at 2.5 Mbps each. What total bitrate should the recorder handle?",
      false,
      null,
    ),
    (
      "Build a network for 41 wired users and expect 12.5% more. Round up. How many wired places?",
      false,
      null,
    ),
    (
      "I have one link and a file of 14 megabytes. How long would it take?",
      false,
      null,
    ),
    (
      "I have 41 wired users and expect between 10% and 20% more. Round up. How many places?",
      false,
      null,
    ),
  ]) {
    test(text, () {
      if (expected == null) {
        expect(BeginnerRateBudget.answer(text, arabic: arabic), isNull);
        return;
      }
      final reply = OfflineAssistantService.reply(
        rawText: text,
        normalized: CasualEnglish.normalize(text),
        target: 'Packet Tracer',
      );
      expect(reply.text, contains(expected));
      expect(reply.repairedPlan, isNull);
    });
  }
}
