import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';

/// The replay signature of a brief: what the plan actually says, reduced to
/// the parts a correction can change (device counts, routing, VLANs).
String planSignature(String brief) {
  final plan = NetworkIntent.parseSimple('chat', brief);
  final counts = <String, int>{};
  for (final node in plan.nodes) {
    counts[node.type] = (counts[node.type] ?? 0) + 1;
  }
  final byType = counts.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return [
    'routing=${plan.routing}',
    'vlans=${plan.vlans.join(',')}',
    for (final entry in byType) '${entry.key}x${entry.value}',
  ].join('|');
}

bool _meaningful(String brief) {
  final plan = NetworkIntent.parseSimple('chat', brief);
  return plan.nodes.isNotEmpty ||
      plan.vlans.isNotEmpty ||
      (plan.routing.isNotEmpty && plan.routing != 'none');
}

/// One mined case: does the original wording still misparse, or has the app
/// learned it (fixture stale - promote to a permanent test)?
String? _staleReason(String wording, String corrected) {
  if (!_meaningful(corrected)) {
    return 'corrected brief parses to nothing - bad fixture case';
  }
  final correctedSig = planSignature(corrected);
  if (planSignature(wording) == correctedSig) {
    return 'wording now parses to the corrected plan - stale fixture, '
        'promote this case to a permanent test and regenerate';
  }
  return null;
}

void main() {
  test('the signature sees count, routing and VLAN corrections', () {
    expect(
      planSignature('2 routers and 4 switches') ==
          planSignature('5 routers and 4 switches'),
      isFalse,
    );
    expect(
      planSignature('2 routers') == planSignature('2 routers routing ospf'),
      isFalse,
    );
    expect(
      planSignature('4 switches in vlan 10') ==
          planSignature('4 switches in vlan 30'),
      isFalse,
    );
    expect(
      planSignature('2 routers, 4 pcs') == planSignature('2 routers, 4 pcs'),
      isTrue,
    );
  });

  test('a still-misparsing case is live; a learned one is stale', () {
    expect(_staleReason('make me 40 pcs', 'make me 25 pcs'), isNull);
    expect(
      _staleReason('make me 25 pcs', 'make me 25 pcs'),
      contains('stale fixture'),
    );
  });

  test('mined fixtures from a real export keep misparsing', () {
    final fixture = File('test/fixtures/misparse_findings.json');
    if (!fixture.existsSync()) {
      // No export has been mined yet, so there is nothing to gate. Reported
      // as a skip, not a pass: a plain return here read as "verified" in
      // every run while no real user wording had ever been checked.
      markTestSkipped(
        'No mined misparse fixture: generate with '
        '`python tool/findings_to_fixtures.py <export.json>`.',
      );
      return;
    }
    final decoded = jsonDecode(fixture.readAsStringSync());
    final cases = (decoded['cases'] as List?) ?? const [];
    expect(cases, isNotEmpty, reason: 'fixture exists but has no cases');

    final failures = <String>[];
    for (final raw in cases) {
      if (raw is! Map) continue;
      final wording = '${raw['wording'] ?? ''}';
      final corrected = '${raw['userMeant'] ?? ''}';
      final reason = _staleReason(wording, corrected);
      if (reason != null) {
        failures.add('[$wording -> $corrected] ($reason)');
      }
    }
    expect(
      failures,
      isEmpty,
      reason:
          'fixture cases that no longer hold:\n${failures.join('\n')}\n'
          'Regenerate with tool/findings_to_fixtures.py and promote '
          'learned cases to permanent tests.',
    );
  });
}
