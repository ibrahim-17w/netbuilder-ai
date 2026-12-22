import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/classroom_capacity_screen.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/classroom_capacity.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _plan = NetworkIntent(
  projectName: 'Classroom fixture',
  nodes: [
    NetNode(name: 'R1', type: 'router', services: ['dhcp']),
    NetNode(name: 'Static', type: 'pc'),
    NetNode(
      name: 'Lease',
      type: 'pc',
      serviceRules: {
        'addressing': {'mode': 'dhcp'},
      },
    ),
    NetNode(
      name: 'Unclear',
      type: 'server',
      services: ['dhcp'],
      serviceRules: {
        'dhcp': {
          'pools': [
            {
              'poolName': 'Out of bounds',
              'startIp': '192.0.2.62',
              'maxUsers': '15',
              'gateway': '192.0.2.1',
              'mask': '255.255.255.192',
            },
          ],
        },
      },
    ),
  ],
  addressing: [
    InterfaceAddr(node: 'R1', iface: 'G0/1', ipCidr: '192.0.2.1/26'),
    InterfaceAddr(node: 'Static', iface: 'Eth0', ipCidr: '192.0.2.5/26'),
    InterfaceAddr(node: 'Lease', iface: 'Eth0', ipCidr: '192.0.2.8/26'),
  ],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'exclusion interval union, unknown malformed server pool, independent arrival',
    () {
      final pools = ClassroomCapacity.of(_plan);
      expect(pools, hasLength(2));
      expect(pools.first.capacity, 57);
      expect(pools.first.fixed, hasLength(2));
      expect(pools.first.exclusions, hasLength(1));
      expect(pools.last.capacity, isNull);
      expect(
        pools.first.project(
          active: 20,
          extraReserved: 3,
          arrivals: 39,
          growth: 4,
          headroom: 2,
        ),
        (now: -5, afterGrowth: -9, margin: -11),
      );
      expect(
        pools.first.project(
          active: 20,
          extraReserved: null,
          arrivals: 39,
          growth: 4,
          headroom: 2,
        ),
        isNull,
      );
    },
  );

  testWidgets(
    'topology More opens classroom rehearsal without editing or saving',
    (tester) async {
      var saves = 0;
      await tester.binding.setSurfaceSize(const Size(700, 950));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: TopologyPreviewScreen(
            intent: _plan,
            onIntentSaved: (_) async {
              saves++;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PopupMenuButton<String>).first);
      await tester.pumpAndSettle();
      final menu = find.text('DHCP arrival & growth');
      await tester.ensureVisible(menu);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      expect(find.byType(ClassroomCapacityScreen), findsOneWidget);
      expect(find.text('Arrival budget: unknown'), findsOneWidget);
      for (final (i, value) in ['20', '3', '39', '4', '2'].indexed) {
        final field = find.byKey(ValueKey('capacity-0-$i'));
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
        await tester.pump();
      }
      expect(find.text('Address shortage at arrival: 5'), findsOneWidget);
      expect(
        find.text('After growth: -9 • Margin vs spare goal: -11'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(saves, 0);
    },
  );

  testWidgets('Arabic compact exercise accepts Arabic-Indic lease counts', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 620));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: ClassroomCapacityScreen(plan: _plan, arabic: true),
      ),
    );
    for (final (i, value) in ['٢٠', '٣', '٣٩', '٤', '٢'].indexed) {
      final field = find.byKey(ValueKey('capacity-0-$i'));
      if (field.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          field,
          150,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
      await tester.pump();
    }
    expect(find.text('نقص العناوين عند الوصول: 5'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
