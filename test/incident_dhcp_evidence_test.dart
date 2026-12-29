import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const head =
    'DHCP incident: no-ip transaction=client-x9 path=sw1/Gi1/VLAN40 at=2026-12-29T19:15:00Z';
const first = '$head\nTrunk: forwarding';
const second =
    'DHCP incident: no-ip transaction=client-x9 path=sw1/Gi1/VLAN40 at=2026-12-29T19:16:00Z\nSelected pool: has-room';

void main() {
  test('uses matching user evidence across chat turns', () {
    final a = OfflineAssistantService.reply(
      rawText: second,
      normalized: second,
      target: 'packet-tracer',
      history: const [
        ChatMessage(role: 'user', text: first),
        ChatMessage(role: 'model', text: 'Not evidence'),
      ],
    );
    expect(a.text, contains('trunk: forwarding'));
    expect(a.text, contains('server capture contain the matching DISCOVER'));
    expect(a.readOnlyDiagnostics, isTrue);
    expect(a.repairedPlan, isNull);
  });
  for (final earlier in [
    first.replaceAll('client-x9', 'other'),
    first.replaceAll('VLAN40', 'VLAN50'),
    first.replaceAll('19:15:00', '18:55:00'),
    first.replaceAll('19:15:00', '19:17:00'),
  ]) {
    test('rejects mixed, old, or future observations: $earlier', () {
      final a = OfflineAssistantService.reply(
        rawText: second,
        normalized: second,
        target: 'packet-tracer',
        history: [ChatMessage(role: 'user', text: earlier)],
      );
      expect(a.text, isNot(contains('trunk: forwarding')));
    });
  }
  test('does not silently resolve same-time conflict', () {
    final a = OfflineAssistantService.reply(
      rawText: '$head\nTrunk: blocked',
      normalized: '$head\nTrunk: blocked',
      target: 'packet-tracer',
      history: const [ChatMessage(role: 'user', text: first)],
    );
    expect(a.text, contains('conflicting observations'));
    expect(
      a.text,
      isNot(contains('ingress and egress of the identified trunk')),
    );
  });
}
