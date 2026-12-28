import 'package:net_builder/services/beginner_network_advice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (prompt, fragments) in [
    (
      'The company website opens if I type its number, but its normal name does not work on any office laptop. whta is the first safe thing I should check?',
      ['DNS', 'exact hostname', 'already configured'],
    ),
    (
      'All our computers can open our intranet by IP address, but the hostname fails. How do I check that without changing settings?',
      ['DNS', 'already configured', 'without changing'],
    ),
    (
      'موقع الشركة بيفتح بالرقم بس اسمه العادي ما عم يفتح عند أي لابتوب بالمكبت. شو أول شيي آمن بفحصه؟',
      ['DNS', 'اسم الموقع بالضبط'],
    ),
    (
      'I am opening a photo studio. Big files move to one storage box inside the studio. Do I buy faster internet to make those copies faster? What is the frist safe thing I should check?',
      ['local network', 'same file', 'already wired'],
    ),
    (
      'Photos copy slowly to our local NAS in the same office; would faster internet help? I cannot interrupt work. What can I check without changing settings?',
      ['local network', 'last completed transfer', 'without'],
    ),
    (
      'عم افتح استديو تصوير ومننقل الملفات الكبيرة لجهاز تخزين جوات الاستديو. إذا جبنا نت أسرع رح يسرع النسح؟ شوو بجرب بالموجود؟',
      ['الشبكة المحلية', 'نفس الملف'],
    ),
  ]) {
    test(prompt, () {
      final reply = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'packet-tracer',
      );
      expect(reply.intent, 'howto');
      expect(reply.repairedPlan, isNull);
      for (final fragment in fragments) {
        expect(reply.text, contains(fragment));
      }
    });
  }
  test('does not assume DNS or local paths without the evidence', () {
    for (final (q, ar) in [
      (
        'Our office website will not open by address or by name. What now?',
        false,
      ),
      (
        'My files upload slowly to cloud storage. Would faster internet help?',
        false,
      ),
      (
        'Build a lab where the company website opens by IP but its hostname fails. How do I wire it?',
        false,
      ),
      (
        'اعملي شبكة استديو فيها جهاز تخزين جوات المكتب. النت أسرع مشان النسخ؟',
        true,
      ),
      (
        'Our company website opens by number and by name. Why does another site fail?',
        false,
      ),
    ]) {
      expect(
        BeginnerNetworkAdvice.connectionTriage(q, arabic: ar),
        isNull,
        reason: q,
      );
    }
  });
}
