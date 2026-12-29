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
  group('same-status address comparisons', () {
    String answer(
      String server,
      List<String> rows, {
      String type = 'A',
      int? count,
    }) =>
        capture(
          'NOERROR',
          type: type,
          server: server,
          count: count ?? rows.length,
        ).replaceFirst(
          ';; SERVER:',
          ';; ANSWER SECTION:\n${rows.join('\n')}\n\n;; SERVER:',
        );

    test('two successful responses can return different addresses', () {
      final result = DnsOutputDiagnosis.maybeAnswer(
        answer('192.0.2.53', ['portal.example. 300 IN A 192.0.2.10']) +
            answer('192.0.2.54', ['portal.example. 20 IN A 198.51.100.9']),
        arabic: false,
      );
      expect(result, contains('address sets differ'));
      expect(result, contains('192.0.2.53#53: 192.0.2.10'));
      expect(result, contains('192.0.2.54#53: 198.51.100.9'));
      expect(result, contains('does not identify a fault'));
    });

    test('order, case, IPv6 notation and TTL do not make sets different', () {
      final first = answer('192.0.2.53', [
        'Portal.Example. 300 IN AAAA 2001:0db8:0:0:0:0:0:1',
        'portal.example. 300 IN AAAA 2001:db8::2',
      ], type: 'AAAA');
      final second = answer('192.0.2.54', [
        'portal.example. 20 IN AAAA 2001:DB8::2',
        'portal.example. 20 IN AAAA 2001:db8::1',
      ], type: 'AAAA');
      final result = DnsOutputDiagnosis.maybeAnswer(
        first + second,
        arabic: false,
      );
      expect(result, contains('address sets match'));
      expect(result, isNot(contains('address sets differ')));
    });

    test('truncated sections and aliases do not silently look equal', () {
      const direct = 'portal.example. 300 IN A 192.0.2.10';
      final first = answer('192.0.2.53', [direct]);
      for (final other in [
        answer('192.0.2.54', [direct], count: 2),
        answer('192.0.2.54', ['portal.example. 300 IN CNAME target.example.']),
        answer('192.0.2.54', ['unrelated.example. 300 IN A 192.0.2.10']),
        answer('192.0.2.54', ['portal.example. 300 IN A 0xC0.0.2.10']),
      ]) {
        final result = DnsOutputDiagnosis.maybeAnswer(
          first + other,
          arabic: false,
        );
        expect(result, contains('do not establish comparable address sets'));
        expect(result, isNot(contains('address sets match')));
      }
    });

    test('empty and positive NOERROR results are kept distinct', () {
      final result = DnsOutputDiagnosis.maybeAnswer(
        capture('NOERROR') +
            answer('192.0.2.54', ['portal.example. 300 IN A 192.0.2.10']),
        arabic: false,
      );
      expect(result, contains('the other is empty'));
      expect(result, contains('before calling it NODATA'));
    });
  });
}
