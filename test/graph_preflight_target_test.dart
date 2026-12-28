import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/reopened_topology_review.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/local_plan_preflight.dart';

void main() {
  test(
    'reopened inventory distinguishes reused ports, broken links and incomplete evidence',
    () {
      final lab = LabEvidence.fromAudit({
        'inventoryComplete': true,
        'devices': [
          for (final d in ['A', 'B', 'C']) {'name': d},
        ],
        'links': [
          {'a': 'A', 'aIf': 'Fa0/1', 'b': 'B', 'bIf': 'eth0'},
          {'a': 'A', 'aIf': 'FastEthernet0/1', 'b': 'missing', 'bIf': 'eth0'},
        ],
      });
      final findings = reopenedTopologyFindings(lab);
      expect(
        findings.any((v) => v.contains('more than one saved cable')),
        isTrue,
      );
      expect(findings.any((v) => v.startsWith('missing:')), isTrue);
      expect(findings.any((v) => v.startsWith('C: no saved cable')), isTrue);
      expect(
        reopenedTopologyFindings(LabEvidence.empty).single,
        contains('Not checked'),
      );
    },
  );
  test(
    'offline graph review points at unconnected node and conflicting ports',
    () {
      const plan = NetworkIntent(
        projectName: 'Structural evidence',
        nodes: [
          NetNode(name: 'SW', type: 'switch'),
          NetNode(name: 'PC', type: 'pc'),
        ],
        links: [],
        addressing: [
          InterfaceAddr(node: 'absent', iface: 'f0', ipCidr: '10.0.0.1/24'),
        ],
        vlans: [10, 20],
        interfaces: [
          InterfaceConfig(
            device: 'SW',
            iface: 'Fa0/1',
            mode: 'access',
            accessVlan: 10,
          ),
          InterfaceConfig(
            device: 'SW',
            iface: 'FastEthernet0/1',
            mode: 'access',
            accessVlan: 20,
          ),
        ],
      );
      final rows = localHardwarePreflight(plan);
      expect(rows.where((r) => r.message.contains('no cable')).length, 2);
      expect(
        rows
            .singleWhere((r) => r.message.contains('conflicting access VLANs'))
            .target
            ?.device,
        'SW',
      );
      expect(
        rows
            .singleWhere((r) => r.message.contains('address references'))
            .target,
        isNull,
      );
    },
  );
}
