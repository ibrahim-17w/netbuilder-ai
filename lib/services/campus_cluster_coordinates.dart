import 'dart:math' as math;
import '../models/network_intent.dart';

/// For a large, unnamed drawing of a campus tree, put every single-homed
/// endpoint around its own access switch. The empty inward arc leaves a
/// clear straight uplink to the core. Unsupported shapes use the old layout.
Map<String, List<int>> campusClusterCoordinates(NetworkIntent intent) {
  if (intent.nodes.length < 64) return {};
  final types = {for (final n in intent.nodes) n.name: n.type.toLowerCase()};
  if (types.length != intent.nodes.length || types.containsKey('')) return {};
  final adj = {for (final n in types.keys) n: <String>{}};
  for (final l in intent.links) {
    if (!adj.containsKey(l.a) || !adj.containsKey(l.b) || l.a == l.b) return {};
    adj[l.a]!.add(l.b);
    adj[l.b]!.add(l.a);
  }
  bool infrastructure(String n) =>
      const {'switch', 'router', 'multilayer_switch'}.contains(types[n]);
  final groups = <(Map<String, (double, double)>, double)>[];
  final seen = <String>{};
  for (final start in types.keys) {
    if (!seen.add(start)) continue;
    final component = [start];
    for (var i = 0; i < component.length; i++) {
      for (final other in adj[component[i]]!) {
        if (seen.add(other)) component.add(other);
      }
    }
    final hubs = component.where(infrastructure).toList()..sort();
    if (hubs.isEmpty) return {};
    final roots = hubs.where(
      (n) => adj[n]!.where(infrastructure).length == hubs.length - 1,
    );
    if (roots.isEmpty) return {};
    final root = roots.first;
    final satellites = hubs.where((n) => n != root).toList();
    if (satellites.any(
      (s) =>
          !adj[s]!.contains(root) || adj[s]!.where(infrastructure).length != 1,
    )) {
      return {};
    }
    if (component
        .where((n) => !infrastructure(n))
        .any((n) => adj[n]!.length != 1 || !infrastructure(adj[n]!.single))) {
      return {};
    }
    final spokes = satellites.isEmpty ? [root] : satellites;
    final fans = {
      for (final hub in spokes)
        hub: adj[hub]!.where((n) => !infrastructure(n)).toList()..sort(),
    };
    final maxCount = fans.values.fold<int>(0, (m, v) => math.max(m, v.length));
    const sweep = 1.60 * math.pi;
    final fanRadius = math.max(130.0, (maxCount - 1) * 105 / sweep);
    // Reserve a separate inner ring for servers/directly attached endpoints.
    // Place them between uplinks so straight export cables stay readable.
    final coreLeaves = satellites.isEmpty
        ? <String>[]
        : (adj[root]!.where((n) => !infrastructure(n)).toList()..sort());
    final slotsPerGap = coreLeaves.isEmpty
        ? 0
        : (coreLeaves.length / spokes.length).ceil();
    final innerRadius = slotsPerGap == 0
        ? 0.0
        : math.max(
            130.0,
            110.0 * (slotsPerGap + 1) * spokes.length / (2 * math.pi),
          );
    final orbit = satellites.isEmpty
        ? 0.0
        : math.max(
            innerRadius + fanRadius + 170,
            (2 * fanRadius + 140) /
                (2 * math.sin(math.pi / math.max(2, spokes.length))),
          );
    final extent = orbit + fanRadius + 100;
    final local = <String, (double, double)>{root: (0, 0)};
    for (var j = 0; j < spokes.length; j++) {
      final hub = spokes[j];
      final angle = -math.pi / 2 + 2 * math.pi * j / spokes.length;
      final hx = orbit * math.cos(angle), hy = orbit * math.sin(angle);
      local[hub] = (hx, hy);
      final leaves = fans[hub]!;
      for (var k = 0; k < leaves.length; k++) {
        final a = leaves.length == 1
            ? angle
            : angle - sweep / 2 + sweep * k / (leaves.length - 1);
        local[leaves[k]] = (
          hx + fanRadius * math.cos(a),
          hy + fanRadius * math.sin(a),
        );
      }
    }
    for (var i = 0; i < coreLeaves.length; i++) {
      final gap = i % spokes.length;
      final slot = i ~/ spokes.length + 1;
      final angle =
          -math.pi / 2 +
          2 * math.pi / spokes.length * (gap + slot / (slotsPerGap + 1));
      local[coreLeaves[i]] = (
        innerRadius * math.cos(angle),
        innerRadius * math.sin(angle),
      );
    }
    groups.add((local, extent));
  }
  final columns = math.sqrt(groups.length).ceil();
  final out = <String, List<int>>{};
  var x = 0.0, y = 0.0, rowHeight = 0.0;
  for (var i = 0; i < groups.length; i++) {
    if (i > 0 && i % columns == 0) {
      y += rowHeight + 120;
      x = 0;
      rowHeight = 0;
    }
    final (local, e) = groups[i];
    for (final entry in local.entries) {
      out[entry.key] = [
        (x + e + entry.value.$1).round(),
        (y + e + entry.value.$2).round(),
      ];
    }
    x += 2 * e + 120;
    rowHeight = math.max(rowHeight, 2 * e);
  }
  return out;
}
