import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

import '../tool/offline_topology_profile.dart';

void main() {
  test('dense fit caps real grid points on a large drawing surface', () {
    final fixture = OfflineTopologyFixture(300);
    const surface = Size(7680, 4800);
    int gridPoints(double scale) {
      final painter = TopologyDiagramPainter(
        intent: fixture.plan,
        positions: const {},
        showLabels: false,
        viewScale: scale,
      );
      final canvas = TestRecordingCanvas();
      painter.paint(canvas, surface);
      final call = canvas.invocations.singleWhere(
        (call) => call.invocation.memberName == #drawPoints,
      );
      return (call.invocation.positionalArguments[1] as List).length;
    }

    expect(gridPoints(0.4), 1000);
    expect(gridPoints(1), 64000);
  });

  testWidgets(
    '390px dense canvas keeps diagnostic labels and focused plugs; zoom restores detail',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final f = OfflineTopologyFixture(300);
      final wires = f.plan.wiredLinks;
      final focus = wires[0];
      final highlight = wires.last;
      final fault = f.plan.nodes[10].name;
      final traced = f.plan.nodes[15].name;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TopologyCanvas(
              intent: f.plan,
              showLegend: false,
              focusedCable: focus,
              highlightedLinks: {(highlight.a, highlight.b)},
              traceNodes: [traced],
              nodeIssues: {
                fault: ['Disconnected'],
              },
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      TopologyDiagramPainter diagram() => t
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((p) => p.painter)
          .whereType<TopologyDiagramPainter>()
          .single;
      final overview = diagram();
      expect(overview.isDenseOverview, isTrue);
      expect(wires.where(overview.showsCablePlugs).length, 2);
      for (final n in [focus.a, focus.b, fault, traced]) {
        expect(overview.showsDeviceLabel(n), isTrue);
      }
      final ordinary = f.plan.nodes[25].name;
      expect(overview.showsDeviceLabel(ordinary), isFalse);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              (w.properties.label ?? '').contains(' $ordinary.') &&
              w.properties.onTap != null,
        ),
        findsOneWidget,
      );
      final viewer = t.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      viewer.transformationController!.value = Matrix4.identity();
      await t.pumpAndSettle();
      expect(diagram().showsDeviceLabel(ordinary), isTrue);
      expect(wires.where(diagram().showsCablePlugs).length, wires.length);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'small pointer steps accumulate without rebuilding every snapped drag event',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      const origin = Offset(240, 240);
      final design = const NetworkIntent(
        projectName: 'Drag snap',
        nodes: [NetNode(name: 'PC1', type: 'pc')],
      ).copyWith(layout: {'PC1': origin});
      var builds = 0;
      Map<String, Offset>? applied;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TopologyCanvas(
              intent: design,
              showLegend: false,
              snapToGrid: true,
              gridSize: 24,
              onWorkspacePositions: (_) => builds++,
              onNodesMoved: (edits) => applied = edits,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final target = find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            (w.properties.label ?? '').contains(' PC1.') &&
            w.properties.onTap != null,
      );
      final gesture = await t.startGesture(t.getCenter(target));
      await gesture.moveBy(const Offset(25, 0));
      await t.pump();
      final startBuilds = builds;
      for (var i = 0; i < 36; ++i) {
        await gesture.moveBy(const Offset(1, 0));
        await t.pump();
      }
      final buildsOnMove = builds - startBuilds;
      await gesture.up();
      await t.pumpAndSettle();
      expect(applied?['PC1']?.dx, greaterThan(origin.dx));
      expect(applied?['PC1']?.dy, origin.dy);
      expect(buildsOnMove, inInclusiveRange(1, 5));
      expect(t.takeException(), isNull);
    },
  );
}
