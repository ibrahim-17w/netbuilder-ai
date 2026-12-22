import '../models/network_intent.dart';
import 'ipv6_tools.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';
import 'packet_tracer/hardware_check.dart';

enum ReferenceProblem {
  duplicateDevice,
  missingDevice,
  ambiguousDevice,
  deviceSpelling,
  absentInterface,
}

typedef PlanReferenceFinding = ({
  ReferenceProblem problem,
  String field,
  String value,
  List<int> deviceRows,
  String? focusDevice,
  String? focusPort,
});

/// Local, evidence-based references only. Never materializes, renames, or
/// deletes an endpoint, and never inspects arbitrary service rule values.
abstract final class PlanReferenceReview {
  static final _logical = RegExp(
    r'^(?:vl(?:an)?|lo(?:opback)?|po(?:rtchannel)?|tunnel|bdi|null|dialer|virtualtemplate|bundleether)[0-9]+$',
    caseSensitive: false,
  );
  static const _security = ['aaaRouter', 'aaaServer', 'vpnPeerA', 'vpnPeerB'];

  static List<PlanReferenceFinding> inspect(
    NetworkIntent plan, {
    bool packetTracerHardware = true,
  }) {
    final rows = <String, List<int>>{};
    String key(String name) => name.trim().toLowerCase();
    for (var i = 0; i < plan.nodes.length; i++) {
      (rows[key(plan.nodes[i].name)] ??= []).add(i);
    }
    final findings = <PlanReferenceFinding>[];
    final variants = <int, List<PtHardwareVariant>>{};
    void add(
      ReferenceProblem problem,
      String field,
      String value,
      List<int> candidates, {
      String? focusDevice,
      String? focusPort,
    }) => findings.add((
      problem: problem,
      field: field,
      value: value,
      deviceRows: List.unmodifiable(candidates),
      focusDevice: focusDevice,
      focusPort: focusPort,
    ));
    for (final group in rows.values.where((group) => group.length > 1)) {
      add(
        ReferenceProblem.duplicateDevice,
        'nodes.name',
        group.map((i) => plan.nodes[i].name).join(' / '),
        group,
      );
    }

    int? owner(String name, String field, {String? editDevice}) {
      final candidates = rows[key(name)] ?? const [];
      if (candidates.isEmpty) {
        add(
          ReferenceProblem.missingDevice,
          field,
          name,
          candidates,
          focusDevice: editDevice,
        );
      } else if (candidates.length > 1) {
        add(
          ReferenceProblem.ambiguousDevice,
          field,
          name,
          candidates,
          focusDevice: editDevice,
        );
      } else {
        final actual = plan.nodes[candidates.single].name;
        if (actual != name) {
          add(
            ReferenceProblem.deviceSpelling,
            field,
            name,
            candidates,
            focusDevice: editDevice ?? actual,
          );
        }
        return candidates.single;
      }
      return null;
    }

    void port(String name, String iface, String field, {bool wire = false}) {
      final id = owner(name, field);
      if (id == null || !packetTracerHardware) return;
      final normalized = ptPortName(iface);
      final base = wire ? normalized : normalized.split('.').first;
      if (!wire && _logical.hasMatch(base)) return;
      if (base.isEmpty) return; // An unspecified port is not an orphan.
      final models = variants.putIfAbsent(
        id,
        () => PtHardwareCheck.variantsForNode(plan.nodes[id]),
      );
      if (models.isEmpty ||
          models.any(
            (v) => v.ports.isEmpty || v.ports.any((p) => p.inferred),
          )) {
        return; // Catalog does not prove absence.
      }
      if (models.every(
        (v) => v.ports.every((p) => ptPortName(p.name) != base),
      )) {
        add(
          ReferenceProblem.absentInterface,
          field,
          '$name / $iface',
          [id],
          focusDevice: plan.nodes[id].name,
          focusPort: iface,
        );
      }
    }

    for (var i = 0; i < plan.links.length; i++) {
      final row = plan.links[i];
      port(row.a, row.aIf, 'links[$i].a/aIf', wire: true);
      port(row.b, row.bIf, 'links[$i].b/bIf', wire: true);
    }
    for (var i = 0; i < plan.addressing.length; i++) {
      final row = plan.addressing[i];
      port(row.node, row.iface, 'addressing[$i].node/iface');
    }
    for (var i = 0; i < plan.interfaces.length; i++) {
      final row = plan.interfaces[i];
      port(row.device, row.iface, 'interfaces[$i].device/iface');
    }
    for (var i = 0; i < plan.natRules.length; i++) {
      final row = plan.natRules[i];
      final iface = row.overloadInterface;
      if (iface != null && iface.isNotEmpty) {
        port(row.device, iface, 'natRules[$i].overloadInterface');
      } else {
        owner(row.device, 'natRules[$i].device');
      }
    }
    for (var i = 0; i < plan.routingInstances.length; i++) {
      owner(plan.routingInstances[i].device, 'routingInstances[$i].device');
    }
    for (var i = 0; i < plan.accessLists.length; i++) {
      owner(plan.accessLists[i].device, 'accessLists[$i].device');
    }
    for (var i = 0; i < plan.wirelessProfiles.length; i++) {
      owner(plan.wirelessProfiles[i].device, 'wirelessProfiles[$i].device');
    }
    final security = plan.security.toJson();
    for (final ref in _security) {
      final value = security[ref];
      if (value is String && value.trim().isNotEmpty) {
        owner(value, 'security.$ref');
      }
    }
    // The plan supports a named device in this particular DHCP DNS field.
    // Legitimate literal addresses or external names are not orphan owners.
    for (var i = 0; i < plan.nodes.length; i++) {
      final node = plan.nodes[i];
      final dhcp = node.serviceRules['dhcp'];
      final pools = dhcp is Map ? dhcp['pools'] : null;
      if (pools is! List) continue;
      for (var j = 0; j < pools.length; j++) {
        final pool = pools[j];
        final ref = pool is Map ? pool['dnsServer'] : null;
        if (ref is! String || ref.trim().isEmpty) continue;
        final clean = ref.trim();
        if (NetworkTools.ipToInt(clean) != null ||
            (clean.contains(':') && Ipv6Tools.parse(clean) != null) ||
            clean.contains('.')) {
          continue;
        }
        owner(
          ref,
          'nodes[$i].serviceRules.dhcp.pools[$j].dnsServer',
          editDevice: rows[key(node.name)]!.length == 1 ? node.name : null,
        );
      }
    }
    return List.unmodifiable(findings);
  }
}
