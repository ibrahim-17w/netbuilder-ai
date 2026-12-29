import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/ios_route_pair_evidence.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const flow = 'Flow: R-A 192.0.2.10 -> R-B 198.51.100.10';
String lookup(String router, String address, {bool discard = false}) =>
    '$router#show ip route $address\n'
    'Routing entry for $address/32\n'
    '  Known via "static", distance 1, metric 0\n'
    '  Routing Descriptor Blocks:\n'
    '${discard ? "  * directly connected, via Null0" : "  * 203.0.113.1"}\n'
    '      Route metric is 0, traffic share count is 1';

String read(String left, String right) =>
    IosRoutePairEvidence.reply('$flow\n$left\n$right', arabic: false)!;

void main() {
  for (final reverse in [false, true]) {
    test(
      'exact lookups localize the ${reverse ? "return" : "forward"} discard',
      () {
        final left = lookup('R-A', '198.51.100.10', discard: !reverse);
        final right = lookup('R-B', '192.0.2.10', discard: reverse);
        final report = read(right, left);
        expect(
          report,
          contains(
            '${reverse ? "return" : "forward"} lookup selects a discard',
          ),
        );
        expect(report, contains('Verify the active policy and live traffic'));
        final response = OfflineAssistantService.reply(
          rawText: '$flow\n$right\n$left',
          normalized: '$flow\n$right\n$left',
          target: 'packet-tracer',
        );
        expect(response.readOnlyDiagnostics, isTrue);
        expect(response.repairedPlan, isNull);
      },
    );
  }
  test('healthy control is not reported as proven reachable', () {
    final report = read(
      lookup('R-A', '198.51.100.10'),
      lookup('R-B', '192.0.2.10'),
    );
    expect(report, contains('forwarding is not proved'));
    expect(report, isNot(contains('selects a discard')));
  });
  test(
    'wrong role or incomplete and competing route rows do not prove a drop',
    () {
      final left = lookup('R-A', '198.51.100.10');
      final wrong = read(left, lookup('R-B', '198.51.100.10', discard: true));
      expect(wrong, contains('one named IOS'));
      final result = read(
        left,
        '${lookup('R-B', '192.0.2.10', discard: true)}\n  * 203.0.113.2',
      );
      expect(result, contains('not enough consistent output'));
      expect(result, isNot(contains('selects a discard')));
    },
  );
  test('a starred discard cannot hide a second unstarred descriptor', () {
    final left = lookup('R-A', '198.51.100.10', discard: true);
    final right = lookup('R-B', '192.0.2.10');
    final mixed = read(
      '$left\n    203.0.113.2\n      Route metric is 0, traffic share count is 1',
      right,
    );
    expect(mixed, contains('not enough consistent output'));
    expect(mixed, isNot(contains('selects a discard')));
  });
  test(
    'a marked line is not evidence without a recognizable route descriptor',
    () {
      final left = lookup('R-A', '198.51.100.10');
      for (final right in [
        lookup(
          'R-B',
          '192.0.2.10',
        ).replaceFirst('203.0.113.1', 'not a next hop'),
        lookup('R-B', '192.0.2.10').replaceFirst('203.0.113.1', '999.0.113.1'),
        lookup(
          'R-B',
          '192.0.2.10',
          discard: true,
        ).replaceFirst('Known via "static"', 'Known via "ospf"'),
        lookup('R-B', '192.0.2.10', discard: true).replaceFirst(
          'directly connected, via Null0',
          'unexpected label via Null0',
        ),
      ]) {
        final report = read(left, right);
        expect(
          report,
          contains('R-B -> 192.0.2.10: not enough consistent output'),
        );
        expect(report, isNot(contains('selects a discard')));
      }
    },
  );
}
