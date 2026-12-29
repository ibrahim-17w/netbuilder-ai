import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'network_tools.dart';

/// Effective, directly-resolved static routes in the offline IPv4 lab.
/// An unmodeled recursive next hop is never presented as a verified link.
class LabStaticRoutes {
  const LabStaticRoutes._();

  /// Null0 is an intentional discard interface, not an unresolved IP hop.
  static bool isDiscard(String nextHop) =>
      RegExp(r'^null\s*0$', caseSensitive: false).hasMatch(nextHop.trim());

  static List<StaticRouteConfig> installed(
    NetworkIntent plan,
    RoutingInstanceConfig instance,
  ) {
    final usable = <String, List<StaticRouteConfig>>{};
    for (final route in instance.staticRoutes) {
      final ad = route.administrativeDistance ?? 1;
      if (ad < 1 ||
          ad >= 255 ||
          (!isDiscard(route.nextHop) &&
              egress(plan, instance.device, route.nextHop) == null)) {
        continue;
      }
      final subnet = NetworkTools.subnet(
        '${route.prefix}/${route.prefixLength}',
      );
      if (subnet == null) continue;
      final key = '${subnet.network}/${subnet.prefix}';
      final existing = usable[key];
      if (existing == null ||
          ad < (existing.first.administrativeDistance ?? 1)) {
        usable[key] = [route];
      } else if (ad == (existing.first.administrativeDistance ?? 1)) {
        existing.add(route);
      }
    }
    return [for (final group in usable.values) ...group];
  }

  static bool hasMixedOspf(NetworkIntent plan) => plan.routingInstances.any(
    (r) =>
        r.protocol.trim().toLowerCase() == 'ospf' && r.staticRoutes.isNotEmpty,
  );

