// Design-quality analysis over a [NetworkIntent]'s cable graph.
//
// This is deliberately a pure, read-only analysis: it turns the plan's
// nodes and links into an undirected graph and answers four questions a
// person reviewing a design would ask - what breaks if this device is
// removed, how much is each device/subnet being asked to carry, and what
// would have to be bought. It performs no I/O and mutates nothing, so it
// can back a future "design quality" report without the UI depending on
// how the numbers are produced.
//
// Scope honesty: this is topology-graph analysis of the cables as drawn,
// not protocol proof. It knows nothing about routing protocols, VLAN
// membership, ACLs/firewalls, spanning tree, link speeds, or whether a
// device is configured correctly, so a connected path in this graph must
// never be presented to a user as proof that traffic will actually flow.
import '../models/network_intent.dart';

/// The result of analysing one plan with [DesignQualityService.analyze].
class DesignQualityReport {
  /// Devices whose removal disconnects at least one other device from the
  /// rest of its (intact) connected group. Ordered worst-first, matching
  /// [blastRadius] (largest [BlastRadiusEntry.disconnectedDevices] first).
  final List<String> singlePointsOfFailure;

  /// One entry per device in the plan, sorted worst-first: most
  /// disconnected devices, then most unreachable pairs, then name.
  final List<BlastRadiusEntry> blastRadius;

  /// Port utilisation for every switch/router, plus IPv4 subnet
  /// utilisation for every subnet named in the addressing rows. Sorted by
  /// utilisation descending, then subject, then detail.
  final List<CapacityLine> capacity;

  /// Nodes grouped by (type, model), sorted by count descending, then
  /// type, then model.
  final List<BomLine> billOfMaterials;

  /// Plain-English lines summarising the report and its limits. The first
  /// line always states the scope limitation, including for an empty plan
  /// (whose data fields are otherwise empty) - the honesty requirement
  /// does not switch off just because there is nothing to analyse.
  final List<String> findings;

  const DesignQualityReport({
    required this.singlePointsOfFailure,
    required this.blastRadius,
    required this.capacity,
    required this.billOfMaterials,
    required this.findings,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DesignQualityReport &&
          _listEquals(singlePointsOfFailure, other.singlePointsOfFailure) &&
          _listEquals(blastRadius, other.blastRadius) &&
          _listEquals(capacity, other.capacity) &&
          _listEquals(billOfMaterials, other.billOfMaterials) &&
          _listEquals(findings, other.findings);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(singlePointsOfFailure),
    Object.hashAll(blastRadius),
    Object.hashAll(capacity),
    Object.hashAll(billOfMaterials),
    Object.hashAll(findings),
  );

  @override
  String toString() =>
      'DesignQualityReport(singlePointsOfFailure: $singlePointsOfFailure, '
      'blastRadius: $blastRadius, capacity: $capacity, '
      'billOfMaterials: $billOfMaterials, findings: $findings)';
}

/// What removing one device does to the cable graph.
///
/// [disconnectedDevices] counts, within the removed device's intact
/// connected group only, the devices left outside the largest surviving
/// sub-group when the removal splits that group. Groups that were already
/// disconnected from each other in the intact plan are not counted as
/// "newly" disconnected, and removing a leaf (or the only other member of
/// a two-device group) leaves its group with a single surviving group, so
/// it counts zero. [unreachablePairs] counts unordered pairs of remaining
/// devices that had a cable path in the intact graph but have none after
/// the removal; pairs involving the removed device itself are not counted.
class BlastRadiusEntry {
  final String removedDevice;
  final int disconnectedDevices;
  final int unreachablePairs;

