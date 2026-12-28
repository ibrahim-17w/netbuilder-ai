import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/pkt/pkt_trunk_repair.dart';
import 'package:net_builder/services/pkt/pkt_workspace_editor.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';

void main() {
  const fixture = 'test/fixtures/labs/trunk-correct.pkt';
  late LabFileInspection baseline, broken;
  late String from, to, target;
  setUpAll(() async {
    baseline = await LabSubmissionService.inspectFile(path: fixture);
    String byIp(String ip) => baseline.evidence.devices
        .firstWhere((d) => d.ports.any((r) => r['ip'] == ip))
        .name;
    from = byIp('192.168.20.11');
    to = byIp('192.168.20.12');
    target = baseline.evidence.device('SW1')!.trunkInterfaces.single.name;
    broken = await PktWorkspaceEditor.editSwitchPort(
      baseline,
      'SW1',
      target,
      enabled: true,
      mode: 'trunk',
      vlans: {10},
    );
  });
  PktTrunkRepairReview review(LabFileInspection f) => PktTrunkRepair.review(
    f,
    source: from,
    destination: to,
    sourceIp: '192.168.20.11',
    destinationIp: '192.168.20.12',
  );
  LabFileInspection variant(void Function(Map<String, dynamic>) changed) {
    final audit = jsonDecode(jsonEncode(broken.audit)) as Map<String, dynamic>;
    changed(audit);
    return LabFileInspection(
      broken.name,
      broken.bytes,
      LabEvidence.fromAudit(audit),
      audit,
    );
  }

  Map<String, dynamic> named(Map<String, dynamic> audit, String name) =>
      (audit['devices'] as List).cast<Map<String, dynamic>>().firstWhere(
        (d) => d['name'] == name,
      );
  test(
    'proposes the exact one-sided saved VLAN gap in either endpoint direction',
    () {
      final found = review(broken);
      final p = found.proposal;
      expect(p, isNotNull, reason: found.reason);
      expect(p!.device, 'SW1');
      expect(p.port, target);
      expect(p.vlan, 20);
      expect(p.beforeVlans, {10});
      expect(p.afterVlans, {10, 20});
      expect(p.cli, 'switchport trunk allowed vlan add 20');
      expect(
        PktTrunkRepair.review(
          broken,
          source: to,
          destination: from,
        ).proposal?.device,
        'SW1',
      );
      expect(review(baseline).proposal, isNull);
    },
  );
  test(
    'unknown explicit list, absent VLAN and ambiguous paths do not propose an edit',
    () {
      final unknown = review(
        variant((a) {
          final d = named(a, 'SW2');
          d['config'] = (d['config'] as String).replaceAll(
            RegExp(r'switchport trunk allowed vlan [^\r\n]+'),
            'switchport trunk allowed vlan add 20',
          );
        }),
      );
      expect(unknown.proposal, isNull);
      expect(unknown.checkDevice, 'SW2', reason: unknown.reason);
      expect(unknown.checkCommand, 'show interfaces trunk');
      final parallel = review(
        variant((a) {
          final links = (a['links'] as List).cast<Map<String, dynamic>>();
          final original = links.firstWhere(
            (l) => {l['a'], l['b']}.containsAll(['SW1', 'SW2']),
          );
          links.add({
            ...original,
            'aIf': 'GigabitEthernet0/2',
            'bIf': 'GigabitEthernet0/2',
          });
        }),
      );
      expect(parallel.proposal, isNull);
      expect(parallel.reason.toLowerCase(), contains('parallel'));
      final acl = review(
        variant((a) {
          final d = named(a, 'SW1');
          d['config'] = (d['config'] as String).replaceFirst(
            'switchport trunk allowed vlan 10',
            'switchport trunk allowed vlan 10\n ip access-group policy in',
          );
        }),
      );
      expect(acl.proposal, isNull);
      expect(acl.reason, contains('filtering'));
    },
  );
  test(
    'reopens one separate verified trial and refuses stale proposals without writing',
    () async {
      final folder = await Directory.systemTemp.createTemp(
        'netbuilder-trunk-test-',
      );
      addTearDown(() => folder.delete(recursive: true));
      final initial = await File(fixture).readAsBytes();
      final brokenBytes = List<int>.of(broken.bytes);
      final found = review(broken);
      final p = found.proposal;
      expect(p, isNotNull, reason: found.reason);
      await expectLater(
        PktTrunkRepair.createTrial(baseline, p!, folder),
        throwsStateError,
      );
      expect(await folder.list().toList(), isEmpty);
      final trial = await PktTrunkRepair.createTrial(broken, p, folder);
      expect(trial.before.pingStatus, PktPingStatus.blocked);
      expect(trial.after.pingStatus, PktPingStatus.likelyReachable);
      expect(trial.after.pingPath, trial.before.pingPath);
      final reopened = await LabSubmissionService.inspectFile(
        path: trial.file.path,
      );
      expect(
        reopened.evidence
            .device('SW1')!
            .parsed
            .interfaceNamed(target)!
            .trunkAllowed,
        {10, 20},
      );
      expect(
        broken.evidence
            .device('SW1')!
            .parsed
            .interfaceNamed(target)!
            .trunkAllowed,
        {10},
      );
      expect(broken.bytes, brokenBytes);
      expect(await File(fixture).readAsBytes(), initial);
    },
  );
}
