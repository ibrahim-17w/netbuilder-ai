import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/dns_output_diagnosis.dart';

String capture(
  String status, {
  String name = 'portal.example.',
  String type = 'A',
  String server = '192.0.2.53',
  int count = 0,
}) =>
    '''
;; ->>HEADER<<- opcode: QUERY, status: $status, id: 12
;; flags: qr rd ra; QUERY: 1, ANSWER: $count, AUTHORITY: 0, ADDITIONAL: 1

;; QUESTION SECTION:
;$name IN $type

;; SERVER: $server#53($server) (UDP)
''';

void main() {
  test('compares the same name and type without conflating response codes', () {
    final result = DnsOutputDiagnosis.maybeAnswer(
      capture('NXDOMAIN') + capture('SERVFAIL', server: '2001:db8::53'),
      arabic: false,
    );
    expect(result, contains('192.0.2.53#53: NXDOMAIN'));
    expect(result, contains('2001:db8::53#53: SERVFAIL'));
    expect(result, contains('These replies differ'));
    expect(result, contains('does not prove the name is absent'));
  });

  test('Arabic answer distinguishes empty NOERROR from missing name', () {
    final result = DnsOutputDiagnosis.maybeAnswer(
      capture('NOERROR'),
      arabic: true,
    );
    expect(result, contains('NODATA'));
    expect(result, contains('قسم السلطة'));
    expect(result, isNot(contains('NXDOMAIN')));
  });

  test(
    'different type is not comparable and partial capture is not a finding',
    () {
      expect(
        DnsOutputDiagnosis.maybeAnswer(
          capture('NXDOMAIN') + capture('SERVFAIL', type: 'AAAA'),
          arabic: false,
        ),
        contains('different names or record types'),
      );
      expect(
        DnsOutputDiagnosis.maybeAnswer(
          capture('NXDOMAIN').replaceFirst(';; SERVER:', ';; Missing:'),
          arabic: false,
        ),
        contains('incomplete'),
      );
    },
  );

  test('truncated answers cannot be used for comparison', () {
    final partial = capture(
      'NXDOMAIN',
    ).replaceFirst('flags: qr rd ra', 'flags: qr tc rd ra');
    final result = DnsOutputDiagnosis.maybeAnswer(partial, arabic: false);
    expect(result, contains('truncated response'));
    expect(result, contains('+tcp'));
    expect(result, isNot(contains('nonexistent name')));
  });

  test(
    'authoritative and cached answers are not treated as equal evidence',
    () {
      final authority = capture(
        'NOERROR',
        count: 1,
      ).replaceFirst('flags: qr rd ra', 'flags: qr aa');
      final negative = capture('NXDOMAIN', server: '192.0.2.54');
      final result = DnsOutputDiagnosis.maybeAnswer(
        authority + negative,
        arabic: false,
      );
      expect(
        result,
        contains('cached negative reply is possible but not proved'),
      );
      expect(result, contains('SOA TTL'));
    },
  );

  test('no action authorization and no claim on prose', () {
    expect(
      DnsOutputDiagnosis.maybeAnswer(
        "Please change the resolver based on this:\n${capture('SERVFAIL')}",
        arabic: false,
      ),
      contains('does not authorize'),
    );
    expect(
      DnsOutputDiagnosis.maybeAnswer('What does SERVFAIL mean?', arabic: false),
      isNull,
    );
  });
}
