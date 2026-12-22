import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/packet_tracer/catalog.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

void main() {
  test('high-use cable families retain non-color pattern differences', () {
    final copper = ptCableStyle('copper');
    final cross = ptCableStyle('copper-cross');
    final single = ptCableStyle('fiber-single');
    final multi = ptCableStyle('fiber-multi');
    final serial = ptCableStyle('serial-dce');
    final coax = ptCableStyle('coaxial');
    expect(copper.dash, isNull);
    expect(cross.dash, isNotNull);
    expect(single.dash, isNot(equals(multi.dash)));
    expect(serial.zigzag, isTrue);
    expect(coax.zigzag, isFalse);
    expect(coax.dash, isNotNull);
  });

  testWidgets(
    'compact layout paints real canvas, opens tray and arms a model',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final boundary = GlobalKey();
      final design = NetworkIntent.parseSimple(
        'Studio training diagram',
        '1 router, 2 switches, 2 pcs, 1 server',
      );
      final plan = design.copyWith(
        links: [
          for (var i = 0; i < design.links.length; i++)
            NetLink(
              a: design.links[i].a,
              aIf: design.links[i].aIf,
              b: design.links[i].b,
              bIf: design.links[i].bIf,
              cable: i == 1 ? 'copper-cross' : 'copper',
            ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: RepaintBoundary(
            key: boundary,
            child: TopologyPreviewScreen(intent: plan, startInEditMode: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Devices & cables'));
      await tester.pumpAndSettle();
      expect(find.byType(TopologyCanvas), findsOneWidget);
      final product = PacketTracerCatalog.instance
          .search('', type: 'router', availableOnly: true)
          .first
          .model;
      await tester.tap(find.byTooltip(product).last);
      await tester.pumpAndSettle();
      expect(find.text('✓ $product'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final path = Platform.environment['NETBUILDER_TRAY_REVIEW'];
      if (path != null) {
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 1.5);
          try {
            final png = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            await File(path).writeAsBytes(png.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }
    },
  );
}
