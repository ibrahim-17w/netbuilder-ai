import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_network_advice.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

final rows = [
  [
    "wifi-en",
    "The Wi-Fi cuts out here and nobody can print. What should I try from a computer plugged in by cable?",
    "test page",
    "plugged-in",
  ],
  [
    "wifi-ar",
    "واي فاي المحل عم يقطع وما حدا عم يطبع. شو جرّب من دون ما طفي الراوتر؟",
    "صفحة اختبار",
    "كبل",
  ],
  [
    "guest-en",
    "On the guest network our phones can browse, but can't print. Desktops on Ethernet print fine. What should I check?",
    "guest isolation",
    "authorized staff device",
  ],
  [
    "guest-ar",
    "الكمبيوتر عالسلك بيطبع، وشبكة الزوار ما بتطبع بس الإنترنت شغال. شو أتأكد؟",
    "عزل شبكة الضيوف",
    "جهاز موظف",
  ],
  [
    "move-en",
    "Our pritner's IP address is different after a reboot. What can I look at right now?",
    "compare the address",
    "address reservation",
  ],
  [
    "move-ar",
    "طابعه المكتب بتختفي بعد إعادة تشغيلها وعنوان الطابعة بيتغير. شو أتأكد بدون ما أعيد التشغيل؟",
    "قارنه",
    "حجز عنوان ثابت",
  ],
];
void main() {
  for (final row in rows) {
    test(row.first, () {
      final q = row[1];
      final a = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      expect(a.text, allOf(contains(row[2]), contains(row[3])));
      expect(a.repairedPlan, isNull);
    });
  }
  test(
    'unrelated print symptoms and explicit commands are not guessed as isolation or stale addresses',
    () {
      for (final q in [
        'Configure guest Wi-Fi to let customers print on our office printer.',
        'My guest Wi-Fi works but both wired and wireless computers cannot print. Should I try anything?',
        'The printed page has streaks after I restarted the printer. What can I check?',
        'I have a printer address of 192.168.4.42. Build an office lab.',
      ]) {
        expect(BeginnerNetworkAdvice.printerTriage(q, arabic: false), isNull);
      }
    },
  );
}
