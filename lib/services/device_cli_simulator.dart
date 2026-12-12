// Interactive Packet-Tracer-style device CLI, answered from a
// [NetworkIntent] plan. Pure service logic: no widgets are imported and no
// state lives outside the session, so the UI can drive it from a text field
// and persist [DeviceCliSession.intent] (or the [CliReply.updatedIntent]
// returned by an `ip address` command) through the existing edit flow.
//
// Reachability (`ping`) is never guessed here: it is the verdict of
// TopologyReasoner.explain over the same plan, rendered Packet-Tracer style.
// Interface-name canonicalisation replicates the small `ptCanonIface`
// helper from topology_canvas.dart locally (same prefix table, same
// punctuation stripping) so this service does not depend on the widget
// layer; `ptLinkEndState` reduces to the addressed / router-unaddressed
// rules used by the brief below. VLAN ids replicate the canvas's
// `vlanAssignments` grouping (first address per node, subnet = first three
// octets, ids by order of appearance) for the same reason.

import '../models/network_intent.dart';
import 'adapters/packet_tracer_adapter.dart';
import 'network_tools.dart';
import 'topology_reasoner.dart';

/// The output of one typed command: the lines to print (the prompt itself
/// is the UI's job) and, when the command changed the plan (currently only
/// `ip address` / `no ip address`), the updated plan the UI should persist.
class CliReply {
  final List<String> lines;
  final NetworkIntent? updatedIntent;

  const CliReply(this.lines, {this.updatedIntent});
}

enum _CliMode { user, privileged, config, configIf }

/// One interactive CLI session on one plan device.
class DeviceCliSession {
  DeviceCliSession({required this.intent, required String deviceName})
    : _deviceName = deviceName,
      _hostname = _sanitizeHostname(deviceName);

  static String _sanitizeHostname(String raw) {
    final parts = raw.trim().split(RegExp(r'\s+'));
    for (final part in parts) {
      if (part.isNotEmpty) return part;
    }
    return 'Device';
  }

  /// The latest plan known to this session.
  NetworkIntent intent;
  final String _deviceName;
  final String _hostname;
  _CliMode _mode = _CliMode.user;
  String? _currentIface;

  static const _invalidInput = "% Invalid input detected at '^' marker.";
  static const _hostTypes = {'pc', 'laptop', 'server', 'printer', 'phone'};
  static const _routingTypes = {'router', 'firewall', 'wireless-router'};

  /// IOS-style prompt for the current mode. Hosts (PC/laptop/server/…)
  /// never leave user mode, so theirs is always `<hostname>>`.
  String get prompt {
    if (isHost) return '$_hostname>';
    return switch (_mode) {
      _CliMode.user => '$_hostname>',
      _CliMode.privileged => '$_hostname#',
      _CliMode.config => '$_hostname(config)#',
      _CliMode.configIf => '$_hostname(config-if)#',
    };
  }

  /// True at privileged EXEC and in both config submodes.
  bool get privileged => !isHost && _mode != _CliMode.user;

  /// True in `(config)#` and `(config-if)#`.
  bool get configMode =>
      !isHost && (_mode == _CliMode.config || _mode == _CliMode.configIf);

  /// True when this device is configured through Desktop > IP
  /// Configuration instead of a CLI: pc/laptop/server/printer/phone kinds,
  /// or any kind whose [DeviceKind] says `ipConfig`.
  bool get isHost {
    final node = _deviceNode;
    if (node == null) return false;
    final type = node.type.trim().toLowerCase();
    if (_hostTypes.contains(type)) return true;
    return deviceKindOf(type)?.ipConfig ?? false;
  }

