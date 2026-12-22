import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/cable_port_swap.dart';
import 'package:shared_preferences/shared_preferences.dart';

const plan = NetworkIntent(
  projectName: 'Port trial',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
    NetNode(
      name: 'PC1',
      type: 'pc',
      model: 'PC-PT',
      variantKey: 'PC-PT+PT-HOST-NM-1CFE',
    ),
  ],
  links: [
    NetLink(
      a: 'R1',
      aIf: 'g0/0',
      b: 'SW1',
      bIf: 'f0/1',
      cable: 'copper',
      exactPorts: true,
    ),
    NetLink(
      a: 'PC1',
      aIf: 'f0',
      b: 'SW1',
      bIf: 'f0/2',
      cable: 'copper',
      exactPorts: true,
    ),
  ],
);

void main() {
  test(
    'swap preserves remote ports and rejects unknown cables, estimated ports and aliases claiming same port',
    () {
      final result = cablePortSwaps(
        plan,
        plan.links.first,
        (l) => l.cable,
      ).single;
      expect(result.device, 'SW1');
      expect(result.links.map((l) => l.bIf), ['f0/2', 'f0/1']);
      expect(result.links.map((l) => l.aIf), ['g0/0', 'f0']);
      expect(plan.links.first.bIf, 'f0/1');
      expect(cablePortSwaps(plan, plan.links.first, (_) => 'invalid'), isEmpty);
      final clash = plan.copyWith(
        links: [
          ...plan.links,
          const NetLink(
            a: 'PC1',
            aIf: 'other',
            b: 'SW1',
            bIf: 'FastEthernet0/2',
            exactPorts: true,
          ),
        ],
      );
      expect(cablePortSwaps(clash, clash.links.first, (l) => l.cable), isEmpty);
    },
  );
  for (final ar in [false, true]) {
    testWidgets('compact design exact port swap $ar', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view
        ..physicalSize = const Size(360, 740)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          locale: Locale(ar ? 'ar' : 'en'),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(
              ctx,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: const TopologyPreviewScreen(
            intent: plan,
            startInEditMode: true,
          ),
        ),
      );
      await t.pumpAndSettle();
      final tools = find.byTooltip('More network tools');
      await t.ensureVisible(tools);
      await t.tap(tools);
      await t.pumpAndSettle();
      await t.tap(find.text('Manage connections').last);
      await t.pumpAndSettle();
      final swap = find.byTooltip(
        ar ? 'تبديل منفذي كابل محددين' : 'Swap two exact cable ports',
      );
      await t.tap(swap.first);
      await t.pumpAndSettle();
      final save = find.widgetWithText(
        FilledButton,
        ar ? 'تطبيق التبديل المحلي' : 'Apply local swap',
      );
      expect(t.widget<FilledButton>(save).onPressed, isNull);
      final dropdown = find.byType(DropdownButtonFormField<int>);
      await t.ensureVisible(dropdown);
      await t.tap(dropdown);
      await t.pumpAndSettle();
      await t.tap(find.text('SW1 f0/2').last);
      await t.pumpAndSettle();
      expect(find.text('SW1: f0/1 ↔ f0/2'), findsOneWidget);
      await t.ensureVisible(save);
      await t.tap(save);
      await t.pumpAndSettle();
      expect(find.textContaining(RegExp('R1 g0/0.*SW1 f0/2')), findsWidgets);
      expect(t.takeException(), isNull);
    });
  }
}
