import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/network_evidence_review.dart';

void main() {
  test('review ties trunk change and rollback to the supplied interface', () {
    final review = NetworkEvidenceReview.review(
      config: '''
hostname SW1
interface FastEthernet0/24
 switchport mode trunk
 switchport trunk allowed vlan 10
''',
      output: 'Port Vlans allowed on trunk\nFa0/24 10',
      requiredVlans: [10, 20],
    );
    expect(review, contains('FastEthernet0/24'));
    expect(review, contains('switchport trunk allowed vlan add 20'));
    expect(review, contains('Rollback'));
    expect(review, contains('missing VLAN 20'));
  });

  test('an implicit allowed list has no invented fault or rollback', () {
    final review = NetworkEvidenceReview.review(
      config: 'interface FastEthernet0/24\n switchport mode trunk',
      output: 'Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)',
      requiredVlans: [20],
    );
    expect(review, contains('0/4 replies'));
    expect(review, isNot(contains('Rollback')));
  });
}