  /// Feed one typed line. Empty input prints nothing.
  CliReply handle(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return const CliReply([]);
    final original = trimmed.split(RegExp(r'\s+'));
    final lower = [for (final t in original) t.toLowerCase()];
    final first = lower.first;

    if (isHost) return _handleHost(lower, original);

    if (first == 'help' || first == '?') {
      return CliReply(_cliHelpLines());
    }
    if (first == 'show') return _handleShow(lower, original);
    if (first == 'ping') return _ping(original);

    if (first == 'enable') {
      if (_mode == _CliMode.user) _mode = _CliMode.privileged;
      return const CliReply([]);
    }
    if (first == 'exit' || first == 'logout' || first == 'quit') {
      _stepOut();
      return const CliReply([]);
    }
    if (first == 'end') {
      if (configMode) {
        _mode = _CliMode.privileged;
        _currentIface = null;
      }
      return const CliReply([]);
    }
    if (_isConfigureTerminal(lower)) {
      if (!privileged) return const CliReply([_invalidInput]);
      // Already in config (or config-if): PT stays where it is.
      if (_mode == _CliMode.privileged) _mode = _CliMode.config;
      return const CliReply([]);
    }
    if (first == 'interface' || first == 'int') {
      if (!configMode) {
        return const CliReply([
          '% not in config mode - use "configure terminal" first',
        ]);
      }
      if (original.length < 2) return const CliReply([_invalidInput]);
      _currentIface = original[1];
      _mode = _CliMode.configIf;
      return const CliReply([]);
    }
    if (first == 'ip' && lower.length >= 2 && lower[1] == 'address') {
      return _ipAddress(original);
    }
    if (first == 'no' &&
        lower.length >= 2 &&
        lower[1] == 'ip' &&
        lower.length >= 3 &&
        lower[2] == 'address') {
      return _noIpAddress();
    }
    if (first == 'shutdown' ||
        (first == 'no' && lower.length >= 2 && lower[1] == 'shutdown')) {
      // The plan has no shutdown field, so this is accepted silently and
      // changes nothing - exactly what a student needs to learn next:
      // the brief shows the interface up because it is addressed.
      if (_mode == _CliMode.configIf) return const CliReply([]);
      return const CliReply([_invalidInput]);
    }
    return CliReply([_unrecognized(original.first)]);
  }

  void _stepOut() {
    switch (_mode) {
      case _CliMode.configIf:
        _mode = _CliMode.config;
        _currentIface = null;
      case _CliMode.config:
        _mode = _CliMode.privileged;
      case _CliMode.privileged:
        _mode = _CliMode.user;
      case _CliMode.user:
        break;
    }
  }

  bool _isConfigureTerminal(List<String> lower) {
    if (lower.length != 2) return false;
    return (lower[0] == 'configure' || lower[0] == 'conf') &&
        (lower[1] == 'terminal' || lower[1] == 'term' || lower[1] == 't');
  }

  CliReply _handleHost(List<String> lower, List<String> original) {
    final first = lower.first;
    if (first == 'help' || first == '?') return CliReply(_hostHelpLines());
    if (first == 'ipconfig') return CliReply(_ipconfigLines());
    if (first == 'ping') return _ping(original);
    if (first == 'exit' || first == 'logout' || first == 'quit') {
      return const CliReply([]);
    }
    if (first == 'show') {
      return const CliReply([
        "% 'show' is not a host command here - try ipconfig",
      ]);
    }
    return CliReply([_unrecognized(original.first)]);
  }

  String _unrecognized(String firstWord) =>
      "% Unrecognized command: '$firstWord'";

  // --- show commands -------------------------------------------------------

  CliReply _handleShow(List<String> lower, List<String> original) {
    bool has(String word) => lower.contains(word);
    if (lower.length >= 2 &&
        lower[1] == 'ip' &&
        (has('interface') || has('interfaces') || has('int')) &&
        has('brief')) {
      return CliReply(_showInterfaceBrief());
    }
    if (lower.length >= 3 &&
        lower[1] == 'ip' &&
        (lower[2] == 'route' || lower[2] == 'routes')) {
      return CliReply(_showIpRoute());
    }
    if (has('vlan') && has('brief')) return CliReply(_showVlanBrief());
    if (has('ospf') && (has('neighbor') || has('neighbors'))) {
      return CliReply(_showOspfNeighbor());
    }
    if (lower.length >= 2 &&
        (lower[1] == 'running-config' ||
            lower[1] == 'run' ||
            (lower[1] == 'running' &&
                lower.length >= 3 &&
                lower[2] == 'config'))) {
      return CliReply(_showRunningConfig());
    }
    if (lower.length >= 2 &&
        (lower[1] == 'arp' ||
            (lower[1] == 'ip' && lower.length >= 3 && lower[2] == 'arp'))) {
      return CliReply(_showArp());
    }
    return CliReply([_unrecognized(original.first)]);
  }

