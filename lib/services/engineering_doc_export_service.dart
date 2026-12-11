import 'dart:math' as math;

import '../models/network_intent.dart';
import 'address_table.dart';
import 'labs/lab_evidence.dart';
import 'labs/lab_submission_service.dart';
import 'network_tools.dart';

/// Complete engineering handoff & documentation bundle generated deterministically
/// offline from either a [NetworkIntent] plan or a decoded [LabFileInspection].
class EngineeringDocBundle {
  final String projectName;
  final String ipamCsv;
  final String cablingCsv;
  final String hldLldMarkdown;
  final String mermaidDiagram;
  final String svgDiagram;

  /// A standalone, printable HTML report: topology diagram, device
  /// inventory, IPAM and cabling tables in one self-contained file that
  /// opens in any browser and prints cleanly - no external assets.
  final String htmlReport;

  const EngineeringDocBundle({
    required this.projectName,
    required this.ipamCsv,
    required this.cablingCsv,
    required this.hldLldMarkdown,
    required this.mermaidDiagram,
    required this.svgDiagram,
    required this.htmlReport,
  });
}

class _DocNode {
  final String name;
  final String type;
  final String subtitle;

  const _DocNode({
    required this.name,
    required this.type,
    required this.subtitle,
  });
}

class _DocLink {
  final String a;
  final String aIf;
  final String b;
  final String bIf;
  final String medium;

  const _DocLink({
    required this.a,
    required this.aIf,
    required this.b,
    required this.bIf,
    required this.medium,
  });
}

class _IpamEntry {
  final String device;
  final String iface;
  final String ipv4;
  final String ipv6;
  final String vlan;
  final String role;

  const _IpamEntry({
    required this.device,
    required this.iface,
    required this.ipv4,
    required this.ipv6,
    required this.vlan,
    required this.role,
  });
}

/// Generates IPAM CSV, Cabling Schedule CSV, HLD/LLD Markdown, Mermaid diagrams,
/// and standalone SVG topology diagrams offline with secret redaction.
class EngineeringDocExportService {
  const EngineeringDocExportService._();

  static EngineeringDocBundle fromPlan(NetworkIntent plan) {
    final safeTitle = _clean(
      plan.projectName.trim().isEmpty ? 'Network-Design' : plan.projectName,
    );
    final rows = AddressTable.rows(plan);
    final ipam = [
      for (final r in rows)
        _IpamEntry(
          device: r.device,
          iface: r.iface,
          ipv4: r.ipv4,
          ipv6: r.ipv6,
          vlan: r.vlan,
          role: _nodeTypeOf(plan, r.device),
        ),
    ];

    final links = [
      for (final l in plan.links)
        _DocLink(
          a: l.a,
          aIf: l.aIf,
          b: l.b,
          bIf: l.bIf,
          medium: (l.cable ?? '').trim().isEmpty ? 'copper' : l.cable!.trim(),
        ),
    ];

    final nodes = [
      for (final n in plan.nodes)
        _DocNode(
          name: n.name,
          type: n.type,
          subtitle: _firstIpForNode(ipam, n.name),
        ),
    ];

    return _buildBundle(
      title: safeTitle,
      routingSummary: plan.routing,
      vlans: plan.vlans,
      nodes: nodes,
      links: links,
      ipam: ipam,
    );
  }

