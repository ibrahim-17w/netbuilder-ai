import 'dart:math' as math;
import 'dart:ui';
import '../models/network_intent.dart';
import 'adapters/packet_tracer_adapter.dart';
import 'layout_engine.dart';

/// Review the actual integer coordinates used by the logical export. Pair
/// sampling bounds review time; sampled counts are flagged as lower bounds.
class PlanDrawingAudit {
  final LayoutSnapshot snapshot;
  final int cramped, crossings, labels, pins;
  final bool sampled;
  const PlanDrawingAudit(
    this.snapshot,
    this.cramped,
    this.crossings,
    this.labels,
    this.pins,
    this.sampled,
  );

  factory PlanDrawingAudit.of(
    NetworkIntent plan,
    String style, {
    bool keepPins = true,
  }) {
    final drawing = keepPins ? plan : plan.copyWith(layout: const {});
    final coords = PacketTracerAdapter.resolvedCanvasPositions(drawing, {
      'style': style,
    });
    final positions = {
      for (final e in coords.entries)
        e.key: Offset(e.value.first.toDouble(), e.value.last.toDouble()),
    };
    final spots = [
      for (final n in plan.nodes)
        if (positions.containsKey(n.name))
          LayoutSpot(
            n.name,
            n.type,
            positions[n.name]!.dx,
            positions[n.name]!.dy,
            0,
          ),
    ];
    final snapshot = LayoutSnapshot(
      style: style,
      spacing: 1,
      columns: 1,
      spots: spots,
      minX: spots.isEmpty ? 0 : spots.map((s) => s.x).reduce(math.min),
      maxX: spots.isEmpty ? 0 : spots.map((s) => s.x).reduce(math.max),
      minY: spots.isEmpty ? 0 : spots.map((s) => s.y).reduce(math.min),
      maxY: spots.isEmpty ? 0 : spots.map((s) => s.y).reduce(math.max),
    );
    // Evenly distributed, deterministic subsets cover the entire drawing rather than only its first site.
    List<T> sample<T>(List<T> xs) => xs.length <= 360
        ? xs
        : [for (var i = 0; i < 360; i++) xs[i * (xs.length - 1) ~/ 359]];
    final nodes = sample(spots);
    final edges = sample(
      plan.links
          .where(
            (l) => positions.containsKey(l.a) && positions.containsKey(l.b),
          )
          .toList(),
    );
    int cramped = 0, crossings = 0, labels = 0;
    Rect label(LayoutSpot s) => Rect.fromCenter(
      center: Offset(s.x, s.y + 21),
      width: math.max(24.0, s.name.runes.length * 7.0),
      height: 14,
    );
    for (var i = 0; i < nodes.length; i++) {
      final a = nodes[i], la = label(a);
      for (var j = i + 1; j < nodes.length; j++) {
        final b = nodes[j];
        if ((a.x - b.x).abs() < 40 && (a.y - b.y).abs() < 40) cramped++;
        if (la.overlaps(label(b))) labels++;
      }
    }
    double side(Offset a, Offset b, Offset c) =>
        (b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx);
    for (var i = 0; i < edges.length; i++) {
      final e = edges[i], a = positions[e.a]!, b = positions[e.b]!;
      for (var j = i + 1; j < edges.length; j++) {
        final f = edges[j];
        if (e.a == f.a || e.b == f.a || e.a == f.b || e.b == f.b) continue;
        final c = positions[f.a]!, d = positions[f.b]!;
        if (side(a, b, c) * side(a, b, d) < 0 &&
            side(c, d, a) * side(c, d, b) < 0) {
          crossings++;
        }
      }
    }
    return PlanDrawingAudit(
      snapshot,
      cramped,
      crossings,
      labels,
      keepPins ? plan.layout.values.whereType<Offset>().length : 0,
      spots.length > 360 || plan.links.length > 360,
    );
  }
}
