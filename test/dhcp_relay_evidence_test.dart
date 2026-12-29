import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/dhcp_relay_evidence.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const pair = '''
DHCPv4 client-link vlan41:
DISCOVER xid=0x41 chaddr=02:00:00:00:00:41 giaddr=0.0.0.0
DHCPv4 server-link uplink:
DISCOVER xid=0x00000041 chaddr=02:00:00:00:00:41 giaddr=192.0.2.1
OFFER xid=0x41 chaddr=02:00:00:00:00:41 giaddr=192.0.2.1 server-id=198.51.100.5 yiaddr=192.0.2.88
''';
String? read(String text) => DhcpRelayEvidence.reply(text, arabic: false);

void main() {
  test('the same relayed Discover has different giaddr on different links', () {
    final msg = read(pair)!;
    expect(msg, contains('matching DISCOVER appears at both capture points'));
    expect(msg, contains('giaddr: vlan41 0.0.0.0; uplink 192.0.2.1'));
    expect(msg, contains('no matching OFFER in the client-side snippet'));
    expect(msg, contains('does not establish packet loss or a root cause'));
  });

  test('a matching offer on both links does not prove the lease', () {
    final text = pair.replaceFirst(
      'DHCPv4 server-link uplink:',
      'OFFER xid=0x41 chaddr=02:00:00:00:00:41 giaddr=192.0.2.1 server-id=198.51.100.5 yiaddr=192.0.2.88\n'
          'DHCPv4 server-link uplink:',
    );
    expect(read(text), contains('does not prove ACK or a bound lease'));
    expect(read(text), isNot(contains('has no matching OFFER')));
    expect(
      read(
        text.replaceFirst('server-id=198.51.100.5', 'server-id=198.51.100.6'),
      ),
      contains('has no matching OFFER'),
    );
  });

  test('the same xid alone does not join different clients', () {
    final msg = read(
      pair.replaceFirst('02:00:00:00:00:41', '02:00:00:00:00:42'),
    );
    expect(msg, contains('an xid alone can collide'));
    expect(msg, isNot(contains('matching DISCOVER')));
  });

  test('missing point or malformed address asks for evidence', () {
    expect(
      read(pair.replaceAll('192.0.2.1', '999.0.2.1')),
      contains('Supply one named'),
    );
    expect(
      read(pair.replaceFirst('server-link uplink', 'server-link vlan41')),
      contains('Supply one named'),
    );
    expect(read('Why do I have a DHCP relay?'), isNull);
  });

  test(
    'real keyless assistant gives the diagnosis without proposing edits',
    () {
      final reply = OfflineAssistantService.reply(
        rawText: pair,
        normalized: pair,
        target: 'packet-tracer',
      );
      expect(
        reply.text,
        contains('no matching OFFER in the client-side snippet'),
      );
      expect(reply.readOnlyDiagnostics, isTrue);
      expect(reply.repairedPlan, isNull);
      expect(reply.repairedFixes, isEmpty);
    },
  );
  test('accepts a brief question, fences and different field orders', () {
    final text = pair.replaceFirst(
      'xid=0x41 chaddr=02:00:00:00:00:41 giaddr=0.0.0.0',
      'GIADDR=0.0.0.0 CHADDR=02:00:00:00:00:41 XID=0x0041',
    );
    final wrapped =
        'Can you compare these two DHCP captures?\n'
        '\u0060\u0060\u0060text\n$text\u0060\u0060\u0060';
    expect(
      read(wrapped),
      contains('matching DISCOVER appears at both capture points'),
    );
  });

  test('duplicate fields and unknown selectors never get silently merged', () {
    for (final token in ['xid=0xab', 'giaddr=192.0.2.2', 'vrf=BLUE']) {
      final text = pair.replaceFirst('giaddr=0.0.0.0', 'giaddr=0.0.0.0 $token');
      expect(read(text), contains('Supply one named'));
      expect(read(text), isNot(contains('matching DISCOVER')));
    }
  });
}
