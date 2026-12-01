import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_file_tools.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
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
  test('an imported broken trunk supports a verified separate copy', () async {
    const path = 'assets/labs/starter-trunk-repair.pkt';
    final original = await LabSubmissionService.inspectFile(path: path);
    final review = LabFileTools.reviewTrunk(original, {10, 20});
    expect(review.observation.status, LabObjectiveStatus.failed);
    expect(review.observation.observed, contains('FastEthernet0/24'));
    expect(review.changes.single, contains('Current and rollback:'));

    final copy = await LabFileTools.repairTrunk(original, {10, 20});
    expect(copy.name, endsWith('-repaired.pkt'));
    expect(copy.hash, isNot(original.hash));
    expect(
      LabFileTools.reviewTrunk(copy, {10, 20}).observation.status,
      LabObjectiveStatus.passed,
    );
    expect(await File(path).readAsBytes(), original.bytes);
  });

  test(
    'implicit allow and missing VLAN evidence never suggest edits',
    () async {
      final file = await LabSubmissionService.inspectFile(
        path: 'test/fixtures/labs/trunk-implicit-all.pkt',
      );
      final healthy = LabFileTools.reviewTrunk(file, {10, 20});
      expect(healthy.observation.status, LabObjectiveStatus.passed);
      expect(healthy.changes, isEmpty);
      final unknown = LabFileTools.reviewTrunk(file, {30});
      expect(unknown.observation.status, LabObjectiveStatus.notChecked);
      expect(unknown.changes, isEmpty);
    },
  );

  test('saved OSPF area evidence stays separate from live adjacency', () {
    LabEvidence evidence({required bool readable, required int rightArea}) =>
        LabEvidence.fromAudit({
          'inventoryComplete': true,
          'devices': [
            for (final (name, host, area, observed) in [
              ('R1', 1, 0, true),
              ('R2', 2, rightArea, readable),
            ])
              {
                'name': name,
                'type': 'router',
                'configObserved': observed,
                'config':
                    'interface GigabitEthernet0/0\n'
                    ' ip address 192.0.2.$host 255.255.255.252\n!\n'
                    'router ospf 1\n network 192.0.2.0 0.0.0.3 area $area\n',
              },
          ],
          'links': [
            {'a': 'R1', 'aIf': 'g0/0', 'b': 'R2', 'bIf': 'g0/0'},
          ],
        });
    final mismatch = NetworkEvidenceReview.reviewOspfLab(
      evidence(readable: true, rightArea: 10),
    );
    expect(mismatch, contains('saved area mismatch (0 and 10)'));
    expect(mismatch, contains('Live adjacency is unverified'));
    final healthy = NetworkEvidenceReview.reviewOspfLab(
      evidence(readable: true, rightArea: 0),
    );
    expect(healthy, contains('configured for area 0 at both ends'));
    final unknown = NetworkEvidenceReview.reviewOspfLab(
      evidence(readable: false, rightArea: 10),
    );
    expect(unknown, contains('incomplete saved interface evidence'));
    expect(unknown, isNot(contains('mismatch')));
  });
}