  List<String> _showInterfaceBrief() {
    const header =
        'Interface              IP-Address      OK? Method Status                Protocol';
    final device = _canonicalDevice;
    // Union of addressing interfaces and link interfaces, in first
    // appearance order (addressing rows first, so an addressed interface
    // keeps the plan's addressing spelling, e.g. Gi0/0).
    final entries =
        <String, ({String display, InterfaceAddr? addr, bool linked})>{};
    for (final row in _addressingFor(device)) {
      entries.putIfAbsent(
        _canonIface(row.iface),
        () => (display: row.iface, addr: row, linked: false),
      );
    }
    for (final link in intent.links) {
      String? iface;
      if (link.a.toLowerCase() == device.toLowerCase()) {
        iface = link.aIf;
      } else if (link.b.toLowerCase() == device.toLowerCase()) {
        iface = link.bIf;
      }
      if (iface == null || iface.isEmpty) continue;
      final key = _canonIface(iface);
      final existing = entries[key];
      entries[key] = existing == null
          ? (display: iface, addr: null, linked: true)
          : (display: existing.display, addr: existing.addr, linked: true);
    }

    final lines = [header];
    final type = _typeOf(device);
    final isRouterLike = _routingTypes.contains(type);
    for (final entry in entries.values) {
      final ip = _validIp(entry.addr);
      final addressed = ip != null;
      final ok = addressed ? 'YES' : 'NO';
      final method = addressed ? 'manual' : 'none';
      final String status;
      final String protocol;
      if (addressed) {
        status = 'up';
        protocol = 'up';
      } else if (isRouterLike) {
        // ptLinkEndState: a router/firewall end with no planned address
        // cannot forward; PT draws it administratively down.
        status = 'administratively down';
        protocol = 'down';
      } else if (entry.linked) {
        // A switch/host port with a cable but no IP is a live L2 port.
        status = 'up';
        protocol = 'up';
      } else {
        status = 'down';
        protocol = 'down';
      }
      lines.add(
        '${entry.display.padRight(22)} ${(ip ?? 'unassigned').padRight(16)} '
        '${ok.padRight(4)}${method.padRight(7)}'
        '${status.padRight(22)} $protocol',
      );
    }
    return lines;
  }

  List<String> _showIpRoute() {
    const codes = 'Codes: L - local, C - connected, O - OSPF, S - static';
    final device = _canonicalDevice;
    final ownRows = [
      for (final r in _addressingFor(device))
        if (_validIp(r) != null) r,
    ];
    final ownSubnets = <String>{};
    final connected = <({int netInt, int prefix, int order, String line})>[];
    var order = 0;
    for (final row in ownRows) {
      final info = NetworkTools.subnet(row.ipCidr);
      if (info == null) continue;
      final key = '${info.network}/${info.prefix}';
      ownSubnets.add(key);
      final netInt = NetworkTools.ipToInt(info.network) ?? 0;
      final ip = row.ipCidr.split('/').first.trim();
      connected.add((
        netInt: netInt,
        prefix: info.prefix,
        order: order++,
        line: 'C    $key is directly connected, ${row.iface}',
      ));
      connected.add((
        netInt: netInt,
        prefix: 32,
        order: order++,
        line: 'L    $ip/32 is directly connected, ${row.iface}',
      ));
    }
    connected.sort((a, b) {
      final byNet = a.netInt.compareTo(b.netInt);
      if (byNet != 0) return byNet;
      final byPrefix = a.prefix.compareTo(b.prefix);
      return byPrefix != 0 ? byPrefix : a.order.compareTo(b.order);
    });
    final lines = [codes, for (final c in connected) c.line];

    // Remote subnets are only a router/firewall's to hold, and only when
    // the plan declares routing: OSPF -> O, static -> S (EIGRP/BGP/RIP get
    // their PT letters). `none` declares no routes, so none are invented.
    if (!_routingTypes.contains(_typeOf(device))) return lines;
    final label = switch (intent.routing.trim().toLowerCase()) {
      'ospf' => 'O',
      'static' => 'S',
      'eigrp' => 'D',
      'bgp' => 'B',
      'rip' => 'R',
      _ => null,
    };
    if (label == null) return lines;

    final (reachableLower, parent, canonicalOf) = _bfsFrom(device);
    // Unique remote subnet -> first owner (in addressing order) among the
    // reachable nodes, so the next hop is deterministic.
    final ownerBySubnet = <String, String>{};
    final subnetInfoByKey = <String, SubnetInfo>{};
    for (final row in intent.addressing) {
      if (_validIp(row) == null) continue;
      if (row.node.toLowerCase() == device.toLowerCase()) continue;
      if (!reachableLower.contains(row.node.toLowerCase())) continue;
      final info = NetworkTools.subnet(row.ipCidr);
      if (info == null) continue;
      final key = '${info.network}/${info.prefix}';
      if (ownSubnets.contains(key)) continue;
      ownerBySubnet.putIfAbsent(key, () => row.node);
      subnetInfoByKey[key] = info;
    }
    final remoteKeys = ownerBySubnet.keys.toList()
      ..sort((a, b) {
        final ia = subnetInfoByKey[a]!;
        final ib = subnetInfoByKey[b]!;
        final byNet = (NetworkTools.ipToInt(ia.network) ?? 0).compareTo(
          NetworkTools.ipToInt(ib.network) ?? 0,
        );
        if (byNet != 0) return byNet;
        final byPrefix = ia.prefix.compareTo(ib.prefix);
        return byPrefix != 0 ? byPrefix : a.compareTo(b);
      });
    for (final key in remoteKeys) {
      final ownerLower = ownerBySubnet[key]!.toLowerCase();
      final nextHop = _nextHopName(ownerLower, parent, canonicalOf, device);
      final via =
          _sharedSubnetIp(fromRows: ownRows, nextHop: nextHop) ?? nextHop;
      lines.add('$label    $key via $via');
    }
    return lines;
  }

