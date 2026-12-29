// Packet-Tracer-style realtime protocol state, derived deterministically
// from a [NetworkIntent] plan.
//
// Nothing here invents configuration the plan does not carry, and nothing
// depends on link order in the plan beyond the documented deterministic
// tie-breaks: the same plan always yields the same roles, so a preview can
// repaint protocol lights (spanning-tree port roles, OSPF adjacency) on
// every frame without flicker between two equally-valid answers.
//
// The interface-matching helper [_canonIface] is a deliberate local replica
// of `ptCanonIface` in `lib/widgets/topology_canvas.dart`. This service must
// not import a widget file, so the small helper is copied (semantics and
// all - see its note) rather than shared.
//
// Pure Dart: no I/O, no Flutter, no async. Every function is synchronous
// and testable from the plan alone.

import '../models/network_intent.dart';

/// Spanning-tree role of one end of a layer-2 link, the way Packet Tracer's
/// STP state reads on a port.
enum StpPortRole {
  /// This port faces the root bridge of its component (the child's
  /// parent-facing port on a spanning-tree edge).
  root,

  /// This port is the parent side of a spanning-tree edge: it forwards
  /// toward the child subtree hanging off it.
  designated,

  /// This port sits on a redundant (non-tree) link between two switches
  /// that are already connected through the tree, so STP blocks it.
  alternate,
}

/// OSPFv2 potential on a direct modeled link, not an IOS neighbor state.
enum OspfAdjacency {
  /// Known modeled fields agree. FULL has not been observed.
  candidate,

  /// Interface or instance evidence is missing.
  unknown,

  /// Known modeled settings prevent adjacency.
  down,
}

/// Kinds (after [_normType]) that bridge frames and therefore take part in
/// spanning tree. Routers, firewalls and hosts never do.
const Set<String> _stpL2Types = {
  'switch',
  'multilayer switch',
  'hub',
  'bridge',
};

/// Kinds (after [_normType]) this service treats as OSPF routers.
/// Firewalls are deliberately excluded: the plan models a firewall as a
/// security hop between subnets, not as an OSPF speaker on a transit link,
/// so a firewall link never carries an OSPF adjacency here (documented
/// choice, not an oversight).
const Set<String> _ospfRouterTypes = {'router', 'wireless router'};

/// Note prefix the preview uses to persist a device's power state inside
/// `NetworkIntent.notes`: `pt-power-off:<node name>`.
const String _powerOffPrefix = 'pt-power-off:';

final RegExp _whitespaceRun = RegExp(r'\s+');
final RegExp _nonAlphaNumRe = RegExp(r'[^a-z0-9]');

/// Device-kind spelling folded for comparison (`'WireLess-Router'`,
/// `'wireless_router'` and `'wireless router'` are one kind here).
String _normType(String raw) => raw
    .trim()
    .toLowerCase()
    .replaceAll('_', ' ')
    .replaceAll('-', ' ')
    .replaceAll(_whitespaceRun, ' ')
    .trim();

/// Canonical short form for interface matching, replicated verbatim from
/// `ptCanonIface` in `lib/widgets/topology_canvas.dart` (lowercase, common
/// IOS prefixes shortened, punctuation dropped) so this service never has
/// to import a widget file.
///
/// Replicated semantics worth knowing: `'GigabitEthernet0/0'` and `'Gi0/0'`
/// both canonicalize to `gi00`, but the terse `'g0/0'` canonicalizes to
/// `g00` and does NOT match them. That is the painter helper's existing
/// behaviour, kept identical on purpose; addressing rows that must match a
/// long-form link interface need the `Gi`/`Fa` spelling.
String _canonIface(String raw) {
  var s = raw.trim().toLowerCase().replaceAll(' ', '');
  const prefixes = {
    'tengigabitethernet': 'te',
    'gigabitethernet': 'gi',
    'fastethernet': 'fa',
    'ethernet': 'eth',
    'serial': 'se',
    'loopback': 'lo',
    'port-channel': 'po',
  };
  for (final e in prefixes.entries) {
    if (s.startsWith(e.key)) {
      s = e.value + s.substring(e.key.length);
      break;
    }
  }
  return s.replaceAll(_nonAlphaNumRe, '');
}