  const BlastRadiusEntry({
    required this.removedDevice,
    required this.disconnectedDevices,
    required this.unreachablePairs,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BlastRadiusEntry &&
          removedDevice == other.removedDevice &&
          disconnectedDevices == other.disconnectedDevices &&
          unreachablePairs == other.unreachablePairs;

  @override
  int get hashCode =>
      Object.hash(removedDevice, disconnectedDevices, unreachablePairs);

  @override
  String toString() =>
      'BlastRadiusEntry($removedDevice: disconnected=$disconnectedDevices, '
      'unreachablePairs=$unreachablePairs)';
}

/// One capacity measurement: a device's ports, or a subnet's addresses.
///
/// [subject] is the device name for a port line or the CIDR network
/// (e.g. `192.168.1.0/30`) for a subnet line. [detail] carries the raw
/// counts. [utilization] is used/capacity as a real ratio and is not
/// clamped: an over-committed device or subnet reports a value above 1.
class CapacityLine {
  final String subject;
  final String detail;
  final double utilization;

  const CapacityLine({
    required this.subject,
    required this.detail,
    required this.utilization,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CapacityLine &&
          subject == other.subject &&
          detail == other.detail &&
          utilization == other.utilization;

  @override
  int get hashCode => Object.hash(subject, detail, utilization);

  @override
  String toString() =>
      'CapacityLine($subject: $detail, utilization=$utilization)';
}

/// One bill-of-materials row: [count] nodes sharing a (type, model) pair.
///
/// [model] is null when the plan's nodes of this type name no model.
class BomLine {
  final String type;
  final String? model;
  final int count;

  const BomLine({required this.type, this.model, required this.count});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BomLine &&
          type == other.type &&
          model == other.model &&
          count == other.count;

  @override
  int get hashCode => Object.hash(type, model, count);

  @override
  String toString() => 'BomLine($type, $model x$count)';
}

/// Computes a [DesignQualityReport] from a plan's nodes, links and
/// addressing rows. Never throws on an empty or single-device plan.
class DesignQualityService {
  const DesignQualityService();

  /// The scope disclaimer carried as the first finding of every report.
  static const String scopeNote =
      'This is topology-graph analysis of the cabled links as drawn, not '
      'protocol proof: it makes no routing, VLAN, ACL/firewall, '
      'spanning-tree or traffic-flow reachability claims, and a cable '
      'path in this graph does not by itself guarantee that traffic will '
      'flow.';

  static DesignQualityReport analyze(NetworkIntent intent) {
    // Graph identity is the node name; first occurrence wins so a plan
    // carrying a duplicate name degrades to one device, not a crash.
    final nodeByName = <String, NetNode>{};
    final nodeNames = <String>[];
    for (final node in intent.nodes) {
      if (nodeByName.containsKey(node.name)) continue;
      nodeByName[node.name] = node;
      nodeNames.add(node.name);
    }

    final adjacency = _buildAdjacency(intent, nodeByName);
    final intactComponents = _components(adjacency, nodeNames);
    final componentOf = <String, int>{};
    for (var i = 0; i < intactComponents.length; i++) {
      for (final name in intactComponents[i]) {
        componentOf[name] = i;
      }
    }

    final blastRadius = _blastRadius(
      adjacency,
      nodeNames,
      intactComponents,
      componentOf,
    );
    final spof = [
      for (final entry in blastRadius)
        if (entry.disconnectedDevices > 0) entry.removedDevice,
    ];
    final capacity = _capacity(intent, nodeByName.values);
    final bom = _billOfMaterials(intent.nodes);
    final findings = _findings(
      nodeNames: nodeNames,
      links: intent.links,
      intactComponents: intactComponents,
      spof: spof,
      blastRadius: blastRadius,
      capacity: capacity,
    );

    return DesignQualityReport(
      singlePointsOfFailure: List.unmodifiable(spof),
      blastRadius: List.unmodifiable(blastRadius),
      capacity: List.unmodifiable(capacity),
      billOfMaterials: List.unmodifiable(bom),
      findings: List.unmodifiable(findings),
    );
  }

  // --- graph --------------------------------------------------------------

  /// Undirected adjacency over the plan's node names. Links naming a
  /// device that is not in [nodes] and self-loops connect nothing new, so
  /// they contribute no edge (a self-loop still uses its device's ports;
  /// that is counted in [_capacity], not here).
  static Map<String, Set<String>> _buildAdjacency(
    NetworkIntent intent,
    Map<String, NetNode> nodes,
  ) {
    final adjacency = {for (final name in nodes.keys) name: <String>{}};
    for (final link in intent.links) {
      if (link.a == link.b) continue;
      final a = adjacency[link.a];
      final b = adjacency[link.b];
      if (a == null || b == null) continue;
      a.add(link.b);
      b.add(link.a);
    }
    return adjacency;
  }

  /// Connected components of [candidates] under [adjacency], found with
  /// breadth-first search. Components and their members follow the order
  /// of [candidates], so results are deterministic.
  static List<List<String>> _components(
    Map<String, Set<String>> adjacency,
    Iterable<String> candidates,
  ) {
    final candidateSet = candidates.toSet();
    final seen = <String>{};
    final components = <List<String>>[];
    for (final start in candidates) {
      if (seen.contains(start)) continue;
      final component = <String>[];
      final queue = <String>[start];
      seen.add(start);
      var head = 0;
      while (head < queue.length) {
        final current = queue[head++];
        component.add(current);
        for (final neighbour in adjacency[current] ?? const <String>{}) {
          if (!candidateSet.contains(neighbour) || seen.contains(neighbour)) {
            continue;
          }
          seen.add(neighbour);
          queue.add(neighbour);
        }
      }
      components.add(component);
    }
    return components;
  }

  /// Blast radius for every device, computed once per connected component
  /// with one depth-first search (Tarjan's articulation-point low links)
  /// instead of re-running breadth-first search after every removal.
  ///
  /// For a removal that splits a component, the surviving groups are the
  /// DFS child subtrees with `low[child] >= disc[u]` plus the remainder on
  /// the parent side; the counts are identical to recounting the graph
  /// after each removal, at O(V + E) instead of O(V * (V + E)).
  static List<BlastRadiusEntry> _blastRadius(
    Map<String, Set<String>> adjacency,
    List<String> nodeNames,
    List<List<String>> intactComponents,
    Map<String, int> componentOf,
  ) {
    final partsByNode = <String, List<int>>{};
    for (final component in intactComponents) {
      if (component.length <= 2) continue;
      final inComponent = component.toSet();
      final disc = <String, int>{};
      final low = <String, int>{};
      final subtree = <String, int>{};
      final separated = <String, List<int>>{};
      var timer = 0;

      void visit(String u, String? parent) {
        disc[u] = timer;
        low[u] = timer;
        timer++;
        subtree[u] = 1;
        for (final v in adjacency[u] ?? const <String>{}) {
          if (!inComponent.contains(v) || v == parent) continue;
          if (!disc.containsKey(v)) {
            visit(v, u);
            subtree[u] = subtree[u]! + subtree[v]!;
            if (low[v]! < low[u]!) low[u] = low[v]!;
            if (low[v]! >= disc[u]!) {
              separated.putIfAbsent(u, () => []).add(subtree[v]!);
            }
          } else if (disc[v]! < low[u]!) {
            low[u] = disc[v]!;
          }
        }
      }

      visit(component.first, null);
      final total = component.length;
      for (final u in component) {
        final split = separated[u];
        if (split == null || split.isEmpty) continue;
        final parts = [...split];
        final sum = split.fold<int>(0, (a, b) => a + b);
        final remainder = total - 1 - sum;
        if (remainder > 0) parts.add(remainder);
        if (parts.length > 1) partsByNode[u] = parts;
      }
    }

    final entries = <BlastRadiusEntry>[];
    for (final removed in nodeNames) {
      final group = intactComponents[componentOf[removed]!];
      final survivors = group.length - 1;
      final parts = partsByNode[removed];
      var disconnected = 0;
      var unreachablePairs = 0;
      if (parts != null && parts.length > 1) {
        var largest = 0;
        for (final p in parts) {
          if (p > largest) largest = p;
        }
        disconnected = survivors - largest;
        // Pairs that had a path intact minus pairs that still have one.
        // Connectivity is an equivalence relation, so counting inside
        // each surviving part equals counting pair by pair.
        unreachablePairs =
            _choose2(survivors) -
            parts.fold<int>(0, (sum, p) => sum + _choose2(p));
      }
      entries.add(
        BlastRadiusEntry(
          removedDevice: removed,
          disconnectedDevices: disconnected,
          unreachablePairs: unreachablePairs,
        ),
      );
    }
    entries.sort((a, b) {
      final byDisconnected = b.disconnectedDevices.compareTo(
        a.disconnectedDevices,
      );
      if (byDisconnected != 0) return byDisconnected;
      final byPairs = b.unreachablePairs.compareTo(a.unreachablePairs);
      if (byPairs != 0) return byPairs;
      return a.removedDevice.compareTo(b.removedDevice);
    });
    return entries;
  }

  static int _choose2(int n) => n < 2 ? 0 : n * (n - 1) ~/ 2;

  // --- capacity -------------------------------------------------------------

  static List<CapacityLine> _capacity(
    NetworkIntent intent,
    Iterable<NetNode> nodes,
  ) {
    final lines = <CapacityLine>[];

    // Port utilisation: every link endpoint counts (a self-loop uses two
    // of the device's own ports). Capacities come from the same public
    // helpers the rest of the app uses - NetworkIntent.switchPortCapacity
    // (the "-NN" of e.g. 2960-24TT, defaulting to 24) and
    // NetworkIntent.routerPortCapacity (copper ports in the bundled PT
    // catalogue, defaulting to 4) - so this report can never disagree
    // with the validator about how many ports a model has.
    final usedPorts = <String, int>{};
    for (final link in intent.links) {
      usedPorts[link.a] = (usedPorts[link.a] ?? 0) + 1;
      usedPorts[link.b] = (usedPorts[link.b] ?? 0) + 1;
    }
    for (final node in nodes) {
      final type = node.type.trim().toLowerCase();
      int? capacity;
      if (type == 'switch') {
        capacity = NetworkIntent.switchPortCapacity(node.model);
      } else if (type == 'router') {
        capacity = NetworkIntent.routerPortCapacity(node.model);
      }
      if (capacity == null) continue;
      final used = usedPorts[node.name] ?? 0;
      final denominator = capacity > 0 ? capacity : 1;
      final modelNote = (node.model ?? '').trim().isEmpty
          ? ''
          : ' (${node.model!.trim()})';
      lines.add(
        CapacityLine(
          subject: node.name,
          detail:
              '$type$modelNote: $used of $capacity ports used '
              '(${_percent(used / denominator)})',
          utilization: used / denominator,
        ),
      );
    }

    lines.addAll(_subnetCapacity(intent.addressing));
    lines.sort((a, b) {
      final byUtilization = b.utilization.compareTo(a.utilization);
      if (byUtilization != 0) return byUtilization;
      final bySubject = a.subject.compareTo(b.subject);
      if (bySubject != 0) return bySubject;
      return a.detail.compareTo(b.detail);
    });
    return lines;
  }

  /// IPv4 subnet utilisation from the addressing rows: distinct assigned
  /// addresses per network, over the usable hosts of its prefix. /31 is a
  /// point-to-point link (both addresses usable, RFC 3021) and /32 is a
  /// single host route, so neither is divided by a nonsensical zero/negative
  /// host count. IPv6 rows are out of scope here; they are not IPv4
  /// subnets and their host counts do not fit this arithmetic.
  static List<CapacityLine> _subnetCapacity(List<InterfaceAddr> addressing) {
    final usedBySubnet = <String, _Subnet>{};
    for (final row in addressing) {
      final parsed = _parseIpv4Cidr(row.ipCidr);
      if (parsed == null) continue;
      final subnet = usedBySubnet.putIfAbsent(
        '${parsed.network}/${parsed.prefix}',
        () => _Subnet(parsed.network, parsed.prefix),
      );
      subnet.used.add(parsed.address);
    }
    return [
      for (final subnet in usedBySubnet.values)
        CapacityLine(
          subject: '${_formatIpv4(subnet.network)}/${subnet.prefix}',
          detail:
              'IPv4 subnet ${_formatIpv4(subnet.network)}/${subnet.prefix}: '
              '${subnet.used.length} of ${_usableHosts(subnet.prefix)} '
              'usable addresses used '
              '(${_percent(subnet.used.length / _usableHosts(subnet.prefix))})'
              '${subnet.prefix == 31 ? ' - point-to-point /31, both addresses usable' : ''}'
              '${subnet.prefix == 32 ? ' - host route /32' : ''}',
          utilization: subnet.used.length / _usableHosts(subnet.prefix),
        ),
    ];
  }

  static int _usableHosts(int prefix) {
    if (prefix >= 32) return 1;
    if (prefix == 31) return 2;
    final usable = (1 << (32 - prefix)) - 2;
    return usable < 1 ? 1 : usable;
  }

  static String _percent(double ratio) =>
      '${(ratio * 100).toStringAsFixed(1)}%';

  // --- bill of materials ----------------------------------------------------

  static List<BomLine> _billOfMaterials(List<NetNode> nodes) {
    // Group case-insensitively but display the first spelling the plan
    // used; a blank model is no model.
    final groups = <String, ({String type, String? model, int count})>{};
    for (final node in nodes) {
      final type = node.type.trim();
      final model = (node.model ?? '').trim();
      final displayModel = model.isEmpty ? null : model;
      final key = '${type.toLowerCase()}|${displayModel?.toLowerCase() ?? ''}';
      final existing = groups[key];
      groups[key] = (
        type: existing?.type ?? type,
        model: existing?.model ?? displayModel,
        count: (existing?.count ?? 0) + 1,
      );
    }
    final lines = [
      for (final g in groups.values)
        BomLine(type: g.type, model: g.model, count: g.count),
    ];
    lines.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      if (byCount != 0) return byCount;
      final byType = a.type.toLowerCase().compareTo(b.type.toLowerCase());
      if (byType != 0) return byType;
      return (a.model ?? '').compareTo(b.model ?? '');
    });
    return lines;
  }

  // --- findings -------------------------------------------------------------

  static List<String> _findings({
    required List<String> nodeNames,
    required List<NetLink> links,
    required List<List<String>> intactComponents,
    required List<String> spof,
    required List<BlastRadiusEntry> blastRadius,
    required List<CapacityLine> capacity,
  }) {
    final findings = <String>[scopeNote];
    if (nodeNames.isEmpty) {
      findings.add(
        'The plan contains no devices, so there is nothing to analyse '
        'yet. Add devices and links, then run this check again.',
      );
      return findings;
    }
    if (nodeNames.length == 1) {
      findings.add(
        'The plan contains a single device (${nodeNames.single}), so '
        'there is no other device for its removal to disconnect.',
      );
    }

    final isolated = [
      for (final component in intactComponents)
        if (component.length == 1) component.single,
    ];
    if (isolated.isNotEmpty && nodeNames.length > 1) {
      findings.add(
        '${isolated.join(', ')} ${_plural(isolated.length, 'has', 'have')} '
        'no cable to any other device in this plan, so ${_plural(isolated.length, 'it is', 'they are')} already disconnected before any failure is considered.',
      );
    }
    if (intactComponents.length > 1) {
      findings.add(
        'The cable graph already splits into '
        '${intactComponents.length} disconnected groups, so devices in '
        'different groups cannot reach each other by cable even when '
        'nothing has failed.',
      );
    }

    if (spof.isNotEmpty) {
      final byName = {for (final e in blastRadius) e.removedDevice: e};
      const maxListed = 10;
      for (final name in spof.take(maxListed)) {
        final entry = byName[name]!;
        findings.add(
          '$name is a single point of failure in the cable graph: if it '
          'is removed, ${entry.disconnectedDevices} other '
          '${entry.disconnectedDevices == 1 ? 'device loses' : 'devices lose'} '
          'their cable connection to the rest of their group'
          '${entry.unreachablePairs > 0 ? ' and ${entry.unreachablePairs} device pair${entry.unreachablePairs == 1 ? '' : 's'} can no longer reach each other by cable' : ''}. '
          'A second path that bypasses $name would remove this weakness.',
        );
      }
      if (spof.length > maxListed) {
        findings.add(
          '...and ${spof.length - maxListed} more single points of '
          'failure (see the blast radius list for the full ranking).',
        );
      }
    } else if (nodeNames.length > 1) {
      findings.add(
        'No single point of failure was found in the cable graph: '
        'removing any single device leaves every other device still '
        'able to reach the rest of its group by cable. This covers one '
        'device removal at a time only; a single cable failure, a '
        'device that is up but misconfigured, and power failure are '
        'not assessed here.',
      );
    }

    for (final line in capacity) {
      if (line.utilization > 1) {
        findings.add(
          '${line.subject} is over capacity: ${line.detail}, which is '
          'more than the design can actually provide. Add capacity or '
          'move some of the load elsewhere.',
        );
      } else if (line.utilization >= 0.8) {
        findings.add(
          '${line.subject} is nearly full: ${line.detail}. There is '
          'little room left to grow without adding capacity.',
        );
      }
    }

    if (links.isEmpty && nodeNames.length > 1) {
      findings.add(
        'The plan has devices but no links, so nothing is cabled to '
        'anything else yet.',
      );
    }
    return findings;
  }

  static String _plural(int count, String singular, String plural) =>
      count == 1 ? singular : plural;

  // --- IPv4 parsing ---------------------------------------------------------

  /// Parses `a.b.c.d[/prefix]` into address and network integers, or null
  /// for anything that is not a well-formed IPv4 CIDR. A bare address with
  /// no prefix is treated as a /32 host route. Never throws: a malformed
  /// addressing row simply contributes no subnet line.
  static ({int address, int network, int prefix})? _parseIpv4Cidr(
    String value,
  ) {
    final parts = value.trim().split('/');
    if (parts.isEmpty || parts.length > 2) return null;
    final octets = parts[0].split('.');
    if (octets.length != 4) return null;
    var address = 0;
    for (final octet in octets) {
      if (octet.isEmpty ||
          octet.length > 3 ||
          !octet.codeUnits.every((c) => c >= 0x30 && c <= 0x39)) {
        return null;
      }
      final n = int.parse(octet);
      if (n > 255) return null;
      address = (address << 8) | n;
    }
    var prefix = 32;
    if (parts.length == 2) {
      final parsed = int.tryParse(parts[1].trim());
      if (parsed == null || parsed < 0 || parsed > 32) return null;
      prefix = parsed;
    }
    final mask = prefix == 0 ? 0 : (0xffffffff << (32 - prefix)) & 0xffffffff;
    return (address: address, network: address & mask, prefix: prefix);
  }

  static String _formatIpv4(int value) =>
      '${(value >> 24) & 0xff}.${(value >> 16) & 0xff}.'
      '${(value >> 8) & 0xff}.${value & 0xff}';
}

/// Mutable accumulator for one subnet while its rows are gathered.
class _Subnet {
  final int network;
  final int prefix;
  final Set<int> used = {};

  _Subnet(this.network, this.prefix);
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
