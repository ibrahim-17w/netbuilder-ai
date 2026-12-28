import 'dart:math' as math;
import 'dart:ui';
import 'dart:convert';

import '../models/network_intent.dart';
import 'request_understanding/build_action_identity.dart';
import 'network_tools.dart';

/// Redacted reproducible recipe for the design, not a promise of identical
/// Packet Tracer output bytes across versions.
class LocalBuildRecipe {
  static const schema = 1;
  static const generator = 'NetBuilder normalized-plan v1';
  final Map<String, dynamic> plan;
  final String target;
  final String generation;
  final String? applicationVersion;
  LocalBuildRecipe.fromPlan(
    NetworkIntent intent, {
    this.target = 'packet-tracer',
    this.generation = generator,
    this.applicationVersion,
  }) : plan = Map<String, dynamic>.from(
         _ordered(intent.toPlannerJson()) as Map,
       );

  Map<String, dynamic> toJson() => {
    'recipeSchema': schema,
    'generation': generation,
    if (applicationVersion != null) 'appVersion': applicationVersion,
    'target': target,
    'plan': plan,
  };
  String get id => BuildActionIdentity.digestJson(toJson());
  List<String> compareJson(Object? input) {
    if (input is! Map ||
        input['recipeSchema'] != schema ||
        input['generation'] is! String ||
        input['target'] is! String ||
        input['plan'] is! Map) {
      throw const FormatException('Unsupported recipe');
    }
    final baseline = Map<String, dynamic>.from(_ordered(input['plan']) as Map);
    return [
      if (generation != input['generation']) 'generation',
      if (applicationVersion != input['appVersion']) 'app version',
      if (target != input['target']) 'target',
      for (final key in ({...plan.keys, ...baseline.keys}.toList()..sort()))
        if (plan.containsKey(key) != baseline.containsKey(key) ||
            jsonEncode(plan[key]) != jsonEncode(baseline[key]))
          key,
    ];
  }

  static Object? _ordered(Object? value) {
    if (value is List) return value.map(_ordered).toList();
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return {for (final key in keys) key: _ordered(value[key])};
    }
    return value;
  }
}

typedef PlanSearchHit = ({
  String device,
  String category,
  String value,
  String source,
});

class LocalPlanSearch {
  final List<PlanSearchHit> entries;
  LocalPlanSearch(NetworkIntent plan)
    : entries = List.unmodifiable([
        for (final n in plan.nodes)
          (
            device: n.name,
            category: 'Device',
            value: n.name,
            source: 'Saved device name',
          ),
        for (final n in plan.nodes)
          if (n.model != null)
            (
              device: n.name,
              category: 'Model',
              value: n.model!,
              source: n.exactModel
                  ? 'Saved model (marked exact)'
                  : 'Saved model (not marked exact)',
            ),
        for (final p in plan.interfaces) ...[
          (
            device: p.device,
            category: 'Port',
            value: p.iface,
            source: 'Saved interface configuration',
          ),
          if (p.accessVlan != null)
            (
              device: p.device,
              category: 'VLAN',
              value: '${p.accessVlan}',
              source: 'Saved access VLAN field on ${p.iface}',
            ),
          for (final v in p.trunkAllowedVlans)
            (
              device: p.device,
              category: 'VLAN',
              value: '$v',
              source: 'Saved trunk allowed VLAN on ${p.iface}',
            ),
        ],
        for (final a in plan.addressing) ...[
          (
            device: a.node,
            category: 'Prefix/address',
            value: a.ipCidr,
            source: 'Saved address row on ${a.iface}',
          ),
          if (_prefix(a.ipCidr) case final prefix? when prefix != a.ipCidr)
            (
              device: a.node,
              category: 'Prefix/address',
              value: prefix,
              source: 'Calculated from saved address ${a.ipCidr} on ${a.iface}',
            ),
        ],
        for (final link in plan.links) ...[
          (
            device: link.a,
            category: 'Port',
            value: link.aIf,
            source: 'Saved cable endpoint',
          ),
          (
            device: link.b,
            category: 'Port',
            value: link.bIf,
            source: 'Saved cable endpoint',
          ),
        ],
      ]);
  static String? _prefix(String cidr) {
    final subnet = NetworkTools.subnet(cidr);
    if (subnet == null) return null;
    return '${subnet.network}/${subnet.prefix}';
  }

  Iterable<PlanSearchHit> find(String query, {String? category}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return entries.where(
      (h) =>
          (category == null || h.category == category) &&
          '${h.device} ${h.value}'.toLowerCase().contains(q),
    );
  }
}

