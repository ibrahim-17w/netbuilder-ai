import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The alignment operations the topology editor offers for a selected group.
enum LayoutAlign { left, centerX, right, top, centerY, bottom }

/// Pure layout edits for the interactive topology canvas.
///
/// Every operation takes the full position map and a selection, changes only
/// the selected devices, and returns a new map: dragging a group is one thing,
/// but tidying it into a row or a column is what Packet Tracer's workspace has
/// and a finger on a phone does not.
class TopologyLayoutTools {
  const TopologyLayoutTools._();

  /// Names in the selection that actually have a position, in a stable order.
  static List<String> _chosen(
    Map<String, Offset> positions,
    Set<String> selection,
  ) => selection.where(positions.containsKey).toList()..sort();

  static Map<String, Offset> align(
    Map<String, Offset> positions,
    Set<String> selection,
    LayoutAlign align,
  ) {
    final chosen = _chosen(positions, selection);
    if (chosen.length < 2) return Map<String, Offset>.of(positions);
    final values = [for (final name in chosen) positions[name]!];
    final out = Map<String, Offset>.of(positions);
    switch (align) {
      case LayoutAlign.left:
        final edge = values.map((p) => p.dx).reduce(math.min);
        for (final name in chosen) {
          out[name] = Offset(edge, out[name]!.dy);
        }
      case LayoutAlign.centerX:
        final edge =
            values.map((p) => p.dx).reduce((a, b) => a + b) / values.length;
        for (final name in chosen) {
          out[name] = Offset(edge, out[name]!.dy);
        }
      case LayoutAlign.right:
        final edge = values.map((p) => p.dx).reduce(math.max);
        for (final name in chosen) {
          out[name] = Offset(edge, out[name]!.dy);
        }
      case LayoutAlign.top:
        final edge = values.map((p) => p.dy).reduce(math.min);
        for (final name in chosen) {
          out[name] = Offset(out[name]!.dx, edge);
        }
      case LayoutAlign.centerY:
        final edge =
            values.map((p) => p.dy).reduce((a, b) => a + b) / values.length;
        for (final name in chosen) {
          out[name] = Offset(out[name]!.dx, edge);
        }
      case LayoutAlign.bottom:
        final edge = values.map((p) => p.dy).reduce(math.max);
        for (final name in chosen) {
          out[name] = Offset(out[name]!.dx, edge);
        }
    }
    return out;
  }

  /// Spread the middle devices evenly between the outermost two, so a fan of
  /// switches sits at equal distance instead of wherever each was dropped.
  static Map<String, Offset> distribute(
    Map<String, Offset> positions,
    Set<String> selection, {
    required bool horizontal,
  }) {
    final chosen = _chosen(positions, selection);
    final out = Map<String, Offset>.of(positions);
    if (chosen.length < 3) return out;
    chosen.sort((a, b) {
      final pa = positions[a]!;
      final pb = positions[b]!;
      final byAxis = horizontal
          ? pa.dx.compareTo(pb.dx)
          : pa.dy.compareTo(pb.dy);
      return byAxis != 0 ? byAxis : a.compareTo(b);
    });
    final first = horizontal
        ? positions[chosen.first]!.dx
        : positions[chosen.first]!.dy;
    final last = horizontal
        ? positions[chosen.last]!.dx
        : positions[chosen.last]!.dy;
    final step = (last - first) / (chosen.length - 1);
    for (var index = 1; index < chosen.length - 1; index++) {
      final name = chosen[index];
      final point = positions[name]!;
      out[name] = horizontal
          ? Offset(first + step * index, point.dy)
          : Offset(point.dx, first + step * index);
    }
    return out;
  }

  /// Round the selected devices to the workspace dot grid, so a hand-dragged
  /// group lines up with the drawing instead of sitting a few pixels off.
  static Map<String, Offset> snap(
    Map<String, Offset> positions,
    Set<String> selection, {
    double grid = 24,
  }) {
    final out = Map<String, Offset>.of(positions);
    if (grid <= 0) return out;
    for (final name in _chosen(positions, selection)) {
      final point = positions[name]!;
      out[name] = Offset(
        (point.dx / grid).round() * grid,
        (point.dy / grid).round() * grid,
      );
    }
    return out;
  }
}
