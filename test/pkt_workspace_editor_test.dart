import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/pkt/pkt_workspace_editor.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:net_builder/services/pkt_plan_import_service.dart';

void main() {
  const path = 'test/fixtures/labs/trunk-correct.pkt';
  late LabFileInspection source;
  setUp(
    () async => source = await LabSubmissionService.inspectFile(path: path),
  );

  test(
    'reconnecting the same two devices changes only the selected cable',
    () async {
      final cable = source.evidence.links.firstWhere(
        (link) =>
            link.a == 'SW1' && link.b == 'SW2' ||
            link.a == 'SW2' && link.b == 'SW1',
      );
      expect(
        PktWorkspaceEditor.canEditCable(source.evidence, cable),
        isTrue,
        reason:
            '${cable.a} ${cable.aIf} (${PktWorkspaceEditor.ethernetPorts(source.evidence.device(cable.a)!)}) '
            '→ ${cable.b} ${cable.bIf} (${PktWorkspaceEditor.ethernetPorts(source.evidence.device(cable.b)!)})',
      );
      final from = (device: cable.a, port: cable.aIf);
      final to = (device: cable.b, port: cable.bIf);
      expect(
        PktWorkspaceEditor.freePorts(source.evidence, from.device),
        isNot(contains(from.port)),
      );
      final free = PktWorkspaceEditor.freePorts(source.evidence, to.device);
      expect(free, isNotEmpty);
      final result = await PktWorkspaceEditor.editCable(
        source,
        replacing: cable,
        from: from,
        to: (device: to.device, port: free.first),
      );
      expect(result.evidence.devices.length, source.evidence.devices.length);
      expect(result.evidence.links.length, source.evidence.links.length);
      expect(
        result.evidence.links.any(
          (item) =>
              item.a == cable.a &&
              item.b == cable.b &&
              canonicalInterface(item.bIf) == canonicalInterface(free.first),
        ),
        isTrue,
      );
      final restored = await PktWorkspaceEditor.editCable(
        result,
        replacing: result.evidence.links.firstWhere(
          (item) => item.a == cable.a && item.b == cable.b,
        ),
        from: from,
        to: to,
      );
      expect(
        restored.evidence.links.any(
          (item) =>
              item.a == cable.a &&
              item.b == cable.b &&
              canonicalInterface(item.bIf) == canonicalInterface(to.port),
        ),
        isTrue,
      );
      expect(await File(path).readAsBytes(), source.bytes);
    },
  );

  test(
    'rejects an occupied port without returning a partially disconnected lab',
    () async {
      final cable = source.evidence.links.first;
      await expectLater(
        PktWorkspaceEditor.editCable(
          source,
          from: (device: cable.a, port: cable.aIf),
          to: (device: cable.b, port: cable.bIf),
        ),
        throwsA(isA<LabSubmitError>()),
      );
      expect(await File(path).readAsBytes(), source.bytes);
    },
  );

  test(
    'saves host IPv4 and DHCP, edits a trunk, and rechecks the same lab',
    () async {
      final guest = source.evidence.devices.firstWhere(
        (device) => device.ports.any((row) => row['ip'] == '192.168.20.11'),
      );
      final other = source.evidence.devices.firstWhere(
        (device) => device.ports.any((row) => row['ip'] == '192.168.20.12'),
      );
      final ipv4 = await PktWorkspaceEditor.editHost(
        source,
        guest.name,
        dhcp: false,
        ip: '192.168.20.21',
        mask: '255.255.255.0',
      );
      expect(
        ipv4.evidence
            .device(guest.name)!
            .ports
            .any((row) => row['ip'] == '192.168.20.21'),
        isTrue,
      );
      final dhcp = await PktWorkspaceEditor.editHost(
        ipv4,
        guest.name,
        dhcp: true,
      );
      expect(dhcp.evidence.device(guest.name)!.dhcpClient, isTrue);

      final sw = source.evidence.device('SW1')!;
      final trunk = sw.trunkInterfaces.single;
      final blocked = await PktWorkspaceEditor.editSwitchPort(
        source,
        sw.name,
        trunk.name,
        enabled: true,
        mode: 'trunk',
        vlans: {10},
      );
      final result = PktAnalysisChat.checkPing(
        PktAnalysisChat.snapshot(
          blocked.audit,
          path: '',
          name: blocked.name,
          forPing: true,
        ),
        source: guest.name,
        destination: other.name,
      );
      expect(result.pingStatus, PktPingStatus.blocked);
      expect(result.text, contains('VLAN 20'));

      final shut = await PktWorkspaceEditor.editSwitchPort(
        source,
        sw.name,
        trunk.name,
        enabled: false,
        mode: '',
        vlans: {},
      );
      final shutResult = PktAnalysisChat.checkPing(
        PktAnalysisChat.snapshot(
          shut.audit,
          path: '',
          name: shut.name,
          forPing: true,
        ),
        source: guest.name,
        destination: other.name,
      );
      expect(shutResult.pingStatus, PktPingStatus.blocked);
      expect(shutResult.text, contains('administratively down'));
    },
  );

  test(
    'places supported hardware at the requested position with fresh settings',
    () async {
      const position = Offset(324, 448);
      final result = await PktWorkspaceEditor.placeDevice(
        source,
        'switch',
        position,
      );
      final newDevice = result.evidence.devices.singleWhere(
        (device) => source.evidence.device(device.name) == null,
      );
      expect(newDevice.kind, 'switch');
      expect(newDevice.trunkInterfaces, isEmpty);
      expect(result.evidence.links.length, source.evidence.links.length);
      expect(
        PktPlanImportService.fromBytes(
          result.bytes,
        ).intent.layout[newDevice.name],
        position,
      );
    },
  );
}
