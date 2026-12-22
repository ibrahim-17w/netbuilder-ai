import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/address_csv_import.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

const plan = NetworkIntent(
  projectName: 'Address import test',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'R2', type: 'router', model: '2911'),
  ],
  addressing: [
    InterfaceAddr(
      node: 'R1',
      iface: 'Gi0/0',
      ipCidr: '192.168.1.1/24',
      ip6Cidr: '2001:db8::1/64',
    ),
    InterfaceAddr(node: 'R2', iface: 'Gi0/0', ipCidr: '192.168.1.2/24'),
  ],
);
const header = 'device,port,ipv4,prefix\n';

Future<void> open(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    const MaterialApp(home: TopologyPreviewScreen(intent: plan)),
  );
  await tester.pumpAndSettle();
}

TopologyCanvas canvas(WidgetTester tester) =>
    tester.widget(find.byType(TopologyCanvas));

void main() {
  test('CSV verifies final duplicates, allows atomic swaps, and keeps IPv6', () {
    final result = AddressImportPreview.parse(
      plan,
      '${header}"R1",GigabitEthernet0/0,192.168.1.2,26\nR2,Gi0/0,192.168.1.1,26',
    );
    expect(result.errors, isEmpty);
    expect(result.plan!.addressing.first.ipCidr, '192.168.1.2/26');
    expect(result.plan!.addressing.first.ip6Cidr, '2001:db8::1/64');
    expect(result.plan!.addressing.last.ipCidr, '192.168.1.1/26');
    for (final bad in [
      '${header}R1,Gi0/0,192.168.1.2,24',
      '${header}R1,Gi0/0,192.168.1.7,24\nR1,Gi0/0,192.168.1.8,24',
      '${header}R1,Wombat12,192.168.1.7,24',
      '${header}R1,Gi0/0,192.168.1.256,24',
      '${header}R1,Gi0/0,192.168.1.7,33',
    ]) {
      final failed = AddressImportPreview.parse(plan, bad);
      expect(failed.errors, isNotEmpty);
      expect(failed.plan, isNull);
    }
  });

  testWidgets('CSV preview is read-only and one Undo restores both addresses', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import IP addresses (CSV)'));
    await tester.pumpAndSettle();
    final csv = find.byType(TextField);
    await tester.enterText(
      csv,
      '${header}R1,Gi0/0,192.168.1.8,26\nR2,Gi0/0,192.168.1.9,26',
    );
    await tester.tap(find.text('Preview changes'));
    await tester.pumpAndSettle();
    expect(canvas(tester).intent.addressing.first.ipCidr, '192.168.1.1/24');
    await tester.tap(find.text('Apply address changes'));
    await tester.pumpAndSettle();
    expect(canvas(tester).intent.addressing.map((a) => a.ipCidr), [
      '192.168.1.8/26',
      '192.168.1.9/26',
    ]);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(canvas(tester).intent.addressing.map((a) => a.ipCidr), [
      '192.168.1.1/24',
      '192.168.1.2/24',
    ]);
  });

  testWidgets('Alt+C opens the keyboard picker and Escape leaves plan intact', (
    tester,
  ) async {
    await open(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(find.text('Connect devices by keyboard'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Connect devices by keyboard'), findsNothing);
    expect(canvas(tester).intent.links, isEmpty);
  });
  test('mixed IPv4 and IPv6 retain both rows and invalid IPv6 blocks all', () {
    const mixed = 'device,port,ip,prefix\n';
    final good = AddressImportPreview.parse(
      plan,
      '${mixed}R1,Gi0/0,192.168.1.8,26\nR1,Gi0/0,2001:db8::abcd,64',
    );
    expect(good.errors, isEmpty);
    expect(good.plan!.addressing.first.ipCidr, '192.168.1.8/26');
    expect(good.plan!.addressing.first.ip6Cidr, '2001:db8::abcd/64');
    final malformed = AddressImportPreview.parse(
      plan,
      '${mixed}R1,Gi0/0,192.168.1.8,26\nR2,Gi0/0,2001:::bad,64',
    );
    expect(malformed.plan, isNull);
    final duplicate = AddressImportPreview.parse(
      plan,
      '${mixed}R2,Gi0/0,2001:0db8:0:0:0:0:0:1,64',
    );
    expect(duplicate.errors.single, contains('Duplicate'));
  });

  testWidgets('keyboard selects both endpoints and adds the offered cable', (
    tester,
  ) async {
    await open(tester);
    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    await key(LogicalKeyboardKey.enter);
    await key(LogicalKeyboardKey.enter);
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.enter);
    await key(LogicalKeyboardKey.arrowDown);
    await key(LogicalKeyboardKey.enter);
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.enter);
    expect(
      find.text('Choose the cable and the exact port at each end.'),
      findsOneWidget,
    );
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.tab);
    tester.testTextInput.enterText('GigabitEthernet0/1');
    await tester.pumpAndSettle();
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.tab);
    tester.testTextInput.enterText('GigabitEthernet0/2');
    await tester.pumpAndSettle();
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.enter);
    final link = canvas(tester).intent.links.single;
    expect(link.aIf, 'GigabitEthernet0/1');
    expect(link.bIf, 'GigabitEthernet0/2');
  });
}
