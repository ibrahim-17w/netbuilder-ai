import 'dart:ui';

import '../models/network_intent.dart';
import 'adapters/packet_tracer_adapter.dart';

/// Propose a coordinate-only drawing. Uses the same supported logical-node
/// payload consumed by existing Packet Tracer paths, not cable waypoints.
Map<String, Offset> packetTracerCampusCoordinates(NetworkIntent plan) {
  final spots = PacketTracerAdapter.resolvedCanvasPositions(
    plan.copyWith(layout: const {}),
    const {'style': 'campus'},
  );
  return {
    for (final entry in spots.entries)
      entry.key: Offset(entry.value[0].toDouble(), entry.value[1].toDouble()),
  };
}
