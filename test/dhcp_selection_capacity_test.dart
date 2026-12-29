import 'package:net_builder/models/chat_message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const report = '''
DHCP capacity: 192.0.2.64/27
Pool: 192.0.2.65-192.0.2.94
Exclusions: 192.0.2.65-192.0.2.71, 192.0.2.93-192.0.2.94
Bindings: 192.0.2.72-192.0.2.89
Conflicts: none
Inventory: same-time
Demand: 2
Relay address: 192.0.2.97
''';

AssistantReply ask(String text) => OfflineAssistantService.reply(
  rawText: text,
  normalized: text,
  target: 'packet-tracer',
);

void main() {
  test(
    'free addresses in the expected scope do not explain an off-scope transaction',
    () {
      final a = ask('$report\nSelection: giaddr-only');
      expect(a.text, contains('= 3 free'));
      expect(
        a.text,
        contains('192.0.2.97 is outside the expected 192.0.2.64/27'),
      );
      expect(a.text, contains('do not establish capacity for that client'));
      expect(a.text, isNot(contains('covers the stated demand')));
      expect(a.readOnlyDiagnostics, isTrue);
      expect(a.repairedPlan, isNull);
    },
  );

  test('a reported server-honored link selection changes the deduction', () {
    final a = ask(
      '$report\nSelection: link-selection\nSelection address: 192.0.2.64',
    );
    expect(a.text, contains('server-honored link selection'));
    expect(
      a.text,
      contains('points at the expected network address 192.0.2.64/27'),
    );
    expect(a.text, isNot(contains('covers the stated demand')));
    expect(a.text, contains('not necessarily the exact allocation pool'));
    expect(
      a.text,
      isNot(contains('do not establish capacity for that client')),
    );
  });

  test(
    'capture with unknown selection policy is not proof of pool selection',
    () {
      final a = ask(report);
      expect(a.text, contains('= 3 free'));
      expect(a.text, contains('actual pool selection is not confirmed'));
      expect(a.text, isNot(contains('covers the stated demand')));
      expect(a.text, isNot(contains('is outside the expected')));
    },
  );

  for (final lastOctet in [64, 95]) {
    test('expected network/broadcast $lastOctet is not usable giaddr', () {
      final a = ask(
        '${report.replaceAll('192.0.2.97', '192.0.2.$lastOctet')}\nSelection: giaddr-only',
      );
      expect(a.text, contains('not a usable relay interface address'));
      expect(a.text, isNot(contains('covers the stated demand')));
      expect(a.repairedPlan, isNull);
    });
  }

  test('an interior link-selection address does not prove the subnet', () {
    final a = ask(
      '$report\nSelection: link-selection\nSelection address: 192.0.2.72',
    );
    expect(a.text, contains('is not its network address'));
    expect(a.text, isNot(contains('covers the stated demand')));
  });

  test('an off-scope shortage is confined to the expected pool', () {
    final a = ask(
      '${report.replaceAll('Demand: 2', 'Demand: 5')}\nSelection: giaddr-only',
    );
    expect(a.text, contains('expected pool alone is short by 2'));
    expect(
      a.text,
      contains('does not establish a shortage in the client-selected pool'),
    );
  });

  test('a selector mode cannot silently borrow the other selector field', () {
    final a = ask('$report\nSelection: link-selection');
    expect(a.text, contains('Provide the effective selection address'));
    expect(a.text, isNot(contains('covers the stated demand')));
  });

  test(
    'Arabic answers preserve the subnet mismatch and read-only behavior',
    () {
      final a = ask(
        'ليش ما عم ياخد عنوان مع إنو في سعة؟\n$report\nSelection: giaddr-only',
      );
      expect(a.text, contains('خارج الشبكة المتوقعة'));
      expect(a.text, contains('192.0.2.97'));
      expect(a.repairedPlan, isNull);
    },
  );

  for (final base in [0, 32, 64, 96, 128, 160, 192, 224]) {
    test(
      'new /27 at $base keeps overlapping inventory and selector separate',
      () {
        final alternate = (base ^ 32) + 7;
        final a = ask('''
DHCP capacity: 198.51.100.$base/27
Pool: 198.51.100.$base-198.51.100.${base + 31}
Exclusions: 198.51.100.${base + 1}-198.51.100.${base + 4}
Bindings: 198.51.100.${base + 5}-198.51.100.${base + 16}
Conflicts: 198.51.100.${base + 15}-198.51.100.${base + 18}
Inventory: same-time
Demand: 10
Relay address: 198.51.100.$alternate
Selection: giaddr-only
''');
        expect(a.text, contains('= 12 free'));
        expect(
          a.text,
          contains('198.51.100.$alternate is outside the expected'),
        );
        expect(a.text, isNot(contains('covers the stated demand')));
      },
    );
  }

  test(
    'corrected selection policy reuses capacity facts without trusting the old selector',
    () {
      final corrected = OfflineAssistantService.reply(
        rawText: 'For that pool: Selection: giaddr-only',
        normalized: 'For that pool: Selection: giaddr-only',
        target: 'packet-tracer',
        history: [
          const ChatMessage(
            role: 'user',
            text:
                '$report\nSelection: link-selection\nSelection address: 192.0.2.64',
          ),
        ],
      );
      expect(corrected.text, contains('= 3 free'));
      expect(corrected.text, contains('192.0.2.97 is outside the expected'));
      expect(corrected.text, isNot(contains('server-honored link selection')));
      expect(corrected.repairedPlan, isNull);
    },
  );
}
