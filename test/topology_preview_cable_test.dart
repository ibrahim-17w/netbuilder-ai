import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Mirrors the harness in topology_trace_visual_test.dart: a direct
// MaterialApp home, a large test surface, and the preview's own callbacks
// (onIntentSaved) to observe the intent the edits produced.

/// The plan payload the build is written from, one step past the preview's
/// saved intent: `create_links` steps carrying each link's `cable` field.
List<Map<String, dynamic>> _planLinks(NetworkIntent plan) {
  final payload = PacketTracerAdapter.autopilotPlan(plan);
  final steps = (payload['steps'] as List).cast<Map>();
  final create = steps.firstWhere((s) => s['action'] == 'create_links');
  return (create['links'] as List)
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
}

Future<void> _pumpPreview(
  WidgetTester tester,
  NetworkIntent plan,
  void Function(NetworkIntent intent) onSaved,
) async {
  // The preview remembers layout in SharedPreferences on save; give it the
  // in-memory store other widget tests use so Save completes.
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: TopologyPreviewScreen(
        intent: plan,
        onIntentSaved: (intent) async => onSaved(intent),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byType(TopologyCanvas), findsOneWidget);
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'manage-cables cable-type picker rewrites the saved link and the build payload',
    (tester) async {
      NetworkIntent? saved;
      const plan = NetworkIntent(
        projectName: 'Cable Lab',
        nodes: [
          NetNode(name: 'R1', type: 'router', model: '2911'),
          NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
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
        ],
      );
      await _pumpPreview(tester, plan, (intent) => saved = intent);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manage connections'));
      await tester.pumpAndSettle();

      // The manage sheet shows the current cable label, and offers an
      // explicit cable-type choice for the link.
      expect(find.text('Copper straight-through'), findsOneWidget);
      await tester.tap(find.byTooltip('Change cable type'));
      await tester.pumpAndSettle();

      // Default selection is the link's current cable.
      expect(
        tester
            .widget<ChoiceChip>(
              find.widgetWithText(ChoiceChip, 'Copper straight-through'),
            )
            .selected,
        isTrue,
      );
      // A serial cable cannot land on this router/switch pair: neither
      // endpoint pair offers a serial-to-serial fit, so it is not offered
      // as a picker chip (the bottom palette labels its tiles separately).
      expect(find.widgetWithText(ChoiceChip, 'Serial'), findsNothing);

      await tester.tap(find.text('Copper crossover'));
      await tester.pump();
      await tester.tap(find.text('Apply cable type'));
      await tester.pumpAndSettle();

      // The manage sheet reflects the chosen cable immediately. (The canvas
      // legend also names the cable, so scope this to the list tile.)
      expect(find.widgetWithText(ListTile, 'Copper crossover'), findsOneWidget);

      await tester.tap(find.byTooltip('Close connections'));
      await tester.pumpAndSettle();
      await _save(tester);

      expect(tester.takeException(), isNull);
      expect(saved, isNotNull);
      expect(saved!.links, hasLength(1));
      expect(saved!.links.single.cable, 'copper-cross');
      expect(saved!.links.single.exactPorts, isTrue);
      // One step on: the build payload carries the chosen cable verbatim.
      expect(_planLinks(saved!).single['cable'], 'copper-cross');
    },
  );

  testWidgets(
    'tapping a serial cable offers the DCE end choice and persists it',
    (tester) async {
      NetworkIntent? saved;
      const plan = NetworkIntent(
        projectName: 'Serial Lab',
        nodes: [
          NetNode(name: 'R1', type: 'router', model: '2911'),
          NetNode(name: 'R2', type: 'router', model: '2911'),
        ],
        links: [
          NetLink(
            a: 'R1',
            aIf: 's0/0/0',
            b: 'R2',
            bIf: 's0/0/0',
            cable: 'serial',
            exactPorts: true,
          ),
        ],
      );
      await _pumpPreview(tester, plan, (intent) => saved = intent);

      // Drive the tap-a-cable sheet through the canvas callback (the same
      // entry point a canvas tap uses) instead of unreliable tap geometry.
      tester
          .widget<TopologyCanvas>(find.byType(TopologyCanvas))
          .onWorkspaceTap!(plan.links.single, Offset.zero);
      await tester.pumpAndSettle();
      expect(find.text('Edit ports or cable type'), findsOneWidget);
      expect(find.text('Remove this connection'), findsOneWidget);

      await tester.tap(find.text('Change cable type'));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Serial'))
            .selected,
        isTrue,
        reason: 'default selection is the link current cable',
      );

      await tester.tap(find.text('Serial DTE'));
      await tester.pumpAndSettle();
      // Serial choices expose an explicit DCE (clocking) end.
      expect(find.text('DCE end (clocking)'), findsOneWidget);
      await tester.tap(find.textContaining('A side'));
      await tester.pump();

      await tester.tap(find.text('Apply cable type'));
      await tester.pumpAndSettle();
      await _save(tester);

      expect(tester.takeException(), isNull);
      expect(saved, isNotNull);
      expect(saved!.links.single.cable, 'serial-dte');
      expect(saved!.links.single.dce, 'a');
      final payloadLink = _planLinks(saved!).single;
      expect(payloadLink['cable'], 'serial-dte');
      expect(payloadLink['dce'], 'a');
    },
  );

  testWidgets(
    'changing a serial link with a persisted DCE end to copper clears the DCE end',
    (tester) async {
      NetworkIntent? saved;
      // The exact link the serial DCE test above persists: a serial kind
      // with the clocking end recorded on the link itself.
      const plan = NetworkIntent(
        projectName: 'Serial To Copper Lab',
        nodes: [
          NetNode(name: 'R1', type: 'router', model: '2911'),
          NetNode(name: 'R2', type: 'router', model: '2911'),
        ],
        links: [
          NetLink(
            a: 'R1',
            aIf: 's0/0/0',
            b: 'R2',
            bIf: 's0/0/0',
            cable: 'serial-dte',
            exactPorts: true,
            dce: 'a',
          ),
        ],
      );
      expect(
        plan.links.single.dce,
        anyOf('a', 'b'),
        reason: 'fixture must start from a link with a persisted DCE end',
      );
      await _pumpPreview(tester, plan, (intent) => saved = intent);

      // Same picker flow as the manage-cables test above: Edit -> More ->
      // Manage connections -> the link's cable-type choice.
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manage connections'));
      await tester.pumpAndSettle();

      // Scoped to the list tile: the canvas legend names the cable too.
      expect(
        find.widgetWithText(ListTile, 'Serial DTE'),
        findsOneWidget,
        reason: 'manage sheet must show the persisted serial kind',
      );
      await tester.tap(find.byTooltip('Change cable type'));
      await tester.pumpAndSettle();

      // Default selection is the link's current (serial) cable.
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Serial DTE'))
            .selected,
        isTrue,
      );

      await tester.tap(find.text('Copper crossover'));
      await tester.pump();
      await tester.tap(find.text('Apply cable type'));
      await tester.pumpAndSettle();

      // The manage sheet reflects the chosen cable immediately.
      expect(find.widgetWithText(ListTile, 'Copper crossover'), findsOneWidget);

      await tester.tap(find.byTooltip('Close connections'));
      await tester.pumpAndSettle();
      await _save(tester);

      expect(tester.takeException(), isNull);
      expect(saved, isNotNull);
      expect(saved!.links, hasLength(1));
      expect(saved!.links.single.cable, 'copper-cross');
      expect(
        saved!.links.single.dce,
        isNull,
        reason: 'a non-serial cable has no DCE (clocking) end to persist',
      );
      expect(saved!.links.single.exactPorts, isTrue);
      // One step on: the build payload carries the copper kind and no DCE end.
      final payloadLink = _planLinks(saved!).single;
      expect(payloadLink['cable'], 'copper-cross');
      expect(payloadLink['dce'], isNull);
    },
  );

  testWidgets('palette Auto between two routers lays a crossover, direct', (
    tester,
  ) async {
    NetworkIntent? saved;
    const plan = NetworkIntent(
      projectName: 'Auto Cable Lab',
      nodes: [
        NetNode(name: 'R1', type: 'router', model: '2911'),
        NetNode(name: 'R2', type: 'router', model: '2911'),
      ],
    );
    await _pumpPreview(tester, plan, (intent) => saved = intent);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    // Palette Auto tile, then two device taps through the canvas
    // callback: direct connect, no popup.
    await tester.ensureVisible(find.text('Auto'));
    await tester.tap(find.text('Auto'));
    await tester.pumpAndSettle();
    final canvas = tester.widget<TopologyCanvas>(find.byType(TopologyCanvas));
    canvas.onNodeTap!.call('R1');
    await tester.pumpAndSettle();
    canvas.onNodeTap!.call('R2');
    await tester.pumpAndSettle();

    // No connection popup: Auto already connected with the PT-correct
    // cable for a router-to-router pair.
    expect(find.text('Add connection'), findsNothing);
    await _save(tester);
    expect(saved, isNotNull);
    expect(saved!.links, hasLength(1));
    expect(
      saved!.links.single.cable,
      'copper-cross',
      reason: 'auto must not lay straight-through between two routers',
    );
    expect(_planLinks(saved!).single['cable'], 'copper-cross');
  });
}
