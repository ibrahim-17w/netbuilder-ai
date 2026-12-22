import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/local_topology_sheets.dart';
import 'package:shared_preferences/shared_preferences.dart';

const plan = NetworkIntent(
  projectName: '<classroom>',
  nodes: [
    NetNode(
      name: 'R1',
      type: 'router',
      siteId: 'North',
      serviceRules: {'password': 'test-private-password'},
    ),
    NetNode(name: 'SW1', type: 'switch', siteId: 'South'),
    NetNode(name: 'PC1', type: 'pc'),
    NetNode(name: 'S1', type: 'server', siteId: 'North'),
  ],
  links: [
    NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Gi0/1'),
    NetLink(a: 'R1', aIf: 'Gi0/2', b: 'SW1', bIf: 'Gi0/3'),
    NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC1', bIf: ''),
  ],
  interfaces: [
    InterfaceConfig(
      device: 'SW1',
      iface: 'Gi0/1',
      mode: 'trunk',
      trunkAllowedVlans: [10, 20],
      nativeVlan: 99,
    ),
    InterfaceConfig(
      device: 'R1',
      iface: 'Gi0/0',
      mode: 'access',
      accessVlan: 10,
    ),
  ],
  notes: ['private-note'],
);

class RecordingSave implements FileDialogs {
  String? body;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? mimeType,
    String? dialogTitle,
  }) async {
    expect(fileName, 'monochrome-topology.html');
    expect(mimeType, 'text/html');
    body = utf8.decode(bytes);
    return Uri.file(r'C:\test\monochrome-topology.html');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> openOutline(WidgetTester t) async {
  await t.pumpWidget(
    const MaterialApp(home: TopologyPreviewScreen(intent: plan)),
  );
  await t.pumpAndSettle();
  await t.tap(find.byTooltip('More actions'));
  await t.pumpAndSettle();
  await t.ensureVisible(find.text('Topology outline'));
  await t.tap(find.text('Topology outline'));
  await t.pumpAndSettle();
}

Future<void> pressOption(WidgetTester t, String text) async {
  await t.tap(find.byTooltip('Inventory and printing'));
  await t.pumpAndSettle();
  await t.tap(find.text(text));
  await t.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'actual outline can browse sites and explicit VLANs without inspecting credentials',
    (t) async {
      await openOutline(t);
      await pressOption(t, 'Grouped inventory');
      expect(find.text('Site: North'), findsOneWidget);
      expect(find.text('Site: South'), findsOneWidget);
      expect(find.text('Unassigned site'), findsOneWidget);
      await t.tap(find.text('Group by site'));
      await t.pumpAndSettle();
      await t.tap(find.text('Group by VLAN').last);
      await t.pumpAndSettle();
      expect(find.text('VLAN 10'), findsOneWidget);
      expect(find.text('VLAN 20'), findsOneWidget);
      expect(find.text('VLAN 99'), findsOneWidget);
      await t.tap(find.text('VLAN 20'));
      await t.pumpAndSettle();
      expect(find.text('SW1'), findsOneWidget);
      expect(find.textContaining('test-private-password'), findsNothing);
      expect(find.textContaining('private-note'), findsNothing);
    },
  );

  testWidgets(
    'actual outline saves offline printable vector diagram through native dialog gateway',
    (t) async {
      final original = FileDialogs.instance;
      final save = RecordingSave();
      FileDialogs.instance = save;
      addTearDown(() => FileDialogs.instance = original);
      await openOutline(t);
      await pressOption(t, 'Save monochrome diagram');
      final doc = save.body!;
      expect(doc, contains('&lt;classroom&gt;'));
      expect(doc, contains('Shape legend'));
      expect(doc, contains('<circle'));
      expect(doc, contains('<polygon'));
      expect(doc, contains('stroke="#000"'));
      expect(doc, contains('R1 / Gi0&#47;0'));
      expect(doc, contains('SW1 / Gi0&#47;3'));
      expect(doc, contains('unknown port'));
      expect(doc, contains('L2'));
      expect(doc, isNot(contains('test-private-password')));
      expect(doc, isNot(contains('private-note')));
      expect(doc, isNot(contains('<script')));
    },
  );

  test(
    'VLAN group records planned memberships and model projection excludes everything else',
    () {
      final rows = LocalTopologyInventory.rows(plan);
      final byVlan = LocalTopologyInventory.groups(rows, byVlan: true);
      expect(byVlan['VLAN 10']!.map((r) => r.name), ['R1', 'SW1']);
      expect(byVlan['VLAN 20']!.single.name, 'SW1');
      expect(byVlan['No explicit VLAN']!.map((r) => r.name), ['PC1', 'S1']);
      expect(rows.toString(), isNot(contains('test-private-password')));
    },
  );
}
