import 'dart:io';
import 'package:net_builder/services/pkt/on_device_pkt_fixer.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/pkt_workspace_controls.dart';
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

  test('IOS text round trips independently of the original', () {
    final before = OnDevicePktFixer.editableIos(source.bytes, 'SW1');
    final draft = '! A & B <test>\n$before';
    final out = OnDevicePktFixer.editIos(source.bytes, 'SW1', draft);
    expect(OnDevicePktFixer.editableIos(out, 'SW1'), draft);
    expect(OnDevicePktFixer.editableIos(source.bytes, 'SW1'), before);
  });

  test('private IOS lines stay masked across isolated edits', () async {
    final before = await OnDevicePktFixer.readIosText(
      source.bytes,
      'SW1',
      false,
    );
    final bytes = await OnDevicePktFixer.writeIosText(
      source.bytes,
      'SW1',
      'enable secret example-only\n$before',
      false,
    );
    final masked = await OnDevicePktFixer.readIosText(bytes, 'SW1', false);
    expect(masked, startsWith('! [private 0]'));
    expect(masked, isNot(contains('example-only')));
    expect(
      () => OnDevicePktFixer.editIos(
        bytes,
        'SW1',
        masked.replaceFirst('! [private 0]', ''),
      ),
      throwsA(isA<OnDevicePktFixError>()),
    );
    final updated = await OnDevicePktFixer.writeIosText(
      bytes,
      'SW1',
      '$masked\n! end',
      false,
    );
    expect(
      await OnDevicePktFixer.readIosText(updated, 'SW1', false),
      '$masked\n! end',
    );
  });
  test('batch adds wired DHCP PCs without changing source', () async {
    final ports = PktWorkspaceEditor.expansionPorts(
      source,
      'SW1',
    ).take(2).toList();
    expect(ports.length, 2);
    final next = await PktWorkspaceEditor.addWorkstations(
      source,
      'SW1',
      ports,
      10,
      const Offset(800, 400),
    );
    expect(next.evidence.links.length, source.evidence.links.length + 2);
    expect(next.evidence.devices.length, source.evidence.devices.length + 2);
    for (final port in ports) {
      expect(next.evidence.device('SW1')!.portFor(port)!.accessVlan, 10);
    }
    expect(source.bytes, File(path).readAsBytesSync());
  });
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
      final ranged = await PktWorkspaceEditor.editSwitchPort(
        source,
        sw.name,
        trunk.name,
        enabled: true,
        mode: 'trunk',
        vlans: {10, 20, 21, 22, 30},
      );
      final editedPort = ranged.evidence.device(sw.name)!.portFor(trunk.name)!;
      expect(editedPort.trunkAllowed, {10, 20, 21, 22, 30});
      expect(
        editedPort.lines,
        contains('switchport trunk allowed vlan 10,20-22,30'),
      );
      expect(
        source.evidence.device(sw.name)!.portFor(trunk.name)!.trunkAllowed,
        trunk.trunkAllowed,
      );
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
      // The cloned switch must also be connectable straight away.
      expect(
        PktWorkspaceEditor.freePorts(result.evidence, newDevice.name),
        contains('FastEthernet0/3'),
      );
    },
  );

  test(
    'places a PC whose unnamed Ethernet port is offered and connectable',
    () async {
      // Regression: Packet Tracer stores no name in a host `<PORT>`, a
      // placed PC has no cable for the decoder to backfill a name from,
      // and PC-PT's only Ethernet variant carries a module - so the placed
      // PC used to read back with no ports at all.
      final result = await PktWorkspaceEditor.placeDevice(
        source,
        'pc',
        const Offset(180, 520),
      );
      final placed = result.evidence.devices.singleWhere(
        (device) => source.evidence.device(device.name) == null,
      );
      expect(placed.kind, 'pc');
      expect(
        placed.ports.where((row) => row['family'] == 'fastethernet'),
        hasLength(1),
      );
      expect(PktWorkspaceEditor.ethernetPorts(placed).values, [
        'FastEthernet0',
      ]);
      expect(PktWorkspaceEditor.freePorts(result.evidence, placed.name), [
        'FastEthernet0',
      ]);
      expect(result.evidence.links.length, source.evidence.links.length);

      // IPv4 editing confirms against the placed PC's single (still
      // unnamed) Ethernet row, before any cable exists to name it.
      final addressed = await PktWorkspaceEditor.editHost(
        result,
        placed.name,
        dhcp: false,
        ip: '192.168.20.31',
        mask: '255.255.255.0',
        gateway: '192.168.20.1',
      );
      expect(
        addressed.evidence
            .device(placed.name)!
            .ports
            .any((row) => row['ip'] == '192.168.20.31'),
        isTrue,
      );

      final spare = PktWorkspaceEditor.freePorts(
        addressed.evidence,
        'SW1',
      ).first;
      final connected = await PktWorkspaceEditor.editCable(
        addressed,
        from: (device: 'SW1', port: spare),
        to: (device: placed.name, port: 'FastEthernet0'),
      );
      expect(connected.evidence.links.length, source.evidence.links.length + 1);
      expect(
        connected.evidence.links.any(
          (link) =>
              (link.a == placed.name &&
                  canonicalInterface(link.aIf) ==
                      canonicalInterface('FastEthernet0') &&
                  link.b == 'SW1') ||
              (link.b == placed.name &&
                  canonicalInterface(link.bIf) ==
                      canonicalInterface('FastEthernet0') &&
                  link.a == 'SW1'),
        ),
        isTrue,
      );
      expect(await File(path).readAsBytes(), source.bytes);
    },
  );

  test('free ports exclude occupied ports under any spelling', () {
    final pc = source.evidence.devices.firstWhere(
      (device) => device.kind == 'pc',
    );
    // The cabled PC's own port is proved by its link and is occupied.
    expect(PktWorkspaceEditor.ethernetPorts(pc).values, ['FastEthernet0']);
    expect(PktWorkspaceEditor.freePorts(source.evidence, pc.name), isEmpty);
    final cable = source.evidence.links.firstWhere(
      (link) => link.a == pc.name || link.b == pc.name,
    );
    expect(
      PktWorkspaceEditor.freePorts(source.evidence, pc.name, replacing: cable),
      ['FastEthernet0'],
    );

    final switchFree = PktWorkspaceEditor.freePorts(source.evidence, 'SW1');
    expect(switchFree, contains('FastEthernet0/3'));
    final canonicalFree = switchFree.map(canonicalInterface).toSet();
    for (final occupied in ['FastEthernet0/1', 'Fa0/2', 'FastEthernet0/24']) {
      expect(canonicalFree, isNot(contains(canonicalInterface(occupied))));
    }
  });

  test('a same-model sibling names an uncabled clone\'s ports', () {
    LabDevice device(String name, List<String> portNames) => LabDevice(
      name: name,
      type: 'Switch',
      model: 'MysterySwitch',
      config: '',
      configObserved: false,
      parsed: LabConfig.empty,
      vlanIds: const [],
      dhcpPools: const [],
      ports: [
        for (final portName in portNames)
          {'name': portName, 'family': 'fastethernet'},
      ],
      serviceStates: const {},
    );
    final evidence = LabEvidence(
      decoded: true,
      inventoryComplete: true,
      devices: [
        device('SW-A', ['FastEthernet0/1', 'FastEthernet0/2']),
        device('SW-B', ['', '']),
      ],
      // Abbreviated spelling on purpose: occupation must be canonical.
      links: const [
        LabLink(
          a: 'SW-A',
          aIf: 'Fa0/1',
          b: 'SW-B',
          bIf: 'Fa0/2',
          cable: 'eStraightThrough',
        ),
      ],
      artifactHash: '',
    );
    // Device-only evidence cannot name the clone: unknown model, no
    // config, and more than one unnamed port (no host convention applies).
    expect(PktWorkspaceEditor.ethernetPorts(evidence.device('SW-B')!), isEmpty);
    // The cabled same-model sibling proves the layout, and the occupied
    // Fa0/2 spelling is still excluded from the clone's free list.
    expect(PktWorkspaceEditor.freePorts(evidence, 'SW-B'), ['FastEthernet0/1']);
    expect(PktWorkspaceEditor.freePorts(evidence, 'SW-A'), ['FastEthernet0/2']);
    // The adopted names also make the clone's existing cable editable.
    expect(
      PktWorkspaceEditor.canEditCable(evidence, evidence.links.single),
      isTrue,
    );
  });

  testWidgets(
    'port picker dedupes spellings and accepts an abbreviated search',
    (tester) async {
      String? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showPktPortPicker(context, 'PC1', const [
                  'FastEthernet0',
                  'Fa0',
                  'FastEthernet0/1',
                ]).then((value) => picked = value);
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('FastEthernet0'), findsOneWidget);
      expect(find.text('Fa0'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'Find an Ethernet port'),
        'fa0/1',
      );
      await tester.pumpAndSettle();
      expect(find.text('FastEthernet0/1'), findsOneWidget);
      expect(find.text('FastEthernet0'), findsNothing);

      await tester.tap(find.widgetWithText(ListTile, 'FastEthernet0/1'));
      await tester.pumpAndSettle();
      expect(picked, 'FastEthernet0/1');
    },
  );
}
