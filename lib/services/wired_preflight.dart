import '../models/network_intent.dart';
import 'network_tools.dart';

/// Actionable observations on the declared *wired* plan, not live probes.
class WiredFinding {
  const WiredFinding(this.nodes, this.reason, this.fix);
  final Set<String> nodes;
  final String reason, fix;
}

class WiredPreflight {
  static List<WiredFinding> inspect(NetworkIntent p) {
    final by = {for (final n in p.nodes) n.name: n};
    final links = <String, List<(String, String)>>{};
    for (final l in p.links) {
      if (!by.containsKey(l.a) || !by.containsKey(l.b)) continue;
      (links[l.a] ??= []).add((l.b, l.bIf));
      (links[l.b] ??= []).add((l.a, l.aIf));
    }
    const routers = {'router', 'firewall'};
    const bridges = {'switch', 'hub', 'bridge'};
    bool host(NetNode n) =>
        (deviceKindOf(n.type)?.ipConfig ?? false) &&
        n.serviceRules['wireless'] == null &&
        (n.serviceRules['addressing'] is! Map ||
            (n.serviceRules['addressing'] as Map)['mode'] != 'dhcp');
    String port(String s) => s
        .trim()
        .toLowerCase()
        .replaceFirst('gigabitethernet', 'gi')
        .replaceFirst('fastethernet', 'fa')
        .replaceFirst(RegExp(r'^g(?=\d)'), 'gi')
        .replaceFirst(RegExp(r'^f(?=\d)'), 'fa');
    final byAddr = <String, List<InterfaceAddr>>{};
    for (final a in p.addressing) {
      if (NetworkTools.subnet(a.ipCidr) != null) (byAddr[a.node] ??= []).add(a);
    }
    final out = <WiredFinding>[];
    // Only compare separately cabled routed ports on a single router.
    // Hosts sharing a prefix, redundant routers, loopbacks, and subinterfaces
    // are not mistaken for two overlapping routed segments.
    for (final n in p.nodes.where((n) => routers.contains(n.type))) {
      final used = {
        for (final l in p.links)
          if (l.a == n.name) port(l.aIf) else if (l.b == n.name) port(l.bIf),
      };
      final rows = (byAddr[n.name] ?? [])
          .where((a) => used.contains(port(a.iface)))
          .toList();
      for (var i = 0; i < rows.length; i++) {
        for (var j = i + 1; j < rows.length; j++) {
          final a = rows[i], b = rows[j];
          if (port(a.iface) == port(b.iface)) continue;
          final na = NetworkTools.subnet(a.ipCidr)!,
              nb = NetworkTools.subnet(b.ipCidr)!;
          if (NetworkTools.ipToInt(na.network)! <=
                  NetworkTools.ipToInt(nb.broadcast)! &&
              NetworkTools.ipToInt(nb.network)! <=
                  NetworkTools.ipToInt(na.broadcast)!) {
            out.add(
              WiredFinding(
                {n.name},
                '${n.name}: routed subnets overlap on ${a.iface} (${a.ipCidr}) and ${b.iface} (${b.ipCidr}).',
                'Use separate non-overlapping prefixes on the two routed links; leave same-LAN hosts together.',
              ),
            );
          }
        }
      }
    }
    final hosts = p.nodes
        .where(host)
        .where((n) => (byAddr[n.name]?.length ?? 0) == 1)
        .toList();
    for (final h in hosts) {
      final local = NetworkTools.subnet(byAddr[h.name]!.first.ipCidr)!;
      bool inside(String ip) {
        final num = NetworkTools.ipToInt(ip.split('/').first);
        return num != null &&
            num >= NetworkTools.ipToInt(local.firstHost)! &&
            num <= NetworkTools.ipToInt(local.lastHost)!;
      }

      // No gateway is required to talk exclusively within one subnet.
      if (!hosts.any(
        (other) =>
            other.name != h.name && !inside(byAddr[other.name]!.first.ipCidr),
      )) {
        continue;
      }
      if ((links[h.name] ?? []).isEmpty) {
        continue; // the separate disconnected check explains this.
      }
      final seen = {h.name}, q = [h.name], near = <String>{};
      var usable = false, unsupported = false;
      for (var i = 0; i < q.length; i++) {
        for (final e in links[q[i]] ?? const <(String, String)>[]) {
          final n = by[e.$1]!;
          if (routers.contains(n.type)) {
            near.add(n.name);
            final entry = port(e.$2);
            for (final a in byAddr[n.name] ?? const <InterfaceAddr>[]) {
              final name = port(a.iface);
              if ((name == entry || name.startsWith('$entry.')) &&
                  inside(a.ipCidr)) {
                usable = true;
              }
            }
          } else if (bridges.contains(n.type)) {
            // A multilayer switch with a configured SVI can route.
            for (final a in byAddr[n.name] ?? const <InterfaceAddr>[]) {
              if (a.iface.toLowerCase().startsWith('vlan') &&
                  inside(a.ipCidr)) {
                usable = true;
              }
            }
            if (seen.add(n.name)) q.add(n.name);
          } else if (!host(n)) {
            unsupported =
                true; // cannot infer gateway behavior of arbitrary appliances
          }
        }
      }
      if (!usable && !unsupported) {
        out.add(
          WiredFinding(
            {h.name, ...near},
            '${h.name}: no modeled gateway in ${local.network}/${local.prefix} for off-subnet traffic.',
            'Review the host mask and connect a router interface with a usable address on this LAN. A local-only LAN can ignore this advisory.',
          ),
        );
      }
    }
    // Two populated wired islands are disconnected even if every individual
    // device has a cable. Wireless or unmodeled interconnects may intentionally
    // bridge segments, so this is never a blanket deployment veto.
    final remaining = links.keys.toSet();
    final groups = <Set<String>>[];
    while (remaining.isNotEmpty) {
      final seed = remaining.first;
      remaining.remove(seed);
      final group = {seed}, queue = [seed];
      for (var i = 0; i < queue.length; i++) {
        for (final edge in links[queue[i]] ?? const <(String, String)>[]) {
          if (remaining.remove(edge.$1)) {
            group.add(edge.$1);
            queue.add(edge.$1);
          }
        }
      }
      groups.add(group);
    }
    if (groups.length > 1) {
      groups.sort((a, b) => b.length.compareTo(a.length));
      for (final group in groups.skip(1)) {
        out.add(
          WiredFinding(
            group,
            'Separate wired component: ${group.join(', ')} has no cable path to ${groups.first.first}.',
            'If these groups should communicate, review their uplink or router; intentionally isolated or wireless groups can ignore this advisory.',
          ),
        );
      }
    }
    return out;
  }
}
