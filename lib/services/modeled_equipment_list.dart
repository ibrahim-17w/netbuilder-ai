import '../models/network_intent.dart';
import 'packet_tracer/catalog.dart';
import 'packet_tracer/hardware_check.dart';

typedef EquipmentGroup = ({
  String? site,
  String role,
  String? model,
  int devices,
});
typedef EquipmentPorts = ({
  NetNode device,
  Map<String, String> known,
  Set<String> connected,
  bool incomplete,
});

class EquipmentList {
  EquipmentList(NetworkIntent plan)
    : cableCounts = _cables(plan.links),
      groups = _groups(plan.nodes),
      portRows = _ports(plan);

  final Map<String?, int> cableCounts;
  final List<EquipmentGroup> groups;
  final List<EquipmentPorts> portRows;

  static Map<String?, int> _cables(List<NetLink> links) {
    final counts = <String?, int>{};
    for (final wire in links) {
      final raw = wire.cable?.trim();
      final known = raw == null || raw.isEmpty
          ? null
          : PacketTracerCatalog.instance.cable(raw)?.label;
      final label =
          known ?? (raw != null && raw.isNotEmpty ? 'Model only: $raw' : null);
      counts.update(label, (n) => n + 1, ifAbsent: () => 1);
    }
    return counts;
  }

  static List<EquipmentGroup> _groups(List<NetNode> nodes) {
    final counts = <(String?, String, String?), int>{};
    for (final node in nodes) {
      final site = node.siteId?.trim();
      final model = node.model?.trim();
      final key = (
        site == '' ? null : site,
        node.type,
        model == '' ? null : model,
      );
      counts.update(key, (n) => n + 1, ifAbsent: () => 1);
    }
    return [
      for (final MapEntry(key: (site, role, model), value: count)
          in counts.entries)
        (site: site, role: role, model: model, devices: count),
    ];
  }

  static List<EquipmentPorts> _ports(NetworkIntent plan) {
    final byName = <String, Set<String>>{};
    final nameCounts = <String, int>{};
    for (final node in plan.nodes) {
      nameCounts.update(node.name, (n) => n + 1, ifAbsent: () => 1);
    }
    for (final cable in plan.links) {
      for (final (node, port) in [(cable.a, cable.aIf), (cable.b, cable.bIf)]) {
        if (port.trim().isNotEmpty) {
          byName.putIfAbsent(node, () => {}).add(ptPortName(port));
        }
      }
    }
    return [
      for (final node in plan.nodes)
        if (nameCounts[node.name] == 1)
          _knownPorts(node, byName[node.name] ?? const {})
        else
          (
            device: node,
            known: const <String, String>{},
            connected: const <String>{},
            incomplete: true,
          ),
    ];
  }

  static EquipmentPorts _knownPorts(NetNode node, Set<String> attached) {
    final candidates = PtHardwareCheck.variantsForNode(node);
    final known = <String, String>{};
    if (candidates.isNotEmpty && (node.model?.trim().isNotEmpty ?? false)) {
      for (final p in candidates.first.ports) {
        if (p.inferred ||
            !{
              'ethernet',
              'fastethernet',
              'gigabitethernet',
              'tengigabitethernet',
              'fiber',
            }.contains(p.family.toLowerCase())) {
          continue;
        }
        final key = ptPortName(p.name);
        if (candidates.every(
          (v) => v.ports.any(
            (other) =>
                !other.inferred &&
                ptPortName(other.name) == key &&
                other.medium == p.medium &&
                other.family == p.family,
          ),
        )) {
          known[key] = p.name;
        }
      }
    }
    return (
      device: node,
      known: Map.unmodifiable(known),
      connected: Set.unmodifiable(attached),
      incomplete:
          known.isEmpty ||
          candidates.length != 1 ||
          candidates.any((v) => v.ports.any((p) => p.inferred)) ||
          attached.any((port) => !known.containsKey(port)),
    );
  }
}

/// The caller supplies independently confirmed planning assumptions. This
/// arithmetic does not measure, configure or infer speeds for a real link.
({double activeClients, double demandMbps, double marginMbps})? estimateUplink({
  required int? clients,
  required double? concurrentPercent,
  required double? perActiveMbps,
  required double? availableMbps,
}) {
  if (clients == null ||
      clients < 0 ||
      clients > 1000000 ||
      concurrentPercent == null ||
      !concurrentPercent.isFinite ||
      concurrentPercent < 0 ||
      concurrentPercent > 100 ||
      perActiveMbps == null ||
      !perActiveMbps.isFinite ||
      perActiveMbps < 0 ||
      perActiveMbps > 1000000000 ||
      availableMbps == null ||
      !availableMbps.isFinite ||
      availableMbps <= 0 ||
      availableMbps > 1000000000) {
    return null;
  }
  final active = clients * concurrentPercent / 100;
  final demand = active * perActiveMbps;
  return (
    activeClients: active,
    demandMbps: demand,
    marginMbps: availableMbps - demand,
  );
}
