import '../models/network_intent.dart';
import 'protocol_state.dart';

typedef StpBridgeInput = ({int priority, String mac});
typedef StpPortInput = ({int id, int pathCost});
typedef VlanStpModel = ({
  Map<String, String> rootBySwitch,
  Map<(String, String), StpPortRole> roles,
  String? unknownReason,
});

/// A bounded, offline per-VLAN election from explicit inputs, not a live
/// BPDU observation. No priority, cost, membership or port ID is invented.
VlanStpModel modeledVlanStp({
  required NetworkIntent plan,
  required int vlan,
  required Map<String, StpBridgeInput> bridges,
  required Map<(String, String), StpPortInput> ports,
}) {
  VlanStpModel unknown(String why) =>
      (rootBySwitch: const {}, roles: const {}, unknownReason: why);
  if (vlan < 1 || vlan > 4094) return unknown('VLAN must be 1–4094.');
  final types = {
    for (final n in plan.nodes)
      n.name: n.type.trim().toLowerCase().replaceAll('-', ' '),
  };
  bool bridge(String? t) =>
      t == 'switch' || t == 'multilayer switch' || t == 'bridge';
  final off = poweredOffByNote(plan).map((s) => s.toLowerCase()).toSet();
  final edges = <NetLink>[];
  for (final l in plan.wiredLinks) {
    if (off.contains(l.a.toLowerCase()) || off.contains(l.b.toLowerCase())) {
      continue;
    }
    if ((types[l.a] == 'hub' && bridge(types[l.b])) ||
        (types[l.b] == 'hub' && bridge(types[l.a]))) {
      return unknown(
        'Shared hub segments are not modeled by this point-to-point STP election.',
      );
    }
    if (!bridge(types[l.a]) || !bridge(types[l.b])) continue;
    final a = plan.interfaceConfigFor(l.a, l.aIf);
    final b = plan.interfaceConfigFor(l.b, l.bIf);
    if (a?.shutdown == true || b?.shutdown == true) continue;
    if (a == null || b == null || a.mode != b.mode || l.isSerial) {
      return unknown(
        'Need compatible Layer 2 VLAN modes on ${l.a} ${l.aIf} and ${l.b} ${l.bIf}.',
      );
    }
    switch (a.mode) {
      case 'access':
        if (a.accessVlan == null || a.accessVlan != b.accessVlan) {
          return unknown('Unequal or missing access VLANs on ${l.a} ↔ ${l.b}.');
        }
        if (a.accessVlan != vlan) continue;
      case 'trunk':
        if (a.trunkAllowedVlans.isEmpty || b.trunkAllowedVlans.isEmpty) {
          return unknown(
            'An explicit allowed VLAN list is needed on both ends of ${l.a} ↔ ${l.b}.',
          );
        }
        if (!a.trunkAllowedVlans.contains(vlan) ||
            !b.trunkAllowedVlans.contains(vlan)) {
          continue;
        }
        if (a.nativeVlan == null || a.nativeVlan != b.nativeVlan) {
          return unknown(
            'Native VLAN confirmation is needed on ${l.a} ↔ ${l.b}.',
          );
        }
      default:
        return unknown(
          'Dynamic or unmodeled switch-port mode on ${l.a} ↔ ${l.b}.',
        );
    }
    if (a.channelGroup != null || b.channelGroup != null || l.a == l.b) {
      return unknown(
        'This election needs ordinary links; bundled and self-loop segment roles are not modeled.',
      );
    }
    edges.add(l);
    if (edges.length > 200) {
      return unknown('VLAN scope exceeds the bounded offline STP preview.');
    }
  }

  final nodes = {
    for (final l in edges) ...[l.a, l.b],
  };
  final bridgeIds = <String, (int, String)>{};
  final byNode = <String, List<NetLink>>{};
  final ids = <String, Set<int>>{};
  final physicalPorts = <(String, String)>{};
  for (final n in nodes) {
    final input = bridges[n];
    final mac = input?.mac.toLowerCase().replaceAll(RegExp(r'[:.\-]'), '');
    if (input == null ||
        input.priority < 0 ||
        input.priority > 61440 ||
        input.priority % 4096 != 0 ||
        mac == null ||
        !RegExp(r'^[0-9a-f]{12}$').hasMatch(mac)) {
      return unknown('Need the VLAN $vlan bridge priority and MAC for $n.');
    }
    final key = (input.priority + vlan, mac);
    if (bridgeIds.containsValue(key)) {
      return unknown('Duplicate bridge ID in VLAN $vlan.');
    }
    bridgeIds[n] = key;
  }
  for (final l in edges) {
    for (final e in [(l.a, l.aIf), (l.b, l.bIf)]) {
      final port = ports[e];
      if (port == null ||
          port.id < 1 ||
          port.id > 65535 ||
          port.pathCost < 1 ||
          port.pathCost > 200000000 ||
          !physicalPorts.add((e.$1, NetworkIntent.ifaceKey(e.$2))) ||
          !ids.putIfAbsent(e.$1, () => {}).add(port.id)) {
        return unknown(
          'Need an unambiguous port ID and path cost for ${e.$1} ${e.$2}.',
        );
      }
      byNode.putIfAbsent(e.$1, () => []).add(l);
    }
  }

  int bridgeOrder(String a, String b) {
    final left = bridgeIds[a]!, right = bridgeIds[b]!;
    final priority = left.$1.compareTo(right.$1);
    return priority == 0 ? left.$2.compareTo(right.$2) : priority;
  }

  (String, String) local(NetLink l, String node) =>
      l.a == node ? (l.a, l.aIf) : (l.b, l.bIf);
  (String, String) remote(NetLink l, String node) =>
      l.a == node ? (l.b, l.bIf) : (l.a, l.aIf);
  final waiting = nodes.toSet();
  final roots = <String, String>{};
  final roles = <(String, String), StpPortRole>{};
  while (waiting.isNotEmpty) {
    final root = (waiting.toList()..sort(bridgeOrder)).first;
    final costs = {root: 0};
    final via = <String, NetLink>{};
    final frontier = {root};
    while (frontier.isNotEmpty) {
      final node =
          (frontier.toList()..sort((a, b) => costs[a]!.compareTo(costs[b]!)))
              .first;
      frontier.remove(node);
      waiting.remove(node);
      roots[node] = root;
      for (final link in byNode[node]!) {
        final peer = remote(link, node);
        final other = peer.$1;
        final own = local(link, node);
        final cost = costs[node]! + ports[peer]!.pathCost;
        final old = costs[other], oldLink = via[other];
        var better = old == null || cost < old;
        if (old == cost && oldLink != null) {
          final oldSender = remote(oldLink, other);
          final sender = bridgeOrder(node, oldSender.$1);
          better =
              sender < 0 ||
              sender == 0 && ports[own]!.id < ports[oldSender]!.id;
        }
        if (better) {
          costs[other] = cost;
          via[other] = link;
          frontier.add(other);
        }
      }
    }
    for (final l in edges.where((e) => costs.containsKey(e.a))) {
      final a = (l.a, l.aIf), b = (l.b, l.bIf);
      final cmp = costs[l.a]!.compareTo(costs[l.b]!);
      final aDesignated = cmp < 0 || cmp == 0 && bridgeOrder(l.a, l.b) < 0;
      final designated = aDesignated ? a : b;
      final other = aDesignated ? b : a;
      roles[designated] = StpPortRole.designated;
      roles[other] = identical(via[other.$1], l)
          ? StpPortRole.root
          : StpPortRole.alternate;
    }
  }
  return (
    rootBySwitch: Map.unmodifiable(roots),
    roles: Map.unmodifiable(roles),
    unknownReason: null,
  );
}

