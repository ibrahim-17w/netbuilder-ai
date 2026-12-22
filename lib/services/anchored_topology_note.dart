import 'dart:convert';
import 'package:flutter/widgets.dart';
import '../models/network_intent.dart';
import 'packet_tracer/catalog.dart';
import 'packet_tracer/hardware_check.dart';

class AnchoredTopologyNote {
  const AnchoredTopologyNote(
    this.device,
    this.port,
    this.text,
    this.last, {
    this.orphan = false,
  });
  static const prefix = 'pt-anchor-note:';
  final String device;
  final String? port;
  final String text;
  final Offset last;
  final bool orphan;

  bool attached(NetworkIntent plan) =>
      !orphan &&
      plan.nodes.where((n) => n.name == device).length == 1 &&
      (port == null ||
          knownPorts(
            plan,
            device,
          ).any((p) => ptPortName(p) == ptPortName(port!)));

  String get caption =>
      '${orphan ? 'Orphaned note' : device}${port != null ? ' · $port' : ''}: $text';

  AnchoredTopologyNote orphaned() =>
      AnchoredTopologyNote(device, port, text, last, orphan: true);
  AnchoredTopologyNote rememberedAt(Offset position) =>
      AnchoredTopologyNote(device, port, text, position, orphan: orphan);
  String encode() =>
      '$prefix${jsonEncode([device, port, text, last.dx, last.dy, orphan])}';

  static AnchoredTopologyNote? decode(String raw) {
    if (!raw.startsWith(prefix)) return null;
    try {
      final list = jsonDecode(raw.substring(prefix.length)) as List;
      final offset = Offset(
        (list[3] as num).toDouble(),
        (list[4] as num).toDouble(),
      );
      if (!offset.isFinite) return null;
      return AnchoredTopologyNote(
        list[0] as String,
        list[1] as String?,
        list[2] as String,
        offset,
        orphan: list[5] == true,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    } on RangeError {
      return null;
    }
  }

  static List<String> knownPorts(NetworkIntent plan, String device) {
    final named = plan.nodes.where((n) => n.name == device).toList();
    if (named.length != 1) return const [];
    final variants = PtHardwareCheck.variantsForNode(named.single);
    final ports = <String, String>{};
    void add(String p) {
      if (p.trim().isNotEmpty) ports.putIfAbsent(ptPortName(p), () => p);
    }

    for (final p in variants.firstOrNull?.ports ?? const <PtPort>[]) {
      if (!p.inferred &&
          variants.every(
            (v) => v.ports.any(
              (other) =>
                  !other.inferred &&
                  ptPortName(other.name) == ptPortName(p.name),
            ),
          )) {
        add(p.name);
      }
    }
    for (final link in plan.wiredLinks) {
      if (link.a == device) add(link.aIf);
      if (link.b == device) add(link.bIf);
    }
    for (final row in plan.interfaces) {
      if (row.device == device) add(row.iface);
    }
    for (final row in plan.addressing) {
      if (row.node == device) add(row.iface);
    }
    return ports.values.toList()..sort();
  }

  static NetworkIntent reconcile(
    NetworkIntent next, {
    Map<String, Offset?>? positions,
    NetworkIntent? previous,
  }) {
    List<String>? updated;
    final priorNotes = previous?.notes.toSet();
    for (var i = 0; i < next.notes.length; i++) {
      final note = decode(next.notes[i]);
      if (note == null || note.orphan) continue;
      final alreadyMissing =
          previous != null &&
          priorNotes!.contains(next.notes[i]) &&
          !note.attached(previous);
      if (!alreadyMissing && note.attached(next)) continue;
      final pos = positions?[note.device] ?? note.last;
      (updated ??= next.notes.toList())[i] = note
          .rememberedAt(pos)
          .orphaned()
          .encode();
    }
    return updated == null ? next : next.copyWith(notes: updated);
  }
}
