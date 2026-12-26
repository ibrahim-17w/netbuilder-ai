import 'dart:math' as math;

import '../models/network_intent.dart';
import 'dhcp_pool_plan.dart';
import 'network_tools.dart';
import 'site_capacity_budget.dart';

typedef IpRange = ({int first, int last});

class ClassroomPool {
  const ClassroomPool(
    this.server,
    this.name,
    this.range,
    this.exclusions,
    this.fixed,
  );
  final String server;
  final String name;
  final IpRange? range;
  final List<IpRange> exclusions;
  final List<int> fixed;

  static String label(IpRange range) =>
      '${NetworkTools.intToIp(range.first)} – ${NetworkTools.intToIp(range.last)}';

  /// Union the known exclusions and infrastructure addresses, never counting
  /// an address twice. Runtime DHCP leases/reservations are not collected.
  int? get capacity {
    final whole = range;
    if (whole == null) return null;
    final removed = <IpRange>[
      ...exclusions,
      for (final address in fixed) (first: address, last: address),
    ]..sort((a, b) => a.first.compareTo(b.first));
    var cursor = whole.first;
    var available = 0;
    for (final r in removed) {
      final first = math.max(whole.first, r.first);
      final last = math.min(whole.last, r.last);
      if (last < first || last < cursor) continue;
      available += math.max(0, first - cursor);
      cursor = last + 1;
    }
    return available + math.max(0, whole.last - cursor + 1);
  }

  ({int now, int afterGrowth, int margin})? project({
    required int? active,
    required int? extraReserved,
    required int? arrivals,
    required int? growth,
    required int? headroom,
  }) {
    final current = SiteCapacityBudget(server, CapacityResource.addresses, [
      capacity,
      active,
      extraReserved,
      arrivals,
      0,
    ], DateTime.utc(2000)).result;
    if (current == null ||
        growth == null ||
        headroom == null ||
        growth < 0 ||
        headroom < 0 ||
        growth > SiteCapacityBudget.maxUnits ||
        headroom > SiteCapacityBudget.maxUnits) {
      return null;
    }
    final projected = current.afterGrowth - growth;
    return (
      now: current.afterGrowth,
      afterGrowth: projected,
      margin: projected - headroom,
    );
  }
}

abstract final class ClassroomCapacity {
  static int? _prefix(String mask) {
    final value = int.tryParse(mask);
    if (value != null && value >= 0 && value <= 32) return value;
    final ip = NetworkTools.ipToInt(mask);
    if (ip == null) return null;
    for (var i = 0; i <= 32; i++) {
      final candidate = i == 0 ? 0 : (0xffffffff << (32 - i)) & 0xffffffff;
      if (candidate == ip) return i;
    }
    return null;
  }

  static IpRange? _hosts(String ip, int? prefix) {
    final n = NetworkTools.ipToInt(ip);
    if (n == null || n == 0 || prefix == null || prefix <= 0 || prefix >= 31) {
      return null;
    }
    final mask = (0xffffffff << (32 - prefix)) & 0xffffffff;
    final network = n & mask;
    return (first: network + 1, last: network + (1 << (32 - prefix)) - 2);
  }

  static List<ClassroomPool> of(NetworkIntent plan) {
    final dhcpNodes = {
      for (final node in plan.nodes)
        if (node.serviceRules['addressing'] case {'mode': 'dhcp'}) node.name,
    };
    final staticIps = {
      for (final a in plan.addressing)
        if (!dhcpNodes.contains(a.node))
          if (NetworkTools.parseCidr(a.ipCidr) case (final ip, _)) ip,
    };
    ClassroomPool pool(
      String node,
      String name,
      IpRange? range,
      List<IpRange> exclusions,
      List<int> gateways,
    ) => ClassroomPool(
      node,
      name,
      range,
      exclusions,
      range == null
          ? const []
          : ({
                ...staticIps,
                ...gateways,
              }.where((a) => a >= range.first && a <= range.last).toList()
              ..sort()),
    );
    final out = <ClassroomPool>[];
    for (final node in plan.nodes.where(
      (n) => n.services.any((s) => s.trim().toLowerCase() == 'dhcp'),
    )) {
      if (node.type.toLowerCase() == 'router') {
        final pools = DhcpPoolPlan.routerPools(plan, node.name);
        for (final p in pools) {
          final lo = NetworkTools.ipToInt(p.excludedFirst);
          final hi = NetworkTools.ipToInt(p.excludedLast);
          out.add(
            pool(
              node.name,
              p.name,
              _hosts(p.gateway, p.prefixLength),
              [if (lo != null && hi != null) (first: lo, last: hi)],
              [if (NetworkTools.ipToInt(p.gateway) case final int ip) ip],
            ),
          );
        }
        continue;
      }
      final raw = node.serviceRules['dhcp'];
      if (raw != null && raw is! Map) continue;
      final settings = DhcpPoolPlan.configFor(plan, node.name)?['pools'];
      if (settings is! List) continue;
      for (final entry in settings.whereType<Map>()) {
        final gateway = '${entry['gateway'] ?? ''}';
        final scope = _hosts(gateway, _prefix('${entry['mask'] ?? ''}'));
        final first = NetworkTools.ipToInt('${entry['startIp'] ?? ''}');
        final count = int.tryParse('${entry['maxUsers'] ?? ''}');
        IpRange? range;
        if (scope != null &&
            first != null &&
            count != null &&
            count > 0 &&
            first >= scope.first &&
            first + count - 1 <= scope.last) {
          range = (first: first, last: first + count - 1);
        }
        out.add(
          pool(node.name, '${entry['poolName'] ?? '?'}', range, const [], [
            if (NetworkTools.ipToInt(gateway) case final int ip) ip,
          ]),
        );
      }
    }
    return out;
  }
}
