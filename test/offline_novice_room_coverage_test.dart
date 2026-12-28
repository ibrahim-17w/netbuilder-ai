import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/beginner_network_advice.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

final rows = [
  [
    "The internet company put its box in one room. What box should I buy so people in the other rooms can get online? What is the first safe thing I should check?",
    false,
  ],
  [
    "The internet company put its box in one rom. What box should I buy so people in the other rooms can get online? What is the first safe thing I should check?",
    false,
  ],
  [
    "شركة النت حطت علبتها بغرفة وحدة. شو علبة اشتري حتى الناس بباقي الغرف تقدر تستخدم النت؟ شو أول شي آمن بفحصه؟",
    true,
  ],
  [
    "شركة النتت حطت علبتها بغرفه وحدة. شو علبة اشتري حتى الناس بباقي الغرف تقدر تستخدم النت؟ شو أول شي آمن بفحصه؟",
    true,
  ],
  [
    "The internet works next to the front desk but drops in the back room behind two thick walls. I cannot interrupt the tills during business hours. What can I inspect first without changing settings?",
    false,
  ],
  [
    "النت تمام جنب الاستقبال بس بآخر غرفة ورا حيطين سمان بيقطع. ما فيني وقف الكاش بالشغل. شو بقدر شوف بالأول بدون تعديل إعدادات؟",
    true,
  ],
];
void main() {
  for (final x in rows) {
    final q = x[0] as String;
    final ar = x[1] as bool;
    test(q, () {
      final r = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      final expectWords = ar
          ? ['نفس الموبايل', 'جنب جهاز النت', 'تغطية']
          : ['same phone', 'next to the box', 'coverage'];
      for (final w in expectWords) {
        expect(r.text, contains(w));
      }
      expect(r.text, isNot(matches(RegExp(r'\b(?:CLI|VLAN|show|DHCP)\b'))));
      expect(r.repairedPlan, isNull);
    });
  }

  test('only covers localized symptoms and does not take over lab commands', () {
    for (final q in [
      'Build a real or simulated office lab. The internet company put its box in one room. How can the other rooms get online?',
      'All rooms lose internet at the same time. What is the first thing to check?',
      'Which television box should I buy for the other rooms?',
      'Configure the Wi-Fi router so it reaches the other rooms.',
    ]) {
      expect(BeginnerNetworkAdvice.roomCoverage(q, arabic: false), isNull);
    }
  });
  test('answers the request for one installer question, not a shopping list', () {
    const q =
        'The internet company put its box in one room. What box should I buy so people in the other rooms can get online? What is the one question I should ask the person who set it up, before buying anything?';
    final r = OfflineAssistantService.reply(
      rawText: q,
      normalized: CasualEnglish.normalize(q),
      target: 'packet-tracer',
    );
    expect(r.questions, [
      'Is there a working network cable or socket in the room with weak Wi-Fi?',
    ]);
    expect(r.repairedPlan, isNull);
  });
}
