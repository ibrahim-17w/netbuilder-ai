import 'dart:convert';
import 'dart:math' as math;

import '../models/network_intent.dart';
import 'topology_scope.dart';

typedef InventoryRow = ({
  String name,
  String type,
  String? model,
  String? site,
  List<int> vlans,
  List<String> ports,
});

abstract final class LocalTopologyInventory {
  /// Narrow allowlist: never serializes a plan, auth, security rules, notes,
  /// SSIDs, addresses or imported device configuration.
  static List<InventoryRow> rows(NetworkIntent plan) {
    final scope = TopologyScopeIndex(plan);
    final vlanByNode = <String, List<int>>{};
    for (final id in scope.vlans) {
      for (final name
          in scope.matching((site: null, vlan: id)) ?? const <String>{}) {
        (vlanByNode[name] ??= []).add(id);
      }
    }
    final ports = <String, Set<String>>{};
    void record(String device, String iface) {
      if (iface.trim().isNotEmpty) (ports[device] ??= {}).add(iface.trim());
    }

    for (final link in plan.links) {
      record(link.a, link.aIf);
      record(link.b, link.bIf);
    }
    for (final row in plan.interfaces) {
      record(row.device, row.iface);
    }
    for (final row in plan.addressing) {
      record(row.node, row.iface);
    }
    return [
      for (final n in plan.nodes)
        (
          name: n.name,
          type: n.type,
          model: n.model,
          site: n.siteId?.trim().isNotEmpty == true ? n.siteId!.trim() : null,
          vlans: List.unmodifiable(vlanByNode[n.name] ?? const []),
          ports: List.unmodifiable(
            (ports[n.name] ?? const <String>{}).toList()..sort(),
          ),
        ),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  static Map<String, List<InventoryRow>> groups(
    List<InventoryRow> inventory, {
    required bool byVlan,
  }) {
    final buckets = <String, List<InventoryRow>>{};
    for (final node in inventory) {
      if (!byVlan) {
        (buckets[node.site == null
                    ? 'Unassigned site'
                    : 'Site: ' + node.site!] ??=
                [])
            .add(node);
      } else if (node.vlans.isEmpty) {
        (buckets['No explicit VLAN'] ??= []).add(node);
      } else {
        for (final vlan in node.vlans) {
          (buckets['VLAN $vlan'] ??= []).add(node);
        }
      }
    }
    final keys = buckets.keys.toList()
      ..sort((a, b) {
        final va = int.tryParse(a.split(' ').last);
        final vb = int.tryParse(b.split(' ').last);
        return byVlan && va != null && vb != null
            ? va.compareTo(vb)
            : a.compareTo(b);
      });
    return {for (final key in keys) key: buckets[key]!};
  }
}

abstract final class PrintableTopologyMap {
  static const _escaped = HtmlEscape();
  static String _esc(String text) => _escaped.convert(text);

  static String _shape(String type, int x, int y, {int size = 17}) {
    final s = size;
    return switch (type.toLowerCase()) {
      'router' => '<circle cx="$x" cy="$y" r="$s"/>',
      'switch' =>
        '<rect x="${x - s}" y="${y - s}" width="${s * 2}" height="${s * 2}"/>',
      'server' =>
        '<polygon points="$x,${y - s} ${x + s},$y $x,${y + s} ${x - s},$y"/>',
      'pc' || 'laptop' =>
        '<polygon points="$x,${y - s} ${x + s},${y + s} ${x - s},${y + s}"/>',
      _ =>
        '<rect x="${x - s}" y="${y - s}" width="${s * 2}" height="${s * 2}" rx="5" stroke-dasharray="4 2"/>',
    };
  }

  static String _port(String port) =>
      port.trim().isEmpty ? 'unknown port' : port;
  static String _clip(String text, int limit) => text.runes.length <= limit
      ? text
      : String.fromCharCodes(text.runes.take(limit)) + '…';

  /// Printable lab drawing using numbered endpoints, deconflicted node slots
  /// and a full port table so dense/overlapping paths remain intelligible.
  static String html(NetworkIntent plan) {
    final inventory = LocalTopologyInventory.rows(plan);
    // Keep rendering and document memory bounded even for imported large labs.
    final visible = inventory.take(80).toList(growable: false);
    const columns = 4;
    const width = 840;
    final height = math.max(
      250,
      ((visible.length + columns - 1) ~/ columns) * 134 + 55,
    );
    final nodes = <String, ({int x, int y, int number})>{};
    for (final (i, n) in visible.indexed) {
      nodes.putIfAbsent(
        n.name,
        () => (
          x: 108 + i % columns * 207,
          y: 77 + i ~/ columns * 134,
          number: i + 1,
        ),
      );
    }
    final links = plan.links.take(200).toList(growable: false);
    final out =
        StringBuffer(
            '''<!doctype html><html lang="en"><head><meta charset="utf-8">
<title>Monochrome topology map</title>
<style>@page{size:landscape;margin:12mm} body{font:13px sans-serif;color:#000;background:#fff}
svg{background:#fff;max-width:100%;height:auto;border:1px solid #000} table{border-collapse:collapse;width:100%}
th,td{padding:4px;border:1px solid #000;text-align:left} tr{break-inside:avoid} .map{break-inside:avoid}
h2,h3{break-after:avoid} .legend svg{vertical-align:middle;margin:4px;border:0}</style></head><body>''',
          )
          ..write(
            '<h1>Monochrome topology map</h1><h2>${_esc(_clip(plan.projectName, 160))}</h2>',
          )
          ..write(
            '<p>Planning diagram only. Print layout is reflowed; use device numbers and the endpoint table where paths cross.</p>',
          );
    if (plan.nodes.length > visible.length ||
        plan.links.length > links.length) {
      out.write(
        '<p>Print limit: first 80 devices and 200 links; this sheet is incomplete.</p>',
      );
    }
    out.write('<div class="legend"><strong>Shape legend: </strong>');
    for (final (kind, label) in const [
      ('router', 'Router'),
      ('switch', 'Switch'),
      ('server', 'Server'),
      ('pc', 'Computer'),
      ('other', 'Other'),
    ]) {
      out.write(
        '<svg width="25" height="25" viewBox="0 0 25 25" aria-hidden="true"><g fill="#fff" stroke="#000" stroke-width="2">${_shape(kind, 12, 12, size: 8)}</g></svg>$label ',
      );
    }
    out.write(
      '</div><div class="map"><svg viewBox="0 0 $width $height" width="$width" height="$height" role="img" aria-label="Numbered network topology"><g fill="none" stroke="#000" stroke-width="1.5">',
    );
    final labels = StringBuffer();
    final parallel = <String, int>{};
    for (final (i, l) in links.indexed) {
      final a = nodes[l.a], b = nodes[l.b];
      if (a == null || b == null) continue;
      final pair = [l.a, l.b]..sort();
      final n = parallel.update(
        jsonEncode(pair),
        (v) => v + 1,
        ifAbsent: () => 0,
      );
      final ax = a.x.toDouble(),
          ay = a.y.toDouble(),
          bx = b.x.toDouble(),
          by = b.y.toDouble();
      final dx = bx - ax, dy = by - ay;
      final length = math.sqrt(dx * dx + dy * dy);
      if (length < 1) {
        out.write('<path d="M$ax $ay q52 -57 52 0 q0 38 -52 0"/>');
        labels.write('<text x="${ax + 49}" y="${ay - 23}">L${i + 1}</text>');
        continue;
      }
      final midX = (ax + bx) / 2 - dy / length * n * 18;
      final midY = (ay + by) / 2 + dx / length * n * 18;
      out.write('<path d="M$ax $ay L$midX $midY L$bx $by"/>');
      labels.write('<text x="$midX" y="${midY - 4}">L${i + 1}</text>');
      if (n < 3 && length > 70) {
        final u = 18 + n * 8;
        labels.write(
          '<text x="${ax + dx / length * 34}" y="${ay + dy / length * 34 - u}">${_esc(_clip(_port(l.aIf), 18))}</text>',
        );
        labels.write(
          '<text x="${bx - dx / length * 34}" y="${by - dy / length * 34 - u}">${_esc(_clip(_port(l.bIf), 18))}</text>',
        );
      }
    }
    out.write(
      '</g><g text-anchor="middle" fill="#000" stroke="#fff" stroke-width="3" paint-order="stroke" font-size="10">$labels</g>',
    );
    for (final n in visible) {
      final v = nodes[n.name]!;
      out.write(
        '<g fill="#fff" stroke="#000" stroke-width="2">${_shape(n.type, v.x, v.y)}</g>',
      );
      out.write(
        '<g text-anchor="middle" font-size="12" fill="#000"><text x="${v.x}" y="${v.y + 4}">${v.number}</text>',
      );
      out.write(
        '<text x="${v.x}" y="${v.y + 32}">${_esc(_clip(n.name, 24))}</text></g>',
      );
    }
    out.write(
      '''</svg></div><h3>Complete port labels for listed links</h3><table><thead>
<tr><th>Link</th><th>First endpoint</th><th>Second endpoint</th><th>Diagram</th></tr></thead><tbody>''',
    );
    for (final (i, l) in links.indexed) {
      final a = nodes[l.a], b = nodes[l.b];
      out.write(
        '<tr><td>L${i + 1}</td><td>${_esc(_clip(l.a, 96))} / ${_esc(_clip(_port(l.aIf), 64))}</td>',
      );
      out.write(
        '<td>${_esc(_clip(l.b, 96))} / ${_esc(_clip(_port(l.bIf), 64))}</td>',
      );
      out.write(
        '<td>${a == null || b == null ? 'Endpoint not on drawing' : '${a.number} – ${b.number}'}</td></tr>',
      );
    }
    return (out..write('</tbody></table></body></html>')).toString();
  }
}
