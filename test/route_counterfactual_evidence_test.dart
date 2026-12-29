import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

AssistantReply ask(String prompt) => OfflineAssistantService.reply(
  rawText: prompt,
  normalized: prompt,
  target: 'packet-tracer',
);

const routes = '''
Routing candidates:
198.51.100.0/24 via 203.0.113.1 AD 1 ready
198.51.100.64/26 via 203.0.113.9 AD 110 ready
198.51.100.64/26 via 203.0.113.7 AD 140 ready
198.51.100.77/32 via 203.0.113.5 AD 255 ready
Destinations: 198.51.100.77, 198.51.100.128
If 203.0.113.9 fails
''';

void main() {
  test(
    'compares candidates then prefixes, and changes only affected destinations',
    () {
      final result = ask('Which traffic moves after the loss?\n$routes');
      expect(
        result.text,
        contains('198.51.100.77: 198.51.100.64/26 via 203.0.113.9'),
      );
      expect(
        result.text,
        contains('198.51.100.77: 198.51.100.64/26 via 203.0.113.7'),
      );
      expect(
        '198.51.100.128: 198.51.100.0/24 via 203.0.113.1'.allMatches(
          result.text,
        ),
        hasLength(2),
      );
      expect(result.text, isNot(contains('via 203.0.113.5')));
      expect(result.readOnlyDiagnostics, isTrue);
      expect(result.repairedPlan, isNull);
    },
  );
  test('an unknown next-hop may change prefix choice even with higher AD', () {
    final result = ask('''
Candidate routes:
192.0.2.0/24 via 203.0.113.13 AD 1 ready
192.0.2.224/27 via 203.0.113.23 AD 240
192.0.2.252/30 via 203.0.113.33 AD 5 unresolved
Targets: 192.0.2.254 and 192.0.2.223
''');
    expect(result.text, contains('192.0.2.254: not uniquely determined'));
    expect(result.text, contains('192.0.2.224/27 via 203.0.113.23'));
    expect(result.text, contains('192.0.2.223: 192.0.2.0/24 via 203.0.113.13'));
    expect(result.text, isNot(contains('via 203.0.113.33')));
  });
  test(
    'withdrawal exposes known discard and then a broader prefix for other hosts',
    () {
      final result = ask('''
Routing candidates:
0.0.0.0/0 via 192.0.2.2 AD 1 ready
203.0.113.0/24 via Null0 AD 210 ready
203.0.113.16/28 via 192.0.2.6 AD 245 ready
Destinations: 203.0.113.29, 198.51.100.29
Without 192.0.2.6
''');
      expect(
        result.text,
        contains('203.0.113.29: 203.0.113.16/28 via 192.0.2.6'),
      );
      expect(
        result.text,
        contains('203.0.113.29: 203.0.113.0/24 via Null0 (AD 210) [discard]'),
      );
    },
  );
  test(
    'tied candidates or no solid route do not earn definitive forwarding',
    () {
      final result = ask('''
Routing candidates:
203.0.113.160/27 via 192.0.2.90 AD 90 unknown
203.0.113.160/27 via 192.0.2.92 AD 90 unknown
Destinations: 203.0.113.171
''');
      expect(result.text, contains('not uniquely determined'));
      expect(result.text, contains('no eligible route is also possible'));
      expect(result.text, contains('A tie does not prove ECMP'));
    },
  );
  test(
    'contradictory or incomplete facts do not turn into a route prescription',
    () {
      final a = ask(
        routes.replaceFirst(
          'Destinations:',
          '198.51.100.64/26 via 203.0.113.7 AD 140 unresolved\nDestinations:',
        ),
      );
      expect(a.text, contains('conflicting reachability facts'));
      expect(a.repairedPlan, isNull);
      final b = ask(routes.replaceFirst('110 ready', '???'));
      expect(b.text, contains('Omitted reachability is unknown'));
      expect(b.text, isNot(contains('77: 198.51.100')));
    },
  );
  test('Arabic prompt derives the same change from machine fields', () {
    final result = ask('ما المسار إذا تعطلت القفزة؟\n$routes');
    expect(result.text, contains('إذا تعطّلت القفزة'));
    expect(
      result.text,
      contains('198.51.100.77: 198.51.100.64/26 via 203.0.113.7'),
    );
  });

  for (final x in [7, 18, 44, 65, 87, 123, 141, 165, 187, 197, 216, 241]) {
    test('fresh subnet and permuted candidates $x', () {
      final exact = '10.19.$x.128/25';
      final aggregate = '10.19.$x.0/24';
      final first = '172.20.$x.5',
          second = '172.20.$x.12',
          wider = '172.20.$x.17';
      final rows = [
        '$exact via $second AD 190 ready',
        '$aggregate via $wider AD 2 ready',
        '$exact via $first AD 155 ready',
      ];
      final reordered = x.isEven
          ? rows.reversed
          : [...rows.skip(1), rows.first];
      final a = ask(
        [
          'Routing candidates:',
          ...reordered,
          'Destinations: 10.19.$x.129, 10.19.$x.127',
          'If $first fails',
        ].join('\n'),
      ).text;
      expect(a, contains('10.19.$x.129: $exact via $first'));
      expect(a, contains('10.19.$x.129: $exact via $second'));
      expect('10.19.$x.127: $aggregate via $wider'.allMatches(a), hasLength(2));
    });
  }
}
