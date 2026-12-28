import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/pkt/saved_hop_decision.dart';

/// Exercise the same offline trace logic in the native Dart runner and Flutter.
void main() {
  String result(
    String ca,
    String cb, {
    bool parallel = false,
    bool reverse = false,
    bool saved = true,
    bool blank = false,
    bool ar = false,
  }) {
    final link = {
      'a': 'A',
      'b': 'B',
      'aIf': blank ? '' : 'Gi0/1',
      'bIf': 'Fa0/1',
    };
    final file = LabEvidence.fromAudit({
      'devices': [
        {
          'name': 'A',
          'type': 'switch',
          'config': 'interface GigabitEthernet0/1\n $ca\n!',
          'configObserved': saved,
        },
        {
          'name': 'B',
          'type': 'switch',
          'config': 'interface FastEthernet0/1\n $cb\n!',
          'configObserved': true,
        },
      ],
      'links': [
        link,
        if (parallel) {...link, 'aIf': 'Gi0/2'},
      ],
    });
    return SavedHopDecision.explain(
      file,
      reverse ? 'B' : 'A',
      reverse ? 'A' : 'B',
      arabic: ar,
    ).join('\n');
  }

  void check(bool pass, String label) {
    if (!pass) throw StateError(label);
  }

  String access(int n) => 'switchport mode access\n switchport access vlan $n';
  String trunk(String v) =>
      'switchport mode trunk\n switchport trunk allowed vlan $v';
  check(
    result(access(10), access(10)).contains('stay in VLAN 10'),
    'access match',
  );
  check(
    result(access(10), access(20)).contains('B classifies it as VLAN 20'),
    'access mismatch',
  );
  check(
    result(
      access(10),
      access(20),
      reverse: true,
    ).contains('A classifies it as VLAN 10'),
    'access reversed',
  );
  check(
    result(trunk('10,20-22'), trunk('19-21')).contains('20, 21.'),
    'trunk intersection',
  );
  check(
    result(trunk('10'), trunk('20')).contains('share no data VLAN'),
    'disjoint',
  );
  for (final unknown in [
    'except 20',
    'add 10',
    'remove 10',
    'all',
    '0-4096',
    '10,unknown',
  ]) {
    check(
      result(trunk(unknown), trunk('10')).contains('unknown'),
      'unsupported list: $unknown',
    );
  }
  final acl = result(
    'ip access-group OUT-A out\n ip access-group IN-A in',
    'ip access-group IN-B in\n ip access-group OUT-B out',
  );
  check(
    acl.contains('OUT-A applies out on A Gi0/1') &&
        acl.contains('IN-B applies in on B Fa0/1') &&
        !acl.contains('IN-A') &&
        !acl.contains('OUT-B'),
    'ACL direction',
  );
  check(result('shutdown', access(20)).contains('is shut'), 'shutdown');
  check(
    result('shutdown', access(20), saved: false).contains('unknown'),
    'unobserved config',
  );
  check(
    result('shutdown', access(20), blank: true).contains('unknown'),
    'unnamed endpoint not inferred',
  );
  check(
    result('shutdown', access(20), parallel: true).contains('Parallel links'),
    'parallel cable ambiguity',
  );
  check(
    result(access(10), access(20), ar: true).contains('يتغير'),
    'localized evidence',
  );
  check(
    SavedHopDecision.explain(
      LabEvidence.empty,
      'X',
      'Y',
    ).single.contains('No saved cable'),
    'missing link',
  );
}
