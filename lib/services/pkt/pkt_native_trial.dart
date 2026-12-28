import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../labs/lab_evidence.dart';
import '../labs/lab_submission_service.dart';
import '../labs/lab_working_copy.dart';
import '../pkt_plan_import_service.dart';
import 'pkt_workspace_editor.dart';

/// Only supports correcting a single explicitly confirmed access port on a
/// one-cable endpoint. No change to routing, trunks, ACLs or shutdown state.
class NativeTrial {
  static Future<File> create({
    required LabFileInspection original,
    required String hash,
    required String destination,
    required String switchPort,
    required int observed,
    required int intended,
    required Directory folder,
  }) async {
    final ev = original.evidence;
    if (hash.isEmpty ||
        original.hash != hash ||
        !ev.inventoryComplete ||
        ev.device(destination)?.isHost != true) {
      throw StateError('Saved revision or host not confirmed.');
    }
    final edge = ev.links
        .where((l) => l.a == destination || l.b == destination)
        .toList();
    if (edge.length != 1) {
      throw StateError('Destination needs one unambiguous access link.');
    }
    final link = edge.single;
    final sw = ev.device(link.a == destination ? link.b : link.a);
    final port = link.a == destination ? link.bIf : link.aIf;
    final prefix = sw == null ? '' : '${sw.name} ';
    final p = sw?.portFor(port);
    if (sw == null ||
        !sw.isSwitch ||
        !sw.configurationUsable ||
        p == null ||
        !switchPort.toLowerCase().startsWith(prefix.toLowerCase()) ||
        canonicalInterface(switchPort.substring(prefix.length)) !=
            canonicalInterface(port) ||
        !p.isAccessMode ||
        p.isTrunk ||
        p.isShutdown ||
        p.accessVlan != observed ||
        observed == intended ||
        !sw.definesVlan(intended)) {
      throw StateError(
        'Trial refused: cable, access mode, VLANs or port evidence do not agree.',
      );
    }
    final candidate = await PktWorkspaceEditor.editSwitchPort(
      original,
      sw.name,
      port,
      enabled: true,
      mode: 'access',
      vlans: {intended},
    );
    final reopened = await LabSubmissionService.inspectBytes(
      candidate.bytes,
      'trial-check.pkt',
    );
    await verify(original, reopened, sw.name, port, observed, intended);
    final result = await LabWorkingCopy.write(folder, candidate.bytes);
    final disk = await LabSubmissionService.inspectFile(path: result.path);
    if (disk.hash != reopened.hash) {
      throw StateError(
        'Saved copy differs from verified bytes: ${result.path}',
      );
    }
    return result;
  }

  static Future<void> verify(
    LabFileInspection a,
    LabFileInspection b,
    String sw,
    String port,
    int oldV,
    int newV,
  ) async {
    Never fail(String s) => throw StateError('Reopened file mismatch: $s');
    if (!a.evidence.inventoryComplete || !b.evidence.inventoryComplete) {
      fail('incomplete inventory');
    }
    final left = a.evidence.devices, right = b.evidence.devices;
    if (left.length != right.length) fail('device count');
    for (final d in left) {
      final n = b.evidence.device(d.name);
      if (n == null ||
          d.type != n.type ||
          d.model != n.model ||
          d.configObserved != n.configObserved) {
        fail(d.name);
      }
      if (d.name != sw) {
        if (d.config != n.config ||
            jsonEncode(d.ports) != jsonEncode(n.ports)) {
          fail('${d.name} configuration/ports');
        }
      } else {
        // Compare all global lines including routes/ACLs, and each interface's
        // effective lines. Ignore only the one intended access-VLAN line and
        // explicit no-shutdown (the original target is proven up).
        String global(String config) {
          final out = <String>[];
          var stanza = false;
          for (final raw in config.split('\n')) {
            final l = raw.trim().toLowerCase();
            if (l.startsWith('interface ')) {
              stanza = true;
              continue;
            }
            if (l == '!' || l == 'exit') {
              stanza = false;
              continue;
            }
            if (stanza &&
                (raw.startsWith(RegExp(r'\s')) ||
                    l.startsWith('switchport ') ||
                    l == 'no shutdown')) {
              continue;
            }
            if (l.isNotEmpty) out.add(l);
          }
          return out.join('\n');
        }

        if (global(d.config) != global(n.config)) fail('global configuration');
        final k = canonicalInterface(port);
        if (!setEquals(
          d.parsed.interfaces.keys.toSet(),
          n.parsed.interfaces.keys.toSet(),
        )) {
          fail('interface inventory');
        }
        for (final entry in d.parsed.interfaces.entries) {
          final x = entry.value, y = n.parsed.interfaces[entry.key]!;
          if (entry.key != k) {
            if (!listEquals(x.lines, y.lines)) fail('other port ${x.name}');
          } else {
            List<String> rest(LabInterface i) => i.lines
                .map((l) => l.trim().toLowerCase())
                .where(
                  (l) =>
                      !l.startsWith('switchport access vlan ') &&
                      l != 'no shutdown' &&
                      l != 'switchport mode access',
                )
                .toList();
            if (x.accessVlan != oldV ||
                y.accessVlan != newV ||
                !y.isAccessMode ||
                y.isTrunk ||
                y.isShutdown ||
                !listEquals(rest(x), rest(y))) {
              fail('intended port delta');
            }
          }
        }
      }
      if (!setEquals(d.vlanIds.toSet(), n.vlanIds.toSet())) {
        fail('declared VLANs');
      }
    }
    List<String> links(LabEvidence e) =>
        e.links
            .map((l) => jsonEncode([l.a, l.aIf, l.b, l.bIf, l.cable]))
            .toList()
          ..sort();
    if (!listEquals(links(a.evidence), links(b.evidence))) fail('cables/ports');
    final aPos = (await PktPlanImportService.fromBytesInBackground(
      a.bytes,
    )).intent.layout;
    final bPos = (await PktPlanImportService.fromBytesInBackground(
      b.bytes,
    )).intent.layout;
    if (aPos.isEmpty || !mapEquals(aPos, bPos)) fail('device coordinates');
  }
}
