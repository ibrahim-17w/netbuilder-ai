import 'dart:convert';
import '../models/network_intent.dart';
import 'network_math.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';
import 'packet_tracer/hardware_check.dart';

typedef HardwareTarget = ({String device, String? port});
typedef LocalHardwareFinding = ({String message, HardwareTarget? target});

List<LocalHardwareFinding> localHardwarePreflight(NetworkIntent plan) {
  final catalog = PacketTracerCatalog.instance;
  final findings = <LocalHardwareFinding>[];
  void add(String message, [HardwareTarget? target]) =>
      findings.add((message: message, target: target));
  final names = <String, int>{};
  for (final node in plan.nodes) {
    names.update(node.name, (n) => n + 1, ifAbsent: () => 1);
  }
  final known = <String, NetNode>{
    for (final n in plan.nodes)
      if (names[n.name] == 1) n.name: n,
  };
  final connected = <String>{
    for (final w in plan.links)
      if (w.a != w.b && known.containsKey(w.a) && known.containsKey(w.b)) ...[
        w.a,
        w.b,
      ],
  };
  for (final entry in names.entries) {
    if (entry.value > 1) {
      add('${entry.key}: duplicate device name; references are ambiguous.');
    } else if (!connected.contains(entry.key) && plan.nodes.length > 1) {
      add(
        '${entry.key}: no cable to another identified device. This may be intentional or wireless; no repair is implied.',
        (device: entry.key, port: null),
      );
    }
  }
  final memberships = <(String, String), Set<int>>{};
  for (final cfg in plan.interfaces) {
    if (!known.containsKey(cfg.device)) {
      add(
        '${cfg.device} ${cfg.iface}: interface configuration references a missing or ambiguous device.',
      );
      continue;
    }
    if (cfg.mode?.toLowerCase() == 'access' && cfg.accessVlan != null) {
      (memberships[(cfg.device, ptPortName(cfg.iface))] ??= <int>{}).add(
        cfg.accessVlan!,
      );
    }
  }
  for (final entry in memberships.entries) {
    if (entry.value.length < 2) continue;
    final (device, port) = entry.key;
    final ids = entry.value.toList()..sort();
    add(
      '$device $port: conflicting access VLANs: ${ids.join(', ')}. Review intended membership before changing this port.',
      (device: device, port: port),
    );
  }
  for (final address in plan.addressing) {
    if (!known.containsKey(address.node)) {
      add(
        '${address.node} ${address.iface}: address references a missing or ambiguous device.',
      );
    }
  }
  final variants = {
    for (final n in known.values) n.name: PtHardwareCheck.variantsForNode(n),
  };
  for (final n in known.values) {
    if (variants[n.name]!.isEmpty) {
      add(
        '${n.name}: model, pinned variant, or installed modules have no confirmed catalog match.',
        (device: n.name, port: null),
      );
    }
  }
  final seen = <(String, String)>{};
  List<PtPort> candidates(String name, String port) => [
    for (final v in variants[name] ?? const <PtHardwareVariant>[])
      for (final p in v.ports)
        if (!p.inferred && ptPortName(p.name) == ptPortName(port)) p,
  ];
  for (final wire in plan.links) {
    final left = candidates(wire.a, wire.aIf);
    final right = candidates(wire.b, wire.bIf);
    for (final end in [(wire.a, wire.aIf, left), (wire.b, wire.bIf, right)]) {
      final (name, port, ports) = end;
      if (!known.containsKey(name)) {
        add('$name $port: missing or ambiguous endpoint.');
        continue;
      }
      final target = (device: name, port: port);
      if (!seen.add((name, ptPortName(port)))) {
        add(
          '$name $port: more than one cable uses this physical port.',
          target,
        );
      }
      if (ports.isEmpty) {
        add(
          '$name $port: this port is not confirmed for the modeled hardware.',
          target,
        );
      } else if (variants[name]!.any(
        (v) => !v.ports.any(
          (p) => !p.inferred && ptPortName(p.name) == ptPortName(port),
        ),
      )) {
        add(
          '$name $port: only some matching variants contain the port. Confirm installed modules.',
          target,
        );
      }
    }
    final raw = wire.cable;
    if (raw == null || raw.isEmpty || left.isEmpty || right.isEmpty) continue;
    final cable = catalog.cable(raw);
    if (cable == null || !cable.templateAvailable) {
      for (final (name, port) in [(wire.a, wire.aIf), (wire.b, wire.bIf)]) {
        add('$name $port: cable $raw has no confirmed offline template.', (
          device: name,
          port: port,
        ));
      }
      continue;
    }
    final compatible = left.any(
      (a) => right.any(
        (b) =>
            cable.mismatch(
              a,
              b,
              modulesA: PtHardwareCheck.installedModules(known[wire.a]!),
              modulesB: PtHardwareCheck.installedModules(known[wire.b]!),
            ) ==
            null,
      ),
    );
    if (!compatible) {
      for (final (name, port) in [(wire.a, wire.aIf), (wire.b, wire.bIf)]) {
        add(
          '$name $port: ${cable.label} is incompatible with the modeled port pair.',
          (device: name, port: port),
        );
      }
    }
  }
  return findings;
}