  /// BFS over `wiredLinks` (device-name graph). Returns the reachable set
  /// (lower-cased names), each node's BFS parent, and a lower-case ->
  /// plan-spelled name lookup.
  (Set<String>, Map<String, String?>, Map<String, String>) _bfsFrom(
    String device,
  ) {
    final canonicalOf = <String, String>{
      for (final n in intent.nodes) n.name.toLowerCase(): n.name,
    };
    final start = device.toLowerCase();
    final parent = <String, String?>{start: null};
    final queue = <String>[start];
    while (queue.isNotEmpty) {
      final cur = queue.removeAt(0);
      for (final link in intent.wiredLinks) {
        String? other;
        if (link.a.toLowerCase() == cur) {
          other = link.b.toLowerCase();
        } else if (link.b.toLowerCase() == cur) {
          other = link.a.toLowerCase();
        }
        if (other == null || parent.containsKey(other)) continue;
        parent[other] = cur;
        canonicalOf.putIfAbsent(
          other,
          () => link.a.toLowerCase() == other ? link.a : link.b,
        );
        queue.add(other);
      }
    }
    return ({for (final k in parent.keys) k}, parent, canonicalOf);
  }

  String _nextHopName(
    String ownerLower,
    Map<String, String?> parent,
    Map<String, String> canonicalOf,
    String device,
  ) {
    final start = device.toLowerCase();
    var cur = ownerLower;
    if (cur == start) return device;
    var hops = 0;
    while (parent[cur] != null && parent[cur] != start && hops++ < 10000) {
      cur = parent[cur]!;
    }
    return canonicalOf[cur] ?? cur;
  }

  /// The next hop's addressed IP on a subnet this device also sits in, or
  /// null when the neighbour is unaddressed on every shared subnet.
  String? _sharedSubnetIp({
    required List<InterfaceAddr> fromRows,
    required String nextHop,
  }) {
    for (final mine in fromRows) {
      for (final theirs in _addressingFor(nextHop)) {
        final ip = _validIp(theirs);
        if (ip == null) continue;
        if (NetworkTools.sameSubnet(mine.ipCidr, theirs.ipCidr)) return ip;
      }
    }
    return null;
  }

  List<String> _showVlanBrief() {
    final device = _canonicalDevice;
    if (_typeOf(device) != 'switch') {
      return const ['% show vlan brief is solely for switches'];
    }
    final (nodeVlan, displayForDerived) = _localVlanAssignments();
    final List<int> vlanIds;
    if (intent.vlans.isNotEmpty) {
      vlanIds = intent.vlans.toSet().toList()..sort();
    } else {
      vlanIds = nodeVlan.values.where((v) => v > 0).toSet().toList()..sort();
    }
    // Switch ports only: a cable from this switch to a pc/server/laptop,
    // listed under the remote host's derived VLAN (mapped onto the plan's
    // explicit vlan ids by order of appearance when it declares some).
    final portsByVlan = <int, List<String>>{};
    for (final link in intent.links) {
      String? switchIface;
      String? remote;
      if (link.a.toLowerCase() == device.toLowerCase()) {
        switchIface = link.aIf;
        remote = link.b;
      } else if (link.b.toLowerCase() == device.toLowerCase()) {
        switchIface = link.bIf;
        remote = link.a;
      }
      if (switchIface == null || remote == null) continue;
      final remoteType = _typeOf(remote);
      if (remoteType != 'pc' &&
          remoteType != 'laptop' &&
          remoteType != 'server') {
        continue;
      }
      final derived = nodeVlan[remote.toLowerCase()] ?? 0;
      if (derived <= 0) continue;
      final display = displayForDerived[derived] ?? derived;
      portsByVlan.putIfAbsent(display, () => []).add(switchIface);
    }

    final lines = [
      'VLAN Name                             Status    Ports',
      for (final id in vlanIds)
        '${id.toString().padRight(5)}${(id == 1 ? 'default' : '').padRight(32)}'
            'active    ${(portsByVlan[id] ?? const <String>[]).join(', ')}',
    ];
    return lines;
  }

