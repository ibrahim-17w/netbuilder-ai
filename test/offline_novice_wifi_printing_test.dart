import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

AssistantReply ask(String q, [List<ChatMessage> history = const []]) =>
    OfflineAssistantService.reply(
      rawText: q,
      normalized: CasualEnglish.normalize(q),
      target: 'packet-tracer',
      history: history,
    );

void main() {
  const cases = [
    (
      'I have 12 people, Wi-Fi drops and nobody can print; what do I need?',
      'It goes out on every phone, but the desk plugged in still works.',
      'plugged in by cable',
      'next to the internet box',
      'test page',
    ),
    (
      'عندي ١٢ موظف، الواي فاي عم يقطع وما حدا عم يقدر يطبع. شو لازم أعمل؟',
      'بيقطع عكل الموبايلات بس الكمبيوتر الموصّل بالسلك شغّال.',
      'موصّل بسلك',
      'جنب جهاز النت',
      'جرّب ورقة',
    ),
  ];
  for (final c in cases) {
    test('plain next action and evidence-led follow-up: ${c.$1}', () {
      final a = ask(c.$1);
      expect(a.questions, hasLength(1));
      expect(a.questions.single, contains(c.$3));
      final b = ask(c.$2, [
        ChatMessage(role: 'user', text: c.$1),
        ChatMessage(role: 'model', text: a.text),
      ]);
      expect(b.text, allOf(contains(c.$4), contains(c.$5)));
      for (final r in [a, b]) {
        expect(r.text, isNot(matches(RegExp(r'\b(?:VLAN|TCP|DHCP|show)\b'))));
        expect(r.repairedPlan, isNull);
      }
    });
  }
}