class PlanReservation {
  static const prefix = 'pt-reserve-range:';
  const PlanReservation(this.kind, this.range, this.label);
  final String kind, range, label;

  String encode() => '$prefix${jsonEncode([kind, range, label])}';

  static List<PlanReservation> of(NetworkIntent plan) => [
    for (final row in plan.notes) ?decode(row),
  ];

  static PlanReservation? decode(String row) {
    if (!row.startsWith(prefix)) return null;
    try {
      final raw = jsonDecode(row.substring(prefix.length));
      if (raw is! List || raw.length != 3 || raw.any((v) => v is! String)) {
        return null;
      }
      final result = PlanReservation(raw[0], raw[1], raw[2]);
      return result.bounds != null ? result : null;
    } on FormatException {
      return null;
    }
  }

  ({int family, BigInt low, BigInt high})? get bounds {
    if (kind == 'vlan') {
      final terms = range.split('-');
      final low = int.tryParse(terms.first.trim());
      final high = int.tryParse(terms.last.trim());
      if (terms.length > 2 ||
          low == null ||
          high == null ||
          low < 1 ||
          high > 4094 ||
          high < low) {
        return null;
      }
      return (family: 0, low: BigInt.from(low), high: BigInt.from(high));
    }
    if (kind != 'ip') return null;
    final terms = range.split('/');
    if (terms.length != 2) return null;
    final v6 = terms.first.contains(':');
    final bytes = v6 ? 128 : 32;
    final prefix = int.tryParse(terms.last);
    final raw = v6 ? NetworkMath.ipv6ToBig(terms.first) : null;
    final ipv4 = v6 ? null : NetworkTools.ipToInt(terms.first);
    final address = raw ?? (ipv4 == null ? null : BigInt.from(ipv4));
    if (address == null || prefix == null || prefix > bytes || prefix < 0) {
      return null;
    }
    final size = BigInt.one << (bytes - prefix);
    final low = address & ~(size - BigInt.one);
    // A reservation names a network, not an endpoint.
    if (address != low) return null;
    return (family: v6 ? 6 : 4, low: low, high: low + size - BigInt.one);
  }

  bool overlaps(PlanReservation other) {
    final a = bounds, b = other.bounds;
    return a != null &&
        b != null &&
        a.family == b.family &&
        a.low <= b.high &&
        b.low <= a.high;
  }

  List<String> warnings(NetworkIntent plan, Iterable<PlanReservation> others) {
    final own = bounds;
    if (own == null) return const [];
    bool match(BigInt value) => value >= own.low && value <= own.high;
    final out = <String>[
      for (final other in others)
        if (!identical(this, other) && overlaps(other))
          'Overlaps reserved ${other.range} (${other.label}).',
    ];
    if (kind == 'vlan') {
      final used = <int>{
        ...plan.vlans,
        for (final p in plan.interfaces) ...[
          if (p.accessVlan != null) p.accessVlan!,
          if (p.nativeVlan != null) p.nativeVlan!,
          ...p.trunkAllowedVlans,
        ],
      };
      for (final vlan in used) {
        if (match(BigInt.from(vlan))) out.add('VLAN $vlan is already modeled.');
      }
    } else {
      for (final row in plan.addressing) {
        final ip = (own.family == 6 ? row.ip6Cidr ?? '' : row.ipCidr)
            .split('/')
            .first;
        final v4 = own.family == 4 ? NetworkTools.ipToInt(ip) : null;
        final value = own.family == 6
            ? NetworkMath.ipv6ToBig(ip)
            : (v4 == null ? null : BigInt.from(v4));
        if (value != null && match(value)) {
          out.add('${row.node} ${row.iface} already uses $ip.');
        }
      }
    }
    return out;
  }
}
