import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/subnet_worksheet.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

const plan = NetworkIntent(
  projectName: 'Worksheet test',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: [NetLink(a: 'R1', aIf: 'Gi0/0', b: 'PC1', bIf: 'f0', cable: 'copper')],
  addressing: [
    InterfaceAddr(
      node: 'R1',
      iface: 'Gi0/0',
      ipCidr: '192.168.1.1/24',
      ip6Cidr: '2001:db8::1/64',
    ),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.2/24'),
  ],
);

Future<void> openTool(WidgetTester tester, String name) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    const MaterialApp(home: TopologyPreviewScreen(intent: plan)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('More actions'));
  await tester.pumpAndSettle();
  final menu = find.text(name);
  await tester.ensureVisible(menu);
  await tester.tap(menu);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'worksheet blocks reserved hosts, undersized networks, and unequal overlaps',
    () {
      final tooSmall = SubnetWorksheetResult.review(plan, const [
        WorksheetAllocation('R1', 'Gi0/0', '172.20.0.1/30', '3'),
      ]);
      expect(tooSmall.errors.single, contains('2 usable hosts'));
      final reserved = SubnetWorksheetResult.review(plan, const [
        WorksheetAllocation('R1', 'Gi0/0', '172.20.0.0/30', '2'),
      ]);
      expect(reserved.errors.single, contains('cannot be assigned'));
      final overlap = SubnetWorksheetResult.review(plan, const [
        WorksheetAllocation('R1', 'Gi0/0', '192.168.1.65/26', '30'),
      ]);
      expect(overlap.errors.single, contains('existing allocation on PC1'));
    },
  );

  test('two distinct hosts on the same subnet are allowed, IPv6 stays', () {
    final verdict = SubnetWorksheetResult.review(plan, const [
      WorksheetAllocation('R1', 'Gi0/0', '10.2.0.1/29', '6'),
      WorksheetAllocation('PC1', 'f0', '10.2.0.2/29', '6'),
    ]);
    expect(verdict.errors, isEmpty);
    expect(verdict.plan!.addressing.first.ip6Cidr, '2001:db8::1/64');
    expect(verdict.plan!.addressing.map((a) => a.ipCidr), [
      '10.2.0.1/29',
      '10.2.0.2/29',
    ]);
  });

  testWidgets(
    'worksheet applies a selected row atomically and leaves other interfaces untouched',
    (tester) async {
      await openTool(tester, 'Subnet worksheet');
      await tester.tap(find.text('R1 Gi0/0'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('worksheet-address-R1 Gi0/0')),
        '10.2.0.1/29',
      );
      await tester.enterText(
        find.byKey(const ValueKey('worksheet-capacity-R1 Gi0/0')),
        '7',
      );
      await tester.tap(find.text('Check selected allocations'));
      await tester.pumpAndSettle();
      expect(find.textContaining('6 usable hosts'), findsWidgets);
      final button = find.widgetWithText(
        FilledButton,
        'Apply selected allocations',
      );
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.enterText(
        find.byKey(const ValueKey('worksheet-capacity-R1 Gi0/0')),
        '6',
      );
      await tester.tap(find.text('Check selected allocations'));
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      TopologyCanvas canvas() => tester.widget(find.byType(TopologyCanvas));
      expect(canvas().intent.addressing.map((a) => a.ipCidr), [
        '10.2.0.1/29',
        '192.168.1.2/24',
      ]);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(canvas().intent.addressing.first.ipCidr, '192.168.1.1/24');
    },
  );

  testWidgets(
    'topology outline searches address and shows its peer, ports and cable without canvas',
    (tester) async {
      await openTool(tester, 'Topology outline');
      expect(
        find.bySemanticsLabel('Devices in the outline: 2'),
        findsOneWidget,
      );
      final input = tester.widget<EditableText>(find.byType(EditableText));
      input.focusNode.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Peer: PC1'), findsOneWidget);
      await tester.tap(find.text('R1'));
      await tester.pumpAndSettle();
      expect(find.byType(TopologyCanvas), findsNothing);
      await tester.enterText(find.byType(TextField), '2001:db8');
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Devices in the outline: 1'),
        findsOneWidget,
      );
      expect(find.text('PC1'), findsNothing);
      await tester.tap(find.text('R1'));
      await tester.pumpAndSettle();
      expect(find.text('Peer: PC1'), findsOneWidget);
      expect(find.textContaining('Gi0/0 to PC1 f0'), findsOneWidget);
      await tester.tap(find.text('Open R1 inspector'));
      await tester.pumpAndSettle();
      expect(find.text('Port rack'), findsOneWidget);
    },
  );
}