/// Nodes keyed by lower-cased name (first node wins on a duplicate), the
/// same case-insensitive node matching the rest of the codebase uses.
Map<String, NetNode> _nodesByLower(NetworkIntent intent) {
  final out = <String, NetNode>{};
  for (final node in intent.nodes) {
    final key = node.name.trim().toLowerCase();
    if (key.isEmpty) continue;
    out.putIfAbsent(key, () => node);
  }
  return out;
}

bool _isL2Node(Map<String, NetNode> nodes, String name) {
  final node = nodes[name.trim().toLowerCase()];
  return node != null && _stpL2Types.contains(_normType(node.type));
}

bool _isOspfRouterNode(Map<String, NetNode> nodes, String name) {
  final node = nodes[name.trim().toLowerCase()];
  return node != null && _ospfRouterTypes.contains(_normType(node.type));
}

bool _isOspf(NetworkIntent intent) =>
    intent.routing.trim().toLowerCase() == 'ospf' ||
    intent.routingInstances.any(
      (r) => r.protocol.trim().toLowerCase() == 'ospf',
    );

/// One layer-2-to-layer-2 wired link, pre-digested for the BFS. Node
/// identity is the lower-cased name; the spelled names/interfaces are kept
/// verbatim for the result keys.
class _StpEdge {
  final int id;
  final String aKey;
  final String bKey;
  final String aName;
  final String bName;
  final String aIf;
  final String bIf;

  const _StpEdge({
    required this.id,
    required this.aKey,
    required this.bKey,
    required this.aName,
    required this.bName,
    required this.aIf,
    required this.bIf,
  });
}