final _bridgeRow = RegExp(
  r'^([a-zA-Z0-9_.-]{1,64})\s+priority=(\d{1,5})\s+mac=([0-9a-fA-F:.-]{12,18})$',
  caseSensitive: false,
);
final _portRow = RegExp(
  r'^([a-zA-Z0-9_.-]{1,64})\s+([a-zA-Z0-9./_-]{1,48})\s+id=(\d{1,5})\s+cost=(\d{1,9})$',
  caseSensitive: false,
);

/// Exact-VLAN, bounded input for the read-only lab UI. Pasted switch/port
/// names must bind uniquely to the current design; missing rows stay unknown.
VlanStpModel reviewVlanStpEvidence({
  required NetworkIntent plan,
  required int vlan,
  required String observations,
}) {
  VlanStpModel unknown(String why) =>
      (rootBySwitch: const {}, roles: const {}, unknownReason: why);
  if (vlan < 1 || vlan > 4094) return unknown('VLAN must be 1–4094.');
  if (observations.length > 32768) return unknown('Evidence is too long.');
  if (observations.trim().isEmpty) {
    return unknown('Add the bridge and port rows for this exact VLAN.');
  }
  final names = <String, List<String>>{};
  for (final n in plan.nodes) {
    names.putIfAbsent(n.name.toLowerCase(), () => []).add(n.name);
  }
  final linkedPorts = <(String, String), Set<String>>{};
  for (final l in plan.wiredLinks) {
    for (final e in [(l.a, l.aIf), (l.b, l.bIf)]) {
      linkedPorts
          .putIfAbsent((e.$1, NetworkIntent.ifaceKey(e.$2)), () => {})
          .add(e.$2);
    }
  }
  final bridges = <String, StpBridgeInput>{};
  final ports = <(String, String), StpPortInput>{};
  for (final (index, raw) in observations.split('\n').indexed) {
    final row = raw.trim();
    if (row.isEmpty) continue;
    final bridge = _bridgeRow.firstMatch(row);
    final port = _portRow.firstMatch(row);
    final claimed = (bridge ?? port)?[1]?.toLowerCase();
    final name = names[claimed]?.singleOrNull;
    if (name == null) {
      return unknown(
        'Line ${index + 1} needs a single recognizable switch and an exact bridge or port row.',
      );
    }
    if (bridge != null) {
      if (bridges.containsKey(name)) {
        return unknown('Repeated bridge row on line ${index + 1}.');
      }
      bridges[name] = (priority: int.parse(bridge[2]!), mac: bridge[3]!);
    } else if (port != null) {
      final iface =
          linkedPorts[(name, NetworkIntent.ifaceKey(port[2]!))]?.singleOrNull;
      if (iface == null || ports.containsKey((name, iface))) {
        return unknown(
          'Repeated or ambiguous connected port on line ${index + 1}.',
        );
      }
      ports[(name, iface)] = (
        id: int.parse(port[3]!),
        pathCost: int.parse(port[4]!),
      );
    }
  }
  return modeledVlanStp(plan: plan, vlan: vlan, bridges: bridges, ports: ports);
}
