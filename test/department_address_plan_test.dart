import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/department_address_plan.dart';

void main() {
  test('growth is reserved before allocating and returns usable ranges', () {
    final plan = planDepartments('10.0.0.0/24', [
      (name: 'Support', hosts: '30', growth: '1'),
      (name: 'Office', hosts: '12', growth: '2'),
    ]);
    expect(plan.error, isNull);
    expect(plan.allocations.first.network, '10.0.0.0/26');
    expect(plan.allocations.first.firstHost, '10.0.0.1');
    expect(plan.allocations.first.lastHost, '10.0.0.62');
    expect(
      plan.allocations.first.usableHosts -
          plan.allocations.first.hostsRequested,
      31,
    );
  });
  test('invalid and undersized requests return no partial plan', () {
    const rows = [
      (name: 'Support', hosts: '62', growth: '0'),
      (name: 'Office', hosts: '12', growth: '2'),
    ];
    expect(planDepartments('10.0.0.0/26', rows).allocations, isEmpty);
    expect(planDepartments('10.0.0.0', rows).error, isNotNull);
    expect(
      planDepartments('10.0.0.0/24', [
        ...rows,
        (name: 'Lab', hosts: 'invalid', growth: '0'),
      ]).allocations,
      isEmpty,
    );
  });
}
