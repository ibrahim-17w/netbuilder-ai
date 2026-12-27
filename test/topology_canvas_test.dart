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

  group('ptCableColor maps every kind to its Packet Tracer colour', () {
    test('copper straight-through is the solid dark default', () {
      expect(ptCableColor(null), kWorkspaceInk);
      expect(ptCableColor('copper'), kWorkspaceInk);
      expect(ptCableColor('straight-through'), kWorkspaceInk);
      expect(ptCableColor('no-such-cable'), kWorkspaceInk);
    });

    test('copper crossover is the same dark as straight-through', () {
      // Packet Tracer's toolbar icon is a black dashed diagonal; the dash,
      // not a hue change, carries the crossover meaning.
      expect(ptCableColor('copper-cross'), kWorkspaceInk);
      expect(ptCableColor('cross-over'), kWorkspaceInk);
    });

    test('fiber kinds are Packet Tracer orange (S lighter, M darker)', () {
      expect(ptCableColor('fiber'), const Color(0xFFE8912A));
      expect(ptCableColor('fiber-single'), const Color(0xFFE8912A));
      expect(ptCableColor('fiber-multi'), const Color(0xFFC96A16));
    });

    test('serial kinds are all red zigzag, console is pale blue', () {
      // Official PT table icons: Serial DCE and DTE are both red zigzags
      // (DCE additionally carries the clock); the blue zigzag is coaxial.
      for (final kind in ['serial', 'serial-dce', 'serial-dte']) {
        expect(ptCableColor(kind), const Color(0xFFD32F2F), reason: kind);
      }
      expect(ptCableColor('console'), const Color(0xFF2FA8D8));
    });

    test('phone is black dotted, coaxial blue, octal green, usb purple', () {
      expect(ptCableColor('phone'), kWorkspaceInk);
      expect(ptCableColor('coaxial'), const Color(0xFF1E7FD9));
      expect(ptCableColor('octal'), const Color(0xFF43A047));
      expect(ptCableColor('ioe'), const Color(0xFF7D742A));
      expect(ptCableColor('usb'), const Color(0xFF9463A7));
    });
  });

  group('ptCableStyle dash table', () {
    test('copper straight and the solid kinds have no dash', () {
      for (final kind in ['copper', 'octal', 'ioe', 'usb']) {
        expect(ptCableStyle(kind).dash, isNull, reason: kind);
        expect(ptCableStyle(kind).zigzag, isFalse, reason: kind);
        expect(ptCableStyle(kind).serialClock, isFalse, reason: kind);
      }
    });

    test('crossover, fiber, phone, coaxial and serial patterns differ', () {
      expect(ptCableStyle('copper-cross').dash, [4.0, 3.0]);
      expect(ptCableStyle('phone').dash, [1.6, 3.0]);
      expect(ptCableStyle('console').dash, [2.0, 2.0, 2.0, 6.0]);
      expect(ptCableStyle('fiber').dash, ptCableStyle('fiber-single').dash);
      expect(ptCableStyle('fiber-single').dash, [12.0, 5.0]);
      expect(ptCableStyle('fiber-multi').dash, [12.0, 4.0, 2.0, 4.0]);
      for (final kind in ['console', 'fiber', 'fiber-single', 'fiber-multi']) {
        expect(ptCableStyle(kind).zigzag, isFalse, reason: kind);
      }
      // The canvas uses dash-dot coax and reserves zigzags for serial.
      expect(ptCableStyle('coaxial').dash, [8.0, 3.0, 2.0, 3.0]);
      expect(ptCableStyle('coaxial').zigzag, isFalse);
      expect(ptCableStyle('coaxial').serialClock, isFalse);
      for (final kind in ['serial', 'serial-dce', 'serial-dte']) {
        expect(ptCableStyle(kind).dash, isNull, reason: kind);
        expect(ptCableStyle(kind).zigzag, isTrue, reason: kind);
      }
      expect(ptCableStyle('serial').serialClock, isTrue);
      expect(ptCableStyle('serial-dce').serialClock, isTrue);
      expect(ptCableStyle('serial-dte').serialClock, isFalse);
    });

    test(
      'console is thinner than copper; colour always comes from ptCableColor',
      () {
        expect(
          ptCableStyle('console').width,
          lessThan(ptCableStyle('copper').width),
        );
        for (final kind in ptCableStyles.keys) {
          expect(ptCableStyle(kind).color, ptCableColor(kind), reason: kind);
          expect(ptCableStyle(kind).id, kind);
        }
      },
    );
  });

  group('ptLinkPath orthogonal anchor routing', () {
    test('horizontal-dominant links elbow through the midpoint channel', () {
      expect(ptLinkPath(const Offset(0, 0), const Offset(300, 100)), [
        const Offset(44, 0),
        const Offset(150, 0),
        const Offset(150, 100),
        const Offset(256, 100),
      ]);
    });

    test('vertical-dominant links route vertical-first', () {
      expect(ptLinkPath(const Offset(0, 0), const Offset(100, 300)), [
        const Offset(0, 17),
        const Offset(0, 150),
        const Offset(100, 150),
        const Offset(100, 283),
      ]);
    });

    test('reverse directions exit the opposite box edges', () {
      expect(ptLinkPath(const Offset(300, 100), const Offset(0, 0)), [
        const Offset(256, 100),
        const Offset(150, 100),
        const Offset(150, 0),
        const Offset(44, 0),
      ]);
      expect(ptLinkPath(const Offset(100, 300), const Offset(0, 0)), [
        const Offset(100, 283),
        const Offset(100, 150),
        const Offset(0, 150),
        const Offset(0, 17),
      ]);
    });

    test('aligned centres stay a single straight anchor segment', () {
      expect(ptLinkPath(const Offset(0, 0), const Offset(300, 0)), [
        const Offset(44, 0),
        const Offset(256, 0),
      ]);
      expect(ptLinkPath(const Offset(0, 0), const Offset(0, 300)), [
        const Offset(0, 17),
        const Offset(0, 283),
      ]);
    });

    test('consecutive points share x or y and endpoints sit on box edges', () {
      const pairs = [
        (Offset(0, 0), Offset(300, 100)),
        (Offset(0, 0), Offset(100, 300)),
        (Offset(300, 200), Offset(50, 400)),
        (Offset(-200, -100), Offset(150, 250)),
        (Offset(0, 0), Offset(500, 20)),
        (Offset(0, 0), Offset(20, 500)),
        (Offset(100, 100), Offset(180, 160)),
      ];
      bool onBoxEdge(Offset point, Offset centre) =>
          (point.dy == centre.dy &&
              (point.dx == centre.dx - kNodeWidth / 2 ||
                  point.dx == centre.dx + kNodeWidth / 2)) ||
          (point.dx == centre.dx &&
              (point.dy == centre.dy - kNodeHeight / 2 ||
                  point.dy == centre.dy + kNodeHeight / 2));
      for (final (a, b) in pairs) {
        final path = ptLinkPath(a, b);
        expect(path.length, greaterThanOrEqualTo(2), reason: '$a->$b');
        expect(onBoxEdge(path.first, a), isTrue, reason: 'start $a->$b');
        expect(onBoxEdge(path.last, b), isTrue, reason: 'end $a->$b');
        for (var i = 1; i < path.length; i++) {
          expect(
            path[i].dx == path[i - 1].dx || path[i].dy == path[i - 1].dy,
            isTrue,
            reason: 'segment $i of $a->$b: ${path[i - 1]} -> ${path[i]}',
          );
        }
      }
    });

    test('short links under ~40px stay a straight anchor segment', () {
      final path = ptLinkPath(const Offset(0, 0), const Offset(20, 20));
      expect(path, [const Offset(44, 0), const Offset(-24, 20)]);
    });

    test('edge offsets spread plugs along the device edge', () {
      expect(
        ptLinkPath(
          const Offset(0, 0),
          const Offset(300, 100),
          aEdgeOffset: -7,
          bEdgeOffset: 7,
        ),
        [
          const Offset(44, -7),
          const Offset(150, -7),
          const Offset(150, 107),
          const Offset(256, 107),
        ],
      );
      // Vertical-dominant: the edge runs horizontally.
      expect(
        ptLinkPath(
          const Offset(0, 0),
          const Offset(100, 300),
          aEdgeOffset: 7,
        ).first,
        const Offset(7, 17),
      );
    });

    test('lane offset shifts only the shared channel', () {
      expect(
        ptLinkPath(const Offset(0, 0), const Offset(300, 100), laneOffset: 10),
        [
          const Offset(44, 0),
          const Offset(160, 0),
          const Offset(160, 100),
          const Offset(256, 100),
        ],
      );
    });
  });

  group('TopologyFrame sheet size', () {
    test('interactive sheet is at least the minimum, centred on devices', () {
      final frame = TopologyFrame.fromPositions({
        'R1': const Offset(100, 100),
        'R2': const Offset(300, 200),
      }, applyMinSheet: true);
      expect(frame.size.width, greaterThanOrEqualTo(2400));
      expect(frame.size.height, greaterThanOrEqualTo(1800));
      // Both devices sit well inside the sheet, not at its corner.
      final rect = frame.origin & frame.size;
      expect(rect.contains(const Offset(100, 100)), isTrue);
      expect(rect.contains(const Offset(300, 200)), isTrue);
      expect((100 - frame.origin.dx).abs(), greaterThan(200));
    });

    test('empty interactive sheet still offers the full workspace', () {
      final frame = TopologyFrame.fromPositions(const {}, applyMinSheet: true);
      expect(frame.size, TopologyFrame.minSheetSize);
    });

    test('thumbnails keep the tight bounding-box frame', () {
      final frame = TopologyFrame.fromPositions({
        'R1': const Offset(100, 100),
        'R2': const Offset(300, 200),
      });
      expect(frame.size.width, lessThan(2400));
      expect(frame.size.height, lessThan(1800));
    });
  });

  group('ptTopologyZones', () {
    const positions = {
      'PC1': Offset(100, 100),
      'PC2': Offset(300, 100),
      'PC3': Offset(100, 300),
    };

    test(
      'groups VLAN members, labels the unambiguous subnet, skips singletons',
      () {
        final intent = NetworkIntent(
          projectName: 'zones',
          nodes: const [
            NetNode(name: 'PC1', type: 'pc'),
            NetNode(name: 'PC2', type: 'pc'),
            NetNode(name: 'PC3', type: 'pc'),
          ],
          addressing: const [
            InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.10.10/24'),
            InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.10.11/24'),
            InterfaceAddr(node: 'PC3', iface: 'f0', ipCidr: '192.168.20.10/24'),
          ],
        );
        final zones = ptTopologyZones(
          intent,
          positions,
          vlanIds: const {'PC1': 10, 'PC2': 10, 'PC3': 20},
        );
        // PC3 is alone on VLAN 20, so it gets no zone.
        expect(zones, hasLength(1));
        expect(zones.single.isSite, isFalse);
        expect(zones.single.label, 'VLAN 10 · 192.168.10.0/24');
        expect(zones.single.rect.contains(positions['PC1']!), isTrue);
        expect(zones.single.rect.contains(positions['PC2']!), isTrue);
      },
    );

    test(
      'omits the subnet text when addressing disagrees with the VLAN id',
      () {
        final intent = NetworkIntent(
          projectName: 'zones',
          nodes: const [
            NetNode(name: 'PC1', type: 'pc'),
            NetNode(name: 'PC2', type: 'pc'),
          ],
          addressing: const [
            InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.10.10/24'),
            InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.99.11/24'),
          ],
        );
        final zones = ptTopologyZones(
          intent,
          positions,
          vlanIds: const {'PC1': 10, 'PC2': 10},
        );
        expect(zones.single.label, 'VLAN 10');
      },
    );

    test('falls back to vlanAssignments when no ids are supplied', () {
      final intent = NetworkIntent(
        projectName: 'zones',
        nodes: const [
          NetNode(name: 'PC1', type: 'pc'),
          NetNode(name: 'PC2', type: 'pc'),
          NetNode(name: 'PC3', type: 'pc'),
        ],
        addressing: const [
          InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.10.10/24'),
          InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.10.11/24'),
          InterfaceAddr(node: 'PC3', iface: 'f0', ipCidr: '192.168.20.10/24'),
        ],
      );
      final zones = ptTopologyZones(intent, positions);
      // Sequential ids (1, 2) do not match the third octet (10), so the
      // header must not claim a subnet.
      expect(zones.single.label, 'VLAN 1');
    });

    test('site zones appear only with more than one distinct site', () {
      const nodes = [
        NetNode(name: 'PC1', type: 'pc', siteId: 'hq'),
        NetNode(name: 'PC2', type: 'pc', siteId: 'hq'),
        NetNode(name: 'PC3', type: 'pc', siteId: 'branch'),
      ];
      final multiSite = ptTopologyZones(
        NetworkIntent(projectName: 'z', nodes: nodes),
        positions,
        vlanIds: const {'PC1': 0, 'PC2': 0, 'PC3': 0},
      );
      // branch has a single placed device, so only hq is zoned.
      expect(multiSite.where((z) => z.isSite).map((z) => z.label), ['hq']);

      final twoEach = {...positions, 'PC4': const Offset(300, 300)};
      final both = ptTopologyZones(
        NetworkIntent(
          projectName: 'z',
          nodes: [
            ...nodes,
            const NetNode(name: 'PC4', type: 'pc', siteId: 'branch'),
          ],
        ),
        twoEach,
        vlanIds: const {'PC1': 0, 'PC2': 0, 'PC3': 0, 'PC4': 0},
      );
      expect(both.map((z) => z.label), containsAll(['hq', 'branch']));

      final singleSite = ptTopologyZones(
        NetworkIntent(
          projectName: 'z',
          nodes: [
            for (final node in nodes)
              NetNode(name: node.name, type: node.type, siteId: 'hq'),
          ],
        ),
        positions,
        vlanIds: const {'PC1': 0, 'PC2': 0, 'PC3': 0},
      );
      expect(singleSite.where((z) => z.isSite), isEmpty);
    });
  });
}
