import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The bottom palette strips (cables, categories, device models) are
// horizontal sliders on a phone. Their tiles are also drag sources for
// drag-onto-canvas, so a plain swipe must scroll the strip while a
// long-press drag still picks the tile up.

Future<void> _openExpandedPalette(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  const plan = NetworkIntent(
    projectName: 'Slider Lab',
    nodes: [NetNode(name: 'R1', type: 'router', model: '2911')],
  );
  await tester.pumpWidget(
    const MaterialApp(home: TopologyPreviewScreen(intent: plan)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit'));
  await tester.pumpAndSettle();

  // Phones start with the palette collapsed to its slim bar.
  final collapsedBar = find.text('Devices & cables');
  if (collapsedBar.evaluate().isNotEmpty) {
    await tester.tap(collapsedBar);
    await tester.pumpAndSettle();
  }
  expect(find.text('1841'), findsOneWidget, reason: 'router models strip up');
}

void main() {
  testWidgets('swiping the device strip scrolls it instead of dragging', (
    tester,
  ) async {
    await _openExpandedPalette(tester);

    final firstTile = find.text('1841');
    await tester.drag(firstTile, const Offset(-260, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.text('1841'),
      findsNothing,
      reason:
          'a horizontal swipe must slide the strip: the first model '
          'scrolled off the left edge (before the fix it stayed put '
          'because the tile drag swallowed the swipe)',
    );
    expect(
      find.text('2911'),
      findsOneWidget,
      reason: 'a later model slid into view',
    );
    expect(find.byType(LongPressDraggable<String>), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a model tile still arms tap-to-place', (tester) async {
    await _openExpandedPalette(tester);

    await tester.tap(find.text('1841'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Tap the workspace to place 1841'),
      findsOneWidget,
      reason: 'tap-to-place survives the long-press drag change',
    );
    expect(tester.takeException(), isNull);
  });
}
