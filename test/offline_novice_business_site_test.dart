import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_network_advice.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (p, a, b) in [
    (
      'Moving our shop with a printer and two card tills. The provider router is downstairs. What can I check before we move?',
      'working network cable socket',
      'same website',
    ),
    (
      'ناقل محلي وفي عدني جهازين كاش وأربع موبيلات وطابعة والرواتر تحت. شوو أول شي آمن بفحصه؟',
      'مأخذ كبل شبكة',
      'نفس الموقع',
    ),
    (
      'I run a café. Visitors want wiif but I do not want them to reach the payment terminal. What can I inspect without changing settings?',
      'internet-only',
      'without changing',
    ),
    (
      'عدني كافيه والزبائن بدهن واي فاي بس ما بدي يشووفوا الكاش أو طابعه المكبت. شو السؤال الي اسأله للي ركبها؟',
      'شبكة ضيوف منفصلة',
      'معزولة عن شبكة الموظفين',
    ),
    (
      'I am starting a compny in three rooms. I do not know what boxes to buy or how many. What is the frist safe thing I should check?',
      'get those rooms online',
      'How many people',
    ),
  ]) {
    test(p, () {
      final q = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      expect(q.text, allOf(contains(a), contains(b)));
      expect(q.repairedPlan, isNull);
    });
  }
  test('guest print and explicit builds are not turned into shop advice', () {
    for (final (p, ar) in [
      ('Guests can print and that is required. What changes?', false),
      (
        'Build a separate cafe guest Wi-Fi so visitors cannot reach the till. How should I configure it?',
        false,
      ),
      (
        'Configure a new shop network after we move upstairs, the router is downstairs and we have a till. How?',
        false,
      ),
      ('أنا ناقل محلي والراوتر تحت والكاش جاهز، اعملي مخطط للشبكة؟', true),
    ]) {
      expect(
        BeginnerNetworkAdvice.connectionTriage(p, arabic: ar),
        isNull,
        reason: p,
      );
    }
  });
  test('tentative intake cannot steal a packaging or explicit build request', () {
    for (final p in [
      'I am starting a company in three rooms. I do not know what boxes to buy for shipping.',
      'I am starting a company in three rooms. I do not know what boxes to buy. Please build me an office network.',
      'I am starting a company. What boxes to buy?',
    ]) {
      expect(
        BeginnerNetworkAdvice.openingOffice(
          p,
          arabic: false,
          onlyTentativeOrInstallerIntake: true,
        ),
        isNull,
      );
    }
  });
}
