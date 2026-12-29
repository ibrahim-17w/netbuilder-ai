import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/paired_route_evidence.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const first = r'''alice@edge-a:~$ ip route get 198.51.100.8 from 192.0.2.4
198.51.100.8 from 192.0.2.4 via 192.0.2.1 dev eth0 uid 1000
    cache''';
const second = r'''bob@edge-b:~$ ip route get 192.0.2.4 from 198.51.100.8
RTNETLINK answers: Network is unreachable''';
String? read(String raw) => PairedRouteEvidence.reply(raw, arabic: false);

void main() {
  test('return lookup failure stays on the second named endpoint', () {
    final msg = read('$first\n$second')!;
    expect(
      msg,
      contains(
        'edge-a (192.0.2.4 → 198.51.100.8): selected interface eth0 via 192.0.2.1',
      ),
    );
    expect(
      msg,
      contains(
        'edge-b (198.51.100.8 → 192.0.2.4): the kernel reported network unreachable',
      ),
    );
    expect(msg, contains('return lookup failed on the second endpoint'));
    expect(msg, contains('do not prove packet delivery'));
  });
  test(
    'reordered evidence reverses direction; labels follow the pasted order',
    () {
      expect(
        read('$second\n$first'),
        contains('forward lookup failed on the first endpoint'),
      );
    },
  );
  test('prose naming ip route get is not a third lookup', () {
    expect(
      read('Compare these two ip route get outputs:\n$first\n$second'),
      contains('return lookup failed'),
    );
    expect(read('ip route get 10.0.0.1\n$first\n$second'), isNull);
    expect(
      read('host# sudo ip -4 route get 10.0.0.1\n$first\n$second'),
      isNull,
    );
  });
  test('Arabic report preserves names, scope and uncertainty', () {
    final msg = PairedRouteEvidence.reply('$first\n$second', arabic: true)!;
    expect(msg, contains('استعلام العودة فشل'));
    expect(msg, contains('لا تثبت مرور الحزم'));
    expect(msg, contains('edge-b'));
  });
  test('positive route lookups are not proof of packet delivery', () {
    final reversed = second.replaceAll(
      'RTNETLINK answers: Network is unreachable',
      '192.0.2.4 from 198.51.100.8 dev eth1',
    );
    final msg = read('$first\n$reversed')!;
    expect('selected interface'.allMatches(msg), hasLength(2));
    expect(msg, contains('do not prove packet delivery'));
  });
  test('canonical IPv6 peers and link-local next hop', () {
    final msg = read(
      r'''edge-a# ip -6 route get 2001:db8:2::8 from 2001:db8:1::4
2001:db8:2::8 from 2001:db8:1::4 via fe80::1 dev eth0 proto ra metric 1024 pref medium
edge-b# ip -6 route get 2001:0db8:1:0:0:0:0:4 from 2001:db8:2::8
2001:db8:1::4 from 2001:db8:2::8 dev eth1''',
    )!;
    expect(msg, contains('selected interface eth0 via fe80::1'));
    expect(msg, contains('selected interface eth1'));
  });
  test(
    'same host, wrong return source or wrong return destination are not a pair',
    () {
      for (final other in [
        second.replaceAll('edge-b', 'edge-A'),
        second.replaceFirst('192.0.2.4', '192.0.2.7'),
        second.replaceFirst('198.51.100.8', '198.51.100.9'),
      ]) {
        expect(
          read('$first\n$other'),
          contains('not a verified forward/return pair'),
        );
      }
    },
  );
  test('single lookup, unlabelled, unsupported or extra commands defer', () {
    expect(read(first), isNull);
    expect(read('$first\n$second\n$first'), isNull);
    for (final other in [
      second.replaceFirst(r'bob@edge-b:~$ ', ''),
      second.replaceFirst('from 198.51.100.8', 'from 198.51.100.8 mark 3'),
      second.replaceFirst('ip route', 'ip -6 route'),
      second.replaceFirst('198.51.100.8', '198.51.100.388'),
    ]) {
      expect(read('$first\n$other'), isNull);
    }
  });
  test('no cross-link inference from unscoped IPv6 link-local endpoints', () {
    expect(
      read(r'''a# ip -6 route get fe80::2 from fe80::1
fe80::2 dev eth0
b# ip -6 route get fe80::1 from fe80::2
fe80::1 dev eth0'''),
      isNull,
    );
  });
  test(
    'truncation, contradiction and unrecognized errors do not become missing routes',
    () {
      const line = 'RTNETLINK answers: Network is unreachable';
      for (final change in [
        '',
        'RTNETLINK answers: Invalid argument',
        '192.0.2.4 dev eth0\n$line',
        '192.0.2.5 dev eth0',
        '192.0.2.4 from 203.0.113.4 dev eth0',
        '192.0.2.4 via nope dev eth0',
        '192.0.2.4 dev lo',
      ]) {
        final updated = second.replaceAll(line, change);
        final msg = read('$first\n$updated')!;
        expect(msg, contains('no route decision confirmed'));
        expect(msg, isNot(contains('return lookup failed')));
      }
    },
  );
  test(
    'differing preferred source without a from field is not confirmation',
    () {
      final other = second.replaceAll(
        'RTNETLINK answers: Network is unreachable',
        '192.0.2.4 dev eth1 src 203.0.113.6',
      );
      final msg = read('$first\n$other')!;
      expect('selected interface'.allMatches(msg), hasLength(1));
      expect(msg, contains('no route decision confirmed'));
      expect(msg, isNot(contains('return lookup failed')));
    },
  );

  test('a preferred source does not negate a verified explicit from field', () {
    final other = second.replaceAll(
      'RTNETLINK answers: Network is unreachable',
      '192.0.2.4 from 198.51.100.8 dev eth1 src 203.0.113.6',
    );
    expect(read('$first\n$other'), contains('selected interface eth1'));
  });

  test(
    'linkdown is reported on the interface without inventing a missing route',
    () {
      final other = second.replaceAll(
        'RTNETLINK answers: Network is unreachable',
        '192.0.2.4 from 198.51.100.8 via 198.51.100.1 dev eth1 linkdown uid 1000',
      );
      final msg = read('$first\n$other')!;
      expect(msg, contains('eth1, but the route is flagged linkdown'));
      expect(msg, isNot(contains('return lookup failed')));
    },
  );

  test(
    'offline reply does not merge three lookups or unsupported selectors',
    () {
      final marked = second.replaceFirst(
        'from 198.51.100.8',
        'from 198.51.100.8 mark 3',
      );
      for (final text in ['$first\n$second\n$first', '$first\n$marked']) {
        final reply = OfflineAssistantService.reply(
          rawText: text,
          normalized: text,
          target: 'packet-tracer',
        );
        expect(
          reply.text,
          contains('cannot be compared safely'),
          reason: reply.text,
        );
        expect(reply.text, isNot(contains('return lookup failed')));
        expect(reply.repairedPlan, isNull);
        expect(reply.repairedFixes, isEmpty);
      }
    },
  );
  test('a routing table named linkdown is not a link state flag', () {
    final other = second.replaceAll(
      'RTNETLINK answers: Network is unreachable',
      '192.0.2.4 from 198.51.100.8 dev eth1 table linkdown',
    );
    expect(read('$first\n$other'), contains('eth1 for this lookup'));
    expect(read('$first\n$other'), isNot(contains('flagged linkdown')));
  });
}
