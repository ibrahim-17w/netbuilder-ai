import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals, mapEquals;

import '../labs/lab_evidence.dart';
import '../labs/lab_submission_service.dart';
import '../labs/lab_working_copy.dart';
import '../pkt_plan_import_service.dart';
import 'pkt_workspace_editor.dart';

/// One explicit saved IPv4 static next-hop replacement. No recursive, ECMP,
/// IPv6, VRF, tracked, route-policy, default-gateway or default-route inference.
typedef PktRouteRepairReview = ({
  String hash,
  String router,
  String before,
  String after,
  String neighbor,
  String port,
});

abstract final class PktStaticRouteRepair {
  static final _ipv4 = RegExp(
    r'^(?:0|[1-9]\d{0,2})(?:\.(?:0|[1-9]\d{0,2})){3}$',
  );

  static PktRouteRepairReview? review(
    LabFileInspection file, {
    required String router,
    required String prefix,
    required String currentHop,
    required String newHop,
  }) {
    final e = file.evidence;
    if (!PktWorkspaceEditor.supportsTopologyEdits(e) || file.hash.isEmpty) {
      return null;
    }
    final devices = e.devices.where((d) => d.name == router.trim()).toList();
    if (devices.length != 1) return null;
    final device = devices.single;
    if (!device.isRouter || !device.configurationUsable) return null;
    final prefixParts = prefix.trim().split('/');
    final old = _address(currentHop);
    final next = _address(newHop);
    if (prefixParts.length != 2 ||
        old == null ||
        next == null ||
        old.address == next.address ||
        old.address == 0 ||
        next.address == 0) {
      return null;
    }
    final net = _address(prefixParts.first);
    final len = int.tryParse(prefixParts.last);
    if (net == null || len == null || len < 0 || len > 32) return null;
    final range = LabIpv4(net.address, len);
    if (range.network != net.address) return null;
    final group = 'ip route ${prefixParts.first} ${_dotted(range.mask)}';
    final before = '$group ${currentHop.trim()}';
    final after = '$group ${newHop.trim()}';
    final matches = _normalized(
      device.config,
    ).where((l) => l == group || l.startsWith('$group ')).toList();
    if (matches.length != 1 || matches.single != before) return null;

    // Only an adjacent, directly connected L3 endpoint is admissible.
    final owners = <(LabDevice, LabInterface)>[];
    for (final d in e.devices) {
      for (final iface in d.parsed.interfaces.values) {
        final address = LabIpv4.tryParse(iface.ipCidr ?? '');
        if (address?.address == next.address) owners.add((d, iface));
      }
    }
    if (owners.length != 1) return null;
    final (peer, peerPort) = owners.single;
    if (peer.name == device.name ||
        peerPort.isShutdown ||
        !peer.configurationUsable ||
        !peer.isRouter) {
      return null;
    }
    final direct = e.links.where((link) {
      final a =
          link.a == device.name &&
          link.b == peer.name &&
          canonicalInterface(link.bIf) == canonicalInterface(peerPort.name);
      final b =
          link.b == device.name &&
          link.a == peer.name &&
          canonicalInterface(link.aIf) == canonicalInterface(peerPort.name);
      return a || b;
    }).toList();
    if (direct.length != 1) return null;
    final link = direct.single;
    final localPort = device.parsed.interfaceNamed(
      link.a == device.name ? link.aIf : link.bIf,
    );
    if (localPort == null || localPort.isShutdown) return null;
    final local = LabIpv4.tryParse(localPort.ipCidr ?? '');
    final remote = LabIpv4.tryParse(peerPort.ipCidr ?? '');
    if (local == null ||
        remote == null ||
        !LabIpv4.sameSubnet(local, remote) ||
        local.address == remote.address ||
        local.prefix < 1 ||
        local.prefix > 31) {
      return null;
    }
    final broadcast = local.network | (0xffffffff ^ local.mask);
    if (local.prefix < 31 &&
        [local.network, broadcast].any(
          (address) => address == local.address || address == remote.address,
        )) {
      return null;
    }
    // Do not change route domains accidentally based on similar IP ranges.
    if ([localPort, peerPort].any(
      (port) => port.lines.any(
        (l) => RegExp(r'\bvrf\b', caseSensitive: false).hasMatch(l),
      ),
    )) {
      return null;
    }

    return (
      hash: file.hash,
      router: device.name,
      before: before,
      after: after,
      neighbor: peer.name,
      port: localPort.name,
    );
  }

