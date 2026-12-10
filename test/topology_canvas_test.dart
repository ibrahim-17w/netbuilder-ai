import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

NetworkIntent _intent() => NetworkIntent(
  projectName: 'office',
  nodes: [
    NetNode(name: 'R1', type: 'router'),
    NetNode(name: 'SW1', type: 'switch'),
    NetNode(name: 'PC1', type: 'pc'),
    NetNode(name: 'PC2', type: 'pc'),
    NetNode(name: 'SRV1', type: 'server', services: ['dhcp', 'dns']),
  ],
  links: [
    NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/1'),
    NetLink(a: 'PC1', aIf: 'f0', b: 'SW1', bIf: 'f0/2'),
    NetLink(a: 'PC2', aIf: 'f0', b: 'SW1', bIf: 'f0/3'),
    NetLink(a: 'SRV1', aIf: 'f0', b: 'SW1', bIf: 'f0/4'),
  ],
  addressing: [
    InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
    InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.1.11/24'),
    InterfaceAddr(node: 'SRV1', iface: 'f0', ipCidr: '192.168.1.20/24'),
  ],
);

void main() {
  test('layout puts distinct nodes at distinct positions and keeps layers', () {
    final intent = _intent();
    final positions = layoutPlan(intent, const Size(800, 600));
    expect(positions.keys, containsAll(['R1', 'SW1', 'PC1', 'SRV1']));
    // router above switch above pcs
    expect(positions['R1']!.dy, lessThan(positions['SW1']!.dy));
    expect(positions['SW1']!.dy, lessThan(positions['PC1']!.dy));
    // distinct x on the same layer
    expect(positions['PC1']!.dx, isNot(equals(positions['PC2']!.dx)));
    // deterministic
    final again = layoutPlan(intent, const Size(800, 600));
    expect(again['R1'], positions['R1']);
  });

  test('plan-supplied layout wins over auto layout', () {
    final intent = _intent().copyWith(layout: {'PC2': const Offset(777, 111)});
    final positions = layoutPlan(intent, const Size(800, 600));
    expect(positions['PC2'], const Offset(777, 111));
    // other nodes still laid out
    expect(positions.containsKey('R1'), isTrue);
  });

  test('layout roundtrips through toJson/fromJson', () {
    final intent = _intent().copyWith(
      layout: {'R1': const Offset(120, 80), 'PC1': null},
    );
    final json = intent.toJson();
    final restored = NetworkIntent.fromJson(json);
    expect(restored.layout['R1'], const Offset(120, 80));
    expect(restored.layout.containsKey('PC1'), isTrue);
    expect(restored.layout['PC1'], isNull);
  });

  test('vlanAssignments numbers subnets deterministically', () {
    final vlans = vlanAssignments(_intent());
    expect(vlans['R1'], 1);
    expect(vlans['PC1'], 1);
    expect(vlans['SRV1'], 1);
  });

  testWidgets('canvas renders nodes and supports tap to inspect', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: TopologyCanvas(intent: _intent()),
          ),
        ),
      ),
    );
    // CustomPaint exists (at least ours)
    expect(find.byType(CustomPaint), findsWidgets);

    // The viewport fits network coordinates uniformly to the available space.
    final semantics = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel(RegExp(r'^router R1\.')));
    await tester.pumpAndSettle();
    // inspector bottom sheet shows the node name and its interface
    expect(find.text('R1'), findsOneWidget);
    expect(find.textContaining('g0/0'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('every device is a semantics stop and the summary speaks', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: TopologyCanvas(intent: _intent()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // One spoken summary for the whole plan...
    expect(
      find.bySemanticsLabel(RegExp(r'Topology of office: 5 devices')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp(r'4 cables')), findsOneWidget);
    // ...and one stop per device, each naming what it is cabled to.
    for (final name in ['R1', 'SW1', 'PC1', 'PC2', 'SRV1']) {
      expect(
        find.bySemanticsLabel(RegExp('$name\\.'), skipOffstage: false),
        findsWidgets,
        reason: '$name must be reachable without a pointer',
      );
    }
    expect(find.bySemanticsLabel(RegExp(r'cabled to SW1')), findsWidgets);
    semantics.dispose();
  });

  testWidgets('marquee drag selects every device inside the box', (
    tester,
  ) async {
    Set<String> selected = const {};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: TopologyCanvas(
              intent: _intent(),
              marqueeSelection: true,
              onMarqueeSelected: (names) => selected = names,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(const Offset(5, 5));
    await tester.pump();
    await gesture.moveBy(const Offset(790, 550));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('topology-marquee')),
      findsOneWidget,
      reason: 'the lasso rectangle must be painted while dragging',
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(selected, containsAll(['R1', 'SW1', 'PC1', 'PC2', 'SRV1']));
  });

  testWidgets('layout tools align the selected devices', (tester) async {
    Map<String, Offset>? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: TopologyCanvas(
              intent: _intent(),
              selectedNodes: const {'PC1', 'PC2'},
              showLayoutTools: true,
              onLayoutChanged: (positions) => changed = positions,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Align left'), findsOneWidget);
    await tester.tap(find.byTooltip('Align left'));
    await tester.pumpAndSettle();
    expect(changed, isNotNull);
    expect(changed!['PC1']!.dx, changed!['PC2']!.dx);
  });

  testWidgets('canvas honours the label and grid switches', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: TopologyCanvas(
              intent: _intent(),
              showLabels: false,
              showGrid: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final painters = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<TopologyDiagramPainter>()
        .toList();
    expect(painters, isNotEmpty);
    expect(painters.first.showLabels, isFalse);
    expect(painters.first.showGrid, isFalse);
  });

  testWidgets('zoom controls show the current scale', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: TopologyCanvas(intent: _intent()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('%'), findsOneWidget);
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(find.textContaining('%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a large lab lays out and renders without errors', (
    tester,
  ) async {
    final big = NetworkIntent(
      projectName: 'big',
      nodes: [
        for (var index = 0; index < 300; index++)
          NetNode(name: 'PC$index', type: 'pc'),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: TopologyCanvas(intent: big),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TopologyCanvas), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
