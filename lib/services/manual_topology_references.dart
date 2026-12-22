import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../models/network_intent.dart';
import 'semantic_intent_normalizer.dart';

typedef CableEndpoint = ({String device, String port});

class PhysicalCableRow {
  final CableEndpoint first;
  final CableEndpoint second;
  final String cable;
  final bool exact;
  final String? clockDevice;
  const PhysicalCableRow(
    this.first,
    this.second,
    this.cable,
    this.exact,
    this.clockDevice,
  );

  bool get markable =>
      exact &&
      first.port.isNotEmpty &&
      second.port.isNotEmpty &&
      cable != 'unspecified';
  String get id => jsonEncode([
    first.device,
    first.port,
    second.device,
    second.port,
    cable,
    exact,
    clockDevice,
  ]);
}

class PhysicalCableChecklist {
  final List<PhysicalCableRow> rows;
  final String revision;
  const PhysicalCableChecklist._(this.rows, this.revision);

  factory PhysicalCableChecklist.fromPlan(NetworkIntent plan) {
    final names = plan.nodes.map((n) => n.name).toSet();
    final rows = <PhysicalCableRow>[];
    for (final link in plan.links) {
      final cable = link.cable?.trim().toLowerCase() ?? '';
      if (cable == 'wireless' || cable == 'wifi') continue;
      final a = (device: link.a.trim(), port: link.aIf.trim());
      final b = (device: link.b.trim(), port: link.bIf.trim());
      final firstIsA =
          jsonEncode([
            a.device,
            a.port,
          ]).compareTo(jsonEncode([b.device, b.port])) <=
          0;
      rows.add(
        PhysicalCableRow(
          firstIsA ? a : b,
          firstIsA ? b : a,
          link.isSerial
              ? 'serial'
              : (cable.isEmpty || cable == 'auto' ? 'unspecified' : cable),
          link.exactPorts &&
              a.device.isNotEmpty &&
              b.device.isNotEmpty &&
              names.contains(link.a) &&
              names.contains(link.b),
          link.isSerial ? (link.dceEnd == 'a' ? a.device : b.device) : null,
        ),
      );
    }
    String key(CableEndpoint e) => jsonEncode([
      e.device.toLowerCase(),
      SemanticIntentNormalizer.normalizeInterfaceToken(e.port).toLowerCase(),
    ]);
    final uses = <String, int>{};
    for (final row in rows) {
      for (final e in [row.first, row.second]) {
        uses.update(key(e), (n) => n + 1, ifAbsent: () => 1);
      }
    }
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (uses[key(row.first)] != 1 || uses[key(row.second)] != 1) {
        rows[i] = PhysicalCableRow(
          row.first,
          row.second,
          row.cable,
          false,
          row.clockDevice,
        );
      }
    }
    rows.sort((a, b) => a.id.compareTo(b.id));
    final devices = <String>[
      for (final n in plan.nodes)
        jsonEncode([
          n.name,
          n.type,
          n.model,
          n.variantKey,
          n.exactModel,
          [...n.modules]..sort(),
        ]),
    ]..sort();
    final document = jsonEncode([devices, rows.map((r) => r.id).toList()]);
    return PhysicalCableChecklist._(
      List.unmodifiable(rows),
      sha256.convert(utf8.encode(document)).toString(),
    );
  }

  String printable(String name, Set<String> marked) {
    const esc = HtmlEscape();
    String end(CableEndpoint e) =>
        esc.convert(e.device) +
        ' / ' +
        esc.convert(e.port.isEmpty ? 'port unknown' : e.port);
    final out =
        StringBuffer(
            '''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>Physical cable checklist</title>
<style>body{font:15px sans-serif;color:#111;margin:1.6rem}table{border-collapse:collapse;width:100%}
td,th{border:1px solid #666;padding:.5rem;text-align:left}tr{break-inside:avoid}</style></head>
<body><h1>Physical cable checklist</h1><p>''',
          )
          ..write(esc.convert(name))
          ..write(' | Physical revision ')
          ..write(revision.substring(0, 12))
          ..write(
            '''</p><p>Manual evidence only. Confirm all cables against the offline model.</p>
<table><thead><tr><th># / Manual mark</th><th>First endpoint</th><th>Second endpoint</th><th>Cable</th></tr></thead><tbody>''',
          );
    for (final (i, r) in rows.indexed) {
      out
        ..write('<tr><td>')
        ..write(i + 1)
        ..write(
          !r.markable
              ? ': Confirm mapping first'
              : (marked.contains(r.id) ? ': Marked' : ': &#9744;'),
        )
        ..write('</td><td>')
        ..write(end(r.first))
        ..write('</td><td>')
        ..write(end(r.second))
        ..write('</td><td>')
        ..write(esc.convert(r.cable))
        ..write(
          r.clockDevice == null ? '' : ' / DCE: ' + esc.convert(r.clockDevice!),
        )
        ..write('</td></tr>');
    }
    return (out..write('</tbody></table></body></html>')).toString();
  }
}

typedef CommandReference = ({String syntax, String mode, String purpose});

/// Conservative reference backed by DeviceCliSession's read-only handlers.
/// Do not mirror vendor help or execute typed text.
abstract final class PacketTracerCommandReference {
  static List<CommandReference> forDevice(NetNode device, {String? port}) {
    final type = device.type.toLowerCase();
    if (!const {'router', 'switch'}.contains(type)) return const [];
    return [
      (
        syntax: 'show ip interface brief',
        mode: 'Privileged EXEC',
        purpose: 'Summarize modeled IPv4 interfaces.',
      ),
      (
        syntax: port == null ? 'show interfaces' : 'show interfaces $port',
        mode: 'Privileged EXEC',
        purpose: 'Inspect modeled interface details.',
      ),
      if (type == 'switch') ...const [
        (
          syntax: 'show vlan brief',
          mode: 'Privileged EXEC',
          purpose: 'List modeled VLANs and assigned access ports.',
        ),
        (
          syntax: 'show interfaces trunk',
          mode: 'Privileged EXEC',
          purpose: 'List modeled trunk interfaces.',
        ),
        (
          syntax: 'show spanning-tree',
          mode: 'Privileged EXEC',
          purpose: 'Display modeled spanning-tree information.',
        ),
      ] else ...const [
        (
          syntax: 'show ip route',
          mode: 'Privileged EXEC',
          purpose: 'Display modeled routing entries.',
        ),
        (
          syntax: 'show ip protocols',
          mode: 'Privileged EXEC',
          purpose: 'Read modeled routing process details.',
        ),
      ],
    ];
  }
}
