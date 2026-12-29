import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/cross_device_evidence.dart';
import 'package:net_builder/services/ipv6_ra_dhcp_evidence.dart';

String ra(
  String source,
  int time,
  int life, {
  int hop = 255,
  int code = 0,
  String validation = 'confirmed',
}) =>
    'RA t=${time}s source=$source hop=$hop code=$code validation=$validation lifetime=${life}s m=1 o=0';
String input(String rows) =>
    'IPv6 RA DHCP evidence:\nObserver: CLIENT1 eth0\nWindow: 120s\n$rows';
String? reply(String text) =>
    Ipv6RaDhcpEvidence.reply(input(text), arabic: false);

void main() {
  test(
    'a zero lifetime RA does not nominate a default even when a DHCPv6 address is reported',
    () {
      final result = reply(
        '${ra('fe80::1', 10, 0)}\nDHCPv6 Reply: ia-na-success 2001:db8::10\nDefault route: none',
      )!;
      expect(result, contains('lifetime zero'));
      expect(result, contains('IA_NA address'));
      expect(result, contains('does not supply an IPv6 default router'));
      expect(result, contains('host route snapshot shows no default route'));
    },
  );

  test(
    'correlates equivalent IPv6 next hop, preserving limits and DHCPv6 distinction',
    () {
      final result = reply(
        '${ra('fe80::1', 10, 180)}\nDHCPv6 Reply: noaddrsavail\nDefault route: via fe80:0:0:0:0:0:0:1',
      )!;
      expect(result, contains('about 70 seconds remaining'));
      expect(result, contains('matches an observed candidate'));
      expect(result, contains('reachability remain unverified'));
      expect(result, contains('does not invalidate'));
    },
  );

  test(
    'scopes lifetime to the exact sender; latest zero can withdraw only that sender',
    () {
      final result = reply(
        [
          ra('fe80::1', 5, 400),
          ra('fe80::2', 20, 800),
          ra('fe80:0:0:0:0:0:0:1', 100, 0),
          ra('fe80::3', 5, 25),
        ].join('\n'),
      )!;
      expect(result, contains('fe80:0:0:0:0:0:0:1: lifetime zero'));
      expect(result, contains('fe80::2: a default-router candidate'));
      expect(result, contains('fe80::3: the observed lifetime has expired'));
    },
  );

  test(
    'rejects wrong RA hop/code/source, incomplete validation and conflicting latest lifetime',
    () {
      final result = reply(
        [
          ra('fe80::1', 10, 180, hop: 254),
          ra('fe80::2', 11, 180, validation: 'unknown'),
          ra('2001:db8::3', 12, 181),
          ra('fe80::4', 14, 182, code: 1),
        ].join('\n'),
      )!;
      expect(result, contains('No validated RA'));
      expect(result, isNot(contains('remaining')));
      expect(
        reply('${ra('fe80::1', 20, 0)}\n${ra('fe80::1', 20, 1000)}'),
        contains('conflicting observations'),
      );
      expect(reply(ra('fe80::1', 121, 1000)), contains('Use Observer:'));
    },
  );

  test('enters chat as scoped read-only evidence, not generic IP advice', () {
    final text = input(ra('fe80::1', 10, 0));
    expect(
      CrossDeviceEvidence.review(text, arabic: false)?.text,
      contains('lifetime zero'),
    );
    expect(
      Ipv6RaDhcpEvidence.reply('Does IPv6 need an RA?', arabic: false),
      isNull,
    );
  });
}
