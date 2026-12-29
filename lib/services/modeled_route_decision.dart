import '../models/network_intent.dart';
import 'network_tools.dart';
import 'lab_static_routes.dart';
import 'packet_tracer/catalog.dart';

typedef RouteDecision = ({
  String? egress,
  String? nextHop,
  String explanation,
  bool discard,
});
typedef _Candidate = ({
  int length,
  int? distance,
  String label,
  String? port,
  String? hop,
  bool? multiplePaths,
});

abstract final class ModeledRouteDecision {
  static bool _covers(int base, int length, int target) {
    if (length == 0) return true;
    final mask = (0xffffffff << (32 - length)) & 0xffffffff;
    return (base & mask) == (target & mask);
  }

  static RouteDecision explain(
    NetworkIntent plan,
    String device,
    String input, {
    bool includeModeledOspf = false,
  }) {
    final target = NetworkTools.ipToInt(input.trim());
    const limit =
        'Saved IPv4 design only; learned routes, recursive next hops, link state and actual forwarding are not verified.';
    RouteDecision result(
      String text, [
      String? port,
      bool discard = false,
      String? nextHop,
    ]) => (
      egress: port,
      nextHop: nextHop,
      discard: discard,
      explanation: '$text\n$limit',
    );
    if (target == null) {
      return result('Enter one IPv4 address (not a CIDR or hostname).');
    }
    final nodes = plan.nodes.where((n) => n.name == device).toList();
    if (nodes.length != 1 ||
        !{'router', 'firewall'}.contains(nodes.single.type)) {
      return result('Choose a uniquely named modeled router or firewall.');
    }
    final connected = <({int base, int length, String port})>{};
    final candidates = <_Candidate>{};
    var bad = 0;
    for (final address in plan.addressing.where((a) => a.node == device)) {
      final ip = address.ipCidr.trim();
      final port = ptPortName(address.iface);
      if (ip.isEmpty) continue;
      final states = {
        for (final p in plan.interfaces)
          if (p.device == device &&
              ptPortName(p.iface) == port &&
              p.shutdown != null)
            p.shutdown!,
      };
      if (states.length == 1 && states.single) continue;
      final parsed = NetworkTools.parseCidr(ip);
      if (states.length > 1 || parsed == null || port.isEmpty) {
        bad++;
        continue;
      }
      final (base, length) = parsed;
      connected.add((base: base, length: length, port: port));
      if (_covers(base, length, target)) {
        candidates.add((
          length: length,
          distance: null,
          label: 'Connected subnet of $ip on $port',
          port: port,
          hop: null,
          multiplePaths: false,
        ));
      }
    }
    final configured = plan.routingInstanceFor(device);
    final useOspfModel =
        (configured?.protocol ?? plan.routing).trim().toLowerCase() == 'ospf' &&
        (LabStaticRoutes.hasMixedOspf(plan) || includeModeledOspf);
    if (useOspfModel) {
      final ambiguous = <String>{};
      final learned = LabStaticRoutes.ospf(
        plan,
        device,
        ambiguousPrefixes: ambiguous,
      );
      for (final e in learned.entries) {
        final prefix = NetworkTools.parseCidr(e.key)!;
        if (!_covers(prefix.$1, prefix.$2, target)) continue;
        candidates.add((
          length: prefix.$2,
          distance: 110,
          label: 'Modeled OSPF ${e.key} via ${e.value.hop} (distance 110)',
          port: null,
          hop: e.value.hop,
          multiplePaths: ambiguous.contains(e.key),
        ));
      }
    }
    for (final inst in plan.routingInstances.where((r) => r.device == device)) {
      final mixed =
          inst.protocol.trim().toLowerCase() == 'ospf' && useOspfModel;
      for (final route in inst.staticRoutes) {
        final base = NetworkTools.ipToInt(route.prefix.trim());
        final length = route.prefixLength;
        if (base == null || length < 0 || length > 32) {
          bad++;
          continue;
        }
        if (!_covers(base, length, target)) continue;
        final distance = route.administrativeDistance;
        if (distance != null && (distance < 1 || distance > 254)) {
          bad++;
          continue;
        }
        final hop = route.nextHop.trim();
        // If the saved plan identifies a direct next-hop endpoint, both
        // interfaces must still be usable before ranking the route.
        final discard = LabStaticRoutes.isDiscard(hop);
        if (!discard &&
            (mixed || LabStaticRoutes.hasDirectPeer(plan, device, hop)) &&
            LabStaticRoutes.egress(plan, device, hop) == null) {
          continue;
        }
        candidates.add((
          length: length,
          distance:
              distance ??
              (discard || LabStaticRoutes.hasDirectPeer(plan, device, hop)
                  ? 1
                  : null),
          label:
              'Static ${route.prefix}/$length via $hop${distance == null ? '' : ' (distance $distance)'}',
          port: null,
          hop: hop,
          multiplePaths: false,
        ));
      }
    }
    if (bad != 0) {
      return result(
        '$bad invalid, conflicting, or unclassifiable IPv4 entries; no reliable winner.',
      );
    }
    if (candidates.isEmpty) {
      return result(
        'No saved connected or static prefix covers $input. Other routes are unknown.',
      );
    }
    final lengths = candidates.map((c) => c.length).toList()..sort();
    final longest = lengths.last;
    final tied = candidates.where((c) => c.length == longest).toList();
    _Candidate? winner;
    var why = 'Longest matching prefix /$longest';
    final shorter = candidates.where((c) => c.length < longest).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    if (shorter.isNotEmpty) {
      why += ' outranks ${shorter.length} shorter matching entries';
    }
    final connectedMatches = tied.where((c) => c.port != null).toList();
    if (tied.length == 1) {
      winner = tied.single;
    } else if (connectedMatches.length == 1) {
      winner = connectedMatches.single;
      why += '; the connected route takes precedence at this prefix length';
    } else if (tied.every((c) => c.port == null && c.distance != null)) {
      tied.sort((a, b) => a.distance!.compareTo(b.distance!));
      if (tied[0].distance != tied[1].distance) {
        winner = tied.first;
        why +=
            '; lower explicit administrative distance ${winner.distance} breaks the static-route tie';
      }
    }
    if (winner == null) {
      return result(
        '$why. No unique winner: no unique supported precedence.\n${tied.take(6).map((c) => c.label).join('\n')}',
      );
    }
    if (winner.multiplePaths == true) {
      return result(
        '$why. No unique modeled OSPF next hop: equal-cost alternatives.',
      );
    }
    if (LabStaticRoutes.isDiscard(winner.hop ?? '')) {
      return result(
        '$why. Selected candidate: ${winner.label}. '
        'Null0 discards this destination in the saved model.',
        null,
        true,
      );
    }
    final hop = NetworkTools.ipToInt(winner.hop ?? '');
    String? egress = winner.port;
    if (egress == null && hop != null && !connected.any((r) => r.base == hop)) {
      final adjacent = connected
          .where((r) => _covers(r.base, r.length, hop))
          .toList();
      if (adjacent.isNotEmpty) {
        final best = adjacent
            .map((r) => r.length)
            .reduce((a, b) => a > b ? a : b);
        final ports = {
          for (final r in adjacent)
            if (r.length == best) r.port,
        };
        if (ports.length == 1) egress = ports.single;
      }
    }
    final exit = egress == null
        ? 'Egress unknown: no unique directly connected interface resolves the next hop.'
        : 'Modeled egress: $egress. Interface operating state is not known.';
    return result(
      [
        '$why.',
        'Selected candidate: ${winner.label}.',
        exit,
        ...shorter.take(4).map((c) => 'Shorter: ${c.label}'),
      ].join('\n'),
      egress,
      false,
      winner.hop,
    );
  }
}
