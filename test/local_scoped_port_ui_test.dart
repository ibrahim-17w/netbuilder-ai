import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:net_builder/screens/scoped_port_screen.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'scoped_plan_interaction_test.dart' show lab;
import 'r10_offline_lessons_test.dart' show tap;

void main() {
  testWidgets(
    'preview > apply > single editor undo restores all local port descriptions',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(390, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final p = lab(5);
      await t.pumpWidget(MaterialApp(home: TopologyPreviewScreen(intent: p)));
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('More actions'));
      await tap(t, find.text('Bulk label access ports'));
      expect(find.byType(ScopedPortScreen), findsOneWidget);
      await tap(t, find.text('Department or VLAN'));
      await tap(t, find.text('Access VLAN 10').last);
      await t.enterText(find.byType(TextField), 'teaching ports');
      await t.pumpAndSettle();
      await tap(t, find.text('Preview changes'));
      expect(find.text('4 access ports would change'), findsOneWidget);
      await tap(t, find.text('Apply to local plan'));
      expect(
        t
            .widget<TopologyCanvas>(find.byType(TopologyCanvas).first)
            .intent
            .interfaces
            .where((p) => p.description == 'teaching ports'),
        hasLength(4),
      );
      await tap(t, find.byTooltip('More actions'));
      await tap(t, find.text('Undo'));
      expect(
        t
            .widget<TopologyCanvas>(find.byType(TopologyCanvas).first)
            .intent
            .interfaces
            .every((p) => p.description == null),
        isTrue,
      );
    },
  );
}
