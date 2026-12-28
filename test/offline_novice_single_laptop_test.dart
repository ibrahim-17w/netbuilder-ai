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
  final cases = [
    [
      "one-laptop-en",
      "The Wi-Fi name is there and the pritner works, but I can't open any websites. What should I check first?",
      "It only fails on one laptop; the phones can open websites on the same Wi-Fi.",
    ],
    [
      "one-laptop-ar",
      "اسم الوايفاي مبين والطابعه شغّالة، بس المواقع ما عم تفتح. شو أول شي بفحصه؟",
      "طلع بس لابتوب واحد ما عم يفتح مواقع، الموبايلات شغالة ع نفس الوايفاي.",
    ],
  ];
  for (final row in cases) {
    test(row.first, () {
      final first = ask(row[1]);
      expect(first.questions, hasLength(1));
      final second = ask(row[2], [
        ChatMessage(role: 'user', text: row[1]),
        ChatMessage(role: 'model', text: first.text),
      ]);
      expect(
        second.text,
        contains(
          row.first.endsWith('-ar')
              ? 'قارِن اسم الواي فاي'
              : 'Compare its Wi-Fi name',
        ),
      );
      for (final r in [first, second]) {
        expect(r.repairedPlan, isNull);
        expect(r.text, isNot(matches(RegExp(r'\b(?:VLAN|TCP|show ip)\b'))));
      }
    });
  }
}
