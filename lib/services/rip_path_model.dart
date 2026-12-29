import '../models/network_intent.dart';
import 'network_tools.dart';
import 'protocol_state.dart';

/// IOS RIP network statements select the classful major network. RIPv2
/// advertises each selected connected subnet with its actual subnet mask.
String? ripMajorNetwork(String value) {
  final text = value.trim().replaceFirst(
    RegExp(r'^network\s+', caseSensitive: false),
    '',
  );
  final ip = NetworkTools.ipToInt(text.split('/').first);
  if (ip == null) return null;
  final first = ip >> 24;
  if (first == 0 || first == 127 || first >= 224) return null;
  final mask = first < 128
      ? 0xff000000
      : first < 192
      ? 0xffff0000
      : 0xffffff00;
  return NetworkTools.intToIp(ip & mask);
}

/// Verify a selected path in a generated RIPv2 lab, not an IOS routing table.
/// Unmodeled redistribution, policy, metrics, timers and paths stay unknown.
String? ripPathGap({
  required NetworkIntent plan,
  required List<String> routers,
  required List<NetLink> path,
  required String sourceCidr,
  required String targetCidr,
}) {
  if (routers.length < 2) return 'No multi-router RIPv2 path.';
  if (routers.length > 16) {
    return 'The path exceeds 15 RIP router hops. A shorter alternative was not established.';
  }
  final off = poweredOffByNote(plan).map((s) => s.toLowerCase()).toSet();
  final configs = <String, Set<String>?>{};
  for (final router in routers) {
    final node = plan.nodes
        .where((n) => n.name.toLowerCase() == router.toLowerCase())
        .singleOrNull;
    if (node?.type.toLowerCase() != 'router') {
      return 'RIPv2 is not verified on this device type ($router).';
    }
    final typed = plan.routingInstances
        .where((r) => r.device.toLowerCase() == router.toLowerCase())
        .toList();
    if (typed.length > 1 ||
        typed.any(
          (r) =>
              r.protocol.trim().toLowerCase() != 'rip' ||
              r.staticRoutes.isNotEmpty ||
              r.neighbors.isNotEmpty,
        )) {
      return 'The route source on $router is mixed or ambiguous.';
    }
    if (typed.isEmpty && plan.routing.trim().toLowerCase() != 'rip') {
      return 'RIPv2 is not explicitly configured on $router.';
    }
    final statements = typed.firstOrNull?.networks ?? const <String>[];
    final major = statements.map(ripMajorNetwork).toSet();
    if (major.contains(null)) {
      return 'A RIP network statement on $router is not supported.';
    }
    configs[router.toLowerCase()] = statements.isEmpty
        ? null
        : major.nonNulls.toSet();
  }
  bool advertises(String router, String cidr) {
    final major = ripMajorNetwork(cidr);
    final enabled = configs[router.toLowerCase()];
    return major != null && (enabled == null || enabled.contains(major));
  }

  bool active(String node, String iface) =>
      !off.contains(node.toLowerCase()) &&
      plan.interfaceConfigFor(node, iface)?.shutdown != true;
  final addrs = <String, List<InterfaceAddr>>{};
  for (final a in plan.addressing) {
    addrs.putIfAbsent(a.node.toLowerCase(), () => []).add(a);
  }
  List<InterfaceAddr> on(String node) => addrs[node.toLowerCase()] ?? const [];
  InterfaceAddr? address(String node, String iface) => on(node)
      .where(
        (a) => NetworkIntent.ifaceKey(a.iface) == NetworkIntent.ifaceKey(iface),
      )
      .singleOrNull;
  for (var i = 1; i < routers.length; i++) {
    final left = routers[i - 1].toLowerCase(), right = routers[i].toLowerCase();
    final link = path
        .where(
          (l) =>
              l.a.toLowerCase() == left && l.b.toLowerCase() == right ||
              l.a.toLowerCase() == right && l.b.toLowerCase() == left,
        )
        .singleOrNull;
    if (link == null || link.aIf.isEmpty || link.bIf.isEmpty) {
      return 'A unique direct RIPv2 transit between $left and $right was not verified.';
    }
    final a = address(link.a, link.aIf), b = address(link.b, link.bIf);
    if (a == null ||
        b == null ||
        !active(link.a, link.aIf) ||
        !active(link.b, link.bIf) ||
        !NetworkTools.sameSubnet(a.ipCidr, b.ipCidr) ||
        !advertises(link.a, a.ipCidr) ||
        !advertises(link.b, b.ipCidr)) {
      return 'The $left ↔ $right RIPv2 transit was not verified. Check link settings and RIP networks; other routes may exist.';
    }
  }
  for (final endpoint in [
    (routers.last, targetCidr, 'target'),
    (routers.first, sourceCidr, 'return'),
  ]) {
    final lan = on(endpoint.$1)
        .where(
          (a) =>
              NetworkTools.sameSubnet(a.ipCidr, endpoint.$2) &&
              active(a.node, a.iface),
        )
        .singleOrNull;
    if (lan == null || !advertises(endpoint.$1, lan.ipCidr)) {
      return 'The ${endpoint.$3} LAN ${endpoint.$2} is not proved to be advertised by ${endpoint.$1}.';
    }
  }
  return null;
}
