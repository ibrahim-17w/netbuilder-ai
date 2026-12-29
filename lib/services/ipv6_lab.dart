import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'ipv6_tools.dart';

typedef Ipv6LabRoute = ({
  String cidr,
  int length,
  int distance,
  String code,
  String? iface,
  String? nextHop,
});

/// Evidence-based IPv6 lab: directly cabled, configured unicast interfaces
/// and explicit next-hop routes. No operating-system sockets or host traffic.
abstract final class Ipv6Lab {
  static bool isLinkLocal(String normalizedAddress) =>
      RegExp(r'^fe[89ab]').hasMatch(normalizedAddress);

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
    final preferred = <String>{};
    for (final row in rows(p, node).where((row) => up(p, row))) {
      final info = Ipv6Tools.prefixInfo(row.ip6Cidr!)!;
      preferred.add('${info['network']}${info['prefix']}');
      preferred.add('${host(row)}/128');
    }
    final best = <String, List<StaticRouteConfig>>{};
    for (final r
        in p.routingInstanceFor(node)?.ipv6StaticRoutes ??
            const <StaticRouteConfig>[]) {
      final ad = r.administrativeDistance ?? 1;
      final key = cidr('${r.prefix}/${r.prefixLength}', network: true);
      if (key == null ||
          preferred.contains(key) ||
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

  /// Local, connected and directly resolved static routes only. Keep tied
  /// candidates instead of choosing one by insertion order.
  static List<Ipv6LabRoute> lookup(
    NetworkIntent plan,
    String node,
    String target,
  ) {
    final candidates = <Ipv6LabRoute>{};
    for (final row in rows(plan, node).where((a) => up(plan, a))) {
      final address = host(row);
      final info = Ipv6Tools.prefixInfo(row.ip6Cidr!)!;
      final cidr = '${info["network"]}${info["prefix"]}';
      if (address == target) {
        candidates.add((
          cidr: '$address/128',
          length: 128,
          distance: -1,
          code: 'L',
          iface: row.iface,
          nextHop: null,
        ));
      }
      if (matches(target, cidr)) {
        candidates.add((
          cidr: cidr,
          length: int.parse(cidr.split('/').last),
          distance: 0,
          code: 'C',
          iface: row.iface,
          nextHop: null,
        ));
      }
    }
    for (final route in active(plan, node)) {
      final cidr = '${route.prefix}/${route.prefixLength}';
      if (matches(target, cidr)) {
        candidates.add((
          cidr: cidr,
          length: route.prefixLength,
          distance: route.administrativeDistance ?? 1,
          code: 'S',
          iface: null,
          nextHop: Ipv6Tools.compress(route.nextHop),
        ));
      }
    }
    final ordered = candidates.toList()
      ..sort((a, b) {
        final prefix = b.length.compareTo(a.length);
        return prefix != 0 ? prefix : a.distance.compareTo(b.distance);
      });
    if (ordered.isEmpty) return const [];
    return ordered
        .where(
          (r) =>
              r.length == ordered.first.length &&
              r.distance == ordered.first.distance,
        )
        .toList();
  }

  static String ping(NetworkIntent p, String node, String raw) {
    if (raw == '::1') {
      return 'Simulated IPv6 echo reply from ::1 (local loopback).';
    }
    final target = address(raw);
    if (target == null) return '% Enter a valid unicast IPv6 address.';
    if (isLinkLocal(target)) {
      return '% IPv6 echo not verified: this link-local destination needs an '
          'interface-scoped test on the same link. This simulator only models '
          'unscoped IPv6 echo.';
    }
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
    ({String? source, String? error, String? at, String? check}) trace(
      String start,
      String end,
      String destination,
    ) {
      final seen = <String>{};
      var current = start;
      String? source;
      while (current != end) {
        if (!seen.add(current)) {
          return (
            source: null,
            error: 'a routing loop (${[...seen, current].join(" -> ")})',
            at: current,
            check: null,
          );
        }
        if (current != start &&
            !p.nodes.any((n) => n.name == current && n.type == 'router')) {
          return (
            source: null,
            error: 'an intermediate node does not model IPv6 routing',
            at: current,
            check: null,
          );
        }
        final peers = links(p, current).toList();
        final routes = lookup(p, current, destination);
        if (routes.isEmpty) {
          return (
            source: null,
            error: 'no modeled direct link or static route at $current',
            at: current,
            check: null,
          );
        }
        if (routes.length != 1) {
          return (
            source: null,
            error: 'no unique next hop at $current',
            at: current,
            check: null,
          );
        }
        final route = routes.single;
        final matching = peers
            .where(
              (link) => route.nextHop != null
                  ? host(link.remote) == route.nextHop
                  : route.iface != null &&
                        NetworkIntent.ifaceKey(link.local.iface) ==
                            NetworkIntent.ifaceKey(route.iface!) &&
                        host(link.remote) == destination,
            )
            .toList();
        if (matching.length != 1) {
          final iface = route.iface;
          final via = route.nextHop;
          final selection = iface != null
              ? 'the selected connected route on $current $iface'
              : 'the selected static route on $current via $via';
          final issue = matching.isEmpty
              ? 'has no matching active modeled neighbor for ${via ?? destination}'
              : 'matches more than one modeled neighbor for ${via ?? destination}';
          return (
            source: null,
            error: '$selection $issue',
            at: current,
            check:
                'Check the saved link endpoints and IPv6 addresses'
                '${iface == null ? ' on $current' : ' on $current $iface'}',
          );
        }
        final step = matching.single;
        source ??= host(step.local);
        current = step.remote.node;
      }
      return (source: source, error: null, at: null, check: null);
    }

    final forward = trace(node, owner.node, target);
    if (forward.error != null) {
      final check =
          forward.check ?? 'Check show ipv6 route $target on ${forward.at}';
      return '% IPv6 echo not verified: ${forward.error}. $check.';
    }
    final source = forward.source!;
    if (isLinkLocal(source)) {
      return '% IPv6 echo not verified: the selected outgoing interface on '
          '$node has only a link-local source in the saved design. '
          'The simulator cannot verify an unscoped echo using that source.';
    }
    final back = trace(owner.node, node, source);
    if (back.error != null) {
      final check =
          back.check ??
          'Check show ipv6 route $source on ${back.at} '
              '(the modeled echo source, not the destination)';
      return '% No IPv6 echo reply: return path: ${back.error}. $check.';
    }
    return 'Simulated IPv6 echo reply from $target. Forward and return paths verified in the saved design.';
  }
}