  static EngineeringDocBundle fromPktInspection(LabFileInspection file) {
    final safeTitle = _clean(
      file.name.replaceAll(RegExp(r'\.pkt$', caseSensitive: false), ''),
    );
    final ev = file.evidence;
    final vlans = <int>{};
    final ipam = <_IpamEntry>[];

    for (final dev in ev.devices) {
      vlans.addAll(dev.vlanIds);
      for (final iface in dev.parsed.interfaces.values) {
        final cidr = iface.ipCidr;
        final vlanStr = iface.accessVlan != null
            ? '${iface.accessVlan}'
            : iface.isTrunk
            ? 'trunk'
            : '';
        if (iface.accessVlan != null) vlans.add(iface.accessVlan!);
        if (cidr != null || vlanStr.isNotEmpty) {
          ipam.add(
            _IpamEntry(
              device: dev.name,
              iface: iface.name,
              ipv4: cidr ?? '',
              ipv6: '',
              vlan: vlanStr,
              role: dev.type,
            ),
          );
        }
      }
      if (dev.parsed.interfaces.isEmpty && dev.ports.isNotEmpty) {
        for (final port in dev.ports) {
          final ip = '${port['ip'] ?? ''}'.trim();
          final mask = '${port['mask'] ?? ''}'.trim();
          final pName = '${port['name'] ?? 'Fa0'}'.trim();
          final cidr = (ip.isNotEmpty && mask.isNotEmpty)
              ? (LabIpv4.cidrOf(ip, mask) ?? ip)
              : ip;
          if (cidr.isNotEmpty) {
            ipam.add(
              _IpamEntry(
                device: dev.name,
                iface: pName,
                ipv4: cidr,
                ipv6: '',
                vlan: '',
                role: dev.type,
              ),
            );
          }
        }
      }
    }

    final links = [
      for (final l in ev.links)
        _DocLink(
          a: l.a,
          aIf: l.aIf,
          b: l.b,
          bIf: l.bIf,
          medium: l.cable.trim().isEmpty ? 'copper' : l.cable.trim(),
        ),
    ];

    final nodes = [
      for (final d in ev.devices)
        _DocNode(
          name: d.name,
          type: d.kind.isEmpty ? 'device' : d.kind,
          subtitle: d.primaryAddress ?? _firstIpForNode(ipam, d.name),
        ),
    ];

    final sortedVlans = vlans.toList()..sort();
    return _buildBundle(
      title: safeTitle.isEmpty ? 'Packet-Tracer-Lab' : safeTitle,
      routingSummary: 'observed in .pkt',
      vlans: sortedVlans,
      nodes: nodes,
      links: links,
      ipam: ipam,
    );
  }

  static EngineeringDocBundle _buildBundle({
    required String title,
    required String routingSummary,
    required List<int> vlans,
    required List<_DocNode> nodes,
    required List<_DocLink> links,
    required List<_IpamEntry> ipam,
  }) {
    final ipamCsv = _buildIpamCsv(ipam);
    final cablingCsv = _buildCablingCsv(links);
    final mermaid = _buildMermaid(nodes, links);
    final svg = _buildSvg(title, nodes, links);
    final md = _buildMarkdown(
      title: title,
      routingSummary: routingSummary,
      vlans: vlans,
      nodes: nodes,
      links: links,
      ipam: ipam,
      mermaid: mermaid,
    );

    final html = _buildHtml(
      title: title,
      routingSummary: routingSummary,
      vlans: vlans,
      nodes: nodes,
      links: links,
      ipam: ipam,
      svg: svg,
    );

    return EngineeringDocBundle(
      projectName: title,
      ipamCsv: NetworkIntent.redactSecrets(ipamCsv),
      cablingCsv: NetworkIntent.redactSecrets(cablingCsv),
      hldLldMarkdown: NetworkIntent.redactSecrets(md),
      mermaidDiagram: NetworkIntent.redactSecrets(mermaid),
      svgDiagram: NetworkIntent.redactSecrets(svg),
      htmlReport: NetworkIntent.redactSecrets(html),
    );
  }

