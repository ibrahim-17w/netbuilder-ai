import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

void main() {
  const net = NetworkIntent(
    projectName: 'Exact membership',
    nodes: [
      NetNode(name: 'PC1', type: 'pc', siteId: 'West'),
      NetNode(name: 'PC2', type: 'pc', siteId: 'West'),
      NetNode(name: 'PC3', type: 'pc', siteId: 'west'),
      NetNode(name: 'West-unassigned', type: 'pc'),
    ],
    links: [NetLink(a: 'PC1', aIf: 'Fa0', b: 'PC3', bIf: 'Fa0')],
    layout: {
      'PC1': Offset(50, 100),
      'PC2': Offset(140, 100),
      'PC3': Offset(2400, 100),
      'West-unassigned': Offset(3400, 300),
    },
  );

  testWidgets(
    'mobile site camera distinguishes exact ids, includes trace hops and resets without edits',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 720);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final before = jsonEncode(net.toJson());
      var moves = 0;
      Future<void> show(List<String> trace) async {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TopologyCanvas(
                intent: net,
                showLegend: false,
                traceNodes: trace,
                onLayoutChanged: (_) => moves++,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      final controls = find.byKey(const ValueKey('open-site-navigator'));
      InteractiveViewer viewer() => t.widget(find.byType(InteractiveViewer));
      Matrix4 transform() => viewer().transformationController!.value;
      TopologyDiagramPainter diagram() => t
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<TopologyDiagramPainter>()
          .single;
      await show([]);
      final initial = transform().clone();
      await t.tap(controls);
      await t.pumpAndSettle();
      expect(find.text('West'), findsOneWidget);
      expect(find.text('west'), findsOneWidget);
      expect(find.text('2 devices'), findsOneWidget);
      expect(find.text('West-unassigned'), findsNothing);
      await t.tap(find.text('West'));
      await t.pumpAndSettle();
      final localScale = transform().getMaxScaleOnAxis();
      expect(localScale, greaterThan(initial.getMaxScaleOnAxis()));
      expect(diagram().intent.links, same(net.links));
      await show(['PC1', 'PC3']);
      expect(transform().getMaxScaleOnAxis(), lessThan(localScale));
      final viewport = Offset.zero & t.getSize(find.byType(InteractiveViewer));
      for (final hop in ['PC1', 'PC2', 'PC3']) {
        final p = MatrixUtils.transformPoint(
          transform(),
          diagram().positions[hop]!,
        );
        expect(viewport.contains(p), isTrue, reason: hop);
      }
      await t.tap(controls);
      await t.pumpAndSettle();
      await t.tap(find.text('Whole network'));
      await t.pumpAndSettle();
      expect(transform().storage, orderedEquals(initial.storage));
      expect(moves, 0);
      expect(jsonEncode(net.toJson()), before);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('plans without assigned sites do not offer guessed locations', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TopologyCanvas(
            intent: NetworkIntent(
              projectName: 'HQ',
              nodes: [NetNode(name: 'HQ-PC1', type: 'pc')],
            ),
            showLegend: false,
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('open-site-navigator')), findsNothing);
  });
}
