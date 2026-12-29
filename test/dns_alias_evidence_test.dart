import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/dns_alias_evidence.dart';

String capture(
  String query,
  List<String> rr, {
  String type = 'A',
  String view = 'branch-7',
  String sec = '00',
  String server = '192.0.2.53',
  String flags = 'qr rd ra',
  String status = 'NOERROR',
}) => [
  'View: $view',
  'At: 2026-12-29T12:00:${sec}Z',
  ';; ->>HEADER<<- opcode: QUERY, status: $status, id: 100',
  ';; flags: $flags; QUERY: 1, ANSWER: ${rr.length}, AUTHORITY: 0, ADDITIONAL: 0',
  ';; QUESTION SECTION:',
  ';$query IN $type',
  '',
  if (rr.isNotEmpty) ...[';; ANSWER SECTION:', ...rr],
  ';; SERVER: $server#53($server) (UDP)',
].join('\n');

const ab = 'WWW.example. 60 IN CNAME edge.example.';
const bc = 'edge.example. 60 IN CNAME vip.example.';
const ip = 'vip.example. 30 IN A 192.0.2.45';
String answer(String a, String b, {bool arabic = false}) =>
    DnsAliasEvidence.reply('DNS alias trace:\n$a\n$b', arabic: arabic)!;

void main() {
  final a = capture('www.example.', [ab]);
  final b = capture('edge.example.', [bc, ip], sec: '05');
  test('ordinary DNS chat is not intercepted', () {
    expect(
      DnsAliasEvidence.reply('Does this alias resolve?\n$a', arabic: false),
      isNull,
    );
    expect(
      DnsAliasEvidence.reply('DNS alias trace extra', arabic: false),
      isNull,
    );
  });
  test('two complete scoped replies join at the actual CNAME target', () {
    final out = answer(a, b);
    expect(
      out,
      contains('www.example. → edge.example. → vip.example. → 192.0.2.45'),
    );
    expect(out, contains('does not prove connectivity'));
  });
  test('one missing answer vs an explicit alias cycle', () {
    final gap = answer(a, capture('edge.example.', [], sec: '05'));
    expect(gap, contains('Incomplete'));
    expect(gap, contains('does not establish NXDOMAIN'));
    final loop = answer(
      a,
      capture('edge.example.', [
        'edge.example. 30 IN CNAME www.example.',
      ], sec: '05'),
    );
    expect(
      loop,
      contains(
        'Observed alias loop: www.example. → edge.example. → www.example.',
      ),
    );
  });
  test(
    'reject mismatched scopes, question types, order and missing metadata',
    () {
      for (final fake in [
        b.replaceFirst('View: branch-7', 'View: guest'),
        b.replaceAll('192.0.2.53', '192.0.2.99'),
        b
            .replaceAll('IN A', 'IN AAAA')
            .replaceFirst('192.0.2.45', '2001:db8::45'),
        b.replaceFirst('12:00:05', '12:02:05'),
        b.replaceFirst('12:00:05', '11:59:59'),
        b.replaceFirst('At:', 'No timestamp:'),
        b.replaceFirst('IN A\n', 'CH A\n'),
        b.replaceFirst('flags: qr', 'flags: tc qr'),
        b.replaceFirst('status: NOERROR', 'status: SERVFAIL'),
        b.replaceFirst('ANSWER: 2', 'ANSWER: 3'),
        b.replaceFirst('192.0.2.45', '192.0.2.999'),
      ]) {
        expect(answer(a, fake), startsWith('Not joined'), reason: fake);
      }
    },
  );
  test('compare TTL with elapsed seconds at boundary', () {
    expect(answer(a.replaceFirst('60 IN', '5 IN'), b), contains('TTL expired'));
    expect(answer(a.replaceFirst('60 IN', '6 IN'), b), contains('192.0.2.45'));
  });
  test(
    'unrelated records and additional sections cannot complete the chain',
    () {
      final wrongA = capture('www.example.', [
        ab,
        'vip.example. 30 IN A 203.0.113.9',
      ]);
      final wrongB = capture('edge.example.', [bc]).replaceFirst(
        ';; SERVER:',
        ';; ADDITIONAL SECTION:\nvip.example. 60 IN A 203.0.113.8\n;; SERVER:',
      );
      expect(answer(wrongA, wrongB), startsWith('Incomplete'));
      expect(
        answer(a, capture('unrelated.example.', [ip])),
        startsWith('Not joined'),
      );
    },
  );
  test('same question requires both captures to agree', () {
    final s = capture('www.example.', [ab, bc, ip]);
    expect(answer(s, s), startsWith('Observed in'));
    expect(
      answer(s, s.replaceFirst('192.0.2.45', '192.0.2.46')),
      contains('disagree'),
    );
    expect(answer(s, a), contains('differ in completeness'));
  });
  test('never chooses between competing aliases or CNAME and address', () {
    for (final conflict in [
      'edge.example. 60 IN CNAME other.example.',
      'edge.example. 60 IN A 192.0.2.18',
    ]) {
      expect(
        answer(a, capture('edge.example.', [bc, conflict, ip])),
        contains('Conflicting answers at edge.example.'),
      );
    }
  });
  test('AAAA and Arabic output', () {
    final a6 = capture('www.example.', [ab], type: 'AAAA');
    final b6 = capture('edge.example.', [
      'edge.example. 30 IN AAAA 2001:db8::1',
    ], type: 'AAAA');
    expect(answer(a6, b6), contains('2001:db8:0:0:0:0:0:1'));
    expect(
      DnsAliasEvidence.reply('تتبع اسم DNS\n$a6\n$b6', arabic: true),
      contains('النتيجة المشاهدة'),
    );
  });
}
