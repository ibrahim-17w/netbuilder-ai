import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'labs/unplugged_link_exercise.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';
import 'topology_scope.dart';

typedef DepartmentEndpoint = ({
  String name,
  List<String> addresses,
  bool dhcp,
  String? derivedGateway,
});

class DepartmentHandout {
  final NetworkIntent plan;
  const DepartmentHandout(this.plan);

  List<String> get departments => TopologyScopeIndex(plan).sites;

  ({List<DepartmentEndpoint> endpoints, List<String> uplinks})? read(
    String site,
  ) {
    final index = TopologyScopeIndex(plan);
    if (!index.sites.contains(site)) return null;
    final members = index.matching((site: site, vlan: null))!;
    final counts = <String, int>{};
    final types = <String, String>{};
    for (final node in plan.nodes) {
      counts.update(node.name, (old) => old + 1, ifAbsent: () => 1);
      types[node.name] = node.type.trim().toLowerCase();
    }
    bool unique(String name) => counts[name] == 1;
    bool networkNode(String name) =>
        const {'switch', 'router', 'firewall'}.contains(types[name]);
    final wiring = UnpluggedLinkExercise(plan);
    final neighbors =
        <String, List<({String at, String other, String port})>>{};
    final ports = <(String, String), List<InterfaceConfig>>{};
    final addresses = <String, List<InterfaceAddr>>{};
    for (final row in plan.addressing) {
      (addresses[row.node] ??= []).add(row);
    }
    for (final row in plan.interfaces) {
      (ports[(row.device, ptPortName(row.iface))] ??= []).add(row);
    }
    for (final link in wiring.cables) {
      if (!unique(link.a) || !unique(link.b)) continue;
      (neighbors[link.a] ??= []).add((
        at: ptPortName(link.aIf),
        other: link.b,
        port: ptPortName(link.bIf),
      ));
      (neighbors[link.b] ??= []).add((
        at: ptPortName(link.bIf),
        other: link.a,
        port: ptPortName(link.aIf),
      ));
    }

    // Only prove an untagged link or one untagged local switch hop. Do not
    // first-match a router across a trunk, ambiguous switch VLAN, or transit.
    void gatewayOn(
      String router,
      String port,
      String cidr,
      Set<(String, String, String)> seen,
    ) {
      if (types[router] != 'router') return;
      final host = NetworkTools.subnet(cidr);
      for (final row in addresses[router] ?? const <InterfaceAddr>[]) {
        if (ptPortName(row.iface) != port) continue;
        final gateway = NetworkTools.parseCidr(row.ipCidr);
        if (host == null || gateway == null || gateway.$2 != host.prefix) {
          continue;
        }
        final ip = NetworkTools.intToIp(gateway.$1);
        if (NetworkTools.checkGateway(hostCidr: cidr, gateway: ip)['ok'] ==
            true) {
          seen.add((router, port, ip));
        }
      }
    }

    bool simplePort(String node, String port) {
      if (port.isEmpty || port.contains('.')) return false;
      final rows = ports[(node, port)] ?? const <InterfaceConfig>[];
      if (rows.length > 1) return false;
      return rows.every(
        (p) =>
            p.shutdown != true &&
            p.channelGroup == null &&
            (p.mode == null || p.mode == 'access') &&
            p.nativeVlan == null &&
            p.trunkAllowedVlans.isEmpty &&
            p.standbyGroup == null &&
            p.standbyVirtualIp == null,
      );
    }

    int vlan(String node, String port) =>
        ports[(node, port)]?.firstOrNull?.accessVlan ?? 1;

    String? deriveGateway(String node, String cidr) {
      final candidates = <(String, String, String)>{};
      final source = (addresses[node] ?? const <InterfaceAddr>[])
          .where((row) => row.ipCidr == cidr)
          .toList();
      if (source.length != 1) return null;
      final sourcePort = ptPortName(source.single.iface);
      final edges = (neighbors[node] ?? [])
          .where((e) => e.at == sourcePort)
          .toList();
      if (edges.length != 1 || !simplePort(node, sourcePort)) return null;
      final edge = edges.single;
      if (!simplePort(edge.other, edge.port)) return null;
      gatewayOn(edge.other, edge.port, cidr, candidates);
      if (types[edge.other] == 'switch' && members.contains(edge.other)) {
        for (final next in neighbors[edge.other] ?? []) {
          if (next.at == edge.port ||
              !simplePort(edge.other, next.at) ||
              !simplePort(next.other, next.port) ||
              vlan(edge.other, edge.port) != vlan(edge.other, next.at)) {
            continue;
          }
          gatewayOn(next.other, next.port, cidr, candidates);
        }
      }
      return candidates.length == 1 ? candidates.single.$3 : null;
    }

    final endpoints = <DepartmentEndpoint>[];
    for (final node in plan.nodes) {
      if (!members.contains(node.name) ||
          !unique(node.name) ||
          networkNode(node.name)) {
        continue;
      }
      final addressing = node.serviceRules['addressing'];
      final dhcp = addressing is Map && addressing['mode'] == 'dhcp';
      final ips = {
        if (!dhcp)
          for (final row in addresses[node.name] ?? const <InterfaceAddr>[])
            if (NetworkTools.parseCidr(row.ipCidr) != null &&
                !row.ipCidr.startsWith('0.0.0.0/'))
              row.ipCidr,
      }.toList();
      final derived = !dhcp && ips.length == 1
          ? deriveGateway(node.name, ips.single)
          : null;
      endpoints.add((
        name: node.name,
        addresses: ips,
        dhcp: dhcp,
        derivedGateway: derived == '0.0.0.0' ? null : derived,
      ));
    }
    final uplinks = <String>[];
    for (final cable in wiring.cables) {
      if (!networkNode(cable.a) ||
          !networkNode(cable.b) ||
          !unique(cable.a) ||
          !unique(cable.b)) {
        continue;
      }
      final left = members.contains(cable.a);
      final right = members.contains(cable.b);
      if (!left && !right) continue;
      final a = left ? '${cable.a} ${cable.aIf}' : '…';
      final b = right ? '${cable.b} ${cable.bIf}' : '…';
      uplinks.add('$a ↔ $b');
    }
    return (endpoints: endpoints, uplinks: uplinks);
  }
}
