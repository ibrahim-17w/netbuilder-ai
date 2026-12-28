// Run with: dart tool/verify_routing_assessment_bank.dart
// Uses only the local text bank. No app, connector, network, or user data.
import 'dart:io';

import 'package:net_builder/services/labs/routing_assessment_bank.dart';

final _v4 = RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b');
final _prefixes = RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}/\d{1,2}\b');

int ip(String text) =>
    text.split('.').map(int.parse).fold(0, (a, n) => a * 256 + n);

String address(int value) => [
  (value >> 24) & 255,
  (value >> 16) & 255,
  (value >> 8) & 255,
  value & 255,
].join('.');

(int, int) prefix(String text) {
  final parts = text.split('/');
  return (ip(parts[0]), int.parse(parts[1]));
}

int size(int bits) => 1 << (32 - bits);
int base(int number, int bits) => number ~/ size(bits) * size(bits);
int end((int, int) p) => p.$1 + size(p.$2) - 1;
bool includes((int, int) p, int n) => n >= p.$1 && n <= end(p);

int seconds(String text) {
  final p = text.split(':').map(int.parse).toList();
  return p[0] * 3600 + p[1] * 60 + p[2];
}

Never fail(String why) => throw StateError(why);
void check(bool ok, String why) {
  if (!ok) fail(why);
}

Match find(RegExp pattern, String text) =>
    pattern.firstMatch(text) ?? fail('No match for ${pattern.pattern}');

String group(RegExp pattern, String text, [int n = 1]) =>
    find(pattern, text).group(n)!;

bool safeIpv4(String text) {
  final n = ip(text);
  return const [
    '10.0.0.0/8',
    '172.16.0.0/12',
    '192.168.0.0/16',
    '192.0.2.0/24',
    '198.51.100.0/24',
    '203.0.113.0/24',
  ].map(prefix).any((p) => includes(p, n));
}

String expected(Map<String, Object> item) {
  final c = item['contextEn']! as String;
  final q = item['stemEn']! as String;
  switch (item['id']) {
    case 'r-vlsm-exact-capacity':
      final pools = _prefixes.allMatches(c).map((m) => prefix(m[0]!)).toList();
      final need = int.parse(group(RegExp(r'needs (\d+) client'), c)) + 1;
      final bits = List.generate(
        31,
        (i) => 30 - i,
      ).firstWhere((n) => size(n) - 2 >= need);
      for (
        var start = pools.first.$1;
        start + size(bits) - 1 <= end(pools.first);
        start += size(bits)
      ) {
        if (pools
            .skip(1)
            .any((r) => start <= end(r) && start + size(bits) - 1 >= r.$1)) {
          continue;
        }
        return '${address(start)}/$bits | ${address(start + size(bits) - 2)}';
      }
      fail('No valid VLSM fit');
    case 'r-ipv6-site-index':
      final m = find(RegExp(r'(2001:db8:[\da-f]+):([\da-f]+)::/56'), c);
      final offset = int.parse(group(RegExp(r'number (\d+)'), q));
      check(offset >= 0 && offset < (1 << (64 - 56)), 'IPv6 offset overflow');
      final h = int.parse(m[2]!, radix: 16) + offset;
      return '${m[1]}:${h.toRadixString(16)}::/64';
    case 'r-ipv4-installed-forwarding':
      final rows =
          RegExp(
              r'([\d./]+) → ([\d.]+) \[',
            ).allMatches(c).map((m) => (prefix(m[1]!), m[2]!)).toList()
            ..sort((a, b) => b.$1.$2.compareTo(a.$1.$2));
      check(
        rows.every((r) => base(r.$1.$1, r.$1.$2) == r.$1.$1),
        'IPv4 route not aligned',
      );
      final hops = RegExp(r'\bto ((?:\d{1,3}\.){3}\d{1,3})\b')
          .allMatches(q)
          .map((m) => rows.firstWhere((r) => includes(r.$1, ip(m[1]!))).$2);
      return hops.join(', then ');
    case 'r-ospf-outbound-cost':
      final lan = int.parse(group(RegExp(r'LAN with cost (\d+)'), c));
      final paths =
          RegExp(r'Edge → ([A-Z]) → .*: ([\d, ]+)')
              .allMatches(c)
              .map(
                (m) => (
                  m[1]!,
                  m[2]!
                      .split(',')
                      .map((n) => int.parse(n.trim()))
                      .fold(lan, (a, n) => a + n),
                ),
              )
              .toList()
            ..sort((a, b) => a.$2.compareTo(b.$2));
      check(paths.first.$2 < paths[1].$2, 'Unexpected equal OSPF cost');
      return '${paths.first.$1}, cost ${paths.first.$2}';
    case 'r-floating-eligible-failover':
      final rows =
          RegExp(r'^(\w+) via ([\d.]+), AD (\d+)(.*)$', multiLine: true)
              .allMatches(c)
              .where((r) => !r[4]!.contains('no route resolves'))
              .toList()
            ..sort((a, b) => int.parse(a[3]!).compareTo(int.parse(b[3]!)));
      final primary = rows.first[2]!;
      final backup = rows.firstWhere((r) => r[1] != 'OSPF')[2]!;
      return '$primary → $backup → $primary';
    case 'r-ospf-passive-exception':
      check(
        c.contains('Gi0/0 connects to R2') &&
            c.contains('Gi0/1 connects to a user LAN') &&
            c.contains('passive-interface default'),
        'Passive case roles',
      );
      // Reviewed against vendor documentation: transit is the only exception.
      return 'Make Gi0/1 passive again; exempt Gi0/0 instead.';
    case 'r-link-local-static-next-hop':
      final m = find(RegExp(r'R3 is (\S+) on (Gi\d/\d)'), c);
      final destination = group(RegExp(r'The network (\S+) is reachable'), c);
      return 'ipv6 route $destination ${m[2]} ${m[1]}';
    case 'r-relay-client-scope':
      final relay = group(RegExp(r'giaddr ([\d.]+)'), c);
      final bits = int.parse(group(RegExp(r'Which /(\d+) scope'), q));
      final network = base(ip(relay), bits);
      check(
        ip(relay) > network && ip(relay) < network + size(bits) - 1,
        'Relay is not a usable address',
      );
      return '${address(network)}/$bits | $relay';
    case 'r-dns-ttl-cutover':
      final started = seconds(group(RegExp(r'At (\d\d:\d\d:\d\d)'), c));
      final ttl = int.parse(group(RegExp(r'TTL (\d+) s'), c));
      final times = RegExp(
        r'at (\d\d:\d\d:\d\d)',
      ).allMatches(q).map((m) => seconds(m[1]!)).toList();
      final remaining = ttl - (times.first - started);
      check(remaining > 0 && times[1] > started + ttl, 'DNS boundary');
      final ips = _v4.allMatches(c).map((m) => m[0]!).toList();
      return '${ips[0]}, $remaining s → ${ips[1]}';
    case 'r-pat-return-endpoint':
      final rows = RegExp(r':(\d+) → ([\d.]+:\d+)').allMatches(c).toList();
      final desired = find(RegExp(r'ports (\d+) and then (\d+)'), q);
      return [desired[1], desired[2]]
          .map((port) => rows.singleWhere((row) => row[1] == port)[2]!)
          .join(', then ');
  }
  return fail('Unknown routing assessment item');
}