  /// The printable report: every dynamic value goes through [_xml], the
  /// topology SVG is embedded inline, and there are no external assets -
  /// the file works offline and prints as-is.
  static String _buildHtml({
    required String title,
    required String routingSummary,
    required List<int> vlans,
    required List<_DocNode> nodes,
    required List<_DocLink> links,
    required List<_IpamEntry> ipam,
    required String svg,
  }) {
    String row(List<String> cells) =>
        '<tr>${cells.map((c) => '<td>${_xml(c)}</td>').join()}</tr>';
    final b = StringBuffer()
      ..writeln('<!DOCTYPE html>')
      ..writeln('<html lang="en"><head><meta charset="utf-8">')
      ..writeln('<title>${_xml(title)} — Network Engineering Report</title>')
      ..writeln(
        '<style>'
        'body{font-family:system-ui,sans-serif;margin:2rem;color:#111}'
        'table{border-collapse:collapse;margin:0.5rem 0 1.5rem}'
        'th,td{border:1px solid #999;padding:0.3rem 0.6rem;text-align:left}'
        'th{background:#eee}svg{max-width:100%;height:auto}'
        '@media print{body{margin:1rem}}'
        '</style></head><body>',
      )
      ..writeln('<h1>${_xml(title)} — Network Engineering Report</h1>')
      ..writeln(
        '<p>${nodes.length} devices · ${links.length} links · '
        'Routing: ${_xml(routingSummary)} · '
        'VLANs: ${_xml(vlans.isEmpty ? 'None / Flat' : vlans.join(', '))}</p>',
      )
      ..writeln('<h2>Topology</h2>')
      ..writeln(svg)
      ..writeln('<h2>Device inventory</h2><table>')
      ..writeln('<tr><th>Device</th><th>Type</th><th>Primary address</th></tr>')
      ..writeln(nodes.map((n) => row([n.name, n.type, n.subtitle])).join('\n'))
      ..writeln('</table><h2>IPAM</h2><table>')
      ..writeln(
        '<tr><th>Device</th><th>Interface</th><th>IPv4</th>'
        '<th>IPv6</th><th>VLAN</th><th>Role</th></tr>',
      )
      ..writeln(
        ipam
            .map(
              (r) => row([r.device, r.iface, r.ipv4, r.ipv6, r.vlan, r.role]),
            )
            .join('\n'),
      )
      ..writeln('</table><h2>Cabling</h2><table>')
      ..writeln(
        '<tr><th>Link</th><th>Side A</th><th>Side B</th><th>Medium</th></tr>',
      )
      ..writeln(
        [
          for (var i = 0; i < links.length; i++)
            row([
              'L${i + 1}',
              '${links[i].a}:${links[i].aIf}',
              '${links[i].b}:${links[i].bIf}',
              links[i].medium,
            ]),
        ].join('\n'),
      )
      ..writeln('</table></body></html>');
    return b.toString().trimRight();
  }

  static String _buildIpamCsv(List<_IpamEntry> ipam) {
    final b = StringBuffer()
      ..writeln('Device,Role,Interface,IPv4,SubnetMask,IPv6,VLAN');
    for (final r in ipam) {
      var mask = '';
      if (r.ipv4.contains('/')) {
        final p = int.tryParse(r.ipv4.split('/').last.trim());
        if (p != null && p >= 0 && p <= 32) {
          mask = NetworkTools.prefixToMask(p);
        }
      }
      b.writeln(
        [
          _csvCell(r.device),
          _csvCell(r.role),
          _csvCell(r.iface),
          _csvCell(r.ipv4),
          _csvCell(mask),
          _csvCell(r.ipv6),
          _csvCell(r.vlan),
        ].join(','),
      );
    }
    return b.toString().trimRight();
  }

  static String _buildCablingCsv(List<_DocLink> links) {
    final b = StringBuffer()
      ..writeln(
        'LinkID,SideA_Device,SideA_Port,SideB_Device,SideB_Port,Medium',
      );
    for (var i = 0; i < links.length; i++) {
      final l = links[i];
      b.writeln(
        [
          _csvCell('L${i + 1}'),
          _csvCell(l.a),
          _csvCell(l.aIf),
          _csvCell(l.b),
          _csvCell(l.bIf),
          _csvCell(l.medium),
        ].join(','),
      );
    }
    return b.toString().trimRight();
  }

  static String _buildMermaid(List<_DocNode> nodes, List<_DocLink> links) {
    final b = StringBuffer()..writeln('flowchart LR');
    final idMap = <String, String>{};
    for (var i = 0; i < nodes.length; i++) {
      final n = nodes[i];
      final safeId = _mermaidId(n.name, i);
      idMap[n.name] = safeId;
      final sub = n.subtitle.isNotEmpty ? ' (${n.subtitle})' : '';
      final label = _clean('${n.name}$sub').replaceAll('"', "'");
      b.writeln('  $safeId["$label"]');
    }
    for (var i = 0; i < links.length; i++) {
      final l = links[i];
      final aId = idMap[l.a] ?? _mermaidId(l.a, 1000 + i);
      final bId = idMap[l.b] ?? _mermaidId(l.b, 2000 + i);
      final edgeLabel = _clean('${l.aIf} - ${l.bIf}').replaceAll('"', "'");
      b.writeln('  $aId ---|"$edgeLabel"| $bId');
    }
    return b.toString().trimRight();
  }

