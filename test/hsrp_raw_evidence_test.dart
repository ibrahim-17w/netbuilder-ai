import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const first = '''
Dist-A#show standby
Vlan72 - Group 90
  State is Active
  Virtual IP address is 198.51.100.65
  Local virtual MAC address is 0000.0c9f.f05a (v2 default)
  Preemption enabled
  Active router is local
  Standby router is 198.51.100.67, priority 101 (expires in 9.9 sec)
  Priority 104 (configured 124)
  Track object 17 state Down decrement 8
  Track object 89 state Down decrement 12
''';
const second = '''
Dist-B#show standby
Vlan72 - Group 90 State is Standby
  Virtual IP address is 198.51.100.65
  Local virtual MAC address is 0000.0c9f.f05a (v2 default)
  Preemption enabled
  Active router is 198.51.100.66, priority 104 (expires in 9.9 sec)
  Standby router is local Priority 101 (configured 101)
  Track object 22 state Up decrement 10
''';

AssistantReply reply(String raw) => OfflineAssistantService.reply(
  rawText: raw,
  normalized: raw,
  target: 'packet-tracer',
);

void main() {
  test(
    'two named full Cisco HSRP captures explain actual tracked priorities',
    () {
      final a = reply('Why did it not switch?\n$first\n$second');
      expect(a.text, contains('Dist-A Vlan72 is Active at 104'));
      expect(a.text, contains('124 - 20 = 104'));
      expect(a.text, contains('not proof of client traffic delivery'));
      expect(a.readOnlyDiagnostics, isTrue);
      expect(a.repairedPlan, isNull);
    },
  );

  test(
    'higher standby priority with preemption disabled follows observed output',
    () {
      final a = reply(
        '${first.replaceFirst('priority 101', 'priority 110')}\n'
        '${second.replaceFirst('enabled', 'disabled').replaceFirst('101 (configured 101)', '110 (configured 110)')}',
      );
      expect(a.text, contains('preemption is disabled'));
    },
  );

  test('wrong group, different VIP, or missing peer demand more evidence', () {
    for (final other in [
      '',
      second.replaceFirst('Group 90', 'Group 91'),
      second.replaceFirst('198.51.100.65', '198.51.100.99'),
    ]) {
      final a = reply('$first\n$other');
      expect(a.text, contains('Paste full show standby'));
      expect(a.text, isNot(contains('does not outrank')));
    }
  });

  test('stale peer priority defers diagnosis', () {
    final a = reply(
      '$first\n${second.replaceFirst('priority 104', 'priority 112')}',
    );
    expect(a.text, contains('disagree about roles, version or peer priority'));
    expect(a.text, isNot(contains('does not outrank')));
  });

  test('Arabic diagnosis preserves priority and names', () {
    final a = reply('لماذا لم تنتقل البوابة؟\n$first\n$second');
    expect(a.text, contains('صاحب الأولوية الفعلية الأعلى'));
    expect(a.text, contains('124 - 20 = 104'));
  });
}
