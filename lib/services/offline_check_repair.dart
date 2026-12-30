import 'dart:isolate';
import '../models/network_intent.dart';
import 'modeled_check_details.dart';
import 'network_tools.dart';
import 'protocol_state.dart';
import 'topology_reasoner.dart';
import '../models/typed_plan_config.dart';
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
  static Future<LocalCheckRepair?> batch(
    NetworkIntent original,
    List<ProjectCheck> checks,
  ) => Isolate.run(() => repairAll(original, checks));

  static LocalCheckRepair? repairAll(
    NetworkIntent original,
    List<ProjectCheck> checks,
  ) {
    var draft = original;
    final steps = <LocalCheckRepair>[];
    final evaluate = OfflineProjectChecks.evaluate;
    for (var round = 0; round < checks.length; round++) {
      final before = draft;
      for (final check in checks) {
        if (evaluate(check, draft) != ModeledCheckOutcome.differs) continue;
        final options = alternatives(draft, checks, check);
        if (options.isEmpty) continue;
        int score(LocalCheckRepair option) => checks
            .where(
              (row) =>
                  evaluate(row, option.plan) == ModeledCheckOutcome.matches,
            )
            .length;
        final best = options.reduce((a, b) => score(b) > score(a) ? b : a);
        steps.add(best);
        draft = best.plan;
      }
      if (identical(before, draft)) break;
    }
    if (steps.isEmpty) return null;
    return (
      plan: draft,
      device: steps.map((e) => e.device).toSet().join(', '),
      port: '',
      before: steps
          .map((e) => '${e.device} ${e.port} · ${e.before}')
          .join('\n'),
      after: steps.map((e) => '${e.device} ${e.port} · ${e.after}').join('\n'),
      evidence: [
        for (final row in checks)
          '${row.label} · ${evaluate(row, original).name} → ${evaluate(row, draft).name}',
      ],
    );
  }

  static LocalCheckRepair? _named(
    NetworkIntent p,
    List<ProjectCheck> checks,
    ProjectCheck row,
  ) {
    final evaluate = OfflineProjectChecks.evaluate;
    if (evaluate(row, p) != ModeledCheckOutcome.differs) return null;
    final device = row.source;
    final port = ptPortName(
      row.kind == modeledAdminCheck ? row.destination : row.expectedPort,
    );
    if (port.isEmpty) return null;
    late NetworkIntent next;
    late String before, after;
    if (row.kind == modeledAdminCheck) {
      final matches = p.interfaces.where(
        (i) => i.device == device && ptPortName(i.iface) == port,
      );
      if (matches.length != 1 || matches.single.channelGroup != null) {
        return null;
      }
      next = p.copyWith(
        interfaces: [
          for (final i in p.interfaces)
            identical(i, matches.single) ? i.copyWith(shutdown: !row.allow) : i,
        ],
      );
      before = row.allow ? 'shutdown' : 'no shutdown';
      after = row.allow ? 'no shutdown' : 'shutdown';
    } else {
      final table = p.routingInstanceFor(device);
      if (table == null ||
          table.protocol != 'static' ||
          p.accessLists.isNotEmpty ||
          p.natRules.isNotEmpty ||
          p.security.extendedAcl ||
          table.staticRoutes.any(
            (r) => r.prefix == row.destination && r.prefixLength == 32,
          )) {
        return null;
      }
      final links = p.links.where(
        (l) =>
            l.exactPorts &&
            ((l.a == device && ptPortName(l.aIf) == port) ||
                (l.b == device && ptPortName(l.bIf) == port)),
      );
      if (links.length != 1) return null;
      final l = links.single;
      final peer = l.a == device ? l.b : l.a;
      final peerPort = ptPortName(l.a == device ? l.bIf : l.aIf);
      if (!p.nodes.any((n) => n.name == peer && n.type == 'router') ||
          p.interfaces.any(
            (i) =>
                i.device == peer &&
                ptPortName(i.iface) == peerPort &&
                i.shutdown == true,
          )) {
        return null;
      }
      final hops = p.addressing.where(
        (a) => a.node == peer && ptPortName(a.iface) == peerPort,
      );
      if (hops.length != 1 ||
          !p.addressing.any(
            (a) =>
                a.node == peer &&
                NetworkTools.contains(a.ipCidr, row.destination),
          )) {
        return null;
      }
      final ip = hops.single.ipCidr.split('/').first;
      if (!p.addressing.any(
        (a) =>
            a.node == device &&
            ptPortName(a.iface) == port &&
            NetworkTools.contains(a.ipCidr, ip),
      )) {
        return null;
      }
      final route = StaticRouteConfig(
        prefix: row.destination,
        prefixLength: 32,
        nextHop: ip,
      );
      next = p.copyWith(
        routingInstances: [
          for (final instance in p.routingInstances)
            identical(instance, table)
                ? table.copyWith(staticRoutes: [...table.staticRoutes, route])
                : instance,
        ],
      );
      before = '${row.destination}/32';
      after = 'ip route ${row.destination} 255.255.255.255 $ip';
    }
    if (evaluate(row, next) != ModeledCheckOutcome.matches) return null;
    final evidence = <String>[];
    for (final c in checks) {
      final a = evaluate(c, p), b = evaluate(c, next);
      if (a != b &&
          (a == ModeledCheckOutcome.matches || !c.allow && c.isPing)) {
        return null;
      }
      evidence.add('${c.label} · ${a.name} → ${b.name}');
    }
    return (
      plan: next,
      device: device,
      port: port,
      before: before,
      after: after,
      evidence: evidence,
    );
  }

  static List<LocalCheckRepair> alternatives(
    NetworkIntent plan,
    List<ProjectCheck> checks,
    ProjectCheck check, {
    int? vlan,
  }) {
    if (check.isNamed) {
      final option = _named(plan, checks, check);
      return [?option];
    }
    if (vlan == null) {
      int? endpoint(String name) {
        final links = plan.links.where(
          (l) => l.exactPorts && (l.a == name || l.b == name),
        );
        if (links.length != 1) return null;
        final l = links.single;
        final ports = plan.interfaces.where(
          (i) =>
              i.mode == 'access' &&
              i.device == (l.a == name ? l.b : l.a) &&
              ptPortName(i.iface) == ptPortName(l.a == name ? l.bIf : l.aIf),
        );
        return ports.length == 1 ? ports.single.accessVlan : null;
      }

      final a = endpoint(check.source), b = endpoint(check.destination);
      if (a != null && a == b)
        return alternatives(plan, checks, check, vlan: a);
    }
    var budget = 96;
    final seen = <String>{plan.buildRevision};
    List<LocalCheckRepair> search(NetworkIntent plan, int depth) {
      if (!check.isPing ||
          !check.allow ||
          OfflineProjectChecks.evaluate(check, plan) !=
              ModeledCheckOutcome.differs) {
        return [];
      }
      final trace = TopologyReasoner.explain(
        plan: plan,
        from: check.source,
        to: check.destination,
        target: '',
      );
      if (trace.ladder.any((s) => s.check == 'ACL' && s.blocked)) return [];
      final result = <LocalCheckRepair>[];
      final pending = <LocalCheckRepair>[];
      void assess(
        NetworkIntent candidate,
        String device,
        String port,
        String before,
        String after,
      ) {
        if (budget <= 0 || !seen.add(candidate.buildRevision)) return;
        budget--;
        if (OfflineProjectChecks.evaluate(check, candidate) !=
            ModeledCheckOutcome.matches) {
          if (depth < 5) {
            pending.add((
              plan: candidate,
              device: device,
              port: port,
              before: before,
              after: after,
              evidence: const [],
            ));
          }
          return;
        }
        final evidence = <String>[];
        for (final row in checks) {
          final a = OfflineProjectChecks.evaluate(row, plan),
              b = OfflineProjectChecks.evaluate(row, candidate);
          if (a != b && (!row.allow || a == ModeledCheckOutcome.matches)) {
            return;
          }
          evidence.add('${row.label} · ${a.name} → ${b.name}');
        }
        result.add((
          plan: candidate,
          device: device,
          port: port,
          before: before,
          after: after,
          evidence: evidence,
        ));
      }

      void attempt(
        InterfaceConfig old,
        InterfaceConfig replacement,
        String before,
        String after,
      ) {
        final candidate = plan.copyWith(
          interfaces: [
            for (final i in plan.interfaces)
              identical(i, old) ? replacement : i,
          ],
        );
        assess(candidate, old.device, old.iface, before, after);
      }

      for (final step in trace.ladder) {
        final route = step.missingRoute;
        if (route == null ||
            step.atDevice == null ||
            plan.accessLists.isNotEmpty ||
            plan.natRules.isNotEmpty ||
            plan.security.extendedAcl) {
          continue;
        }
        final table = plan.routingInstanceFor(step.atDevice!);
        if (table == null ||
            table.protocol != 'static' ||
            table.staticRoutes.any(
              (r) =>
                  r.prefix == route.prefix &&
                  r.prefixLength == route.prefixLength,
            )) {
          continue;
        }
        final next = plan.copyWith(
          routingInstances: [
            for (final instance in plan.routingInstances)
              if (identical(instance, table))
                instance.copyWith(
                  staticRoutes: [...instance.staticRoutes, route],
                )
              else
                instance,
          ],
        );
        assess(
          next,
          table.device,
          '${route.prefix}/${route.prefixLength}',
          'missing route',
          'via ${route.nextHop}',
        );
      }
      for (final link in plan.links) {
        if (!link.exactPorts ||
            !trace.hopEdges.any(
              (e) => {link.a, link.b}.containsAll([e.from, e.to]),
            )) {
          continue;
        }
        final left = plan.routingInstanceFor(link.a),
            right = plan.routingInstanceFor(link.b);
        if (left == null ||
            right == null ||
            left.protocol != 'ospf' ||
            right.protocol != 'ospf') {
          continue;
        }
        final a = modeledOspfArea(plan, link.a, link.aIf),
            b = modeledOspfArea(plan, link.b, link.bIf);
        if (a == null || b == null || a == b) continue;
        for (final (table, port, old, area) in [
          (left, link.aIf, a, b),
          (right, link.bIf, b, a),
        ]) {
          final areas = {...table.ospfInterfaceAreas}
            ..removeWhere(
              (k, _) =>
                  NetworkIntent.ifaceKey(k) == NetworkIntent.ifaceKey(port),
            );
          areas[port] = area;
          final next = plan.copyWith(
            routingInstances: [
              for (final t in plan.routingInstances)
                t == table ? t.copyWith(ospfInterfaceAreas: areas) : t,
            ],
          );
          assess(next, table.device, port, 'OSPF area $old', 'OSPF area $area');
        }
      }
      for (final i in plan.interfaces) {
        final link = plan.links
            .where(
              (l) =>
                  (l.a == i.device &&
                      ptPortName(l.aIf) == ptPortName(i.iface)) ||
                  (l.b == i.device && ptPortName(l.bIf) == ptPortName(i.iface)),
            )
            .firstOrNull;
        if (link == null || !link.exactPorts || i.channelGroup != null) {
          continue;
        }
        final pair = {link.a, link.b};
        if (!trace.hopEdges.any((e) => pair.containsAll([e.from, e.to])) &&
            !pair.contains(check.source) &&
            !pair.contains(check.destination)) {
          continue;
        }
        if (i.shutdown == true) {
          attempt(i, i.copyWith(shutdown: false), 'shutdown', 'no shutdown');
        }
        if (vlan == null || !plan.vlans.contains(vlan)) continue;
        if (i.mode == 'access' &&
            i.accessVlan != vlan &&
            (pair.contains(check.source) || pair.contains(check.destination))) {
          attempt(
            i,
            i.copyWith(accessVlan: vlan),
            'VLAN ${i.accessVlan ?? 1}',
            'VLAN $vlan',
          );
        }
        if (i.mode == 'trunk' &&
            i.trunkAllowedVlans.isNotEmpty &&
            !i.trunkAllowedVlans.contains(vlan)) {
          attempt(
            i,
            i.copyWith(trunkAllowedVlans: [...i.trunkAllowedVlans, vlan]),
            'trunk ${i.trunkAllowedVlans.join(",")}',
            'add VLAN $vlan',
          );
        }
      }
      if (result.isEmpty) {
        for (final part in pending) {
          if (budget <= 0) break;
          for (final rest in search(part.plan, depth + 1)) {
            final proof = <String>[];
            var safe = true;
            for (final row in checks) {
              final start = OfflineProjectChecks.evaluate(row, plan);
              final end = OfflineProjectChecks.evaluate(row, rest.plan);
              if (start != end &&
                  (!row.allow || start == ModeledCheckOutcome.matches)) {
                safe = false;
              }
              proof.add('${row.label} · ${start.name} → ${end.name}');
            }
            if (safe) {
              result.add((
                plan: rest.plan,
                device: '${part.device} → ${rest.device}',
                port: '${part.port} → ${rest.port}',
                before: '${part.before}\n${rest.before}',
                after: '${part.after}\n${rest.after}',
                evidence: proof,
              ));
            }
          }
          if (result.isNotEmpty) break;
        }
      }
      return result;
    }

    return search(plan, 0);
  }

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