  /// Intra-area OSPF with unit link cost, using only directly modeled adjacencies.
  static Map<String, ({String hop, String port, int cost})> ospf(
    NetworkIntent plan,
    String start, {
    Set<String>? ambiguousPrefixes,
    Map<String, Set<({String hop, String port, int cost})>>? equalCostPaths,
  }) {
    final learned = <String, ({String hop, String port, int cost})>{};
    final queue = [(node: start, hop: '', port: '', cost: 0, area: -1)];
    final distances = <(String, int), int>{};
    final seen = <(String, int, String, String)>{};
    InterfaceAddr? addr(String n, String i) => plan.addressing
        .where(
          (a) =>
              a.node == n &&
              NetworkIntent.ifaceKey(a.iface) == NetworkIntent.ifaceKey(i),
        )
        .firstOrNull;
    int? area(String n, InterfaceAddr row) {
      final cfg = plan.routingInstanceFor(n);
      if ((cfg?.protocol ?? plan.routing).toLowerCase() != 'ospf') return null;
      if (cfg == null) return 0;
      for (final e in cfg.ospfInterfaceAreas.entries) {
        if (NetworkIntent.ifaceKey(e.key) ==
            NetworkIntent.ifaceKey(row.iface)) {
          return e.value;
        }
      }
      final host = NetworkTools.ipToInt(row.ipCidr.split('/').first);
      for (final statement in cfg.networks) {
        final w = statement.trim().split(RegExp(r'\s+'));
        if (w.length != 4 || w[2] != 'area' || host == null) continue;
        final base = NetworkTools.ipToInt(w[0]),
            wild = NetworkTools.ipToInt(w[1]);
        if (base != null &&
            wild != null &&
            ((base ^ host) & (0xffffffff ^ wild)) == 0) {
          return int.tryParse(w[3]) ?? NetworkTools.ipToInt(w[3]);
        }
      }
      return cfg.ospfInterfaceAreas.isEmpty &&
              cfg.networks.isEmpty &&
              cfg.ospfAreas.length <= 1
          ? (cfg.ospfAreas.firstOrNull ?? 0)
          : null;
    }

    for (var q = 0; q < queue.length; q++) {
      final cur = queue[q];
      if (cur.cost > 0) {
        for (final row in plan.addressing.where((a) => a.node == cur.node)) {
          if (area(cur.node, row) != cur.area ||
              plan.interfaceConfigFor(cur.node, row.iface)?.shutdown == true) {
            continue;
          }
          final network = NetworkTools.subnet(row.ipCidr);
          if (network != null) {
            final key = '${network.network}/${network.prefix}';
            final path = (hop: cur.hop, port: cur.port, cost: cur.cost + 1);
            final known = learned[key];
            if (known == null || path.cost < known.cost) {
              learned[key] = path;
              ambiguousPrefixes?.remove(key);
              equalCostPaths?[key] = {path};
            } else if (path.cost == known.cost &&
                (path.hop != known.hop || path.port != known.port)) {
              ambiguousPrefixes?.add(key);
              equalCostPaths?.putIfAbsent(key, () => {known}).add(path);
            }
          }
        }
      }
      for (final l in plan.links) {
        final left = l.a == cur.node;
        if (!left && l.b != cur.node) continue;
        final other = left ? l.b : l.a,
            local = left ? l.aIf : l.bIf,
            far = left ? l.bIf : l.aIf;
        if (other == start ||
            !plan.nodes.any(
              (n) => n.name == other && {'router', 'firewall'}.contains(n.type),
            )) {
          continue;
        }
        final a = addr(cur.node, local), b = addr(other, far);
        if (a == null ||
            b == null ||
            !NetworkTools.sameSubnet(a.ipCidr, b.ipCidr) ||
            plan.ospfAdjacencyBlock(cur.node, local) != null ||
            plan.ospfAdjacencyBlock(other, far) != null) {
          continue;
        }
        final ar = area(cur.node, a);
        if (ar == null ||
            ar != area(other, b) ||
            (cur.area >= 0 && ar != cur.area)) {
          continue;
        }
        final hop = cur.cost == 0 ? b.ipCidr.split('/').first : cur.hop;
        final firstPort = cur.cost == 0 ? local : cur.port;
        final depth = cur.cost + 1;
        final key = (other, ar);
        final previous = distances.putIfAbsent(key, () => depth);
        if (depth > previous || !seen.add((other, ar, hop, firstPort))) {
          continue;
        }
        queue.add((
          node: other,
          hop: hop,
          port: firstPort,
          cost: depth,
          area: ar,
        ));
      }
    }
    return learned;
  }

  static bool hasDirectPeer(NetworkIntent plan, String device, String hop) {
    return _candidateInterface(plan, device, hop, requireUp: false) != null;
  }

  /// Direct physical link with two live, addressed ends on one subnet.
  static String? egress(NetworkIntent plan, String node, String via) {
    return _candidateInterface(plan, node, via, requireUp: true);
  }

  static String? _candidateInterface(
    NetworkIntent plan,
    String node,
    String via, {
    required bool requireUp,
  }) {
    for (final link in plan.links) {
      final left = link.a.toLowerCase() == node.toLowerCase();
      if (!left && link.b.toLowerCase() != node.toLowerCase()) continue;
      final src = left ? link.a : link.b, dst = left ? link.b : link.a;
      final iface = left ? link.aIf : link.bIf,
          far = left ? link.bIf : link.aIf;
      if (requireUp &&
          (plan.interfaceConfigFor(src, iface)?.shutdown == true ||
              plan.interfaceConfigFor(dst, far)?.shutdown == true)) {
        continue;
      }
      final local = plan.addressing
          .where(
            (a) =>
                a.node == src &&
                NetworkIntent.ifaceKey(a.iface) ==
                    NetworkIntent.ifaceKey(iface),
          )
          .firstOrNull;
      final remote = plan.addressing
          .where(
            (a) =>
                a.node == dst &&
                NetworkIntent.ifaceKey(a.iface) == NetworkIntent.ifaceKey(far),
          )
          .firstOrNull;
      if (local != null &&
          remote != null &&
          remote.ipCidr.split('/').first == via &&
          NetworkTools.sameSubnet(local.ipCidr, remote.ipCidr)) {
        return iface;
      }
    }
    return null;
  }
}