  /// The canvas's vlanAssignments grouping, replicated locally: first
  /// address per node; subnet key = first three octets; ids 1..n by order
  /// of appearance in the addressing list (0 = unassigned). Also returns
  /// the display id per derived id when the plan declares explicit vlans.
  (Map<String, int>, Map<int, int>) _localVlanAssignments() {
    final subnets = <String, int>{};
    final firstAddress = <String, InterfaceAddr>{};
    for (final a in intent.addressing) {
      final nodeKey = a.node.toLowerCase();
      firstAddress.putIfAbsent(nodeKey, () => a);
      if (!a.ipCidr.contains('/')) continue;
      final p = a.ipCidr.split('.').take(3).join('.');
      subnets.putIfAbsent(p, () => subnets.length + 1);
    }
    final nodeVlan = <String, int>{};
    for (final n in intent.nodes) {
      final addr = firstAddress[n.name.toLowerCase()]?.ipCidr ?? '';
      if (addr.isEmpty) {
        nodeVlan[n.name.toLowerCase()] = 0;
        continue;
      }
      final p = addr.split('.').take(3).join('.');
      nodeVlan[n.name.toLowerCase()] = subnets[p] ?? 0;
    }
    final displayForDerived = <int, int>{};
    for (final derived in subnets.values) {
      if (intent.vlans.isNotEmpty && derived - 1 < intent.vlans.length) {
        displayForDerived[derived] = intent.vlans[derived - 1];
      } else {
        displayForDerived[derived] = derived;
      }
    }
    return (nodeVlan, displayForDerived);
  }

  List<String> _showOspfNeighbor() {
    const header =
        'Neighbor ID     Pri   State          Dead Time   Address         Interface';
    if (intent.routing.trim().toLowerCase() != 'ospf') {
      return const ['% OSPF is not running on this device in this plan'];
    }
    final device = _canonicalDevice;
    final rows = <({String ip, String iface, String line})>[];
    final mismatches = <String>[];
    for (final link in intent.links) {
      String? localIface;
      String? remoteIface;
      String? remote;
      if (link.a.toLowerCase() == device.toLowerCase()) {
        localIface = link.aIf;
        remoteIface = link.bIf;
        remote = link.b;
      } else if (link.b.toLowerCase() == device.toLowerCase()) {
        localIface = link.bIf;
        remoteIface = link.aIf;
        remote = link.a;
      }
      if (localIface == null || remoteIface == null || remote == null) {
        continue;
      }
      if (!_routingTypes.contains(_typeOf(remote))) continue;
      final localAddr = _addressForIface(device, localIface);
      final remoteAddr = _addressForIface(remote, remoteIface);
      final localIp = _validIp(localAddr);
      final remoteIp = _validIp(remoteAddr);
      if (localIp == null || remoteIp == null) continue;
      if (!NetworkTools.sameSubnet(localAddr!.ipCidr, remoteAddr!.ipCidr)) {
        mismatches.add('% OSPF: no adjacency - subnet mismatch on $localIface');
        continue;
      }
      // Deterministic 2-router rule (PT's highest router-id wins): the
      // higher addressed IP (string compare, per spec) is the DR.
      final state = remoteIp.compareTo(localIp) > 0 ? 'FULL/DR' : 'FULL/BDR';
      rows.add((
        ip: remoteIp,
        iface: localIface,
        line:
            '${remoteIp.padRight(16)}${'1'.padRight(6)}$state'
            '${'00:00:38'.padRight(15)}${remoteIp.padRight(16)}$localIface',
      ));
    }
    rows.sort((a, b) {
      final byIp = a.ip.compareTo(b.ip);
      return byIp != 0 ? byIp : a.iface.compareTo(b.iface);
    });
    mismatches.sort();
    final lines = [header, for (final r in rows) r.line, ...mismatches];
    if (lines.length == 1) lines.add('% OSPF: no neighbors');
    return lines;
  }

  List<String> _showRunningConfig() {
    String? generated;
    try {
      final configs = PacketTracerAdapter.deviceConfigs(intent);
      for (final entry in configs.entries) {
        if (entry.key.toLowerCase() == _canonicalDevice.toLowerCase() ||
            entry.key.toLowerCase() == _hostname.toLowerCase()) {
          generated = entry.value;
          break;
        }
      }
    } catch (_) {
      generated = null;
    }
    if (generated != null && generated.trim().isNotEmpty) {
      final lines = [
        for (final l in generated.split('\n')) l.replaceAll('\r', ''),
      ];
      while (lines.isNotEmpty && lines.last.trim().isEmpty) {
        lines.removeLast();
      }
      if (lines.isNotEmpty) return lines;
    }
    // Fallback endpoint summary: the adapter generates no CLI config for
    // this kind (e.g. a firewall), so state the addressed interfaces.
    final rows = _addressingFor(_canonicalDevice);
    if (rows.isNotEmpty) {
      return [
        'hostname $_hostname',
        for (final row in rows) ...[
          'interface ${row.iface}',
          ' ip address ${row.ipCidr.split('/').first} '
              '${NetworkTools.prefixToMask(NetworkTools.parseCidr(row.ipCidr)?.$2 ?? 24)}',
          'exit',
        ],
      ];
    }
    return const ['% No configuration generated for this device'];
  }

