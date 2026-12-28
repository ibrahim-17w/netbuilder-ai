import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/local_plan_tools_screen.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'local_plan_tools_test.dart' show plan;
import 'r10_offline_lessons_test.dart' show tap;

void main() {
  testWidgets(
    'More opens source lookup, and selecting a prefix focuses its owning device',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(400, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(home: TopologyPreviewScreen(intent: plan)),
      );
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('More actions'));
      await tap(t, find.text('Find fields and build recipe'));
      expect(find.byType(LocalPlanToolsScreen), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '192.168.30.0/28');
      await t.pumpAndSettle();
      expect(
        find.textContaining('Calculated from saved address'),
        findsOneWidget,
      );
      await tap(t, find.textContaining('PC1 · 192.168.30.0/28'));
      expect(find.byType(LocalPlanToolsScreen), findsNothing);
      expect(find.text('PC1'), findsWidgets);
      expect(find.byTooltip('Power off'), findsOneWidget);
    },
  );
}
