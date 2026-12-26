import '../models/network_intent.dart';
import 'packet_tracer/catalog.dart';

class ExpansionProposal {
  ExpansionProposal(this.original, this.department, this.clients);
  final NetworkIntent original;
  final String department;
  final int clients;

  static ExpansionProposal? prepare(
    NetworkIntent plan,
    String name,
    String count,
  ) {
    final label = name.trim();
    final n = int.tryParse(count.trim());
    if (!RegExp(
          r'^[\p{L}\p{N}][\p{L}\p{N} _-]{1,39}$',
          unicode: true,
        ).hasMatch(label) ||
        n == null ||
        n < 1 ||
        n > 500) {
      return null;
    }
    final key = label.toLowerCase();
    if (plan.nodes.any(
          (d) =>
              d.siteId?.trim().toLowerCase() == key ||
              d.name.trim().toLowerCase() == key,
        ) ||
        plan.notes.any(
          (line) => line.toLowerCase().startsWith('department demand: $key ('),
        )) {
      return null;
    }
    return ExpansionProposal(plan, label, n);
  }

  NetworkIntent detachedPlan() => original.copyWith(
    projectName: '${original.projectName} (expansion: $department)',
    notes: [
      ...original.notes,
      'Hypothetical expansion from saved revision ${original.revision}. Original project and topology are unchanged.',
      'Department demand: $department ($clients requested clients, not modeled).',
      'Wired IPv4 planning delta: +$clients endpoint devices, +$clients client IPv4 addresses and +$clients access ports. No actual allocation or switch count inferred.',
      'Unresolved: logical ownership, jack and switch capacity, VLAN, subnets, routing and DHCP relay. No new devices, links or addresses were inferred.',
    ],
  );
}

typedef RoomMoveReview = ({
  List<String> addresses,
  List<String> currentCables,
  List<String> targetCables,
  bool sourceUnique,
  bool targetUnique,
  bool knownJack,
  bool alreadyThere,
});

RoomMoveReview reviewRoomMove(
  NetworkIntent plan,
  String device,
  String target,
  String jack,
) {
  final sourceUnique = plan.nodes.where((n) => n.name == device).length == 1;
  final targetUnique = plan.nodes.where((n) => n.name == target).length == 1;
  final normalized = ptPortName(jack);
  bool at(NetLink l, String node, {String? port}) =>
      (l.a == node && (port == null || ptPortName(l.aIf) == port)) ||
      (l.b == node && (port == null || ptPortName(l.bIf) == port));
  final existing = plan.links
      .where((l) => sourceUnique && at(l, device))
      .toList();
  final reserved = plan.links
      .where(
        (l) =>
            targetUnique &&
            normalized.isNotEmpty &&
            at(l, target, port: normalized),
      )
      .toList();
  String cable(NetLink l) =>
      '${l.a} ${l.aIf} ↔ ${l.b} ${l.bIf}${l.exactPorts ? '' : ' (estimated port assignment)'}';
  final known =
      targetUnique &&
      normalized.isNotEmpty &&
      (plan.interfaces.any(
            (i) => i.device == target && ptPortName(i.iface) == normalized,
          ) ||
          plan.addressing.any(
            (i) => i.node == target && ptPortName(i.iface) == normalized,
          ) ||
          reserved.any((l) => l.exactPorts));
  return (
    addresses: [
      for (final row in plan.addressing)
        if (sourceUnique && row.node == device)
          '${row.iface}: ${[row.ipCidr, row.ip6Cidr ?? ''].where((s) => s.isNotEmpty).join(' / ')}',
    ],
    currentCables: existing.map(cable).toList(),
    targetCables: reserved.map(cable).toList(),
    sourceUnique: sourceUnique,
    targetUnique: targetUnique,
    knownJack: known,
    alreadyThere:
        sourceUnique &&
        reserved.length == 1 &&
        reserved.any((l) => at(l, device)),
  );
}
