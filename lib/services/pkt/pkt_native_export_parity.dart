import 'dart:io';
import 'pkt_config_preservation.dart';
import 'package:crypto/crypto.dart' as crypto;
import '../../models/network_intent.dart';
import '../labs/lab_evidence.dart';
import '../pkt_plan_import_service.dart';

/// Reopen exported bytes through the established import API. Report limited
/// evidence instead of substituting planned values for missing saved fields.
class NativeExportParity {
  static Future<List<String>> inspect(
    File file,
    NetworkIntent plan,
    Map<String, dynamic> audit,
    Map<dynamic, dynamic> positions,
  ) async {
    try {
      final bytes = await file.readAsBytes();
      if (audit['artifactHash'] != crypto.sha256.convert(bytes).toString()) {
        return [
          'Export parity unverified: saved file changed or audit fingerprint missing.',
        ];
      }
      final saved = (await PktPlanImportService.fromBytesInBackground(
        bytes,
      )).intent;
      return compare(plan, saved, LabEvidence.fromAudit(audit), positions);
    } catch (_) {
      return [
        'Export parity unverified: the saved file could not be reopened.',
      ];
    }
  }

  static List<String> compare(
    NetworkIntent plan,
    NetworkIntent saved,
    LabEvidence ev,
    Map<dynamic, dynamic> pos,
  ) {
    final out = <String>[], skipped = <String>[];
    if (!ev.inventoryComplete) out.add('Saved inventory incomplete.');
    final names = saved.nodes.map((x) => x.name).toSet();
    for (final d in plan.nodes) {
      if (!names.contains(d.name)) out.add('Device missing: ${d.name}');
    }
    final intendedNames = plan.nodes.map((d) => d.name).toSet();
    for (final name in names.difference(intendedNames)) {
      out.add('Unexpected device: $name');
    }
    if (saved.links.length != plan.links.length) {
      out.add(
        'Cable count: expected ${plan.links.length}, reopened ${saved.links.length}.',
      );
    }
    for (final a in plan.addressing) {
      if (!saved.addressing.any(
        (s) =>
            s.node == a.node &&
            canonicalInterface(s.iface) == canonicalInterface(a.iface) &&
            s.ipCidr == a.ipCidr,
      )) {
        out.add('IPv4/prefix not matched: ${a.node} ${a.iface} ${a.ipCidr}');
      }
    }
    String ends(String a, String ai, String b, String bi) => ([
      '$a:${canonicalInterface(ai)}',
      '$b:${canonicalInterface(bi)}',
    ]..sort()).join(' / ');
    final links = saved.links.map((l) => ends(l.a, l.aIf, l.b, l.bIf)).toSet();
    for (final l in plan.links) {
      if (l.aIf.isEmpty || l.bIf.isEmpty) {
        skipped.add('unspecified cable ports');
        continue;
      }
      final key = ends(l.a, l.aIf, l.b, l.bIf);
      if (!links.contains(key)) out.add('Cable/port mismatch: $key');
    }
    for (final vlan in plan.vlans) {
      if (!ev.devices.any((d) => d.isSwitch && d.definesVlan(vlan))) {
        out.add('VLAN $vlan not found on a saved switch.');
      }
    }
    for (final i in plan.interfaces) {
      final p = ev.device(i.device)?.portFor(i.iface);
      if (i.accessVlan != null && p?.accessVlan != i.accessVlan) {
        out.add(
          'Access VLAN mismatch: ${i.device} ${i.iface} (expected ${i.accessVlan})',
        );
      }
      if (i.mode == 'trunk' && p?.isTrunk != true) {
        out.add('Trunk missing: ${i.device} ${i.iface}');
      }
    }
    for (final r in plan.routingInstances) {
      final d = ev.device(r.device);
      if (d?.configurationUsable != true) {
        out.add('Routing configuration unavailable: ${r.device}');
        continue;
      }
      final lines = d!.config
          .trim()
          .toLowerCase()
          .split('\n')
          .map((s) => s.trim().replaceAll(RegExp(r'\s+'), ' '))
          .toList();
      if (r.protocol == 'ospf' &&
          r.processId != null &&
          !lines.contains('router ospf ${r.processId}')) {
        out.add('OSPF process ID mismatch: ${r.device}');
      }
      if (r.protocol != 'static' &&
          !lines.any(
            (s) =>
                s == 'router ${r.protocol}' ||
                s.startsWith('router ${r.protocol} '),
          )) {
        out.add('Routing process missing: ${r.device} ${r.protocol}');
      }
      for (final route in r.staticRoutes) {
        final bits = route.prefixLength;
        if (bits < 0 || bits > 32) {
          out.add('Invalid intended route prefix');
          continue;
        }
        final n = bits == 0 ? 0 : 0xffffffff << (32 - bits),
            mask = [24, 16, 8, 0].map((s) => (n >> s) & 255).join('.');
        final line = 'ip route ${route.prefix} $mask ${route.nextHop}';
        if (!lines.any((s) => s == line || s.startsWith('$line '))) {
          out.add(
            'Static route mismatch: ${r.device} ${route.prefix}/$bits via ${route.nextHop}',
          );
        }
      }
    }
    if (plan.routingInstances.isEmpty && !['', 'none'].contains(plan.routing)) {
      skipped.add('no per-router intent to compare');
    }
    for (final e in pos.entries) {
      final xy = e.value, p = saved.layout[e.key];
      if (xy is! List || xy.length != 2 || xy[0] is! num || xy[1] is! num) {
        skipped.add('unsupported planned coordinate');
        continue;
      }
      if (p == null || (p.dx - xy[0]).abs() > 1 || (p.dy - xy[1]).abs() > 1) {
        out.add('Position mismatch: ${e.key}');
      }
    }
    if (pos.isEmpty) skipped.add('no explicit coordinates in export plan');
    return [
      ...PktConfigPreservation.compare(
        plan.importedConfigDigests,
        saved.importedConfigDigests,
      ),
      ...out,
      if (out.isEmpty) 'No mismatch among compared saved fields.',
      if (skipped.isNotEmpty) 'Not compared: ${skipped.toSet().join("; ")}.',
      'Saved-file comparison only; no live Packet Tracer test.',
    ];
  }
}
