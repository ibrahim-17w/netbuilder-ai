import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'topology_lookup_arrange_test.dart' show design;

void main() {
  testWidgets(
    'phone toolbar jumps to an IP without covering the canvas, then inspects its port',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(home: TopologyPreviewScreen(intent: design)),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Find on canvas'));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('topology-lookup-query')),
        '192.0.2.1',
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Show on canvas').first);
      await t.pumpAndSettle();
      final c = t.widget<TopologyCanvas>(find.byType(TopologyCanvas));
      expect(c.focusRequest?.name, 'R1');
      expect(c.selectedNode, 'R1');
      expect(find.byKey(const ValueKey('device-port-rack')), findsNothing);
      await t.tap(find.text('Inspect'));
      await t.pumpAndSettle();
      final rack = find.byKey(const ValueKey('device-port-rack'));
      expect(t.widget<ExpansionTile>(rack).initiallyExpanded, isTrue);
      expect(
        find.descendant(
          of: rack,
          matching: find.byWidgetPredicate((w) => w is ListTile && w.selected),
        ),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
}