  static String _buildMarkdown({
    required String title,
    required String routingSummary,
    required List<int> vlans,
    required List<_DocNode> nodes,
    required List<_DocLink> links,
    required List<_IpamEntry> ipam,
    required String mermaid,
  }) {
    final b = StringBuffer()
      ..writeln('# $title — Network Engineering HLD / LLD')
      ..writeln()
      ..writeln('## 1. Architecture Overview')
      ..writeln('- **Total Devices:** ${nodes.length}')
      ..writeln('- **Physical/Logical Links:** ${links.length}')
      ..writeln('- **Routing Design:** $routingSummary')
      ..writeln(
        '- **VLANs:** ${vlans.isEmpty ? 'None / Flat' : vlans.join(', ')}',
      )
      ..writeln()
      ..writeln('## 2. Device Inventory')
      ..writeln('| Device | Type | Primary Address |')
      ..writeln('| --- | --- | --- |');
    for (final n in nodes) {
      b.writeln(
        '| ${_md(n.name)} | ${_md(n.type)} | ${_md(n.subtitle.isEmpty ? '-' : n.subtitle)} |',
      );
    }

    b
      ..writeln()
      ..writeln('## 3. IPAM & VLAN Allocation Table')
      ..writeln('| Device | Interface | IPv4 | IPv6 | VLAN |')
      ..writeln('| --- | --- | --- | --- | --- |');
    if (ipam.isEmpty) {
      b.writeln('| - | - | - | - | - |');
    } else {
      for (final r in ipam) {
        b.writeln(
          '| ${_md(r.device)} | ${_md(r.iface)} | ${_md(r.ipv4.isEmpty ? '-' : r.ipv4)} | '
          '${_md(r.ipv6.isEmpty ? '-' : r.ipv6)} | ${_md(r.vlan.isEmpty ? '-' : r.vlan)} |',
        );
      }
    }

    b
      ..writeln()
      ..writeln('## 4. Cabling & Port Schedule')
      ..writeln('| Side A | Port A | Side B | Port B | Medium |')
      ..writeln('| --- | --- | --- | --- | --- |');
    if (links.isEmpty) {
      b.writeln('| - | - | - | - | - |');
    } else {
      for (final l in links) {
        b.writeln(
          '| ${_md(l.a)} | ${_md(l.aIf)} | ${_md(l.b)} | ${_md(l.bIf)} | ${_md(l.medium)} |',
        );
      }
    }

    b
      ..writeln()
      ..writeln('## 5. Topology Diagram (Mermaid)')
      ..writeln('```mermaid')
      ..writeln(mermaid)
      ..writeln('```');
    return b.toString().trimRight();
  }

