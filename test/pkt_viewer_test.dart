import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/pkt_viewer_screen.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';
import 'package:net_builder/services/pkt/pkt_layout_editor.dart';
import 'package:net_builder/services/pkt/seed_library.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:net_builder/services/pkt_plan_import_service.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

/// The built-in viewer: what a tap on a `.pkt` path shows when Packet Tracer
/// is not installed.
void main() {
  const starter = 'assets/labs/starter-trunk-repair.pkt';

  testWidgets(
    'phone file review jumps from a saved finding to device controls',
    (tester) async {
      tester.view
        ..physicalSize = const Size(390, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final before = File(starter).readAsBytesSync();
      final plan = NetworkIntent.parseSimple(
        'comparison',
        '1 router and 4 PCs',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PktViewerScreen(filePath: starter, intent: plan),
        ),
      );
      await _finishReading(tester);

      final review = find.byKey(const ValueKey('pkt-review-file'));
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(find.text('Review & repair file'), findsOneWidget);
      expect(find.textContaining('No packets were sent'), findsOneWidget);
      expect(find.text('Save a copy'), findsNothing);
      await tester.tap(find.text('Compare with current plan'));
      await tester.pumpAndSettle();
      expect(find.text('Current plan vs. file'), findsOneWidget);
      expect(find.textContaining('Different in this file:'), findsOneWidget);
      expect(
        find.textContaining('not proof of simulator launch'),
        findsOneWidget,
      );
      await tester.tap(find.byType(CloseButton).last);
      await tester.pumpAndSettle();

      await tester.tap(review);
      await tester.pumpAndSettle();
      final sw = find.byKey(const ValueKey('pkt-review-device-SW1'));
      await tester.ensureVisible(sw);
      expect(sw.hitTestable(), findsOneWidget);
      await tester.tap(sw);
      await tester.pumpAndSettle();
      expect(find.text('Check ping from here'), findsOneWidget);
      expect(File(starter).readAsBytesSync(), orderedEquals(before));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'wide Windows viewer docks the device inspector and supports undo',
    (tester) async {
      tester.view
        ..physicalSize = const Size(1220, 780)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: PktViewerScreen(filePath: starter, intent: null),
        ),
      );
      await _finishReading(tester);
      final node = find.bySemanticsLabel(RegExp(r'^[^ ]+ SW1\.'));
      final canvas = find.byType(TopologyCanvas);
      await tester.tap(node);
      await tester.pumpAndSettle();
      expect(find.text('Device details and settings'), findsOneWidget);
      expect(canvas.hitTestable(), findsOneWidget);
      await tester.tap(find.text('Edit layout'));
      await tester.pumpAndSettle();
      final original = tester.widget<TopologyCanvas>(canvas).layout!['SW1'];
      await tester.drag(node, const Offset(48, 22));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TopologyCanvas>(canvas).layout!['SW1'],
        isNot(original),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(tester.widget<TopologyCanvas>(canvas).layout!['SW1'], original);
    },
    skip: !Platform.isWindows,
  );

  testWidgets('large findings leave the diagram available on a compact phone', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 490)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: PktViewerScreen(
          filePath: starter,
          intent: null,
          buildWarnings: List.generate(25, (i) => 'Finding ${i + 1}'),
        ),
      ),
    );
    await _finishReading(tester);
    final findings = find.textContaining('File and build findings (');
    await tester.ensureVisible(findings);
    await tester.tap(findings);
    await tester.pumpAndSettle();
    expect(find.text('Finding 1'), findsOneWidget);
    expect(
      tester.getSize(find.byType(TopologyCanvas)).height,
      greaterThan(135),
    );
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    final connect = find.text('Connect');
    await tester.ensureVisible(connect);
    await tester.tap(connect);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Tap a device to choose a port'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('a layout copy changes only the selected logical coordinates', () async {
    final original = await File(starter).readAsBytes();
    final seed = SeedLibrary.fromPkt(original);
    final before = seed.devices.singleWhere((device) => device.name == 'SW1');
    const position = Offset(382.25, 525.5);
    final copy = await PktLayoutEditor.moveDevices(original, {'SW1': position});
    final updated = SeedLibrary.fromPkt(copy);
    final after = updated.devices.singleWhere((device) => device.name == 'SW1');
    final logical = RegExp(r'<LOGICAL>[\s\S]*?</LOGICAL>');
    final originalLogical = logical.firstMatch(before.xml)![0]!;
    expect(after.xml.replaceFirst(logical, originalLogical), before.xml);
    expect(updated.document.replaceFirst(after.xml, before.xml), seed.document);
    expect(PktPlanImportService.fromBytes(copy).intent.layout['SW1'], position);
    expect(
      utf8.decode(decryptPkt(await File(starter).readAsBytes())),
      seed.document,
    );
  });

  test(
    'manual ping sees the guest VLAN trunk fault and the working control',
    () async {
      Future<PktAnalysisReply> check(String path, String prefix) async {
        final file = await LabSubmissionService.inspectFile(path: path);
        final snapshot = PktAnalysisChat.snapshot(
          file.audit,
          path: '',
          name: file.name,
          forPing: true,
        );
        final endpoints = (snapshot['interfaces'] as List)
            .whereType<Map>()
            .where((row) => '${row['ip']}'.startsWith(prefix))
            .where(
              (row) =>
                  '${row['ip']}'.endsWith('.11') ||
                  '${row['ip']}'.endsWith('.12'),
            )
            .toList();
        expect(endpoints, hasLength(2));
        return PktAnalysisChat.checkPing(
          snapshot,
          source: endpoints.first['device'] as String,
          sourceIp: endpoints.first['ip'] as String,
          destination: endpoints.last['device'] as String,
          destinationIp: endpoints.last['ip'] as String,
        );
      }

      final broken = await check(starter, '192.168.20.');
      expect(broken.pingStatus, PktPingStatus.blocked);
      expect(broken.pingPath, containsAll(['SW1', 'SW2']));
      expect(broken.text, contains('VLAN 20'));

      final repaired = await check(
        'test/fixtures/labs/trunk-correct.pkt',
        '192.168.20.',
      );
      expect(repaired.pingStatus, PktPingStatus.likelyReachable);
    },
  );

  testWidgets('move selected devices together and undo in one step', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: PktViewerScreen(filePath: starter, intent: null)),
    );
    await _finishReading(tester);
    final canvas = find.byType(TopologyCanvas);
    final sw1 = find.bySemanticsLabel(RegExp('^[^ ]+ SW1\\.'));
    final sw2 = find.bySemanticsLabel(RegExp('^[^ ]+ SW2\\.'));
    final initial = Map.of(tester.widget<TopologyCanvas>(canvas).layout!);
    await tester.tap(find.text('Edit layout'));
    await tester.pumpAndSettle();
    await tester.tap(sw1);
    await tester.tap(sw2);
    await tester.pumpAndSettle();
    expect(tester.widget<TopologyCanvas>(canvas).selectedNodes, {'SW1', 'SW2'});
    await tester.drag(sw1, const Offset(40, 36));
    await tester.pumpAndSettle();
    final moved = Map.of(tester.widget<TopologyCanvas>(canvas).layout!);
    expect(moved['SW1'], isNot(initial['SW1']));
    expect(moved['SW2'], isNot(initial['SW2']));

    await tester.tap(find.byTooltip('Undo move'));
    await tester.pumpAndSettle();
    expect(tester.widget<TopologyCanvas>(canvas).layout, initial);
    await tester.tap(find.byTooltip('Redo move'));
    await tester.pumpAndSettle();
    expect(tester.widget<TopologyCanvas>(canvas).layout, moved);
  });

  testWidgets('chooses a ping target by IPv4 address and highlights the path', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: PktViewerScreen(filePath: starter, intent: null)),
    );
    await _finishReading(tester);
    await tester.tap(find.text('Check ping'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose source'));
    await tester.pumpAndSettle();
    final search = find.widgetWithText(
      TextField,
      'Device name or IPv4 address',
    );
    await tester.enterText(search, '192.168.20.11');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '192.168.20.11'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose destination'));
    await tester.pumpAndSettle();
    await tester.enterText(search, '192.168.20.12');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '192.168.20.12'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TopologyCanvas>(find.byType(TopologyCanvas))
          .highlightedLinks,
      isNotEmpty,
    );
    await tester.tap(find.text('Blocked'));
    await tester.pumpAndSettle();
    expect(find.textContaining('VLAN 20'), findsWidgets);
    expect(find.textContaining('No ICMP packets were sent'), findsOneWidget);
    await tester.ensureVisible(find.text('Step through trace'));
    await tester.tap(find.text('Step through trace'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hop 1 of'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Next hop'));
    await tester.tap(find.byTooltip('Next hop'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hop 2 of'), findsOneWidget);
  });

  testWidgets('draws the plan at the given positions', (tester) async {
    const intent = NetworkIntent(
      projectName: 'office-lab',
      nodes: [
        NetNode(name: 'R1', type: 'router'),
        NetNode(name: 'SW1', type: 'switch'),
        NetNode(name: 'PC1', type: 'pc'),
      ],
      links: [
        NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/1'),
        NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC1', bIf: 'f0'),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PktViewerScreen(
          filePath: r'C:\pkt_output\office-lab.pkt',
          intent: intent,
          positions: const {
            'R1': Offset(400, 80),
            'SW1': Offset(400, 200),
            'PC1': Offset(400, 320),
          },
        ),
      ),
    );
    await _finishReading(tester);

    expect(find.text('office-lab.pkt'), findsOneWidget);
    expect(find.text('3 devices'), findsOneWidget);
    expect(find.text('2 cables'), findsOneWidget);
    // The canvas draws the PT-style view (labels are painted, not Text
    // widgets), with the positions the build echoed.
    expect(find.byType(TopologyCanvas), findsOneWidget);
    expect(find.text('Plan preview'), findsOneWidget);
  });

  testWidgets('fits off-screen desktop coordinates into a phone preview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const intent = NetworkIntent(
      projectName: 'phone-lab',
      nodes: [
        NetNode(name: 'R1', type: 'router'),
        NetNode(name: 'SW1', type: 'switch'),
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'PC2', type: 'pc'),
        NetNode(name: 'PC3', type: 'pc'),
        NetNode(name: 'PC4', type: 'pc'),
      ],
      links: [
        NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/1'),
        NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC1', bIf: 'f0'),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PktViewerScreen(
          filePath: '/tmp/phone-lab.pkt',
          intent: intent,
          positions: const {
            'R1': Offset(1800, 1200),
            'SW1': Offset(2200, 1500),
            'PC1': Offset(1800, 2200),
            'PC2': Offset(1950, 2200),
            'PC3': Offset(2100, 2200),
            'PC4': Offset(2250, 2200),
          },
        ),
      ),
    );
    await _finishReading(tester);
    final semantics = tester.ensureSemantics();

    for (final name in ['R1', 'SW1', 'PC1', 'PC2', 'PC3', 'PC4']) {
      final node = find.bySemanticsLabel(RegExp('^[^ ]+ $name\\.'));
      expect(
        node,
        findsOneWidget,
        reason: '$name should be in the fitted view',
      );
      final rect = tester.getRect(node);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
      expect(rect.bottom, lessThanOrEqualTo(740));
    }
    semantics.dispose();
  });

  testWidgets('no plan in the conversation says so instead of guessing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PktViewerScreen(filePath: '/tmp/lab.pkt', intent: null),
      ),
    );
    await _finishReading(tester);
    expect(
      find.text('Open a readable .pkt to view its topology.'),
      findsOneWidget,
    );
    expect(find.textContaining('lab.pkt'), findsWidgets);
  });

  testWidgets('decoded file inventory takes precedence over the plan', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PktViewerScreen(
          filePath: 'assets/labs/starter-trunk-repair.pkt',
          intent: NetworkIntent(
            projectName: 'unrelated',
            nodes: [NetNode(name: 'Unused node', type: 'pc')],
          ),
          buildWarnings: ['Sample build warning'],
        ),
      ),
    );
    await _finishReading(tester);
    expect(find.text('Decoded file'), findsOneWidget);
    expect(find.text('6 devices'), findsOneWidget);
    expect(find.text('5 cables'), findsOneWidget);
    await tester.tap(find.textContaining('File and build findings'));
    await tester.pumpAndSettle();
    expect(find.text('Sample build warning'), findsOneWidget);
  });

  testWidgets('displayName overrides cache-prefixed path in header', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PktViewerScreen(
          filePath: 'assets/labs/starter-trunk-repair.pkt',
          displayName: 'Friday Practice Lab.pkt',
          intent: null,
        ),
      ),
    );
    await _finishReading(tester);

    expect(find.text('Friday Practice Lab.pkt'), findsOneWidget);
    expect(find.text('starter-trunk-repair.pkt'), findsNothing);
    expect(find.text('Decoded file'), findsOneWidget);
  });

  testWidgets(
    'tapping a decoded device opens cables, ports, and saved config',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PktViewerScreen(
            filePath: 'assets/labs/starter-trunk-repair.pkt',
            intent: null,
          ),
        ),
      );
      await _finishReading(tester);
      final semantics = tester.ensureSemantics();

      await tester.tap(find.bySemanticsLabel(RegExp('^[^ ]+ SW1\\.')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Cables ('), findsOneWidget);
      expect(find.text('Interfaces'), findsOneWidget);
      expect(find.text('Saved configuration'), findsOneWidget);
      semantics.dispose();
    },
  );

  testWidgets('Inspect & fix in chat button invokes onOpenInChat callback', (
    tester,
  ) async {
    LabFileInspection? handedOffFile;
    String? handedOffPath;
    await tester.pumpWidget(
      MaterialApp(
        home: PktViewerScreen(
          filePath: 'assets/labs/starter-trunk-repair.pkt',
          intent: null,
          onOpenInChat: (file, path) {
            handedOffFile = file;
            handedOffPath = path;
          },
        ),
      ),
    );
    await _finishReading(tester);

    await tester.tap(find.byTooltip('Inspect & fix in chat'));
    await tester.pumpAndSettle();

    expect(handedOffFile, isNotNull);
    expect(handedOffPath, 'assets/labs/starter-trunk-repair.pkt');
    expect(handedOffFile!.evidence.devices.length, 6);
  });

  testWidgets('device quick action chips hand off pre-filled prompt to chat', (
    tester,
  ) async {
    String? handedOffDraft;
    LabFileInspection? handedOffFile;
    await tester.pumpWidget(
      MaterialApp(
        home: PktViewerScreen(
          filePath: 'assets/labs/starter-trunk-repair.pkt',
          intent: null,
          onQuickActionInChat: (file, path, draft) {
            handedOffFile = file;
            handedOffDraft = draft;
          },
        ),
      ),
    );
    await _finishReading(tester);
    final semantics = tester.ensureSemantics();

    await tester.tap(find.bySemanticsLabel(RegExp('^[^ ]+ SW1\\.')));
    await tester.pumpAndSettle();

    expect(find.text('Quick actions in chat'), findsOneWidget);
    final vlanChip = find.text('Create VLAN 20');
    await tester.ensureVisible(vlanChip);
    await tester.pumpAndSettle();
    await tester.tap(vlanChip);
    await tester.pumpAndSettle();

    expect(handedOffFile, isNotNull);
    expect(handedOffDraft, 'Create VLAN 20 on SW1');
    semantics.dispose();
  });
}

Future<void> _finishReading(WidgetTester tester) async {
  for (
    var i = 0;
    i < 200 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
    i++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(find.byType(CircularProgressIndicator), findsNothing);
  await tester.pumpAndSettle();
}
