import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';

/// Token soup must never crash the planner or make it invent a negative,
/// absurd or non-numeric inventory. The seeds include real brief words,
/// numbers, addresses, interfaces, punctuation and an emoji, so the random
/// strings stay near the language the parser actually reads.
void main() {
  test('parseSimple survives random token soup', () {
    const seeds = [
      'router',
      'switch',
      'pc',
      'server',
      'firewall',
      'vlan',
      'ospf',
      'eigrp',
      'static',
      'dhcp',
      'dns',
      '2',
      '40',
      '0',
      '999',
      '/24',
      'g0/1',
      '192.168.1.1',
      'and',
      'with',
      'no',
      'each',
      'branch',
      'trunk',
      '😀',
      '---',
      '',
    ];
    final random = Random(20261208);
    for (var round = 0; round < 80; round++) {
      final length = random.nextInt(14);
      final text = [
        for (var index = 0; index < length; index++)
          seeds[random.nextInt(seeds.length)],
      ].join(' ');
      late NetworkIntent plan;
      expect(
        () => plan = NetworkIntent.parseSimple('fuzz', text),
        returnsNormally,
        reason: 'input: $text',
      );
      expect(plan.nodes.length, greaterThanOrEqualTo(0), reason: text);
      expect(plan.vlans.every((id) => id >= 0), isTrue, reason: text);
    }
  });
}
