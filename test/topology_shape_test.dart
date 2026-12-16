import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';

/// Topology shape words are cabling, verified on the plan's links — not
/// just a drawing restyle over chain/star cables.
void main() {
  bool cabled(NetworkIntent plan, String a, String b) =>
      plan.links.any((l) => (l.a == a && l.b == b) || (l.a == b && l.b == a));

  int countType(NetworkIntent plan, String type) =>
      plan.nodes.where((n) => n.type == type).length;

  test('ring topology closes the router chain into a loop', () {
    final plan = NetworkIntent.parseSimple(
      'shape',
      'ring topology with 4 routers 2 switches 4 pcs',
    );
    expect(countType(plan, 'router'), 4);
    expect(cabled(plan, 'R4', 'R1'), isTrue, reason: 'the loop closes');
    expect(cabled(plan, 'R1', 'R2'), isTrue);
    expect(cabled(plan, 'R2', 'R3'), isTrue);
    expect(cabled(plan, 'R3', 'R4'), isTrue);
    expect(plan.assumptions.join(' '), contains('Ring topology'));
    expect(plan.notes, contains('layout: ring'));
  });

  test('full mesh wires every router pair the ports allow', () {
    final plan = NetworkIntent.parseSimple(
      'shape',
      'full mesh topology with 3 routers 1 switch 3 pcs',
    );
    expect(cabled(plan, 'R1', 'R2'), isTrue);
    expect(cabled(plan, 'R2', 'R3'), isTrue);
    expect(cabled(plan, 'R1', 'R3'), isTrue, reason: 'the mesh chord');
    expect(plan.assumptions.join(' '), contains('Mesh topology'));
  });

  test('mesh wifi is a wireless product, not a cabling shape', () {
    final plan = NetworkIntent.parseSimple(
      'shape',
      'mesh wifi with 2 access points 1 router 1 switch 2 pcs',
    );
    expect(plan.assumptions.join(' '), isNot(contains('Mesh topology')));
  });

  test('bus topology chains the switches along a backbone', () {
    final plan = NetworkIntent.parseSimple(
      'shape',
      'bus topology with 1 router 3 switches 6 pcs',
    );
    expect(countType(plan, 'switch'), 3);
    expect(cabled(plan, 'SW1', 'SW2'), isTrue);
    expect(cabled(plan, 'SW2', 'SW3'), isTrue);
    expect(plan.assumptions.join(' '), contains('Bus topology'));
  });

  test('everyday place names scope counts like floors do', () {
    final plan = NetworkIntent.parseSimple(
      'shape',
      'the lobby needs 3 access points and the cafe 2',
    );
    expect(countType(plan, 'wireless'), 5);
  });

  test('a trailing each distributes over the sites just counted', () {
    final plan = NetworkIntent.parseSimple('shape', '2 sites 3 pcs each');
    expect(countType(plan, 'pc'), 6);
  });

  test('a scanner is placed as a printer, and the plan says so', () {
    final plan = NetworkIntent.parseSimple(
      'shape',
      'a site device list: 5 pcs, 2 printers, 1 scanner at HQ',
    );
    expect(countType(plan, 'printer'), 3);
    expect(
      plan.assumptions.join(' '),
      contains('no scanner device'),
      reason: 'the substitution must be disclosed, not silent',
    );
  });

  test('bare model names leave no phantom default switch', () {
    final plan = NetworkIntent.parseSimple(
      'shape',
      'ISR4331 and ISR4331 in a branch office, 4 pcs',
    );
    expect(countType(plan, 'router'), 2);
    expect(countType(plan, 'switch'), 0);
    expect(countType(plan, 'pc'), 4);
  });
}
