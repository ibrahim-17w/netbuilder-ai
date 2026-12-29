import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/cross_device_evidence.dart';

String check(String prefix, String lines) => CrossDeviceEvidence.review(
  'BGP export review: peer=192.0.2.9 prefix=$prefix\n'
  'neighbor 192.0.2.9 prefix-list CAMPUS out\n'
  '$lines',
  arabic: false,
)!.text;

void main() {
  const list =
      'ip prefix-list CAMPUS seq 20 permit 198.51.100.0/24 ge 25 le 28\n'
      'ip prefix-list CAMPUS seq 5 deny 198.51.100.128/25';
  test('first match by sequence, independent of pasted order', () {
    expect(
      check('198.51.100.128/25', list),
      contains('Deny by rule CAMPUS seq 5'),
    );
    expect(
      check('198.51.100.0/25', list),
      contains('Permit by rule CAMPUS seq 20'),
    );
    expect(check('198.51.100.0/29', list), contains('Implicit deny'));
  });
  test('exact prefix and match length boundaries are distinct', () {
    const exact = 'ip prefix-list CAMPUS seq 10 permit 198.51.100.0/24';
    expect(check('198.51.100.0/24', exact), contains('Permit'));
    expect(check('198.51.100.0/25', exact), contains('Implicit deny'));
    expect(check('198.51.100.1/24', exact), startsWith('Use BGP'));
  });
  test('does not infer combined policy or live advertisement', () {
    expect(
      check('198.51.100.0/25', list),
      contains('does not verify peer state'),
    );
    expect(
      check(
        '198.51.100.0/25',
        '$list\nneighbor 192.0.2.9 route-map EXPORT out',
      ),
      startsWith('Unknown'),
    );
    expect(check('198.51.100.0/25', '$list\n$list'), startsWith('Unknown'));
  });
}
