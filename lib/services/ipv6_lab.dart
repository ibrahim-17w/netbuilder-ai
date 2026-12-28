import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'ipv6_tools.dart';

/// Evidence-based IPv6 lab: directly cabled, configured unicast interfaces
/// and explicit next-hop routes. No operating-system sockets or host traffic.
abstract final class Ipv6Lab {
  static String? address(String text) {
    if (text.contains('%') || !text.contains(':')) return null;
    final host = Ipv6Tools.compress(text);
    if (host == null ||
        host == '::' ||
        host == '::1' ||
        host.startsWith('ff') ||
        host.toLowerCase().startsWith('::ffff:')) {
      return null;
    }
    return host;
  }

  static String? cidr(String text, {bool network = false}) {
    final parts = text.split('/');
    if (parts.length != 2 || text.contains('%')) return null;
    final addr = network ? Ipv6Tools.compress(parts[0]) : address(parts[0]);
    final prefix = int.tryParse(parts[1]);
    if (addr == null || prefix == null || prefix < 0 || prefix > 128) {
      return null;
    }
    final net = Ipv6Tools.prefixInfo('$addr/$prefix')?['network'];
    if (network && net != addr) return null;
    return '$addr/$prefix';
  }

  static bool matches(String target, String cidr) {
    final p = cidr.split('/');
    return p.length == 2 &&
        Ipv6Tools.prefixInfo('$target/${p[1]}')?['network'] ==
            Ipv6Tools.prefixInfo(cidr)?['network'] &&
        Ipv6Tools.prefixInfo(cidr) != null;
  }

  static Iterable<InterfaceAddr> rows(NetworkIntent plan, String node) => plan
      .addressing
      .where((a) => a.node == node && cidr(a.ip6Cidr ?? '') != null);
  static String host(InterfaceAddr a) =>
      Ipv6Tools.compress(a.ip6Cidr!.split('/').first)!;
  static bool up(NetworkIntent p, InterfaceAddr a) =>
      p.interfaceConfigFor(a.node, a.iface)?.shutdown != true;
  static Iterable<({InterfaceAddr local, InterfaceAddr remote})> links(
    NetworkIntent p,
    String node,
  ) sync* {
    for (final l in p.links) {
      final left = l.a == node;
      if (!left && l.b != node) continue;
      final other = left ? l.b : l.a;
      final local = rows(p, node)
          .where(
            (a) =>
                NetworkIntent.ifaceKey(a.iface) ==
                NetworkIntent.ifaceKey(left ? l.aIf : l.bIf),
          )
          .firstOrNull;
      final remote = rows(p, other)
          .where(
            (a) =>
                NetworkIntent.ifaceKey(a.iface) ==
                NetworkIntent.ifaceKey(left ? l.bIf : l.aIf),
          )
          .firstOrNull;
      if (local == null ||
          remote == null ||
          !up(p, local) ||
          !up(p, remote) ||
          !matches(host(remote), local.ip6Cidr!) ||
          !matches(host(local), remote.ip6Cidr!)) {
        continue;
      }
      yield (local: local, remote: remote);
    }
  }

  static List<StaticRouteConfig> active(NetworkIntent p, String node) {
    final hops = links(p, node).map((l) => host(l.remote)).toSet();
    final best = <String, List<StaticRouteConfig>>{};
    for (final r
        in p.routingInstanceFor(node)?.ipv6StaticRoutes ??
            const <StaticRouteConfig>[]) {
      final ad = r.administrativeDistance ?? 1;
      final key = cidr('${r.prefix}/${r.prefixLength}', network: true);
      if (key == null ||
          ad < 1 ||
          ad >= 255 ||
          !hops.contains(Ipv6Tools.compress(r.nextHop))) {
        continue;
      }
      final old = best[key];
      if (old == null || ad < (old.first.administrativeDistance ?? 1)) {
        best[key] = [r];
      } else if (ad == (old.first.administrativeDistance ?? 1)) {
        old.add(r);
      }
    }
    return [for (final rs in best.values) ...rs];
  }

  static String ping(NetworkIntent p, String node, String raw) {
    if (raw == '::1') {
      return 'Simulated IPv6 echo reply from ::1 (local loopback).';
    }
    final target = address(raw);
    if (target == null) return '% Enter a valid unicast IPv6 address.';
    final owners = p.addressing
        .where(
          (a) =>
              a.ip6Cidr != null &&
              cidr(a.ip6Cidr!) != null &&
              host(a) == target,
        )
        .toList();
    if (owners.length != 1) {
      return '% IPv6 destination is unknown or ambiguous in this design; no echo reply verified.';
    }
    final owner = owners.single;
    if (!up(p, owner)) {
      return '% IPv6 destination interface is administratively down.';
    }
    if (owner.node == node) {
      return 'Simulated IPv6 echo reply from $target (local address).';
    }
    ({String? source, String? error}) trace(
      String start,
      String end,
      String destination,
    ) {
      final seen = <String>{};
      var current = start;
      String? source;
      while (current != end) {
        if (!seen.add(current)) return (source: null, error: 'a routing loop');
        if (current != start &&
            !p.nodes.any((n) => n.name == current && n.type == 'router')) {
          return (
            source: null,
            error: 'an intermediate node does not model IPv6 routing',
          );
        }
        final peers = links(p, current).toList();
        final direct = peers
            .where((l) => host(l.remote) == destination)
            .toList();
        if (direct.length > 1) {
          return (source: null, error: 'ambiguous interface');
        }
        var step = direct.firstOrNull;
        if (step == null) {
          final routes =
              active(p, current)
                  .where(
                    (r) =>
                        matches(destination, '${r.prefix}/${r.prefixLength}'),
                  )
                  .toList()
                ..sort((a, b) => b.prefixLength.compareTo(a.prefixLength));
          if (routes.isEmpty) {
            return (
              source: null,
              error: 'no modeled direct link or static route at $current',
            );
          }
          final longest = routes.first.prefixLength;
          final hops = {
            for (final r in routes.where((r) => r.prefixLength == longest))
              Ipv6Tools.compress(r.nextHop),
          };
          final viable = peers
              .where((l) => hops.contains(host(l.remote)))
              .toList();
          if (viable.length != 1) {
            return (source: null, error: 'no unique next hop at $current');
          }
          step = viable.single;
        }
        source ??= host(step.local);
        current = step.remote.node;
      }
      return (source: source, error: null);
    }

    final forward = trace(node, owner.node, target);
    if (forward.error != null) {
      return '% IPv6 echo not verified: ${forward.error}.';
    }
    final back = trace(owner.node, node, forward.source!);
    if (back.error != null) {
      return '% No IPv6 echo reply: return path has ${back.error}.';
    }
    return 'Simulated IPv6 echo reply from $target. Forward and return paths verified in the saved design.';
  }
}
