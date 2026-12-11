import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/fuzzy_hit_promotion.dart';

void main() {
  test('repeated consistent pairs become safe candidates', () {
    final report = parseFuzzyHits('''
[2026-01-01T00:00:00.000Z] fuzzy-token: firewoll->firewall, gatewaay->gateway
[2026-01-01T00:01:00.000Z] fuzzy-token: firewoll->firewall
[2026-01-01T00:02:00.000Z] fuzzy-token: firewoll->firewall
some other diagnostics line
''');
    expect(report.turns, 3);
    expect(report.skippedLines, 0);
    final firewoll = report.candidates.firstWhere((c) => c.from == 'firewoll');
    expect(firewoll.to, 'firewall');
    expect(firewoll.count, 3);
    expect(firewoll.turns, 3);
    expect(firewoll.consistency, 1.0);
    expect(firewoll.safeToAdd, isTrue);
    expect(firewoll.dartEntry, "'firewoll': 'firewall',");
    // gatewaay was seen once: below the default threshold of 2.
    expect(report.candidates.map((c) => c.from), isNot(contains('gatewaay')));
    expect(report.dartSnippet, contains("'firewoll': 'firewall',"));
  });

  test('a token corrected two ways is ambiguous, not safe', () {
    final report = parseFuzzyHits('''
fuzzy-token: swich->switch, swich->switch, swich->snitch
''');
    final swich = report.candidates.firstWhere((c) => c.to == 'switch');
    expect(swich.count, 2);
    expect(swich.consistency, closeTo(2 / 3, 0.001));
    expect(swich.ambiguous, isTrue);
    expect(report.safe, isEmpty);
  });

  test('malformed lines and pairs are counted and skipped', () {
    final report = parseFuzzyHits('''
fuzzy-token: 
fuzzy-token: nonsense, ->nowhere, ok->
fuzzy-token: routr->router
''');
    expect(report.skippedLines, 2);
    expect(report.skippedPairs, 3);
    expect(report.turns, 1);
    expect(
      report.candidates,
      isEmpty,
      reason: 'one sighting is below threshold',
    );
  });

  test('a pair repeated inside one turn counts twice but turns once', () {
    final report = parseFuzzyHits(
      'fuzzy-token: vlnas->vlans, vlnas->vlans\n'
      'fuzzy-token: vlnas->vlans\n',
    );
    final c = report.candidates.single;
    expect(c.count, 3);
    expect(c.turns, 2);
  });
}
