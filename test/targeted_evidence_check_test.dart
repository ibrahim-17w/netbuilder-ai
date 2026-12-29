import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const evidence = '''
DHCP next evidence:
Transaction: A123
Evidence transaction: A123
Trunk: forwarding
Selected pool: has-room
Server view: unknown
''';

void main() {
  test(
    'asks the next discriminating check instead of revisiting known data',
    () {
      final a = OfflineAssistantService.reply(
        rawText: evidence,
        normalized: evidence,
        target: 'packet-tracer',
      );
      expect(a.text, contains('server capture contain the matching DISCOVER'));
      expect(a.text, contains('do not need repeating'));
      expect(a.readOnlyDiagnostics, isTrue);
      expect(a.repairedPlan, isNull);
    },
  );

  final cases = <String, String>{
    'matched-offer': 'same OFFER at the client-facing relay',
    'matched-discover': 'server log for an OFFER or an explicit refusal',
    'no-matching-discover': 'DISCOVER entering the relay',
  };
  for (final entry in cases.entries) {
    test('moves to the next check with ${entry.key}', () {
      final raw = evidence.replaceFirst('unknown', entry.key);
      final a = OfflineAssistantService.reply(
        rawText: raw,
        normalized: raw,
        target: 'packet-tracer',
      );
      expect(a.text, contains(entry.value));
      expect(a.repairedPlan, isNull);
    });
  }

  test('ignores a server OFFER tied to another transaction', () {
    final raw = evidence
        .replaceFirst(
          'Evidence transaction: A123',
          'Evidence transaction: B234',
        )
        .replaceFirst('unknown', 'matched-offer');
    final a = OfflineAssistantService.reply(
      rawText: raw,
      normalized: raw,
      target: 'packet-tracer',
    );
    expect(a.text, contains('different capture cannot rule anything out'));
    expect(a.text, isNot(contains('same OFFER at the client-facing relay')));
  });

  test('prioritizes the known forwarding boundary over pool inspection', () {
    final raw = evidence.replaceFirst('forwarding', 'blocked');
    final a = OfflineAssistantService.reply(
      rawText: raw,
      normalized: raw,
      target: 'packet-tracer',
    );
    expect(a.text, contains('ingress and egress of the identified trunk'));
  });

  test('asks for a server refusal before confirming exhaustion caused it', () {
    final raw = evidence.replaceFirst('has-room', 'exhausted');
    final a = OfflineAssistantService.reply(
      rawText: raw,
      normalized: raw,
      target: 'packet-tracer',
    );
    expect(a.text, contains('not proof the request arrived or was refused'));
  });

  test('does not treat an unknown pool as already checked', () {
    final raw = evidence.replaceFirst('has-room', 'unknown');
    final a = OfflineAssistantService.reply(
      rawText: raw,
      normalized: raw,
      target: 'packet-tracer',
    );
    expect(a.text, contains('neither transport nor allocation'));
  });
}
