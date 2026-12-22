import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:net_builder/widgets/topology_lookup_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

final design =
    const NetworkIntent(
      projectName: 'Local testing topology',
      nodes: [
        NetNode(name: 'R1', type: 'router'),
        NetNode(name: 'SW1', type: 'switch'),
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'Unrelated', type: 'server'),
      ],
      links: [
        NetLink(a: 'R1', aIf: 'GigabitEthernet0/1', b: 'SW1', bIf: 'Fa0/1'),
      ],
      addressing: [
        InterfaceAddr(
          node: 'R1',
          iface: 'GigabitEthernet0/1',
          ipCidr: '192.0.2.1/24',
          ip6Cidr: '2001:db8::1/64',
        ),
        InterfaceAddr(node: 'SW1', iface: 'Fa0/2', ipCidr: '192.0.2.2/24'),
      ],
      vlans: [20, 200],
      interfaces: [
        InterfaceConfig(
          device: 'R1',
          iface: 'GigabitEthernet0/1',
          mode: 'access',
          accessVlan: 20,
        ),
        InterfaceConfig(
          device: 'SW1',
          iface: 'Fa0/2',
          mode: 'access',
          accessVlan: 200,
        ),
      ],
    ).copyWith(
      layout: const {
        'R1': Offset(120, 110),
        'SW1': Offset(200, 190),
        'PC1': Offset(520, 300),
        'Unrelated': Offset(730, 350),
      },
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'compact Arabic layout menu aligns selected centres without crowding canvas',
    (tester) async {
      tester.view.physicalSize = const Size(405, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: TopologyPreviewScreen(intent: design, startInEditMode: true),
        ),
      );
      await tester.pumpAndSettle();
      final more = find.text('More');
      final toolbar = find
          .ancestor(of: more, matching: find.byType(SingleChildScrollView))
          .last;
      await tester.drag(toolbar, const Offset(300, 0));
      await tester.pumpAndSettle();
      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select a device group'));
      await tester.pumpAndSettle();
      TopologyCanvas canvas() => tester.widget(find.byType(TopologyCanvas));
      canvas().onMarqueeSelected!({'R1', 'SW1'});
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('رتّب التحديد'));
      await tester.pumpAndSettle();
      final distribute = find.ancestor(
        of: find.text('توزيع أفقي'),
        matching: find.byType(PopupMenuItem<int>),
      );
      expect(tester.widget<PopupMenuItem<int>>(distribute).enabled, isFalse);
      await tester.tap(find.text('محاذاة للأعلى'));
      await tester.pumpAndSettle();
      expect(canvas().layout?['SW1'], const Offset(200, 110));
      expect(canvas().layout?['Unrelated'], const Offset(730, 350));
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'indexed Arabic digits, address and independent ports return exact owner',
    () {
      final index = TopologyLookup(design);
      expect(index.match('١٩٢.٠.٢.١').first.node, 'R1');
      expect(index.match('2001:db8::1').first.port, 'GigabitEthernet0/1');
      final port = index
          .match('gi0/1')
          .where((p) => p.kind == TopologyLookupKind.port)
          .single;
      expect((port.node, port.port), ('R1', 'GigabitEthernet0/1'));
      expect(index.match('VLAN ٢٠').first.vlan, 20);
      expect(index.match('مُوَجِّه').first.node, 'R1');
    },
  );

  testWidgets(
    'real keyboard search opens exact address port and exact VLAN scope',
    (tester) async {
      tester.view.physicalSize = const Size(412, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(home: TopologyPreviewScreen(intent: design)),
      );
      await tester.pumpAndSettle();
      Future<void> search(String query) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(find.byType(TopologyLookupDialog), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('topology-lookup-query')),
          query,
        );
        await tester.pumpAndSettle();
      }

      await search('١٩٢.٠.٢.١');
      await tester.tap(find.text('192.0.2.1/24').first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TopologyCanvas>(find.byType(TopologyCanvas))
            .focusRequest
            ?.name,
        'R1',
      );
      final rack = find.byKey(const ValueKey('device-port-rack'));
      expect(tester.widget<ExpansionTile>(rack).initiallyExpanded, isTrue);
      final highlighted = find.descendant(
        of: rack,
        matching: find.byWidgetPredicate((w) => w is ListTile && w.selected),
      );
      expect(highlighted, findsOneWidget);
      Navigator.of(tester.element(rack)).pop();
      await tester.pumpAndSettle();
      await search('VLAN ٢٠');
      await tester.tap(find.text('VLAN 20').first);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TopologyCanvas>(find.byType(TopologyCanvas)).scopeNodes,
        {'R1'},
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'group distribution in actual editor moves middle only and undoes once',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: TopologyPreviewScreen(intent: design, startInEditMode: true),
        ),
      );
      await tester.pumpAndSettle();
      final finder = find.byType(TopologyCanvas);
      TopologyCanvas canvas() => tester.widget<TopologyCanvas>(finder);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select a device group'));
      await tester.pumpAndSettle();
      canvas().onMarqueeSelected!({'R1', 'SW1', 'PC1'});
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Distribute horizontally'));
      await tester.pumpAndSettle();
      expect(canvas().layout?['SW1'], const Offset(320, 190));
      expect(canvas().layout?['R1'], const Offset(120, 110));
      expect(canvas().layout?['PC1'], const Offset(520, 300));
      expect(canvas().layout?['Unrelated'], const Offset(730, 350));
      await tester.tap(find.byTooltip('Distribute horizontally'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(
        canvas().layout?['SW1'] ?? canvas().intent.layout['SW1'],
        const Offset(200, 190),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