  static Future<({File file, LabFileInspection inspected})> createCopy(
    LabFileInspection source,
    PktRouteRepairReview approved,
    Directory folder,
  ) async {
    final original = await LabSubmissionService.inspectBytes(
      source.bytes,
      source.name,
    );
    final parts = approved.before.split(' ');
    final next = approved.after.split(' ');
    if (parts.length != 5 || next.length != 5) _reject();
    final len = LabIpv4.prefixOfMask(parts[3]);
    if (len == null) _reject();
    final current = review(
      original,
      router: approved.router,
      prefix: '${parts[2]}/$len',
      currentHop: parts[4],
      newHop: next[4],
    );
    if (current != approved) _reject();
    final candidate = await PktWorkspaceEditor.replaceReviewedStaticRoute(
      original,
      approved.router,
      approved.before,
      approved.after,
    );
    await _assertDelta(original, candidate, approved);
    final copied = await LabWorkingCopy.write(
      folder,
      candidate.bytes,
      retested: true,
    );
    try {
      final reopened = await LabSubmissionService.inspectFile(
        path: copied.path,
      );
      if (reopened.hash != candidate.hash) _reject();
      return (file: copied, inspected: reopened);
    } catch (_) {
      try {
        await copied.delete();
      } on FileSystemException {
        // Only our new copy is eligible for cleanup.
      }
      rethrow;
    }
  }

  static Future<void> _assertDelta(
    LabFileInspection original,
    LabFileInspection updated,
    PktRouteRepairReview approved,
  ) async {
    final a = original.evidence, b = updated.evidence;
    if (a.devices.length != b.devices.length ||
        original.hash == updated.hash ||
        !PktWorkspaceEditor.supportsTopologyEdits(b)) {
      _reject();
    }
    List<String> links(LabEvidence evidence) =>
        evidence.links
            .map((l) => jsonEncode([l.a, l.aIf, l.b, l.bIf, l.cable]))
            .toList()
          ..sort();
    if (!listEquals(links(a), links(b))) _reject();
    for (final before in a.devices) {
      final after = b.device(before.name);
      if (after == null ||
          before.model != after.model ||
          before.type != after.type ||
          before.configObserved != after.configObserved ||
          jsonEncode(before.ports) != jsonEncode(after.ports) ||
          !mapEquals(before.serviceStates, after.serviceStates) ||
          !listEquals(before.vlanIds, after.vlanIds) ||
          !_samePools(before, after)) {
        _reject();
      }
      if (before.name != approved.router) {
        if (before.config != after.config) _reject();
        continue;
      }
      final base = _normalized(before.config);
      final next = _normalized(after.config);
      if (next.where((l) => l == approved.after).length != 1 ||
          next.contains(approved.before) ||
          !listEquals(
            base.where((l) => l != approved.before).toList(),
            next.where((l) => l != approved.after).toList(),
          )) {
        _reject();
      }
    }
    final left = (await PktPlanImportService.fromBytesInBackground(
      original.bytes,
    )).intent.layout;
    final right = (await PktPlanImportService.fromBytesInBackground(
      updated.bytes,
    )).intent.layout;
    if (left.isEmpty || !mapEquals(left, right)) _reject();
  }

  static List<String> _normalized(String config) => config
      .split('\n')
      .map((line) => line.trim().replaceAll(RegExp(r'\s+'), ' '))
      .where((line) => line.isNotEmpty)
      .toList();

  static bool _samePools(LabDevice before, LabDevice after) {
    List<List<String?>> fields(LabDevice d) => d.dhcpPools
        .map(
          (p) => [
            p.name,
            p.network,
            p.mask,
            p.gateway,
            p.startIp,
            p.enabled,
            p.source,
          ],
        )
        .toList();
    return jsonEncode(fields(before)) == jsonEncode(fields(after));
  }

  static LabIpv4? _address(String input) =>
      _ipv4.hasMatch(input.trim()) ? LabIpv4.tryParse(input.trim()) : null;
  static String _dotted(int ip) =>
      [24, 16, 8, 0].map((offset) => (ip >> offset) & 255).join('.');
  static Never _reject() => throw const LabSubmitError(
    'The single static route delta could not be verified. No repair copy was kept.',
  );
}
