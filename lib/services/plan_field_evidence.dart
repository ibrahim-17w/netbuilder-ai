import '../models/network_intent.dart';

/// A bounded structural comparison for local modeled results. It intentionally
/// excludes free-text notes, service configuration, and credentials.
class PlanFieldEvidence {
  static Map<String, String> capture(NetworkIntent plan) {
    final collected = <String, List<String>>{};
    var tooLarge = false;
    void add(String key, String value) {
      if ((collected.length >= 160 && !collected.containsKey(key)) ||
          key.length > 120 ||
          value.length > 240) {
        tooLarge = true;
        return;
      }
      (collected[key] ??= []).add(value);
    }

    for (final n in plan.nodes) {
      add(
        'Device or hardware: ${n.name}',
        '${n.type} ${n.model} ${n.variantKey} ${([...n.modules]..sort()).join(",")}',
      );
    }
    for (final a in plan.addressing) {
      add(
        'IP address or prefix: ${a.node} ${a.iface}',
        '${a.ipCidr} ${a.ip6Cidr}',
      );
    }
    for (final l in plan.links) {
      add(
        'Cable or ports: ${l.a} ${l.aIf} - ${l.b} ${l.bIf}',
        '${l.cable} ${l.dce}',
      );
    }
    for (final i in plan.interfaces) {
      add(
        'Interface state or VLAN: ${i.device} ${i.iface}',
        '${i.shutdown} ${i.mode} ${i.accessVlan} ${i.nativeVlan} ${([...i.trunkAllowedVlans]..sort())}',
      );
    }
    for (final r in plan.routingInstances) {
      add(
        'Routing protocol: ${r.device}',
        '${r.protocol} ${r.processId} ${r.autonomousSystem} ${([...r.ospfAreas]..sort())}',
      );
      for (final pair in r.ospfInterfaceAreas.entries) {
        add('OSPF area: ${r.device} ${pair.key}', '${pair.value}');
      }
      add(
        'Advertised networks: ${r.device}',
        ([...r.networks]..sort()).join(','),
      );
      add(
        'Routing neighbors: ${r.device}',
        ([...r.neighbors]..sort()).join(','),
      );
      for (final route in r.staticRoutes) {
        add(
          'Static route: ${r.device} ${route.prefix}/${route.prefixLength}',
          '${route.nextHop} ${route.administrativeDistance}',
        );
      }
    }
    add('Planned VLAN list', ([...plan.vlans]..sort()).join(','));
    add('Default routing mode', plan.routing);
    final result = {
      for (final section in collected.entries)
        section.key: (section.value..sort()).join(' | '),
    };
    if (tooLarge ||
        result.entries.fold<int>(
              0,
              (sum, e) => sum + e.key.length + e.value.length + 10,
            ) >
            9500) {
      return const {};
    }
    return result;
  }

  static List<String> differences(
    Map<String, String> previous,
    NetworkIntent current,
  ) {
    if (previous.isEmpty) return const [];
    final next = capture(current);
    if (next.isEmpty) return const [];
    final keys = {...previous.keys, ...next.keys}.toList()..sort();
    return [
      for (final key in keys)
        if (previous[key] != next[key])
          '$key (${!previous.containsKey(key)
              ? "added"
              : !next.containsKey(key)
              ? "removed"
              : "changed"})',
    ];
  }
}
