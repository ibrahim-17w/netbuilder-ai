import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/ipv6_ping_mtu_output.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const header = 'PING 2001:db8::9 (2001:db8::9) 1452 data bytes';
const ptb = 'From 2001:db8::1 icmp_seq=1 Packet too big: mtu=1400';
const local = 'ping: local error: message too long, mtu: 1400';
const footer = '''
--- 2001:db8::9 ping statistics ---
1 packets transmitted, 0 received, +1 errors, 100% packet loss, time 0ms
''';

void main() {
  test('raw iputils feedback yields a derived limit in offline chat', () {
    final text =
        'Why did the big probe fail?\n```console\n'
        '\$ ping -6 -n -c 1 -s 1452 2001:db8::9\n'
        '$header\n$ptb\n$footer```';
    final reply = OfflineAssistantService.reply(
      rawText: text,
      normalized: text,
      target: 'packet-tracer',
    );
    expect(reply.text, contains('at least 1500 bytes'));
    expect(reply.text, contains('by at least 100 bytes'));
    expect(reply.text, contains('1352 bytes of Echo data'));
    expect(reply.text, contains('does not guarantee delivery'));
    expect(reply.readOnlyDiagnostics, isTrue);
    expect(reply.repairedPlan, isNull);
  });

  test(
    'sender-local failure does not get presented as fresh router feedback',
    () {
      final actual = Ipv6PingMtuOutput.reply(
        '$header\n$local\n$footer',
        arabic: false,
      );
      expect(actual, contains('reported a local size error'));
      expect(actual, isNot(contains('Network Packet Too Big feedback')));
    },
  );

  test(
    'a healthy reply in a mixed run prevents a single working limit claim',
    () {
      final actual = Ipv6PingMtuOutput.reply(
        '$header\n$ptb\n1460 bytes from 2001:db8::9: icmp_seq=2 ttl=64 time=1 ms',
        arabic: false,
      );
      expect(actual, contains('mixed network evidence'));
      expect(actual, isNot(contains('1352 bytes of Echo data')));
    },
  );

  test('different router MTUs are reported separately', () {
    final actual = Ipv6PingMtuOutput.reply(
      '$header\n$ptb\nFrom 2001:db8::2 icmp_seq=2 Packet too big: mtu=1380',
      arabic: false,
    );
    expect(actual, contains('1380, 1400'));
    expect(actual, contains('mixed network evidence'));
  });

  test('minimum packet length below MTU requires the quote', () {
    final actual = Ipv6PingMtuOutput.reply(
      '${header.replaceFirst('1452', '1330')}\n$ptb',
      arabic: false,
    );
    expect(actual, contains('Inspect the quoted packet length'));
    expect(actual, isNot(contains('bytes of Echo data fit')));
  });

  for (final input in [
    '$header\n$footer',
    '$header\n$ptb\n$header\n$local',
    'PING 192.0.2.9 (192.0.2.9) 1452 data bytes\n$ptb',
    '$header\nFrom 192.0.2.1 icmp_seq=1 Packet too big: mtu=1400',
  ]) {
    test('does not classify unrelated or incomplete evidence: $input', () {
      expect(Ipv6PingMtuOutput.reply(input, arabic: false), isNull);
    });
  }

  test('iputils hostname format accepts no space before the address', () {
    final result = Ipv6PingMtuOutput.reply(
      'PING example.test(2001:db8::9) 1452 data bytes\n$ptb',
      arabic: false,
    );
    expect(result, contains('1352 bytes of Echo data'));
  });

  test('offline chat presents the arithmetic in Arabic', () {
    final text = 'ليش الفحص الكبير ما مر؟\n$header\n$ptb';
    final reply = OfflineAssistantService.reply(
      rawText: text,
      normalized: text,
      target: 'packet-tracer',
    );
    expect(reply.text, contains('1500 بايت'));
    expect(reply.text, contains('1352 بايت'));
  });
}
