import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/packet_tracer/hardware_check.dart';
import 'package:net_builder/services/topology_dependency_edits.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

const plan = NetworkIntent(
  projectName: 'Dependency test',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
  ],
  links: [NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Fa0/1')],
  addressing: [
    InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '192.168.4.1/24'),
  ],
  interfaces: [
    InterfaceConfig(device: 'R1', iface: 'Gi0/2', shutdown: true),
    InterfaceConfig(device: 'SW1', iface: 'Fa0/1', mode: 'access'),
  ],
  routingInstances: [RoutingInstanceConfig(device: 'R1', protocol: 'ospf')],
  accessLists: [AccessListConfig(device: 'R1', name: 'LAB')],
  natRules: [
    NatRuleConfig(
      device: 'R1',
      kind: 'overload',
      inside: 'Gi0/1',
      outside: 'Gi0/0',
    ),
  ],
  wirelessProfiles: [WirelessProfileConfig(device: 'R1', ssid: 'Lab')],
  security: SecurityIntent(aaa: true, aaaRouter: 'R1'),
);

void main() {
  test(
    'device deletion drops attached typed state without touching survivors',
    () {
      final after = TopologyDependencyEdits.remove(plan, {'R1'});
      expect(after.nodes.single.name, 'SW1');
      expect(after.interfaces.single.device, 'SW1');
      expect(after.security.aaaRouter, isNull);
      expect(after.addressing, isEmpty);
      expect(after.links, isEmpty);
      expect(after.routingInstances, isEmpty);
      expect(after.accessLists, isEmpty);
      expect(after.natRules, isEmpty);
      expect(after.wirelessProfiles, isEmpty);
      expect(
        TopologyDependencyEdits.removalSummary(
          plan,
          after,
        )['Routing instances'],
        1,
      );
      expect(plan.routingInstances.single.device, 'R1');
    },
  );

  test(
    'hardware check preserves valid ports and identifies unsupported settings',
    () {
      final router = PtHardwareCheck.variantsForNode(plan.nodes.first).first;
      expect(
        TopologyDependencyEdits.incompatiblePorts(plan, 'R1', router),
        isEmpty,
      );
      final sw = PtHardwareCheck.variantsForNode(plan.nodes.last).first;
      expect(
        TopologyDependencyEdits.incompatiblePorts(plan, 'R1', sw),
        contains('Gi0/0'),
      );
    },
  );

  testWidgets('topology menu finds a device by interface IP', (tester) async {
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
    final search = find.text('Search topology');
    await tester.ensureVisible(search);
    await tester.pumpAndSettle();
    expect(search.hitTestable(), findsOneWidget);
    await tester.tap(search);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('topology-lookup-query')),
      '192.168.4.1',
    );
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(of: dialog, matching: find.text('SW1')),
      findsNothing,
    );
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('192.168.4.1/24')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Port rack'), findsOneWidget);
  });
  testWidgets('device deletion previews dependencies and Undo restores them', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: TopologyPreviewScreen(intent: plan, startInEditMode: true),
      ),
    );
    await tester.pumpAndSettle();
    TopologyCanvas canvas() => tester.widget(find.byType(TopologyCanvas));
    canvas().onNodeSecondaryTap!('R1', const Offset(500, 350));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove device'));
    await tester.pumpAndSettle();
    expect(find.text('Routing instances: 1'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(canvas().intent.routingInstances, isEmpty);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(canvas().intent.routingInstances.single.device, 'R1');
    expect(canvas().intent.wirelessProfiles.single.device, 'R1');
    expect(canvas().intent.links, hasLength(1));
  });
}
