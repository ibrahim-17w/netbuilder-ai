import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/config_auditor_service.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/widgets/config_audit_dialog.dart';

const _r1Config = '''
hostname R1
enable password WeakPass123
ip http server
interface GigabitEthernet0/0
 ip address 10.0.0.1 255.255.255.0
interface GigabitEthernet0/1
 ip address 192.168.1.1 255.255.255.0
line vty 0 4
 transport input telnet
''';

const _sw1Config = '''
hostname SW1
interface FastEthernet0/1
 switchport mode trunk
 switchport trunk native vlan 10
interface FastEthernet0/2
 switchport mode access
''';

const _sw2Config = '''
hostname SW2
interface FastEthernet0/1
 switchport mode trunk
 switchport trunk native vlan 20
''';

LabDevice _device({
  required String name,
  required String type,
  required String config,
  List<Map<String, dynamic>> ports = const [],
}) => LabDevice(
  name: name,
  type: type,
  model: '',
  config: config,
  configObserved: config.trim().isNotEmpty,
  parsed: LabConfig.parse(config),
  vlanIds: const [10, 20],
  dhcpPools: const [],
  ports: ports,
  serviceStates: const {},
);

LabFileInspection _inspection() {
  final evidence = LabEvidence(
    decoded: true,
    inventoryComplete: true,
    artifactHash: 'abc123',
    devices: [
      _device(name: 'R1', type: 'router', config: _r1Config),
      _device(name: 'SW1', type: 'switch', config: _sw1Config),
      _device(name: 'SW2', type: 'switch', config: _sw2Config),
      _device(
        name: 'PC1',
        type: 'pc',
        config: '',
        // A host whose address only exists in the saved port panel: the
        // duplicate-IP sweep must still see it.
        ports: const [
          {'name': 'Fa0', 'ip': '192.168.1.1', 'mask': '255.255.255.0'},
        ],
      ),
    ],
    links: const [
      LabLink(a: 'R1', b: 'SW1', aIf: 'Gi0/1', bIf: 'Fa0/1', cable: 'copper'),
      LabLink(a: 'SW1', b: 'SW2', aIf: 'Gi0/2', bIf: 'Fa0/2', cable: 'copper'),
      LabLink(a: 'SW2', b: 'PC1', aIf: 'Fa0/3', bIf: 'Fa0', cable: 'copper'),
    ],
  );
  return LabFileInspection('campus.pkt', Uint8List(0), evidence, const {});
}

void main() {
  test(
    'auditPktInspection audits every device, catches host-only duplicate IPs, and redacts secrets',
    () {
      final report = ConfigAuditorService.auditPktInspection(_inspection());
      expect(report.devicesAudited, ['R1', 'SW1', 'SW2', 'PC1']);
      final ids = report.findings.map((f) => f.id).toSet();
      expect(ids, contains('cisco-enable-password'));
      expect(ids, contains('cisco-vty-telnet'));
      expect(ids, contains('cross-native-vlan'));
      expect(
        ids,
        contains('cross-dup-ip-192.168.1.1'),
        reason: 'the PC port IP must collide with R1 Gi0/1',
      );

      // The score is recomputed over every finding, severity by severity.
      var penalty = 0;
      for (final f in report.findings) {
        penalty += switch (f.severity) {
          AuditSeverity.critical => 25,
          AuditSeverity.high => 15,
          AuditSeverity.medium => 8,
          AuditSeverity.info => 2,
        };
      }
      expect(report.score, (100 - penalty).clamp(0, 100));

      expect(report.remediationScript, contains('<STRONG-SECRET>'));
      expect(report.remediationScript, isNot(contains('WeakPass123')));
      for (final f in report.findings) {
        expect(f.evidence, isNot(contains('WeakPass123')));
      }
    },
  );

  testWidgets(
    'showConfigAuditDialog renders the score, findings and copy remediation action',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final report = ConfigAuditorService.auditPktInspection(_inspection());
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showConfigAuditDialog(
                    context,
                    report,
                    title: 'campus.pkt',
                  ),
                  child: const Text('Open audit'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open audit'));
      await tester.pumpAndSettle();

      expect(find.textContaining('${report.score}/100'), findsOneWidget);
      expect(find.textContaining('4 device(s)'), findsOneWidget);
      expect(find.text('Copy remediation CLI'), findsOneWidget);
      expect(find.textContaining('Telnet allowed'), findsWidgets);
      expect(find.textContaining('Duplicate IPv4 address'), findsWidgets);
      expect(find.textContaining('WeakPass123'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