  List<String> _showArp() {
    const header =
        'Protocol  Address          Age (min)  Hardware Addr   Type  Interface';
    final device = _canonicalDevice;
    final mine = [
      for (final r in _addressingFor(device))
        if (_validIp(r) != null) r,
    ];
    final seen = <String>{};
    final rows = <({int ipInt, String iface, String line})>[];
    for (final src in mine) {
      for (final other in intent.addressing) {
        final ip = _validIp(other);
        if (ip == null) continue;
        if (other.node.toLowerCase() == device.toLowerCase()) continue;
        if (!NetworkTools.sameSubnet(src.ipCidr, other.ipCidr)) continue;
        if (!seen.add('$ip|${src.iface}')) continue;
        rows.add((
          ipInt: NetworkTools.ipToInt(ip) ?? 0,
          iface: src.iface,
          // No MAC is invented: the plan carries none, so the hardware
          // and age columns are honest dashes beside a dynamic type.
          line:
              '${'Internet'.padRight(10)}${ip.padRight(20)}'
              '${'-'.padRight(13)}${'-'.padRight(16)}'
              '${'dynamic'.padRight(9)}${src.iface}',
        ));
      }
    }
    rows.sort((a, b) {
      final byIp = a.ipInt.compareTo(b.ipInt);
      return byIp != 0 ? byIp : a.iface.compareTo(b.iface);
    });
    return [header, for (final r in rows) r.line];
  }

  // --- ip address ----------------------------------------------------------

  CliReply _ipAddress(List<String> original) {
    if (_mode != _CliMode.configIf || _currentIface == null) {
      return const CliReply([
        '% ip address can only be configured in interface config mode',
      ]);
    }
    if (original.length < 4) return const CliReply([_invalidInput]);
    final ipInt = NetworkTools.ipToInt(original[2]);
    final prefix = _prefixFromMask(original[3]);
    if (ipInt == null || prefix == null) {
      return const CliReply([_invalidInput]);
    }
    final cidr = '${NetworkTools.intToIp(ipInt)}/$prefix';
    final nodeName = _canonicalDevice;
    final iface = _currentIface!;
    final next = [...intent.addressing];
    final index = next.indexWhere(
      (a) =>
          a.node.toLowerCase() == nodeName.toLowerCase() &&
          _canonIface(a.iface) == _canonIface(iface),
    );
    final replacement = InterfaceAddr(
      node: nodeName,
      iface: iface,
      ipCidr: cidr,
      ip6Cidr: index >= 0 ? next[index].ip6Cidr : null,
    );
    if (index >= 0) {
      next[index] = replacement;
    } else {
      next.add(replacement);
    }
    intent = intent.copyWith(addressing: next);
    return CliReply(const [], updatedIntent: intent);
  }

  CliReply _noIpAddress() {
    if (_mode != _CliMode.configIf || _currentIface == null) {
      return const CliReply([
        '% ip address can only be configured in interface config mode',
      ]);
    }
    final nodeName = _canonicalDevice;
    final iface = _currentIface!;
    final next = [
      for (final a in intent.addressing)
        if (!(a.node.toLowerCase() == nodeName.toLowerCase() &&
            _canonIface(a.iface) == _canonIface(iface)))
          a,
    ];
    if (next.length == intent.addressing.length) {
      return const CliReply([]);
    }
    intent = intent.copyWith(addressing: next);
    return CliReply(const [], updatedIntent: intent);
  }

  int? _prefixFromMask(String mask) {
    final value = NetworkTools.ipToInt(mask);
    if (value == null) return null;
    var prefix = 0;
    var seenZero = false;
    for (var i = 31; i >= 0; i--) {
      final bit = (value >> i) & 1;
      if (bit == 1) {
        if (seenZero) return null; // non-contiguous mask
        prefix++;
      } else {
        seenZero = true;
      }
    }
    return prefix;
  }

  // --- ping ----------------------------------------------------------------

