import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

AssistantReply ask(String q, [List<ChatMessage> h = const []]) =>
    OfflineAssistantService.reply(
      rawText: q,
      normalized: CasualEnglish.normalize(q),
      target: 'packet-tracer',
      history: h,
    );
void main() {
  const cases = [
    (
      'I am starting a company. What equipment do I need to get everyone online in the new office?',
      'The internet company already gave us a box. It only works well in one room.',
      'provider',
      'How many people',
      'Don’t buy another internet line',
      2,
    ),
    (
      'عم افتح شركة بتلات غرف وما بعرف شوو العلب الي لازم اشتريها ولا قديش. شو السؤال اللي اسأله للي ركبها قبل ما اشتري شي؟',
      'شركة النت عطتنا جهاز، بس منيح بغرفة وحدة.',
      'اسأل اللي ركّبها',
      'مأخذ كبل شغّال',
      'ما تحتاج تشتري خط نت تاني',
      1,
    ),
  ];
  for (final c in cases) {
    test(c.$1, () {
      final a = ask(c.$1);
      expect(a.questions, hasLength(c.$6));
      expect(a.text, allOf(contains(c.$3), contains(c.$4)));
      final b = ask(c.$2, [
        ChatMessage(role: 'user', text: c.$1),
        ChatMessage(role: 'model', text: a.text),
      ]);
      expect(b.questions, hasLength(1));
      expect(b.text, contains(c.$5));
      for (final r in [a, b]) {
        expect(r.repairedPlan, isNull);
        expect(
          r.text,
          isNot(matches(RegExp(r'\b(?:VLAN|OSPF|CLI|show|DHCP)\b'))),
        );
      }
    });
  }
  test('uses previously supplied counts and does not ask for them again', () {
    final a = ask(
      'I am opening a small business with 12 people in three rooms. What do I need?',
    );
    expect(a.questions, hasLength(1));
    expect(a.questions.single, contains('provider'));
  });
  test('uses room, laptop and printer follow-up without re-asking staff count', () {
    const q =
        'I am opening a small business with 12 people in three rooms. What do I need?';
    final first = ask(q);
    final next = ask(
      'Mostly laptops. Two people need to print, and guests come in sometimes.',
      [
        ChatMessage(role: 'user', text: q),
        ChatMessage(role: 'model', text: first.text),
      ],
    );
    expect(next.questions, [
      'Does the printer plug in with a network cable or use Wi-Fi?',
    ]);
    expect(
      next.text,
      allOf(
        contains('rooms they’ll work in'),
        contains('staff network'),
        contains('separate guest connection'),
      ),
    );
    expect(next.text, isNot(contains('How many people')));
    expect(next.repairedPlan, isNull);
  });
  test(
    'explicit build, unrelated shopping and repeat do not enter the office flow',
    () {
      final command = ask(
        'Build a lab for my new office with 12 PCs. What equipment do I need?',
      );
      expect(command.text, isNot(contains('Before buying anything')));
      final other = ask(
        'I am opening a present. What equipment do I need to make bread?',
      );
      expect(other.text, isNot(contains('Before buying anything')));
      final repeat = ask('Can you repeat that?', [
        const ChatMessage(
          role: 'user',
          text: 'I am opening a company. What equipment do I need?',
        ),
      ]);
      expect(repeat.text, isNot(contains('Before buying anything')));
    },
  );
}
