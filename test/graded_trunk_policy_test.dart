import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';

LabInterface trunk(List<String> lines) => LabInterface('Gi0/1', [
  'switchport mode trunk',
  for (final line in lines) 'switchport trunk allowed vlan $line',
]);

void main() {
  test('last saved interface mode and shutdown command determine state', () {
    const active = LabInterface('Gi0/1', [
      'switchport mode access',
      'shutdown',
      'switchport mode trunk',
      'no shutdown',
    ]);
    expect(active.isTrunk, isTrue);
    expect(active.isAccessMode, isFalse);
    expect(active.carries(10).carries, isTrue);
    const disabled = LabInterface('Gi0/1', [
      'switchport mode trunk',
      'no shutdown',
      'switchport mode access',
      'shutdown',
    ]);
    expect(disabled.isTrunk, isFalse);
    expect(disabled.isAccessMode, isTrue);
    expect(disabled.isShutdown, isTrue);
  });

  test('remove operates on the implicit default set', () {
    final p = trunk(['remove 10,30-31']);
    expect(p.carries(10).carries, isFalse);
    expect(p.carries(31).carries, isFalse);
    expect(p.carries(32).carries, isTrue);
  });
  test('none followed by add does not discard the later edit', () {
    final p = trunk(['none', 'add 10,20', 'remove 10']);
    expect(p.trunkAllowed, {20});
  });
  test('all and except replace prior state before later operations', () {
    final p = trunk(['20', 'all', 'except 10,30-31', 'add 31']);
    expect(p.carries(10).carries, isFalse);
    expect(p.carries(20).carries, isTrue);
    expect(p.carries(30).carries, isFalse);
    expect(p.carries(31).carries, isTrue);
  });
  test(
    'invalid evidence does not prove that even its valid-looking VLAN works',
    () {
      final p = trunk(['10,20-4095', 'add 42']);
      expect(p.carries(10).carries, isNull);
      expect(p.carries(42).carries, isNull);
      expect(trunk(['10,broken', '20']).trunkAllowed, {20});
    },
  );
  test('negated allow-list resets to all, then a later removal applies', () {
    const p = LabInterface('Gi0/1', [
      'switchport mode trunk',
      'switchport trunk allowed vlan 10',
      'no switchport trunk allowed vlan',
      'switchport trunk allowed vlan remove 20',
    ]);
    expect(p.carries(10).carries, isTrue);
    expect(p.carries(20).carries, isFalse);
    expect(p.carries(21).carries, isTrue);
  });
}
