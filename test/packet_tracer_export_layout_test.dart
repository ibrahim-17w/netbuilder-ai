import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/packet_tracer_export_layout.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

NetworkIntent fixture() => NetworkIntent.parseSimple(
  'Campus rehearsal',
  '1 router, 2 switches, 6 PCs',
).copyWith(notes: ['layout: radial'], layout: const {'R1': Offset(90, 410)});

void main() {
  test(
    'organized logical view payload carries every promised location, not cable changes',
    () {
      final original = fixture();
      final lanes = packetTracerCampusCoordinates(original);
      final next = original.copyWith(layout: lanes);
      final from = PacketTracerAdapter.autopilotPlan(original);
      final to = PacketTracerAdapter.autopilotPlan(next);
      expect(lanes.keys.toSet(), original.nodes.map((n) => n.name).toSet());
      expect(lanes.values.toSet(), hasLength(original.nodes.length));
      final router = original.nodes.firstWhere((n) => n.type == 'router');
      final sw = original.nodes.firstWhere((n) => n.type == 'switch');
      final pc = original.nodes.firstWhere((n) => n.type == 'pc');
      expect(lanes[router.name]!.dy, lessThan(lanes[sw.name]!.dy));
      expect(lanes[sw.name]!.dy, lessThan(lanes[pc.name]!.dy));
      expect(layoutPlan(next, const Size(800, 600)), lanes);
      final layout = to['layout'] as Map;
      final positions = layout['positions'] as Map;
      for (final entry in lanes.entries) {
        expect(positions[entry.key], [
          entry.value.dx.round(),
          entry.value.dy.round(),
        ]);
      }
      expect(to['steps'], from['steps']);
      expect(layout.containsKey('cableWaypoints'), isFalse);
      expect(original.layout, {'R1': const Offset(90, 410)});
    },
  );
}
