import '../models/network_intent.dart';
import 'network_tools.dart';
import 'offline_project_checks.dart';
import 'packet_tracer/catalog.dart';
import 'project_checks.dart';

typedef LocalCheckRepair = ({
  NetworkIntent plan,
  String device,
  String port,
  String before,
  String after,
  List<String> evidence,
});

abstract final class OfflineCheckRepair {
  static LocalCheckRepair? propose(
    NetworkIntent plan,
    List<ProjectCheck> checks,
    ProjectCheck check,
    String intendedCidr,
  ) {
    if (!check.isPing ||
        !check.allow ||
        OfflineProjectChecks.evaluate(check, plan) !=
            ModeledCheckOutcome.differs ||
        plan.accessLists.isNotEmpty ||
        plan.natRules.isNotEmpty ||
        plan.security.extendedAcl ||
        plan.security.portSecurity ||
        plan.security.dhcpSnooping ||
        plan.security.ipsecVpn ||
        plan.nodes.any((n) => n.type == 'firewall') ||
        plan.interfaces.any(
          (i) =>
              i.aclIn != null ||
              i.aclOut != null ||
              i.accessVlan != null ||
              i.mode == 'trunk',
        ) ||
        plan.vlans.isNotEmpty) {
      return null;
    }

    final intended = NetworkTools.parseCidr(intendedCidr.trim());
    if (intended == null) return null;
    final (base, prefix) = intended;
    if (prefix < 1 || prefix > 30) return null;
    final mask = (0xffffffff << (32 - prefix)) & 0xffffffff;
    if (base & mask != base) return null;

    final endpoints = plan.nodes
        .where((n) => n.name == check.source || n.name == check.destination)
        .toList();
    if (endpoints.length != 2 ||
        endpoints.any((n) => !{'pc', 'laptop', 'server'}.contains(n.type))) {
      return null;
    }
    final touched = plan.links
        .where(
          (l) =>
              [check.source, check.destination].contains(l.a) ||
              [check.source, check.destination].contains(l.b),
        )
        .toList();
    if (touched.length != 1) return null;
    final cable = touched.single;
    if (!cable.exactPorts ||
        cable.isSerial ||
        !{cable.a, cable.b}.containsAll([check.source, check.destination])) {
      return null;
    }
    final addresses = plan.addressing
        .where((a) => a.node == check.source || a.node == check.destination)
        .toList();
    if (addresses.length != 2) return null;
    final edited = addresses
        .where(
          (a) =>
              a.node == check.source &&
              ptPortName(a.iface) ==
                  ptPortName(cable.a == a.node ? cable.aIf : cable.bIf),
        )
        .firstOrNull;
    final peer = addresses
        .where(
          (a) =>
              a.node == check.destination &&
              ptPortName(a.iface) ==
                  ptPortName(cable.a == a.node ? cable.aIf : cable.bIf),
        )
        .firstOrNull;
    if (edited == null || peer == null) return null;
    final from = NetworkTools.parseCidr(edited.ipCidr);
    final to = NetworkTools.parseCidr(peer.ipCidr);
    if (from == null ||
        to == null ||
        from.$2 == prefix ||
        to.$2 != prefix ||
        from.$1 == to.$1 ||
        (from.$1 & mask) != base ||
        (to.$1 & mask) != base ||
        [
          from.$1,
          to.$1,
        ].any((ip) => ip == base || ip == (base | (0xffffffff ^ mask)))) {
      return null;
    }
    final after = '${NetworkTools.intToIp(from.$1)}/$prefix';
    final candidate = plan.copyWith(
      addressing: [
        for (final row in plan.addressing)
          if (identical(row, edited))
            InterfaceAddr(
              node: row.node,
              iface: row.iface,
              ipCidr: after,
              ip6Cidr: row.ip6Cidr,
            )
          else
            row,
      ],
    );
    if (OfflineProjectChecks.evaluate(check, candidate) !=
        ModeledCheckOutcome.matches) {
      return null;
    }
    final evidence = <String>[];
    for (final row in checks) {
      final before = OfflineProjectChecks.evaluate(row, plan);
      final after = OfflineProjectChecks.evaluate(row, candidate);
      evidence.add('${row.label}: ${before.name} → ${after.name}');
      if ((before == ModeledCheckOutcome.matches && before != after) ||
          (!row.allow && before != after)) {
        return null;
      }
    }
    return (
      plan: candidate,
      device: edited.node,
      port: edited.iface,
      before: edited.ipCidr,
      after: after,
      evidence: List.unmodifiable(evidence),
    );
  }
}
