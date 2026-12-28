import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_network_advice.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (p, a, b) in [
    (
      'Both Ethernet cables run between the same two switches. It slows the whole office whenever both are connected. What can I check without changing settings?',
      'network loop',
      'trace and label',
    ),
    (
      'We bought a second box for more cable sokets, now everything slows down whenever we connect both cables between the two boxes. What is the frist safe thing I should check?',
      'network loop',
      'trace and label',
    ),
    (
      'اشترينا سويتش تاني وصارت الشبكه تبطأ بس نوصل كبلين بين العلبتين. شوو أول شي آمن بفحصه؟',
      'حلقة بالشبكة',
      'رقم المنفذ',
    ),
    (
      'The office printer still wroks for everyone, but no one can open any websites, even by cable. What is the one question I should ask the person who set it up?',
      'Internet light',
      'Ask the installer',
    ),
    (
      'The local printer works but nobody can browse on Ethernet. What can I check without changing settings?',
      'Internet light',
      'doesn’t prove',
    ),
    (
      'الطابعه لسا شغالة عند الكل بس ولا واحد عم يفتح مواقع حتى عالكبل. شوو السؤال الي اسأله للي ركبها؟',
      'لمبة الإنترنت',
      'اسأل اللي ركّبها',
    ),
  ]) {
    test(p, () {
      final r = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      expect(r.repairedPlan, isNull);
      expect(r.text, allOf(contains(a), contains(b)));
    });
  }
  test(
    'keeps ambiguous cable reports, actual lab and unrelated printer complaints out of narrow triage',
    () {
      for (final p in [
        'Two cables connect a switch and a desktop. The network is slow. What should I check?',
        'Build a Packet Tracer lab with two switches and two cables even if it slows down. What will happen?',
        'Printers all stopped working and the internet looks fine. What should I check?',
        'Our remote printer works and no one can open websites on Ethernet. What should I check?',
      ]) {
        expect(
          BeginnerNetworkAdvice.connectionTriage(p, arabic: false),
          isNull,
          reason: p,
        );
      }
    },
  );
}
