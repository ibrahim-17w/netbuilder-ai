import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/widgets/device_port_rack.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const sw = NetNode(name: 'SW1', type: 'switch', model: '2960-24TT');
  const pc = NetNode(name: 'PC1', type: 'pc');
  const plan = NetworkIntent(
    projectName: 'Rack',
    nodes: [sw, pc],
    links: [
      NetLink(
        a: 'SW1',
        aIf: 'Fa0/1',
        b: 'PC1',
        bIf: 'FastEthernet0',
        cable: 'copper',
        exactPorts: true,
      ),
    ],
    interfaces: [
      InterfaceConfig(
        device: 'SW1',
        iface: 'FastEthernet0/1',
        mode: 'access',
        accessVlan: 20,
      ),
      InterfaceConfig(device: 'SW1', iface: 'Gi0/1', mode: 'trunk'),
    ],
  );

  testWidgets('actual topology inspector shows peer, modes and free ports', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(home: TopologyPreviewScreen(intent: plan)),
    );
    await tester.pumpAndSettle();
    tester.widget<TopologyCanvas>(find.byType(TopologyCanvas)).onNodeTap!(
      'SW1',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Port rack'));
    await tester.pumpAndSettle();
    final row = find.ancestor(
      of: find.textContaining('PC1 · FastEthernet0'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(of: row, matching: find.text('Occupied')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('Access')),
      findsOneWidget,
    );
    final trunk = find.ancestor(
      of: find.text('Trunk'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(of: trunk, matching: find.text('Free')),
      findsOneWidget,
    );
    expect(find.text('Mode unknown'), findsWidgets);
  });

  testWidgets('incomplete plan does not advertise open ports', (tester) async {
    final incomplete = plan.copyWith(
      links: const [NetLink(a: 'SW1', aIf: '', b: 'PC1', bIf: '')],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DevicePortRack(plan: incomplete, device: sw),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Port rack'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Some ports are unknown'), findsOneWidget);
    expect(find.text('Unknown'), findsWidgets);
    expect(find.text('Free'), findsNothing);
  });
}
