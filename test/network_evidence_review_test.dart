import 'dart:io';
import 'dart:typed_data';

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
  test('a shut trunk is diagnosed without an allow-list fix or rollback', () {
    final report = NetworkEvidenceReview.review(
      config:
          'interface FastEthernet0/24\n switchport mode trunk\n'
          ' switchport trunk allowed vlan 10\n shutdown',
      output: '',
      requiredVlans: [10, 20],
    );
    expect(report, contains('is shut down'));
    expect(report, isNot(contains('Proposed changes for review')));
    expect(report, isNot(contains('Rollback on')));
  });

  test(
    'read-only review distinguishes missing VLANs from unreadable evidence',
    () {
      String review(String allow) => NetworkEvidenceReview.review(
        config: 'interface FastEthernet0/24\n switchport mode trunk\n $allow',
        output: '',
        requiredVlans: [10, 20],
      );
      final known = review('switchport trunk allowed vlan remove 20');
      expect(known, contains('is missing VLANs 20'));
      expect(known, isNot(contains('is missing VLANs 10')));
      expect(known, isNot(contains('Rollback on')));
      final unknown = review('switchport trunk allowed vlan 10,wrong');
      expect(unknown, contains('unreadable saved allow-list'));
      expect(unknown, isNot(contains('Proposed changes for review')));
    },
  );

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

  group('imported review shares the grader policy without widening repairs', () {
    LabFileInspection saved(List<String> left, List<String> right) {
      final evidence = LabEvidence.fromAudit({
        'inventoryComplete': true,
        'devices': [
          for (final (name, commands) in [('SW1', left), ('SW2', right)])
            {
              'name': name,
              'type': 'switch',
              'configObserved': true,
              'config':
                  'hostname $name\nvlan 10\n!\nvlan 20\n!\n'
                  'interface FastEthernet0/24\n switchport mode trunk\n'
                  '${commands.map((command) => " $command\n").join()}',
            },
        ],
        'links': [
          {'a': 'SW1', 'aIf': 'f0/24', 'b': 'SW2', 'bIf': 'f0/24'},
        ],
      });
      return LabFileInspection(
        'synthetic.pkt',
        Uint8List(0),
        evidence,
        const {},
      );
    }

    test('valid incremental rule can pass read-only review', () {
      final file = saved([
        'switchport trunk allowed vlan none',
        'switchport trunk allowed vlan add 10,20',
      ], []);
      final review = LabFileTools.reviewTrunk(file, {10, 20});
      expect(review.observation.status, LabObjectiveStatus.passed);
      expect(review.changes, isEmpty);
    });

    test('complex missing rule is diagnosed without proposing a rewrite', () {
      final file = saved(['switchport trunk allowed vlan remove 20'], []);
      final review = LabFileTools.reviewTrunk(file, {10, 20});
      expect(review.observation.status, LabObjectiveStatus.failed);
      expect(review.observation.observed, contains('VLAN 20 does not cross'));
      expect(review.changes, isEmpty);
    });

    test(
      'does not propose an allow-list repair when native VLAN still mismatches',
      () {
        final file = saved([
          'switchport trunk allowed vlan 10',
          'switchport trunk native vlan 10',
        ], []);
        final review = LabFileTools.reviewTrunk(file, {10, 20});
        expect(review.observation.status, LabObjectiveStatus.failed);
        expect(review.observation.observed, contains('native on only one end'));
        expect(review.changes, isEmpty);
      },
    );
  });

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
  test(
    'saved OSPF review scopes passive defaults and exceptions to the process',
    () {
      LabEvidence evidence(
        String left, {
        bool multiple = false,
      }) => LabEvidence.fromAudit({
        'inventoryComplete': true,
        'devices': [
          for (final (name, host) in [('R1', 1), ('R2', 2)])
            {
              'name': name,
              'type': 'router',
              'configObserved': true,
              'config':
                  'interface GigabitEthernet0/0\n'
                  ' ip address 192.0.2.$host 255.255.255.252\n ip ospf 10 area 0\n!\n'
                  'router ospf 10\n${name == "R1" ? left : ""}\n!\n'
                  '${multiple ? "router ospf 20\n passive-interface default\n" : ""}',
            },
        ],
        'links': [
          {'a': 'R1', 'aIf': 'g0/0', 'b': 'R2', 'bIf': 'g0/0'},
        ],
      });
      final passive = NetworkEvidenceReview.reviewOspfLab(
        evidence(' passive-interface default', multiple: true),
      );
      expect(passive, contains('R1 GigabitEthernet0/0 is configured passive'));
      expect(passive, contains('Live adjacency is unverified'));
      for (final left in [
        '',
        ' passive-interface default\n no passive-interface Gi0/0',
      ]) {
        final active = NetworkEvidenceReview.reviewOspfLab(
          evidence(left, multiple: true),
        );
        expect(active, contains('configured for area 0 at both ends'));
        expect(active, isNot(contains('is configured passive')));
      }
    },
  );
}