  CliReply _ping(List<String> original) {
    if (original.length < 2) return const CliReply([_invalidInput]);
    final arg = original[1];
    final device = _canonicalDevice;
    final isIpLiteral = NetworkTools.ipToInt(arg) != null;

    // Resolve an IP literal to its owning device when the plan addresses
    // it, so the reasoner walks device-to-device; a name is handed over
    // as typed and the reasoner's own resolver canonicalises it.
    var explainTo = arg;
    if (isIpLiteral) {
      final ipInt = NetworkTools.ipToInt(arg);
      for (final row in intent.addressing) {
        if (NetworkTools.ipToInt(row.ipCidr.split('/').first.trim()) == ipInt) {
          explainTo = row.node;
          break;
        }
      }
    } else {
      final node = _nodeByName(arg);
      if (node != null) explainTo = node.name;
    }

    final verdict = TopologyReasoner.explain(
      plan: intent,
      from: device,
      to: explainTo,
      target: 'can $device ping $arg',
    );
    final displayIp = _pingDisplayIp(arg, isIpLiteral, verdict);
    final hops = verdict.hopNodes.length - 1 < 0
        ? 0
        : verdict.hopNodes.length - 1;
    final ttl = 255 - hops;
    final lines = <String>['Pinging $displayIp with 32 bytes of data:'];

    if (verdict.reachable == true) {
      for (var i = 0; i < 4; i++) {
        lines.add('Reply from $displayIp: bytes=32 time<1ms TTL=$ttl');
      }
      lines.addAll([
        '',
        'Ping statistics for $displayIp:',
        '    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss),',
        'Approximate round trip times in milli-seconds:',
        '    Minimum = 0ms, Maximum = 0ms, Average = 0ms',
      ]);
      return CliReply(lines);
    }

    final step = _findingStep(verdict);
    final check = step?.check ?? 'Unknown';
    final detail = (step?.detail ?? 'No route to the target.')
        .split('\n')
        .first;

    if (verdict.reachable == null) {
      for (var i = 0; i < 4; i++) {
        lines.add('No reply - $detail');
      }
    } else {
      final String replyLine;
      if (check == 'Link' || check == 'Addressing') {
        replyLine = 'Request timed out.';
      } else {
        final gateway = _gatewayIpInSourceSubnet();
        replyLine = gateway == null
            ? 'Request timed out.'
            : 'Reply from $gateway: Destination host unreachable.';
      }
      for (var i = 0; i < 4; i++) {
        lines.add(replyLine);
      }
    }
    lines.addAll([
      '',
      'Ping statistics for $displayIp:',
      '    Packets: Sent = 4, Received = 0, Lost = 4 (100% loss),',
      'Failure: $check: $detail',
    ]);
    return CliReply(lines);
  }

  /// The blocking step, else the cannot-tell step, else the last step.
  ReasonStep? _findingStep(ReachabilityVerdict verdict) {
    for (final s in verdict.ladder.reversed) {
      if (s.blocked) return s;
    }
    for (final s in verdict.ladder.reversed) {
      if (s.cannotTell) return s;
    }
    return verdict.ladder.isEmpty ? null : verdict.ladder.last;
  }

  String _pingDisplayIp(
    String arg,
    bool isIpLiteral,
    ReachabilityVerdict verdict,
  ) {
    if (isIpLiteral) {
      return NetworkTools.intToIp(NetworkTools.ipToInt(arg)!);
    }
    final targetNode = _nodeByName(verdict.to) ?? _nodeByName(arg);
    if (targetNode == null) return arg;
    final target = targetNode.name;
    // Prefer the target's address on the interface facing the previous
    // hop of the walked path (a router's LAN address, not its transit).
    if (verdict.hopNodes.length >= 2 &&
        verdict.hopNodes.last.toLowerCase() == target.toLowerCase()) {
      final prev = verdict.hopNodes[verdict.hopNodes.length - 2];
      for (final link in intent.links) {
        String? targetIface;
        if (link.a.toLowerCase() == target.toLowerCase() &&
            link.b.toLowerCase() == prev.toLowerCase()) {
          targetIface = link.aIf;
        } else if (link.b.toLowerCase() == target.toLowerCase() &&
            link.a.toLowerCase() == prev.toLowerCase()) {
          targetIface = link.bIf;
        }
        if (targetIface == null) continue;
        final ip = _validIp(_addressForIface(target, targetIface));
        if (ip != null) return ip;
      }
    }
    for (final row in _addressingFor(target)) {
      final ip = _validIp(row);
      if (ip != null) return ip;
    }
    return arg;
  }

