import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const route = '''
Routing candidates:
198.51.100.0/24 via 203.0.113.1 AD 1 ready
198.51.100.64/26 via 203.0.113.2 AD 110 ready
198.51.100.64/26 via 203.0.113.3 AD 140 ready
Destinations: 198.51.100.77
If 203.0.113.2 fails
''';
const lease = '''
DHCP timeline
Lease start: 08:00
Lease: 8h
Observed: 12:00
Timers: defaults
Latest ACK: confirmed
''';

ChatMessage user(String text) => ChatMessage(role: 'user', text: text);
ChatMessage model(String text) => ChatMessage(role: 'model', text: text);
AssistantReply ask(String text, List<ChatMessage> history) =>
    OfflineAssistantService.reply(
      rawText: text,
      normalized: text,
      target: 'packet-tracer',
      history: history,
    );

void main() {
  test('a confident but wrong subnet premise is corrected, not echoed', () {
    final wrong = ask('192.0.2.0/26 has 126 usable hosts, right?', []);
    expect(wrong.text, contains('Not 126'));
    expect(wrong.text, contains('62 usable host addresses'));
    expect(wrong.readOnlyDiagnostics, isTrue);
    final right = ask('198.51.100.0/27 gives 30 usable hosts, correct?', []);
    expect(right.text, contains('Yes.'));
    expect(right.text, contains('32 total'));
  });

  test('route corrections accumulate without making a hypothetical real', () {
    final turns = [
      user(route),
      model('First explanation'),
      user('For those routes: 203.0.113.3 is down'),
      model('Another explanation'),
    ];
    final a = ask('For those routes: destination: 198.51.100.90', turns);
    expect(a.text, contains('198.51.100.90: 198.51.100.64/26 via 203.0.113.2'));
    expect(
      a.text,
      contains(
        'If 203.0.113.2 fails:\n198.51.100.90: 198.51.100.0/24 via 203.0.113.1',
      ),
    );
    expect(a.text, isNot(contains('via 203.0.113.3')));
    expect(a.repairedPlan, isNull);
    expect(a.readOnlyDiagnostics, isTrue);
  });

  test(
    'answer prose never becomes evidence; unrelated turns and new chats block carryover',
    () {
      for (final turns in [
        <ChatMessage>[],
        [model(route)],
        [user(route), model('results'), user('What is a DHCP relay?')],
        [user(route), user('For that lease: Observed: 13:15')],
        [user(route), user('For those routes: 203.0.113.88 is down')],
      ]) {
        final a = ask('For those routes: destination: 198.51.100.90', turns);
        expect(a.text, contains('active reasoning case in this chat'));
        expect(a.text, isNot(contains('via 203.0.113.1')));
      }
    },
  );

  test('a newer full case replaces older facts', () {
    final a = ask('For those routes: destination: 198.51.100.90', [
      user(route),
      user(route.replaceAll('203.0.113.', '192.0.2.')),
    ]);
    expect(a.text, contains('via 192.0.2.2'));
    expect(a.text, isNot(contains('via 203.0.113.2')));
  });

  test(
    'DHCP newer observation expires old certainty; a T2 override retains default T1',
    () {
      final a = ask('For that lease: Observed: 14:30', [
        user(lease),
        model('Old answer'),
        user('For that lease: T2: 6h'),
      ]);
      expect(a.text, contains('T1: 12:00:00'));
      expect(a.text, contains('T2: 14:00:00'));
      expect(a.text, contains('Expiry: 16:00:00'));
      expect(a.text, contains('if no newer valid ACK'));
      expect(a.readOnlyDiagnostics, isTrue);
    },
  );

  test(
    'incomplete anchor and ambiguous midnight are not valid corrections',
    () {
      final a = ask('For that lease: Observed: 00:10', [user(lease)]);
      expect(a.text, contains('could not safely apply'));
      expect(a.text, isNot(contains('Expiry:')));
      final b = ask('For that lease: Observed: 15:00', [
        user('DHCP timeline\nLease: 8h'),
      ]);
      expect(b.text, contains('active reasoning case'));
      final wrong = ask('For that lease: T2: 10h', [user(lease)]);
      expect(wrong.text, contains('could not safely apply'));
      expect(wrong.text, isNot(contains('Expiry:')));
      final c = ask('For that lease: ACK: 13:00', [user(lease)]);
      expect(c.text, contains('new lease binding'));
    },
  );
}