/// Spanning-tree port roles for every end of every layer-2-to-layer-2 link
/// in [intent], keyed by `(node name, interface)` spelled exactly as the
/// link spells them.
///
/// Election, deterministically (a plan carries no bridge priority and no
/// MAC addresses, so the usual STP election inputs do not exist here):
///
/// * The root bridge of each connected layer-2 component is the device
///   whose name is lexicographically lowest (all priorities are treated
///   as the equal default, so the name decides). Documented plan-wide:
///   a plan with several disconnected switch islands gets one root per
///   island, each that island's lowest name.
/// * A breadth-first walk from the root builds the tree, visiting each
///   node's neighbours in name order (then interface, then plan order),
///   so parallel links between the same pair resolve the same way every
///   run: the first in that order is the tree edge, the rest are not.
/// * A tree edge's parent-facing port (on the parent side) is
///   [StpPortRole.designated]; its child-facing port is
///   [StpPortRole.root].
/// * Every non-tree edge - a redundant link between switches already
///   connected through the tree - is [StpPortRole.alternate] at both ends.
///
/// Self-loops are ignored entirely, and only ends of links whose *both*
/// devices are layer-2 kinds (switch, multilayer switch, hub, bridge)
/// appear in the result: a router-to-switch link, say, is not an STP link
/// and gets no entry at either end.
Map<(String, String), StpPortRole> computeStpRoles(NetworkIntent intent) {
  final nodes = _nodesByLower(intent);

  final edges = <_StpEdge>[];
  for (final link in intent.wiredLinks) {
    final aKey = link.a.trim().toLowerCase();
    final bKey = link.b.trim().toLowerCase();
    if (aKey.isEmpty || bKey.isEmpty || aKey == bKey) continue;
    if (!_isL2Node(nodes, link.a) || !_isL2Node(nodes, link.b)) continue;
    edges.add(
      _StpEdge(
        id: edges.length,
        aKey: aKey,
        bKey: bKey,
        aName: link.a,
        bName: link.b,
        aIf: link.aIf,
        bIf: link.bIf,
      ),
    );
  }
  if (edges.isEmpty) return const {};

  final adjacency = <String, List<_StpEdge>>{};
  for (final edge in edges) {
    adjacency.putIfAbsent(edge.aKey, () => []).add(edge);
    adjacency.putIfAbsent(edge.bKey, () => []).add(edge);
  }

  // Neighbours in name order for determinism; own/other interface and
  // then plan order break ties between parallel links to one neighbour.
  int compareAt(String cur, _StpEdge x, _StpEdge y) {
    String otherKeyOf(_StpEdge e) => e.aKey == cur ? e.bKey : e.aKey;
    String ownIfOf(_StpEdge e) => e.aKey == cur ? e.aIf : e.bIf;
    String otherIfOf(_StpEdge e) => e.aKey == cur ? e.bIf : e.aIf;
    var c = otherKeyOf(x).compareTo(otherKeyOf(y));
    if (c != 0) return c;
    c = ownIfOf(x).compareTo(ownIfOf(y));
    if (c != 0) return c;
    c = otherIfOf(x).compareTo(otherIfOf(y));
    if (c != 0) return c;
    return x.id.compareTo(y.id);
  }

  adjacency.forEach((key, list) {
    list.sort((x, y) => compareAt(key, x, y));
  });

  // Component roots in name order: scanning layer-2 nodes lowest-name
  // first and starting a BFS at the first unvisited one makes that node -
  // the lowest name in its component - the component's root.
  final l2Keys =
      [
        for (final node in nodes.values)
          if (_stpL2Types.contains(_normType(node.type)))
            node.name.trim().toLowerCase(),
      ]..sort((a, b) {
        final nameA = nodes[a]!.name;
        final nameB = nodes[b]!.name;
        final c = nameA.toLowerCase().compareTo(nameB.toLowerCase());
        return c != 0 ? c : nameA.compareTo(nameB);
      });

  final visited = <String>{};
  // Tree edge id -> node key of the parent side (the designated end).
  final treeParentByEdge = <int, String>{};
  for (final rootKey in l2Keys) {
    if (visited.contains(rootKey)) continue;
    visited.add(rootKey);
    final queue = <String>[rootKey];
    var head = 0;
    while (head < queue.length) {
      final cur = queue[head++];
      for (final edge in adjacency[cur] ?? const <_StpEdge>[]) {
        final other = edge.aKey == cur ? edge.bKey : edge.aKey;
        if (!visited.add(other)) continue;
        treeParentByEdge[edge.id] = cur;
        queue.add(other);
      }
    }
  }

  final out = <(String, String), StpPortRole>{};
  for (final edge in edges) {
    final parentKey = treeParentByEdge[edge.id];
    if (parentKey == null) {
      out[(edge.aName, edge.aIf)] = StpPortRole.alternate;
      out[(edge.bName, edge.bIf)] = StpPortRole.alternate;
    } else if (parentKey == edge.aKey) {
      out[(edge.aName, edge.aIf)] = StpPortRole.designated;
      out[(edge.bName, edge.bIf)] = StpPortRole.root;
    } else {
      out[(edge.aName, edge.aIf)] = StpPortRole.root;
      out[(edge.bName, edge.bIf)] = StpPortRole.designated;
    }
  }
  return out;
}

/// Parse `a.b.c.d/prefix` into `(ip as an int, prefix)`, or null. Mirrors
/// `NetworkTools.parseCidr` (kept local so this service imports only the
/// plan model).
(int, int)? _parseCidr(String cidr) {
  final parts = cidr.trim().split('/');
  if (parts.length != 2) return null;
  final ip = _ipToInt(parts[0]);
  final prefix = int.tryParse(parts[1].trim());
  if (ip == null || prefix == null || prefix < 0 || prefix > 32) return null;
  return (ip, prefix);
}

