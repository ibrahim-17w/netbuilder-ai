import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_network_advice.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

AssistantReply ask(String q) => OfflineAssistantService.reply(
  rawText: q,
  normalized: CasualEnglish.normalize(q),
  target: 'packet-tracer',
);
void main() {
  const en =
      'The internet is down. Do we really have to stop printing to the wired office printer on the same LAN?';
  const ar =
      'انقطع النت. يعني ما عاد فينا نطبع على طابعة الشركة السلكية بنفس الشبكة؟';
  for (final row in [
    (en, 'test page', 'cloud'),
    (
      en.replaceFirst('printer', 'pritner').replaceFirst('wired', 'wierd'),
      'test page',
      'cloud',
    ),
    (ar, 'صفحة اختبار', 'سحابية'),
    (
      ar
          .replaceFirst('النت', 'النتت')
          .replaceFirst('طابعة', 'طابعه')
          .replaceFirst('الشبكة', 'الشبكه'),
      'صفحة اختبار',
      'سحابية',
    ),
  ]) {
    test(row.$1, () {
      final a = ask(row.$1);
      expect(a.text, allOf(contains(row.$2), contains(row.$3)));
      expect(a.repairedPlan, isNull);
      expect(a.text, isNot(matches(RegExp(r'\b(?:show|TCP|VLAN)\b'))));
    });
  }
  test('does not intercept cloud-first unrelated or network-build requests', () {
    for (final q in [
      'Build a lab with a wired printer on the same LAN. The internet is down. Can we still print?',
      'The internet is down. How long will it take the provider?',
      'The internet is down; can I send a file to a printer at home?',
      'My coffee is cold. Should I print the invoice?',
    ]) {
      expect(
        BeginnerNetworkAdvice.localPrintingOutage(q, arabic: false),
        isNull,
      );
      expect(
        ask(q).text,
        isNot(contains('A printer on the same local network can still print')),
      );
    }
  });
  test('local printer works but no one can browse even over cable', () {
    final ar = ask(
      'الطابعه لسا شغالة عند الكل بس ولا واحد عم يفتح مواقع حتى عالكبل. شو أول شي آمن بفحصه؟',
    );
    final en = ask(
      'The printer still works for everyone, but nobody can open websites even on a wired computer. What should I check first?',
    );
    expect(ar.text, allOf(contains('لمبة الإنترنت'), contains('ما بيأكد')));
    expect(
      en.text,
      allOf(contains('Internet light'), contains('doesn’t prove')),
    );
    expect([ar.repairedPlan, en.repairedPlan], everyElement(isNull));
  });
}
