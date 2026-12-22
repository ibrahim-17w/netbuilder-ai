import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

import '../tool/offline_topology_profile.dart';

void main() {
  test('dense canvas hides only routine labels below normal reading scale', () {
    final large = OfflineTopologyFixture(300, seed: 42).plan;
    final small = OfflineTopologyFixture(50, seed: 42).plan;
    final names = large.nodes.map((node) => node.name).toList();
    final overview = TopologyDiagramPainter(
      intent: large,
      positions: const <String, Offset>{},
      viewScale: 0.4,
      selected: names[0],
      dragging: names[1],
      selectedNodes: {names[2]},
      issues: {
        names[3]: ['Problem'],
      },
    );
    expect(overview.isDenseOverview, isTrue);
    for (final name in names.take(4)) {
      expect(overview.showsDeviceLabel(name), isTrue);
    }
    expect(overview.showsDeviceLabel(names[4]), isFalse);
    expect(
      TopologyDiagramPainter(
        intent: large,
        positions: const {},
        viewScale: 1,
      ).showsDeviceLabel(names[4]),
      isTrue,
    );
    expect(
      TopologyDiagramPainter(
        intent: small,
        positions: const {},
        viewScale: 0.4,
      ).showsDeviceLabel(small.nodes.first.name),
      isTrue,
    );
  });
}
