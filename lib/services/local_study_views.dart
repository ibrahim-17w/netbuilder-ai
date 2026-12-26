import '../models/network_intent.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';

typedef MobileRoute = ({String prefix, String via, String kind, String state});
typedef BranchSlice = ({Set<String> names, int internal, int boundary});

abstract final class LocalStudyViews {
  static List<MobileRoute> routes(NetworkIntent plan, String device) {
    if (plan.nodes.where((n) => n.name == device).length != 1) return const [];
    final results = <MobileRoute>{};
    for (final a in plan.addressing.where((a) => a.node == device)) {
      final admin = {
        for (final i in plan.interfaces)
          if (i.device == device &&
              ptPortName(i.iface) == ptPortName(a.iface) &&
              i.shutdown != null)
            i.shutdown!,
      };
      final state = admin.length != 1
          ? 'unknown'
          : admin.single
          ? 'disabled'
          : 'enabled';
      final ipv4 = NetworkTools.parseCidr(a.ipCidr);
      if (ipv4 != null) {
        final (ip, n) = ipv4;
        final mask = n == 0 ? 0 : (0xffffffff << (32 - n)) & 0xffffffff;
        results.add((
          prefix: '${NetworkTools.intToIp(ip & mask)}/$n',
          via: a.iface,
          kind: 'connected-v4',
          state: state,
        ));
      }
      if (a.ip6Cidr case final ipv6? when ipv6.isNotEmpty) {
        // The model stores interface addresses, not evidence of installed IPv6 routes.
        results.add((
          prefix: ipv6,
          via: a.iface,
          kind: 'interface-v6',
          state: state,
        ));
      }
    }
    for (final instance in plan.routingInstances.where(
      (r) => r.device == device,
    )) {
      for (final r in instance.staticRoutes) {
        if (NetworkTools.ipToInt(r.prefix) == null ||
            r.prefixLength < 0 ||
            r.prefixLength > 32) {
          continue;
        }
        results.add((
          prefix: '${r.prefix}/${r.prefixLength}',
          via: r.nextHop,
          kind: 'static',
          state: r.administrativeDistance?.toString() ?? 'unknown',
        ));
      }
    }
    return results.toList();
  }

  static List<String> sites(NetworkIntent plan) => {
    for (final n in plan.nodes)
      if (n.siteId?.trim().isNotEmpty ?? false) n.siteId!.trim(),
  }.toList()..sort();

  static BranchSlice branch(NetworkIntent plan, String site) {
    final names = <String>{
      for (final n in plan.nodes)
        if (n.siteId?.trim() == site &&
            plan.nodes.where((node) => node.name == n.name).length == 1)
          n.name,
    };
    var internal = 0, boundary = 0;
    for (final link in plan.links) {
      final a = names.contains(link.a), b = names.contains(link.b);
      if (a && b) internal++;
      if (a != b) boundary++;
    }
    return (
      names: Set.unmodifiable(names),
      internal: internal,
      boundary: boundary,
    );
  }
}