int? _ipToInt(String ip) {
  final parts = ip.trim().split('.');
  if (parts.length != 4) return null;
  var value = 0;
  for (final part in parts) {
    final octet = int.tryParse(part.trim());
    if (octet == null || octet < 0 || octet > 255) return null;
    value = (value << 8) | octet;
  }
  return value;
}

/// True when two CIDRs sit in the same subnet: the prefixes must agree
/// (mismatched masks are not one subnet, the same rule
/// `NetworkTools.sameSubnet` applies) and the network addresses
/// (`ip & mask`) must be equal.
bool _sameSubnet(String cidrA, String cidrB) {
  final a = _parseCidr(cidrA);
  final b = _parseCidr(cidrB);
  if (a == null || b == null) return false;
  if (a.$2 != b.$2) return false;
  final mask = a.$2 == 0 ? 0 : (0xFFFFFFFF << (32 - a.$2)) & 0xFFFFFFFF;
  return (a.$1 & mask) == (b.$1 & mask);
}

/// The planned CIDR for one interface of one node, matched the way
/// `ptLinkEndState` matches addressing: node name case-insensitively and
/// interface by [_canonIface] equality, with a non-empty `ipCidr`. Rows
/// whose CIDR does not parse, or whose address is the `0.0.0.0` placeholder
/// the adapters leave for an unconfigured interface, count as unaddressed.
/// The first usable row in plan order wins.
String? _cidrFor(NetworkIntent intent, String nodeName, String iface) {
  final nodeKey = nodeName.trim().toLowerCase();
  final canon = _canonIface(iface);
  if (nodeKey.isEmpty || canon.isEmpty) return null;
  for (final row in intent.addressing) {
    if (row.node.trim().toLowerCase() != nodeKey) continue;
    if (_canonIface(row.iface) != canon) continue;
    final cidr = row.ipCidr.trim();
    if (cidr.isEmpty) continue;
    final parsed = _parseCidr(cidr);
    if (parsed == null || parsed.$1 == 0) continue;
    return cidr;
  }
  return null;
}

/// Resolve an unambiguous configured OSPFv2 area. Interfaces explicitly
/// mapped to an area take priority over IOS network statements.
int? modeledOspfArea(NetworkIntent intent, String device, String iface) {
  final configs = intent.routingInstances
      .where((r) => r.device.toLowerCase() == device.toLowerCase())
      .toList();
  if (configs.length > 1) return null;
  if (configs.isEmpty) {
    return intent.routing.trim().toLowerCase() == 'ospf' ? 0 : null;
  }
  final r = configs.single;
  if (r.protocol.trim().toLowerCase() != 'ospf') return null;
  final mapped = r.ospfInterfaceAreas.entries
      .where(
        (e) => NetworkIntent.ifaceKey(e.key) == NetworkIntent.ifaceKey(iface),
      )
      .map((e) => e.value)
      .toSet();
  if (mapped.isNotEmpty) return mapped.length == 1 ? mapped.single : null;
  if (r.networks.isNotEmpty) {
    final cidr = _cidrFor(intent, device, iface);
    final ip = cidr == null ? null : _parseCidr(cidr)?.$1;
    if (ip == null) return null;
    final areas = <int>{};
    for (final network in r.networks) {
      final m = _ospfNetwork.firstMatch(network.trim());
      if (m == null) return null;
      final base = _ipToInt(m[1]!), wildcard = _ipToInt(m[2]!);
      final area = int.tryParse(m[3]!) ?? _ipToInt(m[3]!);
      if (base == null ||
          wildcard == null ||
          area == null ||
          area < 0 ||
          area > 0xffffffff) {
        return null;
      }
      final mask = (~wildcard) & 0xffffffff;
      if ((ip & mask) == (base & mask)) areas.add(area);
    }
    return areas.length == 1 ? areas.single : null;
  }
  if (r.ospfInterfaceAreas.isNotEmpty) return null;
  final areas = r.ospfAreas.toSet();
  return areas.length > 1 ? null : areas.firstOrNull ?? 0;
}

