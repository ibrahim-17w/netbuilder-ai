import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/dhcp_capacity_evidence.dart';

const _union = '''
DHCP capacity: 192.0.2.0/26
Pool: 192.0.2.0-192.0.2.63
Exclusions: 192.0.2.1-192.0.2.9, 192.0.2.7-192.0.2.12, 192.0.2.60-192.0.2.62
Bindings: 192.0.2.13-192.0.2.39, 192.0.2.17
Conflicts: 192.0.2.36-192.0.2.42, 192.0.2.61
Demand: 18
Inventory: same-time
''';

const _peerDown = '''
DHCP capacity: 192.0.2.64/26
Pool: 192.0.2.98-192.0.2.122
Exclusions: none
Bindings: 192.0.2.98-192.0.2.117
Conflicts: none
Demand: 18
Inventory: same-time
Peer: unavailable non-synchronizing
Peer pool: 192.0.2.70-192.0.2.97
''';

String read(String text, {bool arabic = false}) =>
    DhcpCapacityEvidence.reply(text, arabic: arabic)!;

void main() {
  test('clips host endpoints and subtracts inclusive unique reservations', () {
    final out = read('Will 18 new devices fit?\n$_union');
    expect(out, contains('47 eligible − 30 unique'));
    expect(out, contains('= 17 free'));
    expect(out, contains('192.0.2.43–192.0.2.59'));
    expect(out, contains('short by 1'));
    expect(out, contains('does not verify relay reachability'));
  });

  test('a non-synchronizing failed peer contributes no capacity', () {
    final out = read(_peerDown);
    expect(out, contains('25 eligible − 20 unique'));
    expect(out, contains('= 5 free'));
    expect(out, contains('short by 13'));
    expect(out, contains('No addresses from the peer pool'));
  });

  test('independent overlapping ranges are withheld, not borrowed', () {
    final out = read('''
DHCP capacity: 192.0.2.0/26
Pool: 192.0.2.10-192.0.2.30
Exclusions: none
Bindings: 192.0.2.15-192.0.2.16
Conflicts: 192.0.2.16-192.0.2.18
Demand: 12
Inventory: same-time
Peer: unavailable non-synchronizing
Peer pool: 192.0.2.25-192.0.2.45
''');
    expect(out, contains('Withheld 6'));
    expect(out, contains('15 eligible − 4 unique'));
    expect(out, contains('= 11 free'));
    expect(out, contains('short by 1'));
  });

  test(
    'missing or unsynchronized inventory leaves actual capacity unknown',
    () {
      for (final input in [
        _union.replaceFirst('Inventory: same-time', 'Inventory: unknown'),
        _union.replaceFirst('Inventory: same-time', ''),
        _union.replaceFirst('Conflicts: ', 'Unrelated: '),
        _union.replaceFirst(RegExp(r'Conflicts: [^\n]+'), 'Conflicts: unknown'),
      ]) {
        final out = read(input);
        expect(out, isNot(contains('= 17 free')));
        expect(out, isNot(contains('short by 1 address')));
        expect(
          out,
          anyOf(
            contains('actual free'),
            contains('Actual free'),
            contains('Use one'),
          ),
        );
      }
    },
  );

  test(
    'a configured ceiling can rule out demand despite missing inventory',
    () {
      final input = _union
          .replaceFirst('Inventory: same-time', 'Inventory: unknown')
          .replaceFirst('Demand: 18', 'Demand: 49');
      final out = read(input);
      expect(out, contains('Configured-only ceiling: 47'));
      expect(out, contains('configured ceiling is short by 2'));
      expect(out, isNot(contains('= 17 free')));
    },
  );

  test(
    'large ranges use inclusive interval arithmetic and clip out-of-scope data',
    () {
      final out = read('''
DHCP capacity: 198.51.0.0/16
Pool: 198.50.255.254-198.52.0.4
Exclusions: 198.50.255.255-198.51.0.2
Bindings: 198.51.1.0, 198.52.0.2
Conflicts: 198.51.1.0, 203.0.113.10
Demand: 65531
Inventory: same-time
''');
      expect(out, contains('65532 eligible − 1 unique'));
      expect(out, contains('= 65531 free'));
      expect(out, contains('0 address(es) remaining'));
    },
  );

  test(
    'invalid ranges, contradictory scope, and omitted exclusions do not infer capacity',
    () {
      for (final input in [
        _union.replaceFirst('192.0.2.0/26', '192.0.2.1/26'),
        _union.replaceFirst('192.0.2.0-192.0.2.63', '192.0.2.63-192.0.2.0'),
        _union.replaceFirst(RegExp(r'Exclusions: [^\n]+'), ''),
        '$_union\nPool: 192.0.2.35',
      ]) {
        expect(read(input), contains('Use one DHCP capacity'));
      }
    },
  );

  test('Arabic field names and digits preserve one answer and its scope', () {
    final out = read('''
سعة DHCP: ١٩٢.٠.٢.٠/٢٩
النطاق: ١٩٢.٠.٢.٠-١٩٢.٠.٢.٧
الاستثناءات: ١٩٢.٠.٢.١
الإيجارات: ١٩٢.٠.٢.٢، ١٩٢.٠.٢.٣
التعارضات: ١٩٢.٠.٢.٣
الطلب: ٣
الجرد: نفس الوقت
''', arabic: true);
    expect(out, contains('= 3 حراً'));
    expect(out, contains('192.0.2.4–192.0.2.6'));
    expect(out, contains('إمكانية الوصول'));
  });

  test('ordinary DHCP evidence is not consumed', () {
    expect(
      DhcpCapacityEvidence.reply('R1#show ip dhcp pool OFFICE', arabic: false),
      isNull,
    );
  });

  test('peer ownership missing is not proof the stated demand fits', () {
    final out = read(
      _peerDown
          .replaceFirst('Demand: 18', 'Demand: 3')
          .replaceFirst(
            'Peer pool: 192.0.2.70-192.0.2.97',
            'Peer pool: unknown',
          ),
    );
    expect(out, contains('At most 5'));
    expect(out, contains('Do not conclude'));
    expect(out, isNot(contains('covers the stated demand')));
  });

  test('new overlapping ranges are computed in actual offline chat', () {
    const facts = '''
DHCP capacity: 198.51.100.64/27
Pool: 198.51.100.64-198.51.100.95
Exclusions: 198.51.100.65-198.51.100.70, 198.51.100.68-198.51.100.72
Bindings: 198.51.100.73-198.51.100.80
Conflicts: 198.51.100.79-198.51.100.83
Demand: 12
Inventory: same-time
''';
    final a = OfflineAssistantService.reply(
      rawText: facts,
      normalized: facts,
      target: 'packet-tracer',
    );
    expect(a.text, contains('= 11 free'));
    expect(a.text, contains('short by 1'));
    expect(a.text, contains('198.51.100.84\u2013198.51.100.94'));
    expect(a.readOnlyDiagnostics, isTrue);
    expect(a.repairedPlan, isNull);
  });

  test('revised demand does not restore an unverified inventory', () {
    final turns = [
      const ChatMessage(role: 'user', text: _union),
      const ChatMessage(role: 'user', text: 'For that pool: Demand: 14'),
      const ChatMessage(
        role: 'user',
        text: 'For that pool: Inventory: unknown',
      ),
    ];
    AssistantReply ask(String text) => OfflineAssistantService.reply(
      rawText: text,
      normalized: text,
      target: 'packet-tracer',
      history: turns,
    );
    final lowered = ask('For that pool: Demand: 6');
    expect(lowered.text, contains('Configured-only ceiling: 47'));
    expect(lowered.text, contains('Demand: 6'));
    expect(lowered.text, isNot(contains('= 17 free')));
    expect(lowered.repairedPlan, isNull);
    final unsupported = ask('For that pool: Inventory: same-time');
    expect(unsupported.text, contains('could not safely apply'));
  });
}