/// Merge prior saved coordinates into the regenerated drawing. New nodes try
/// their positioned neighbor first. No synthetic cables are added.
Map<String, Offset> retainPinnedPlanPositions(
  NetworkIntent intent,
  Map<String, Offset> proposed,
  Map<String, Offset> saved,
) {
  final live = {for (final n in intent.nodes) n.name};
  final pinned = {
    for (final e in saved.entries)
      if (live.contains(e.key) && e.value.isFinite) e.key: e.value,
  };
  if (pinned.isEmpty) return proposed;
  final links = <String, List<String>>{};
  for (final l in intent.links) {
    (links[l.a] ??= []).add(l.b);
    (links[l.b] ??= []).add(l.a);
  }
  const gap = 110.0;
  (int, int) cell(Offset p) => ((p.dx / gap).floor(), (p.dy / gap).floor());
  final occupied = <(int, int), List<Offset>>{};
  void keep(Offset p) => (occupied[cell(p)] ??= []).add(p);
  for (final p in pinned.values) {
    keep(p);
  }
  bool available(Offset p) {
    final (x, y) = cell(p);
    for (var a = x - 1; a <= x + 1; a++) {
      for (var b = y - 1; b <= y + 1; b++) {
        if ((occupied[(a, b)] ?? const <Offset>[]).any(
          (o) => (o - p).distance < gap,
        )) {
          return false;
        }
      }
    }
    return true;
  }

  final todo = live.where((n) => !pinned.containsKey(n)).toList()..sort();
  for (final name in todo) {
    final neighbor = (links[name] ?? const <String>[])
        .where(pinned.containsKey)
        .firstOrNull;
    final base = neighbor == null
        ? (proposed[name] ?? const Offset(0, 0))
        : pinned[neighbor]!;
    var p = base;
    for (var attempt = 1; !available(p); attempt++) {
      final ring = ((attempt - 1) ~/ 8 + 1) * gap;
      final angle = ((attempt - 1) % 8) * math.pi / 4;
      p = base + Offset(math.cos(angle) * ring, math.sin(angle) * ring);
    }
    pinned[name] = p;
    keep(p);
  }
  return pinned;
}

/// Bounded repro for independent, wired LANs. Never infer that a remote
/// service, route or policy is disposable.
NetworkIntent? localComponentRepro(NetworkIntent plan, String seed) {
  final names = plan.nodes.map((n) => n.name).toSet();
  if (names.length != plan.nodes.length ||
      !names.contains(seed) ||
      plan.notes.isNotEmpty ||
      plan.questions.isNotEmpty ||
      plan.importedConfigDigests.isNotEmpty ||
      plan.routing != 'none' ||
      jsonEncode(plan.security.toJson(includeSecrets: false)) !=
          jsonEncode(const SecurityIntent().toJson(includeSecrets: false)) ||
      plan.routingInstances.isNotEmpty ||
      plan.accessLists.isNotEmpty ||
      plan.natRules.isNotEmpty ||
      plan.wirelessProfiles.isNotEmpty ||
      plan.interfaces.isNotEmpty ||
      plan.vlans.isNotEmpty ||
      plan.nodes.any(
        (n) =>
            !{'switch', 'pc', 'laptop'}.contains(n.type) ||
            n.services.isNotEmpty ||
            n.serviceRules.isNotEmpty,
      )) {
    return null;
  }
  final adjacency = <String, Set<String>>{for (final n in names) n: {}};
  for (final cable in plan.links) {
    if (!names.contains(cable.a) || !names.contains(cable.b)) return null;
    adjacency[cable.a]!.add(cable.b);
    adjacency[cable.b]!.add(cable.a);
  }
  final kept = <String>{seed};
  final queue = [seed];
  for (var i = 0; i < queue.length; i++) {
    for (final neighbor in adjacency[queue[i]]!) {
      if (kept.add(neighbor)) queue.add(neighbor);
    }
  }
  if (kept.length == names.length) return null;
  return plan.copyWith(
    nodes: [
      for (final n in plan.nodes)
        if (kept.contains(n.name)) n,
    ],
    links: [
      for (final l in plan.links)
        if (kept.contains(l.a) && kept.contains(l.b)) l,
    ],
    addressing: [
      for (final a in plan.addressing)
        if (kept.contains(a.node)) a,
    ],
    layout: {
      for (final e in plan.layout.entries)
        if (kept.contains(e.key)) e.key: e.value,
    },
  );
}