final _ospfNetwork = RegExp(
  r'^(?:network\s+)?([\d.]+)\s+([\d.]+)\s+area\s+([\d.]+)$',
  caseSensitive: false,
);

/// Model direct OSPFv2 prerequisites. Broadcast election, authentication,
/// timers and actual packet exchange are not established by this plan check.
Map<(String, String), OspfAdjacency> computeOspfAdjacency(
  NetworkIntent intent,
) {
  if (!_isOspf(intent)) return const {};
  final nodes = _nodesByLower(intent);
  final off = poweredOffByNote(intent).map((n) => n.toLowerCase()).toSet();
  final out = <(String, String), OspfAdjacency>{};
  for (final link in intent.wiredLinks) {
    final aKey = link.a.trim().toLowerCase(),
        bKey = link.b.trim().toLowerCase();
    if (aKey.isEmpty ||
        bKey.isEmpty ||
        aKey == bKey ||
        !_isOspfRouterNode(nodes, link.a) ||
        !_isOspfRouterNode(nodes, link.b)) {
      continue;
    }
    final aArea = modeledOspfArea(intent, link.a, link.aIf);
    final bArea = modeledOspfArea(intent, link.b, link.bIf);
    final aCidr = _cidrFor(intent, link.a, link.aIf);
    final bCidr = _cidrFor(intent, link.b, link.bIf);
    var state = OspfAdjacency.unknown;
    if (off.contains(aKey) ||
        off.contains(bKey) ||
        intent.ospfAdjacencyBlock(link.a, link.aIf) != null ||
        intent.ospfAdjacencyBlock(link.b, link.bIf) != null ||
        (aArea != null && bArea != null && aArea != bArea)) {
      state = OspfAdjacency.down;
    } else if (aCidr != null && bCidr != null) {
      if (_parseCidr(aCidr)!.$1 == _parseCidr(bCidr)!.$1) {
        state = OspfAdjacency.down;
      } else if (!_sameSubnet(aCidr, bCidr)) {
        // Point-to-point OSPF links need not satisfy the LAN mask check.
        if (!link.isSerial) state = OspfAdjacency.down;
      } else if (aArea != null && bArea != null) {
        state = OspfAdjacency.candidate;
      }
    }
    out[(link.a, link.aIf)] = state;
    out[(link.b, link.bIf)] = state;
  }
  return out;
}

/// A device-wide DR role cannot be inferred from direct links or router IDs.
/// Obtain the role on the specific segment from an interface capture.
String ospfRouterRole(NetworkIntent intent, String routerName) => '';

/// Names of devices the preview has powered off, recovered from the plan's
/// notes: every entry of the form `pt-power-off:<name>` contributes its
/// `<name>` - the whole remainder of the entry after the prefix, so a
/// name containing `:` survives intact. Entries are trimmed first; a bare
/// prefix with no name adds nothing, and non-power notes are ignored.
/// Names are returned as written (not validated against the plan's nodes,
/// so a stale entry for a removed device round-trips harmlessly).
Set<String> poweredOffByNote(NetworkIntent intent) {
  final out = <String>{};
  for (final note in intent.notes) {
    final trimmed = note.trim();
    if (!trimmed.startsWith(_powerOffPrefix)) continue;
    final name = trimmed.substring(_powerOffPrefix.length).trim();
    if (name.isNotEmpty) out.add(name);
  }
  return out;
}

/// The `pt-power-off:<name>` note entries for [off], sorted by name so the
/// persisted notes are stable for a given set. Blank names are skipped.
/// Inverse of [poweredOffByNote]: parsing a plan whose notes contain
/// these entries (and any other notes) returns [off] again.
List<String> powerOffNotes(Set<String> off) {
  final names = <String>{
    for (final name in off)
      if (name.trim().isNotEmpty) name.trim(),
  }.toList()..sort();
  return [for (final name in names) '$_powerOffPrefix$name'];
}