void main() {
  const keys = {
    'id',
    'domain',
    'contextEn',
    'contextAr',
    'stemEn',
    'stemAr',
    'optionsEn',
    'optionsAr',
    'correct',
    'explanationEn',
    'explanationAr',
    'sourceUrl',
  };
  check(routingAssessmentBank.length == 10, 'Incorrect bank length');
  final ids = <String>{};
  final answerPositions = <int>{};
  final arabic = RegExp(r'[\u0600-\u06ff]');
  for (final item in routingAssessmentBank) {
    final id = item['id']! as String;
    check(id.startsWith('r-') && ids.add(id), 'Bad or duplicate ID: $id');
    check(
      item.keys.toSet().containsAll(keys) && item.length == keys.length,
      'Schema mismatch for $id',
    );
    check(
      const {
        'addressing',
        'switching',
        'routing',
        'services',
        'operations',
      }.contains(item['domain']),
      'Unexpected domain for $id',
    );
    final correct = item['correct']! as int;
    answerPositions.add(correct);
    check(correct >= 0 && correct < 4, 'Answer out of range for $id');
    for (final language in ['En', 'Ar']) {
      final options = item['options$language']! as List<String>;
      check(
        options.length == 4 &&
            options.toSet().length == 4 &&
            options.every((o) => o.trim().isNotEmpty && o.length <= 95),
        'Unusable mobile choices for $id/$language',
      );
      for (final k in ['context', 'stem', 'explanation']) {
        final value = item['$k$language']! as String;
        check(
          value.trim().isNotEmpty &&
              (language == 'En' || arabic.hasMatch(value)),
          'Missing localized $k for $id/$language',
        );
      }
    }
    final url = Uri.parse(item['sourceUrl']! as String);
    check(
      url.scheme == 'https' &&
          const {'www.cisco.com', 'www.rfc-editor.org'}.contains(url.host),
      'Non-primary source for $id',
    );
    final text = item.entries
        .where((e) => e.key != 'sourceUrl')
        .map((e) => e.value)
        .join('\n');
    check(
      _v4.allMatches(text).every((m) => safeIpv4(m[0]!)),
      'Unexpected nonsynthetic IPv4 for $id',
    );
    check(
      RegExp(
        r'\b[\da-f]{2,4}(?::[\da-f]{1,4})*::[\da-f]*',
        caseSensitive: false,
      ).allMatches(text).every((m) {
        final start = m[0]!.toLowerCase();
        return start.startsWith('2001:db8:') || start.startsWith('fe80:');
      }),
      'Unexpected nonsynthetic IPv6 for $id',
    );
    final en = item['optionsEn']! as List<String>;
    final ar = item['optionsAr']! as List<String>;
    final enKey = expected(item);
    check(
      en.where((o) => o == enKey).length == 1 && en[correct] == enKey,
      'Incorrect answer for $id: $enKey',
    );
    List<String> numbers(String s) =>
        RegExp(r'\d+').allMatches(s).map((m) => m[0]!).toList();
    for (var i = 0; i < 4; i++) {
      check(
        numbers(en[i]).join(',') == numbers(ar[i]).join(','),
        'Arabic numeric option mismatch for $id index $i',
      );
    }
  }
  check(answerPositions.length == 4, 'Position bias: missing answer index');
  stdout.writeln(
    'Passed ${routingAssessmentBank.length} routing assessment case checks.',
  );
}
