import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/screens/wired_repair_screen.dart';
import 'package:net_builder/services/labs/wired_repair_case.dart';
import 'package:net_builder/services/validator_service.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _EmptyLabPreferences extends MemoryService {
  @override
  Future<String?> readPref(String key) async => null;
}

NetworkIntent site({String uplink = '10.0.0.65/26', bool conflict = false}) =>
    NetworkIntent(
      projectName: 'Review',
      nodes: const [
        NetNode(name: 'R1', type: 'router'),
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'PC2', type: 'pc'),
        NetNode(name: 'Spare', type: 'pc'),
      ],
      links: const [
        NetLink(a: 'R1', aIf: 'g0/0', b: 'PC1', bIf: 'fa0'),
        NetLink(a: 'R1', aIf: 'g0/1', b: 'PC2', bIf: 'fa0'),
      ],
      addressing: [
        const InterfaceAddr(
          node: 'R1',
          iface: 'GigabitEthernet0/0',
          ipCidr: '10.0.0.1/24',
        ),
        InterfaceAddr(node: 'R1', iface: 'GigabitEthernet0/1', ipCidr: uplink),
        InterfaceAddr(
          node: 'PC1',
          iface: 'fa0',
          ipCidr: conflict ? '10.0.0.1/24' : '10.0.0.2/24',
        ),
        const InterfaceAddr(node: 'PC2', iface: 'fa0', ipCidr: '10.0.1.2/24'),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'pre-deploy findings identify specific affected nodes; no false same-LAN overlaps',
    () {
      final bad = ValidatorService.validate(site(conflict: true));
      expect(
        bad
            .singleWhere((i) => i.message.contains('routed subnets overlap'))
            .devices,
        {'R1'},
      );
      expect(
        bad.singleWhere((i) => i.message.contains('Duplicate IP')).devices,
        {'R1', 'PC1'},
      );
      expect(
        bad
            .singleWhere((i) => i.message.contains('no modeled gateway'))
            .devices,
        {'PC2', 'R1'},
      );
      expect(
        bad.any(
          (i) => i.devices.contains('Spare') && i.message.contains('no link'),
        ),
        true,
      );
      final good = ValidatorService.validate(site(uplink: '10.0.1.1/24'));
      expect(
        good.any(
          (i) =>
              i.message.contains('routed subnets overlap') ||
              i.message.contains('no modeled gateway'),
        ),
        false,
      );
      final lan = ValidatorService.validate(
        WiredRepairCase.plan('10.24.8.73/24', true),
      );
      expect(
        lan.any(
          (i) =>
              i.message.contains('gateway') ||
              i.message.contains('routed subnets overlap'),
        ),
        false,
      );
    },
  );
  test(
    'reachable in both directions, alternative valid address, bad masks, missing links and duplicate fail',
    () {
      for (final ip in ['10.24.8.42/24', '10.24.8.91/24']) {
        expect(
          WiredRepairCase.grade(WiredRepairCase.plan(ip, true)).passed,
          true,
        );
        expect(
          WiredRepairCase.grade(WiredRepairCase.plan(ip, false)).passed,
          false,
        );
      }
      for (final bad in [
        'garbage',
        '10.24.9.42/24',
        '10.24.8.2/24',
        '10.24.8.255/24',
        '10.24.8.42/25',
      ]) {
        expect(
          WiredRepairCase.grade(WiredRepairCase.plan(bad, true)).passed,
          false,
          reason: bad,
        );
      }
    },
  );
  testWidgets(
    'open diagram menu, review different findings and highlight real devices',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(1300, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(home: TopologyPreviewScreen(intent: site(conflict: true))),
      );
      await t.tap(find.byTooltip('More actions'));
      await t.pumpAndSettle();
      final review = find.text('Connectivity review');
      await t.ensureVisible(review);
      await t.pumpAndSettle();
      expect(review.hitTestable(), findsOneWidget);
      await t.tap(review);
      await t.pumpAndSettle();
      final tile = find.textContaining('Duplicate IP');
      await t.ensureVisible(tile);
      await t.tap(tile);
      await t.pumpAndSettle();
      expect(
        t.widget<TopologyCanvas>(find.byType(TopologyCanvas)).selectedNodes,
        {'PC1', 'R1'},
      );
      await t.tap(find.text('Return to diagram to edit'));
      await t.pumpAndSettle();
      expect(find.byType(TopologyPreviewScreen), findsOneWidget);
    },
  );
  testWidgets(
    'Practice landing to repair workbench: progressive hints, failure, alternate repair, regression',
    (t) async {
      t.view.physicalSize = const Size(1500, 1450);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      Future<void> frames() async {
        for (var frame = 0; frame < 8; frame++) {
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      final memory = _EmptyLabPreferences();
      await t.pumpWidget(
        ChangeNotifierProvider<MemoryService>.value(
          value: memory,
          child: MaterialApp(
            home: Scaffold(body: LabsScreen(onUseBrief: (_, _) {})),
          ),
        ),
      );
      await frames();
      final cat = find.text('Interactive break-fix labs');
      await t.ensureVisible(cat);
      await t.tap(cat);
      await frames();
      final launch = find.text('Repair workbench');
      await t.ensureVisible(launch);
      await t.tap(launch);
      await frames();
      expect(find.byType(WiredRepairScreen), findsOneWidget);
      Future<void> click(String text) async {
        final f = find.text(text);
        await t.ensureVisible(f);
        await t.tap(f);
        await frames();
      }

      await click('Test repair');
      expect(find.textContaining('Restored:'), findsNothing);
      await click('Next hint (0/3)');
      expect(find.textContaining('1. Test'), findsOneWidget);
      expect(find.textContaining('2. Compare'), findsNothing);
      await click('Next hint (1/3)');
      expect(find.textContaining('2. Compare'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, '10.24.8.91/24');
      await t.pump();
      await click('Test repair');
      expect(find.textContaining('Restored:'), findsOneWidget);
      await click('Desk B');
      expect(find.textContaining('Restored:'), findsNothing);
      await click('Test repair');
      expect(find.textContaining('Restored:'), findsNothing);
      await click('Desk cable connected');
      await click('Test repair');
      expect(find.textContaining('Restored:'), findsOneWidget);
      await click('Desk cable connected');
      expect(find.textContaining('Restored:'), findsNothing);
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
