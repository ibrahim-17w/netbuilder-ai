import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/read_only_network_advice.dart';

void main() {
  for (final (p, phrases) in [
    (
      'Replacement fibre modem is here. Can I force the old fibre plug in to see whether it fits?',
      ['Don’t force', 'look into the fiber', 'ISP', 'outside label'],
    ),
    (
      'جبنا مودم فايبر بدييل وبدي جرّب وصلة الفايبر القديمة إذا بتركب. عطيني سؤال واحد اسأله للمسؤول.',
      [
        'لا تجرّب التركيب بالقوة',
        'ليزر غير مرئي',
        'الملصق الخارجي',
        'مزوّد النت',
      ],
    ),
    (
      'USB-only printer is plugged into the receptionist’s PC. An employee needs to print while that PC is asleep. What can we check without changing settings?',
      ['awake and online', 'printer name or queue', 'without approval'],
    ),
    (
      'طابعة المحل USB بس وموصولة على كمبوتر الاستقبال. الموظف التاني بده يطبع حتى لما كمبيوتر الاستقبال نايم. عطيني سؤال واحد واضح اسأله للمسؤول بدل قائمة أوامر.',
      ['اسأل المسؤول', 'بيشارك طابعة USB', 'صاحي وواصل'],
    ),
  ]) {
    test(p, () {
      final a = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      expect(a.repairedPlan, isNull);
      expect(a.intent, 'howto');
      for (final fragment in phrases) {
        expect(a.text, contains(fragment));
      }
      if (p.contains('سؤال واحد')) {
        expect(RegExp(r'[?؟]').allMatches(a.text).length, 1);
      }
    });
  }
  test(
    'keeps unrelated fiber and USB questions and explicit simulator builds out of this path',
    () {
      for (final (p, ar) in [
        (
          'Build a Packet Tracer lab with a replacement fibre modem and two switches. What fibre connector would fit?',
          false,
        ),
        (
          'I ordered USB headphones and my PC is asleep. What should I do?',
          false,
        ),
        (
          'The Wi-Fi printer has a USB port but my laptop cannot find it. What should I check?',
          false,
        ),
        (
          'عم صمم شبكة بالمحاكي وفي راوتر فايبر جديد وطابعة بسلك. شو بحتاج؟',
          true,
        ),
      ]) {
        expect(ReadOnlyNetworkAdvice.authority(p, arabic: ar), isNull);
      }
    },
  );
}