  static String _buildSvg(
    String title,
    List<_DocNode> nodes,
    List<_DocLink> links,
  ) {
    final tiers = <int, List<_DocNode>>{0: [], 1: [], 2: []};
    for (final n in nodes) {
      final low = n.type.toLowerCase();
      if (low.contains('router') ||
          low.contains('firewall') ||
          low.contains('cloud') ||
          low.contains('modem')) {
        tiers[0]!.add(n);
      } else if (low.contains('switch') || low.contains('wlc')) {
        tiers[1]!.add(n);
      } else {
        tiers[2]!.add(n);
      }
    }
    final activeTiers = [
      for (final t in tiers.entries)
        if (t.value.isNotEmpty) t.value,
    ];
    final maxCols = activeTiers.isEmpty
        ? 1
        : activeTiers.map((t) => t.length).reduce(math.max);
    final width = math.max(760, maxCols * 180 + 80);
    final height = math.max(360, activeTiers.length * 130 + 110);

    final pos = <String, ({double cx, double cy})>{};
    for (var rowIdx = 0; rowIdx < activeTiers.length; rowIdx++) {
      final row = activeTiers[rowIdx];
      final y = 90.0 + rowIdx * 130.0;
      final step = width / (row.length + 1);
      for (var col = 0; col < row.length; col++) {
        pos[row[col].name] = (cx: step * (col + 1), cy: y);
      }
    }

    final b = StringBuffer()
      ..writeln(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $width $height" '
        'width="$width" height="$height">',
      )
      ..writeln('  <rect width="100%" height="100%" fill="#f8fafc" />')
      ..writeln(
        '  <text x="24" y="34" font-family="Segoe UI, Arial, sans-serif" '
        'font-size="16" font-weight="700" fill="#0f172a">'
        '${_xml(title)}</text>',
      );

    // Draw edges first
    for (final l in links) {
      final p1 = pos[l.a];
      final p2 = pos[l.b];
      if (p1 == null || p2 == null) continue;
      final mx = (p1.cx + p2.cx) / 2;
      final my = (p1.cy + p2.cy) / 2 - 4;
      final stroke = l.medium.contains('fiber')
          ? '#d97706'
          : l.medium.contains('serial')
          ? '#dc2626'
          : '#475569';
      b
        ..writeln(
          '  <line x1="${p1.cx.toStringAsFixed(1)}" y1="${p1.cy.toStringAsFixed(1)}" '
          'x2="${p2.cx.toStringAsFixed(1)}" y2="${p2.cy.toStringAsFixed(1)}" '
          'stroke="$stroke" stroke-width="2" />',
        )
        ..writeln(
          '  <text x="${mx.toStringAsFixed(1)}" y="${my.toStringAsFixed(1)}" '
          'text-anchor="middle" font-family="monospace" font-size="10" fill="#334155">'
          '${_xml('${l.aIf}-${l.bIf}')}</text>',
        );
    }

    // Draw nodes
    for (final n in nodes) {
      final p = pos[n.name];
      if (p == null) continue;
      const boxW = 136.0;
      const boxH = 48.0;
      final x = p.cx - boxW / 2;
      final y = p.cy - boxH / 2;
      final fill = _nodeColor(n.type);
      b
        ..writeln(
          '  <rect x="${x.toStringAsFixed(1)}" y="${y.toStringAsFixed(1)}" '
          'width="$boxW" height="$boxH" rx="8" fill="$fill" stroke="#1e293b" stroke-width="1.5" />',
        )
        ..writeln(
          '  <text x="${p.cx.toStringAsFixed(1)}" y="${(p.cy - 2).toStringAsFixed(1)}" '
          'text-anchor="middle" font-family="Segoe UI, Arial, sans-serif" '
          'font-size="12" font-weight="700" fill="#0f172a">${_xml(n.name)}</text>',
        );
      final sub = n.subtitle.isNotEmpty ? n.subtitle : n.type;
      b.writeln(
        '  <text x="${p.cx.toStringAsFixed(1)}" y="${(p.cy + 14).toStringAsFixed(1)}" '
        'text-anchor="middle" font-family="monospace" font-size="10" fill="#334155">'
        '${_xml(sub)}</text>',
      );
    }

    b.writeln('</svg>');
    return b.toString().trimRight();
  }

  static String _nodeColor(String type) {
    final low = type.toLowerCase();
    if (low.contains('router')) return '#dbeafe';
    if (low.contains('firewall')) return '#fee2e2';
    if (low.contains('switch')) return '#dcfce7';
    if (low.contains('server')) return '#fef3c7';
    return '#f1f5f9';
  }

  static String _nodeTypeOf(NetworkIntent plan, String device) {
    for (final n in plan.nodes) {
      if (n.name == device) return n.type;
    }
    return '';
  }

  static String _firstIpForNode(List<_IpamEntry> ipam, String device) {
    for (final e in ipam) {
      if (e.device == device && e.ipv4.isNotEmpty) return e.ipv4;
    }
    return '';
  }

  static String _mermaidId(String raw, int fallback) {
    final clean = raw.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
    return clean.isEmpty ? 'node_$fallback' : 'n_$clean';
  }

  static String _csvCell(String raw) {
    final safe = _clean(raw);
    if (safe.contains(',') ||
        safe.contains('"') ||
        safe.contains('\n') ||
        safe.contains('\r')) {
      return '"${safe.replaceAll('"', '""')}"';
    }
    return safe;
  }

  static String _md(String raw) =>
      _clean(raw).replaceAll('|', '\\|').replaceAll('\n', ' ');

  static String _xml(String raw) => _clean(raw)
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _clean(String raw) => NetworkIntent.redactSecrets(raw).trim();
}
