import '../models/network_intent.dart';
import 'packet_tracer/catalog.dart';

class TopologyDependencyEdits {
  static const _refs = ['aaaRouter', 'aaaServer', 'vpnPeerA', 'vpnPeerB'];

  static NetworkIntent remove(NetworkIntent plan, Set<String> names) {
    bool keep(String name) => !names.contains(name);
    final security = plan.security.toJson();
    for (final key in _refs) {
      if (names.contains(security[key])) security.remove(key);
    }
    return plan.copyWith(
      nodes: plan.nodes.where((item) => keep(item.name)).toList(),
      links: plan.links.where((item) => keep(item.a) && keep(item.b)).toList(),
      addressing: plan.addressing.where((item) => keep(item.node)).toList(),
      layout: {...plan.layout}..removeWhere((key, _) => !keep(key)),
      interfaces: plan.interfaces.where((item) => keep(item.device)).toList(),
      routingInstances: plan.routingInstances
          .where((item) => keep(item.device))
          .toList(),
      accessLists: plan.accessLists.where((item) => keep(item.device)).toList(),
      natRules: plan.natRules.where((item) => keep(item.device)).toList(),
      wirelessProfiles: plan.wirelessProfiles
          .where((item) => keep(item.device))
          .toList(),
      security: SecurityIntent.fromJson(security),
    );
  }

  static Map<String, int> removalSummary(
    NetworkIntent before,
    NetworkIntent after,
  ) {
    final a = before.security.toJson(), b = after.security.toJson();
    return {
      'Cables': before.links.length - after.links.length,
      'Address entries': before.addressing.length - after.addressing.length,
      'Interface settings': before.interfaces.length - after.interfaces.length,
      'Routing instances':
          before.routingInstances.length - after.routingInstances.length,
      'Access lists': before.accessLists.length - after.accessLists.length,
      'NAT rules': before.natRules.length - after.natRules.length,
      'Wireless profiles':
          before.wirelessProfiles.length - after.wirelessProfiles.length,
      'Security references': _refs.where((key) => a[key] != b[key]).length,
    }..removeWhere((_, count) => count == 0);
  }

  static Set<String> incompatiblePorts(
    NetworkIntent plan,
    String device,
    PtHardwareVariant proposed,
  ) {
    final ports = {
      for (final port in proposed.ports)
        if (!port.inferred) ptPortName(port.name),
    };
    final wired = <String>{
      for (final link in plan.wiredLinks)
        if (link.a == device) link.aIf else if (link.b == device) link.bIf,
    };
    final configured = <String>{
      for (final row in plan.addressing)
        if (row.node == device) row.iface,
      for (final row in plan.interfaces)
        if (row.device == device) row.iface,
    };
    return {
      for (final port in wired)
        if (port.trim().isEmpty)
          'Unassigned cable endpoint'
        else if (!ports.contains(ptPortName(port)))
          port,
      for (final port in configured)
        if (port.isNotEmpty &&
            !RegExp(
              r'^(?:vl(?:an)?|lo(?:opback)?|po(?:rtchannel)?)[0-9]+',
              caseSensitive: false,
            ).hasMatch(port) &&
            !ports.contains(ptPortName(port.split('.').first)))
          port,
    };
  }
}
