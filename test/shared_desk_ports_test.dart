import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/shared_desk_ports.dart';

const opening =
    'At a repair depot 60 technicians wrok different shifts. Most are mobile, and employees share a row of wierd hot desks. How many device sokets should I allow before the uplink? I haven’t counted the physical desks yet.';
const openingAr =
    'بمركز الصيانه في ٦٠ فني عورديات مختلفه. اغلبهن بيتنقلوا وبيتشاركوا صف مكاتتب سلكية ثابته. قديش منافذ للأجهزه قبل وصلة الربط؟ لسا ما عديت المكاتب الفعليه.';
const follow =
    'I cehcked: nine of those desks each have one Ethernet lead, and both lable printers are wired. Use that information to total only the device sockets.';
const followAr =
    'تأكدتت: في تسع مكاتب وكل واحد إله كيبل شبكه واحد، وطابعتين اللصاقات موصولين بكبل. احسب بس منافذ الاجهزة من المعلومات اللي فوق.';
ChatMessage say(String text, [String date = '']) =>
    ChatMessage(role: 'user', text: text, createdAt: date);
ChatMessage model(String text) => ChatMessage(role: 'model', text: text);
AssistantReply run(String p, [List<ChatMessage> h = const []]) =>
    OfflineAssistantService.reply(
      rawText: p,
      normalized: CasualEnglish.normalize(p),
      target: 'Packet Tracer',
      history: h,
    );

void main() {
  for (final (first, second, clarify, amount) in [
    (opening, follow, 'physical wired desks', '11 device sockets'),
    (openingAr, followAr, 'كم مكتب سلكي', '11 منفذ'),
  ]) {
    test(
      'Actual assistant counts desk hardware rather than shift staffing: $second',
      () {
        final initial = run(first);
        expect(initial.text, contains(clarify));
        expect(initial.repairedPlan, isNull);
        final result = run(second, [say(first), model(initial.text)]);
        expect(result.text, contains(amount));
        expect(result.text, contains('9'));
        expect(result.text, contains('2'));
        expect(result.text, isNot(contains('60')));
        expect(result.repairedPlan, isNull);
      },
    );
  }
  for (final (prompt, expected) in [
    (
      'Our 87 staff share 7 hot desks with a single network cable per desk. There are two USB-only label printers. How many device ports before the uplink?',
      '7 device sockets',
    ),
    (
      'Our team works across shifts and uses 7 fixed wired desks with one Ethernet cable per desk. We have three USB printers and two Ethernet printers. How many device ports?',
      '9 device sockets',
    ),
    (
      'عنا ١٨ شخص بيتناوبوا على سبع مكاتب سلكية، لكل مكتب كبل شبكة واحد. طابعتين موصولين بكبل USB بس. قديش منافذ للأجهزة؟',
      '7 منفذ',
    ),
    (
      'Our 87 staff share 7 hot desks with one Ethernet lead per desk. There are two label printers. How many device sockets?',
      'which printers use USB',
    ),
    (
      'Our 87 staff share 7 or 8 wired hot desks with one Ethernet lead per desk. There are two label printers. How many device sockets?',
      'How many physical wired desks',
    ),
  ]) {
    test(prompt, () {
      final result = run(prompt);
      expect(result.text, contains(expected));
      expect(result.repairedPlan, isNull);
    });
  }
  test(
    'A different latest user turn or old baseline does not authorize inference',
    () {
      expect(
        SharedDeskPorts.answer(
          follow,
          arabic: false,
          history: [say(opening), say('Why does my browser freeze?')],
        ),
        isNull,
      );
      final now = DateTime.utc(2026, 12, 24, 22);
      expect(
        SharedDeskPorts.answer(
          follow,
          arabic: false,
          history: [
            say(
              opening,
              now.subtract(const Duration(hours: 1)).toIso8601String(),
            ),
          ],
          now: now,
        ),
        isNull,
      );
      expect(
        SharedDeskPorts.answer(
          '$follow Also build a network.',
          arabic: false,
          history: [say(opening)],
        ),
        isNull,
      );
    },
  );
}