  /// First addressed router/firewall interface (in addressing order) that
  /// sits in one of this device's own subnets: the PT "Reply from" source
  /// for a destination-host-unreachable.
  String? _gatewayIpInSourceSubnet() {
    final device = _canonicalDevice;
    final mine = [
      for (final r in _addressingFor(device))
        if (_validIp(r) != null) r,
    ];
    if (mine.isEmpty) return null;
    for (final row in intent.addressing) {
      final ip = _validIp(row);
      if (ip == null) continue;
      if (!_routingTypes.contains(_typeOf(row.node))) continue;
      for (final src in mine) {
        if (NetworkTools.sameSubnet(src.ipCidr, row.ipCidr)) return ip;
      }
    }
    return null;
  }

  // --- host ipconfig -------------------------------------------------------

  List<String> _ipconfigLines() {
    Map<String, String> cfg;
    try {
      cfg = PacketTracerAdapter.endpointIpConfig(intent, _canonicalDevice);
    } catch (_) {
      cfg = const {'ip': '0.0.0.0', 'mask': '0.0.0.0', 'gw': '0.0.0.0'};
    }
    final ip = cfg['ip'] ?? '0.0.0.0';
    final dhcpServerExists = intent.nodes.any(
      (n) =>
          n.type.trim().toLowerCase() == 'server' &&
          n.services.any((s) => s.trim().toLowerCase() == 'dhcp'),
    );
    final dhcp = cfg['dhcp'] == 'true' || (ip == '0.0.0.0' && dhcpServerExists);
    final lines = [
      'DHCP Enabled. . . . . . . . . . . : ${dhcp ? 'Yes' : 'No'}',
      'IP Address. . . . . . . . . . . . : $ip',
      'Subnet Mask . . . . . . . . . . . : ${cfg['mask'] ?? '0.0.0.0'}',
      'Default Gateway . . . . . . . . . : ${cfg['gw'] ?? '0.0.0.0'}',
    ];
    final dns = cfg['dns'];
    if (dns != null && dns.isNotEmpty && dns != '0.0.0.0') {
      lines.add('DNS Server . . . . . . . . . . . . : $dns');
    }
    return lines;
  }

  // --- help ----------------------------------------------------------------

  List<String> _cliHelpLines() => const [
    'Available commands:',
    'enable',
    'exit / logout',
    'configure terminal (conf t)',
    'interface <name>',
    'ip address <ip> <mask>',
    'no shutdown / shutdown',
    'end',
    'show ip interface brief',
    'show ip route',
    'show vlan brief',
    'show ospf neighbor',
    'show running-config',
    'show arp',
    'ping <ip-or-hostname>',
    'help',
  ];

  List<String> _hostHelpLines() => const [
    'Available commands:',
    'ipconfig',
    'ping <ip-or-hostname>',
    'exit',
    'help',
  ];

  // --- lookups -------------------------------------------------------------

  String get _canonicalDevice {
    final full = _deviceName.trim().toLowerCase();
    for (final n in intent.nodes) {
      if (n.name.toLowerCase() == full) return n.name;
    }
    final short = _hostname.toLowerCase();
    for (final n in intent.nodes) {
      if (n.name.toLowerCase() == short) return n.name;
    }
    return _hostname;
  }

  NetNode? get _deviceNode => _nodeByName(_canonicalDevice);

  NetNode? _nodeByName(String name) {
    if (name.trim().isEmpty) return null;
    for (final n in intent.nodes) {
      if (n.name.toLowerCase() == name.toLowerCase()) return n;
    }
    return null;
  }

  String _typeOf(String nodeName) =>
      _nodeByName(nodeName)?.type.trim().toLowerCase() ?? '';

  List<InterfaceAddr> _addressingFor(String nodeName) => [
    for (final a in intent.addressing)
      if (a.node.toLowerCase() == nodeName.toLowerCase()) a,
  ];

  InterfaceAddr? _addressForIface(String nodeName, String iface) {
    final wanted = _canonIface(iface);
    for (final a in _addressingFor(nodeName)) {
      if (_canonIface(a.iface) == wanted) return a;
    }
    return null;
  }

  /// The usable IPv4 of a row, or null for `0.0.0.0`/unparsable/empty rows
  /// (the placeholder the adapters leave for an unconfigured interface).
  String? _validIp(InterfaceAddr? row) {
    if (row == null) return null;
    final ip = row.ipCidr.split('/').first.trim();
    if (ip.isEmpty || ip == '0.0.0.0') return null;
    if (NetworkTools.parseCidr(row.ipCidr) == null) return null;
    return ip;
  }

  /// Local replication of topology_canvas' `ptCanonIface` (same prefix
  /// table and punctuation stripping) to keep the widget layer out of
  /// this service: `GigabitEthernet0/1`, `Gi0/1` and `gi0/1` compare
  /// equal.
  static String _canonIface(String raw) {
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
    return s.replaceAll(RegExp(r'[^a-z0-9]'), '');
  }
}
