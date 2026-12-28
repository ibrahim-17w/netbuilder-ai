import 'package:net_builder/services/beginner_network_advice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (p, needed) in [
    (
      'Every compuer works except my laptop. My phone works at the same desk. What can I inspect frist without changing settings?',
      ['exact Wi-Fi name', 'mobile data'],
    ),
    (
      'Only my laptop cannot open websites, but my phone works at this desk. What should I try first?',
      ['exact Wi-Fi name', 'mobile data'],
    ),
    (
      'كل الكمبوترات شغالة إلا لابتوبي وحتى موبيلي شغال ع نفس المكبت. شو أول شي بشوفه؟',
      ['اسم شبكة الواي فاي', 'بيانات الموبايل'],
    ),
    (
      'Internet was fine until someone connected a second home routr. Now two PCs on the same office network show a different default gateway. What should I check?',
      ['working device', 'DHCP', 'without unplugging'],
    ),
    (
      'كان النت شغال لحتى شبكنا راوتر بيت بالمكبت، وصار لبعض الأجهزة بوابة مختلفة. شو أول شيي آمن بفحصه؟',
      ['البوابة الافتراضية', 'DHCP', 'بدون فصل'],
    ),
    (
      'The internet wroks next to the front desk but drops in the back room. whta should I check first?',
      ['same phone', 'same website'],
    ),
    (
      'The internet compny put its box in one room. What box should I buy so other rooms can get online?',
      ['same phone', 'same website'],
    ),
  ]) {
    test(p, () {
      final a = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      expect(a.repairedPlan, isNull);
      for (final fragment in needed) {
        expect(a.text, contains(fragment));
      }
    });
  }
  test('keeps unrelated cases and explicit simulator requests out of triage', () {
    for (final (p, ar) in [
      (
        'Every computer works except my laptop camera. The phone works at the same desk. What is wrong with my microphone?',
        false,
      ),
      (
        'Every laptop and phone fails at the same desk. What router should I buy?',
        false,
      ),
      (
        'Build a Packet Tracer lab where a second router is plugged in and gives a different gateway. How should it look?',
        false,
      ),
      ('Added a home router. Is this a good Wi-Fi position?', false),
      (
        'اعملي شبكة وراوتر بيت، صارت بعض الأجهزة عندها بوابة مختلفة. شو الحل؟',
        true,
      ),
    ]) {
      expect(
        BeginnerNetworkAdvice.connectionTriage(p, arabic: ar),
        isNull,
        reason: p,
      );
    }
  });
}
