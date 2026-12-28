import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/topology_reasoner.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

void main() {
  test(
    'TopologyReasoner populates hopNodes and hopEdges for reachable and blocked paths',
    () {
      final plan = NetworkIntent.parseSimple(
        'Trace Lab',
        '1 router, 1 switch, 2 pcs',
      );
      expect(plan.nodes, isNotEmpty);

      final okVerdict = TopologyReasoner.explain(
        plan: plan,
        from: 'PC1',
        to: 'PC2',
        target: 'can PC1 ping PC2',
      );
      expect(okVerdict.hopNodes.length, greaterThanOrEqualTo(3));
      expect(okVerdict.hopNodes.first, 'PC1');
      expect(okVerdict.hopNodes.last, 'PC2');
      expect(okVerdict.hopEdges, hasLength(okVerdict.hopNodes.length - 1));
      expect(okVerdict.hopEdges.every((e) => e.ok), isTrue);

      // Build a blocked path between two cabled devices missing an IP on PC2.
      final brokenPlan = NetworkIntent(
        projectName: 'Broken Trace',
        nodes: const [
          NetNode(name: 'PC1', type: 'pc'),
          NetNode(name: 'SW1', type: 'switch'),
          NetNode(name: 'PC2', type: 'pc'),
        ],
        links: const [
          NetLink(a: 'PC1', aIf: 'Fa0', b: 'SW1', bIf: 'Fa0/1'),
          NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC2', bIf: 'Fa0'),
        ],
        addressing: const [
          InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.1.10/24'),
        ],
      );
      final blocked = TopologyReasoner.explain(
        plan: brokenPlan,
        from: 'PC1',
        to: 'PC2',
        target: 'why cannot PC1 ping PC2',
      );
      expect(blocked.reachable, isFalse);
      expect(blocked.hopNodes, ['PC1', 'SW1', 'PC2']);
      expect(blocked.hopEdges, hasLength(2));
      expect(blocked.hopEdges.last.ok, isFalse);
    },
  );

  testWidgets(
    'TopologyPreviewScreen renders interactive step controls and advances trace hops',
    (tester) async {
      final plan = NetworkIntent.parseSimple(
        'Trace Canvas Lab',
        '1 router, 1 switch, 2 pcs',
      );
      final verdict = TopologyReasoner.explain(
        plan: plan,
        from: 'PC1',
        to: 'PC2',
        target: 'trace PC1 to PC2',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: TopologyPreviewScreen(intent: plan, initialTrace: verdict),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TopologyCanvas), findsOneWidget);
      expect(
        find.textContaining('Step 1 of ${verdict.hopNodes.length}'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Next hop'));
      await tester.pump();
      expect(
        find.textContaining('Step 2 of ${verdict.hopNodes.length}'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Previous hop'));
      await tester.pump();
      expect(
        find.textContaining('Step 1 of ${verdict.hopNodes.length}'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'TopologyPreviewScreen simulates a ping from the canvas and steps the ladder',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final plan = NetworkIntent.parseSimple(
        'Simulate Lab',
        '1 router, 1 switch, 2 pcs',
      );
      final verdict = TopologyReasoner.explain(
        plan: plan,
        from: 'PC1',
        to: 'PC2',
        target: 'can PC1 ping PC2',
      );

      await tester.pumpWidget(
        MaterialApp(home: TopologyPreviewScreen(intent: plan)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Simulate ping:'), findsNothing);

      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      // The menu lists more tools than a 1000 px window shows; scroll to the
      // entry as a person would before tapping it.
      await tester.ensureVisible(find.text('Simulate packet path'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simulate packet path'));
      await tester.pumpAndSettle();
      expect(find.text('Simulate ping:'), findsOneWidget);

      await tester.tap(find.byType(DropdownButton<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('PC1').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButton<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('PC2').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Forward & reply'));
      await tester.pumpAndSettle();
      expect(find.text('Forward: PC1 → PC2'), findsOneWidget);
      expect(find.text('Reply: PC2 → PC1'), findsOneWidget);
      expect(find.text('Passes model checks'), findsNWidgets(2));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Trace'));
      await tester.pumpAndSettle();

      expect(
        find.text(verdict.reachable == true ? 'reachable' : 'blocked'),
        findsOneWidget,
      );
      expect(find.textContaining('Step 1 of'), findsOneWidget);
      expect(find.textContaining(verdict.ladder.first.check), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Next hop'));
      await tester.pump();
      expect(find.textContaining('Step 2 of'), findsOneWidget);

      await tester.tap(find.byTooltip('Play trace'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byTooltip('Clear trace'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Step 1 of'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('preview exposes device, view and group controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final plan = NetworkIntent.parseSimple(
      'Controls Lab',
      '1 router, 1 switch, 2 pcs',
    );
    await tester.pumpWidget(
      MaterialApp(home: TopologyPreviewScreen(intent: plan)),
    );
    await tester.pumpAndSettle();

    final canvasFinder = find.byType(TopologyCanvas);
    expect(
      tester.widget<TopologyCanvas>(canvasFinder).onWorkspaceTap,
      isNotNull,
      reason: 'tapping a cable on the canvas must open its sheet',
    );

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Snap to grid'));
    await tester.pumpAndSettle();
    expect(tester.widget<TopologyCanvas>(canvasFinder).snapToGrid, isTrue);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Device labels'));
    await tester.pumpAndSettle();
    expect(tester.widget<TopologyCanvas>(canvasFinder).showLabels, isFalse);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Device list'));
    await tester.pumpAndSettle();
    expect(find.text('Find a device'), findsOneWidget);
    expect(find.text('R1'), findsWidgets);
    await tester.tapAt(const Offset(700, 80));
    await tester.pumpAndSettle();

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select a device group'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TopologyCanvas>(canvasFinder).marqueeSelection,
      isTrue,
    );

    await tester.tap(find.bySemanticsLabel(RegExp(r'^router R1\.')));
    await tester.tap(find.bySemanticsLabel(RegExp(r'^switch SW1\.')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Align left'), findsOneWidget);
    await tester.tap(find.byTooltip('Align left'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('preview modes are exclusive', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final plan = NetworkIntent.parseSimple(
      'Mode Lab',
      '1 router, 1 switch, 2 pcs',
    );
    await tester.pumpWidget(
      MaterialApp(home: TopologyPreviewScreen(intent: plan)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Connect cable'), findsOneWidget);

    await tester.tap(find.text('Connect cable'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.textContaining('Select the first device'), findsOneWidget);

    // Choosing another mode leaves the connect mode instead of stacking.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove a device'));
    await tester.pumpAndSettle();
    expect(find.text('Connect cable'), findsOneWidget);
    expect(find.textContaining('Select a device to remove'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preview fits a phone width without overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final plan = NetworkIntent.parseSimple(
      'Phone Lab',
      '1 router, 1 switch, 2 pcs',
    );
    await tester.pumpWidget(
      MaterialApp(home: TopologyPreviewScreen(intent: plan)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TopologyCanvas), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preview survives RTL and large text scaling', (tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final plan = NetworkIntent.parseSimple(
      'RTL Lab',
      '1 router, 1 switch, 2 pcs',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: TopologyPreviewScreen(intent: plan),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TopologyCanvas), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
