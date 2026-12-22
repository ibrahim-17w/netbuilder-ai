import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tool/offline_topology_profile.dart';

void main() {
  const seed = int.fromEnvironment(
    'NETBUILDER_PROFILE_SEED',
    defaultValue: OfflineTopologyFixture.defaultSeed,
  );
  const samples = int.fromEnvironment(
    'NETBUILDER_CANVAS_PROFILE_SAMPLES',
    defaultValue: 5,
  );
  const report = bool.fromEnvironment('NETBUILDER_PROFILE_REPORT');

  for (final count in OfflineTopologyFixture.sizes) {
    testWidgets(
      'production topology preview renders, pans and zooms $count devices',
      (tester) async {
        RangeError.checkValueInInterval(samples, 3, 15, 'samples');
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fixture = OfflineTopologyFixture(count, seed: seed);
        final open = <int>[];
        final pan = <int>[];
        final zoom = <int>[];
        final canvas = find.descendant(
          of: find.byType(TopologyPreviewScreen),
          matching: find.byType(TopologyCanvas),
        );
        final surface = find.descendant(
          of: canvas,
          matching: find.byType(InteractiveViewer),
        );
        final zoomButton = find.descendant(
          of: canvas,
          matching: find.byTooltip('Zoom in'),
        );
        final fitButton = find.descendant(
          of: canvas,
          matching: find.byTooltip('Fit network'),
        );

        Future<int> time(Future<void> Function() paint) async {
          final watch = Stopwatch()..start();
          await paint();
          return watch.elapsedMicroseconds;
        }

        for (var i = -1; i < samples; i++) {
          // Fresh preview instance for every opening measurement. One complete
          // pan/zoom sequence primes the environment and isn't recorded.
          await tester.pumpWidget(const SizedBox.shrink());
          final openUs = await time(() async {
            await tester.pumpWidget(
              MaterialApp(home: TopologyPreviewScreen(intent: fixture.plan)),
              phase: EnginePhase.paint,
            );
            await tester.pump(Duration.zero, EnginePhase.paint);
          });
          expect(canvas, findsOneWidget);
          expect(surface, findsOneWidget);
          expect(
            tester.widget<TopologyCanvas>(canvas).intent.nodes,
            hasLength(count),
          );
          expect(
            find.descendant(of: surface, matching: find.byType(CustomPaint)),
            findsWidgets,
          );
          expect(tester.takeException(), isNull);
          final controller = tester
              .widget<InteractiveViewer>(surface)
              .transformationController!;
          await tester.tap(fitButton);
          await tester.pumpAndSettle();

          final firstScale = controller.value.getMaxScaleOnAxis();
          await tester.tap(zoomButton);
          final zoomUs = await time(
            () => tester.pump(
              const Duration(milliseconds: 16),
              EnginePhase.paint,
            ),
          );
          expect(controller.value.getMaxScaleOnAxis(), greaterThan(firstScale));

          final before = controller.value.getTranslation();
          final viewport = tester.getRect(surface);
          final drag = await tester.startGesture(
            Offset(viewport.left + 50, viewport.top + 60),
          );
          await drag.moveBy(const Offset(25, 18));
          await drag.moveBy(const Offset(55, 40));
          final panUs = await time(
            () => tester.pump(
              const Duration(milliseconds: 16),
              EnginePhase.paint,
            ),
          );
          final after = controller.value.getTranslation();
          expect((after - before).length, greaterThan(1));
          await drag.up();
          expect(tester.takeException(), isNull);
          if (i >= 0) {
            open.add(openUs);
            pan.add(panUs);
            zoom.add(zoomUs);
          }
        }

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        final results = {
          'preview_open_two_paint_frames': OfflineProfileTiming.fromSamples(
            open,
          ).toJson(),
          'zoom_paint_frame': OfflineProfileTiming.fromSamples(zoom).toJson(),
          'pan_paint_frame': OfflineProfileTiming.fromSamples(pan).toJson(),
        };
        for (final metric in results.values) {
          expect(metric['samples'], samples);
          expect(metric['min_us'], greaterThanOrEqualTo(0));
          expect(metric['p95_us'], greaterThanOrEqualTo(metric['median_us']!));
        }
        if (report) {
          // ignore: avoid_print
          print(
            'NETBUILDER_CANVAS_PROFILE ${jsonEncode({
              'runtime': Platform.version.split(' ').first,
              'os': Platform.operatingSystem,
              'fixture': 'wired_lan_v1',
              'devices': count,
              'seed': seed,
              'viewport_logical_px': [1280, 800],
              'device_pixel_ratio': 1,
              'frame_scope': 'widget_test_through_paint_not_gpu_or_fps',
              'warmup_sequences': 1,
              'timings': results,
            })}',
          );
        }
      },
    );
  }
}
