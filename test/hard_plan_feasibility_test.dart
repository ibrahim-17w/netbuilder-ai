import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/hard_plan_feasibility.dart';

void main() {
  String? check(
    int n,
    int m, {
    String suffix = '',
  }) => HardPlanFeasibility.impossible(
    'Draft two isolated IPv4 VLANs. There are $n clients in the first and $m in the second, plus one gateway in each. Stay inside 10.15.40.0/26. $suffix',
    arabic: false,
  );
  test('32-address first VLAN leaves one /27, not 32 free clients', () {
    expect(check(15, 31), contains('at most 29 clients'));
  });
  test('largest remaining aligned block rather than total free addresses', () {
    expect(check(4, 31), contains('at most 29 clients'));
  });
  test('exact fit is not blocked', () {
    expect(check(29, 29), isNull);
  });
  test('additional growth and ambiguous scope are not inferred', () {
    expect(check(31, 17, suffix: 'There may be extra growth.'), isNull);
    expect(check(31, 17, suffix: 'Also consider 10.15.40.0/25.'), isNull);
  });
}
