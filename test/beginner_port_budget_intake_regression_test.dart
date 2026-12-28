import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_port_budget.dart';

void main() {
  final unsafeCounts = [
    'Would a 16-port switch be enough for 10 desks but only 4 connected to Ethernet?',
    'Would a 16-port switch be enough for 10 desks, two printers and a wireless access point?',
    'Would a 16-port switch be enough for 10 desks with no uplink?',
    'Would a 16-port switch be enough for 10 desks and 2 uplinks?',
    'Would a 16-port switch be enough for 10 desks, including 4 PCs?',
    'Would a 16-port switch be enough for 10 desks and two printers over Wi-Fi?',
    'Would an eight-port switch be enough for two access points drawing 20 watts?',
  ];
  for (final q in unsafeCounts) {
    test(q, () => expect(BeginnerPortBudget.answer(q), isNull));
  }
  test('explicit wired scenario with one uplink still sizes correctly', () {
    final a = BeginnerPortBudget.answer(
      'Would a 16-port switch be enough for 10 wired desks, two printers and one access point with one uplink?',
    );
    expect(a, allOf(contains('14 switch ports'), contains('2 ports remain')));
  });
}
