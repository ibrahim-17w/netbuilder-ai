import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../labs/lab_evidence.dart';
import '../labs/lab_submission_service.dart';
import '../labs/lab_working_copy.dart';
import '../pkt_analysis_chat.dart';
import '../pkt_plan_import_service.dart';
import 'pkt_workspace_editor.dart';

class PktTrunkRepairReview {
  final PktTrunkProposal? proposal;
  final String reason;
  final String? checkDevice, checkCommand;

  const PktTrunkRepairReview(
    this.reason, {
    this.proposal,
    this.checkDevice,
    this.checkCommand,
  });
}

class PktTrunkProposal {
  final String hash, source, destination, sourceIp, destinationIp, device, port;
  final int vlan;
  final Set<int> beforeVlans;
  final List<String> path;

  PktTrunkProposal._(
    this.hash,
    this.source,
    this.destination,
    this.sourceIp,
    this.destinationIp,
    this.device,
    this.port,
    this.vlan,
    Set<int> old,
    List<String> nodes,
  ) : beforeVlans = Set.unmodifiable(old),
      path = List.unmodifiable(nodes);

  Set<int> get afterVlans => {...beforeVlans, vlan};
  String get cli => 'switchport trunk allowed vlan add $vlan';

  bool _same(PktTrunkProposal other) =>
      hash == other.hash &&
      source == other.source &&
      destination == other.destination &&
      sourceIp == other.sourceIp &&
      destinationIp == other.destinationIp &&
      device == other.device &&
      port == other.port &&
      vlan == other.vlan &&
      setEquals(beforeVlans, other.beforeVlans) &&
      listEquals(path, other.path);
}

class PktTrunkTrial {
  final File file;
  final PktAnalysisReply before, after;

  const PktTrunkTrial(this.file, this.before, this.after);
}

typedef _End = ({LabDevice device, LabInterface port});

/// A bounded same-subnet access-to-access repair. Never bypasses security
/// policy, edits the source, or sends network traffic.
abstract final class PktTrunkRepair {
  static PktAnalysisReply _ping(
    LabFileInspection file,
    String from,
    String to,
    String? sourceIp,
    String? destinationIp,
  ) => PktAnalysisChat.checkPing(
    PktAnalysisChat.snapshot(
      file.audit,
      path: '',
      name: file.name,
      forPing: true,
    ),
    source: from,
    destination: to,
    sourceIp: sourceIp,
    destinationIp: destinationIp,
  );

  static PktTrunkRepairReview review(
    LabFileInspection file, {
    required String source,
    required String destination,
    String? sourceIp,
    String? destinationIp,
  }) {
    final ev = file.evidence;
    PktTrunkRepairReview need(String reason, String device, String command) =>
        PktTrunkRepairReview(
          reason,
          checkDevice: device,
          checkCommand: command,
        );
    if (file.hash.isEmpty ||
        !ev.decoded ||
        !PktWorkspaceEditor.supportsTopologyEdits(ev)) {
      return const PktTrunkRepairReview(
        'The save does not identify a complete, unique topology. Re-save the lab before proposing a repair.',
      );
    }
    final from = ev.device(source), to = ev.device(destination);
    if (from == null ||
        to == null ||
        !from.isHost ||
        !to.isHost ||
        from.name == to.name) {
      return const PktTrunkRepairReview(
        'Choose two distinct saved hosts for this same-VLAN repair.',
      );
    }
    final reply = _ping(file, from.name, to.name, sourceIp, destinationIp);
    final path = reply.pingPath;
    if (path.length < 4 ||
        path.first != from.name ||
        path.last != to.name ||
        path.toSet().length != path.length) {
      return const PktTrunkRepairReview(
        'The recorded ping path does not identify a host-to-host switched transit path.',
      );
    }

    final pairs = <(String, String)>[];
    for (var i = 0; i + 1 < path.length; i++) {
      final a = path[i], b = path[i + 1];
      final links = ev.links
          .where((l) => (l.a == a && l.b == b) || (l.a == b && l.b == a))
          .toList();
      if (links.length != 1 ||
          _alternatePath(ev, from.name, to.name, links.single)) {
        return const PktTrunkRepairReview(
          'Parallel or alternate cables make the selected forwarding path ambiguous. No repair is proposed.',
        );
      }
      final l = links.single;
      pairs.add(l.a == a ? (l.aIf, l.bIf) : (l.bIf, l.aIf));
    }
    bool uniquePort(String name, String port) =>
        port.trim().isNotEmpty &&
        ev.links
                .where(
                  (l) =>
                      (l.a == name &&
                          canonicalInterface(l.aIf) ==
                              canonicalInterface(port)) ||
                      (l.b == name &&
                          canonicalInterface(l.bIf) ==
                              canonicalInterface(port)),
                )
                .length ==
            1;
    _End? end(String name, String port) {
      final d = ev.device(name);
      final swport = d?.parsed.interfaceNamed(port);
      if (d == null ||
          !d.isSwitch ||
          !d.configurationUsable ||
          !uniquePort(name, port) ||
          swport == null ||
          swport.isShutdown) {
        return null;
      }
      return (device: d, port: swport);
    }

    final sourceEdge = end(path[1], pairs.first.$2);
    final destEdge = end(path[path.length - 2], pairs.last.$1);
    for (final pair in [
      (sourceEdge, path[1], pairs.first.$2),
      (destEdge, path[path.length - 2], pairs.last.$1),
    ]) {
      if (pair.$1 == null ||
          !_exactMode(pair.$1!.port, 'access') ||
          _accessVlan(pair.$1!.port) == null) {
        final port = pair.$3;
        return need(
          'The host-facing port lacks one explicit, enabled access VLAN.',
          pair.$2,
          port.isEmpty
              ? 'show interfaces switchport'
              : 'show interfaces $port switchport',
        );
      }
    }
    final vlan = _accessVlan(sourceEdge!.port)!;
    if (_accessVlan(destEdge!.port) != vlan) {
      return const PktTrunkRepairReview(
        'The host-facing ports declare different access VLANs. Their intended assignment is ambiguous.',
      );
    }
    if (!uniquePort(from.name, pairs.first.$1) ||
        !uniquePort(to.name, pairs.last.$2)) {
      return const PktTrunkRepairReview(
        'One host-facing cable does not identify a unique saved interface.',
      );
    }
    final sa = _hostAddress(from, pairs.first.$1, sourceIp),
        da = _hostAddress(to, pairs.last.$2, destinationIp);
    if (sa == null || da == null) {
      return const PktTrunkRepairReview(
        'The selected addresses are not both recorded on the exact host cable interfaces. Verify and re-save them first.',
      );
    }
    if (sa.address == da.address || !LabIpv4.sameSubnet(sa, da)) {
      return const PktTrunkRepairReview(
        'The selected addresses are not distinct members of the same saved IPv4 subnet.',
      );
    }

    final missing = <(_End, Set<int>)>[];
    for (var i = 1; i + 1 < pairs.length; i++) {
      final names = (path[i], path[i + 1]);
      final l = end(names.$1, pairs[i].$1), r = end(names.$2, pairs[i].$2);
      for (final p in [(l, names.$1), (r, names.$2)]) {
        if (ev.device(p.$2)?.isSwitch != true) {
          return const PktTrunkRepairReview(
            'This is not an all-switch path. Routed and appliance paths need different evidence.',
          );
        }
        if (p.$1 == null || !_exactMode(p.$1!.port, 'trunk')) {
          return need(
            'An exact enabled trunk configuration is missing.',
            p.$2,
            'show interfaces trunk',
          );
        }
      }
      final left = l!, right = r!;
      final nativeLeft = _native(left.port), nativeRight = _native(right.port);
      if (nativeLeft == null ||
          nativeRight == null ||
          nativeLeft != nativeRight ||
          nativeLeft == vlan) {
        return need(
          'Native VLAN tagging is uncertain, mismatched, or uses the target VLAN.',
          left.device.name,
          'show interfaces trunk',
        );
      }
      for (final trunk in [left, right]) {
        final allowed = _allowList(trunk.port);
        if (allowed == null) {
          return need(
            'The saved trunk allow-list is not explicit enough to prove a single omission.',
            trunk.device.name,
            'show interfaces trunk',
          );
        }
        if (!allowed.contains(vlan)) missing.add((trunk, allowed));
      }
    }
    for (final name in path.skip(1).take(path.length - 2)) {
      final sw = ev.device(name)!;
      if (!sw.definesVlan(vlan)) {
        return need(
          'VLAN $vlan is not confirmed in this switch’s saved VLAN database.',
          name,
          'show vlan id $vlan',
        );
      }
      if (sw.config
          .split('\n')
          .any(
            (line) => RegExp(
              r'^\s*(?:(?:ip|ipv6|mac)\s+(?:access-group|traffic-filter)|vlan\s+filter|private-vlan|switchport\s+protected|vlan\s+access-map|channel-group)\b',
              caseSensitive: false,
            ).hasMatch(line),
          )) {
        return const PktTrunkRepairReview(
          'Saved filtering or aggregation needs manual review. No rule or trunk is changed.',
        );
      }
    }
    if (missing.length != 1) {
      return PktTrunkRepairReview(
        missing.isEmpty
            ? 'No trunk on the saved path omits VLAN $vlan.'
            : 'More than one trunk end omits VLAN $vlan. This is not a single-change repair.',
      );
    }
    if (reply.pingStatus != PktPingStatus.blocked) {
      return const PktTrunkRepairReview(
        'The same offline ping check did not confirm a blocked path. No trial is proposed.',
      );
    }
    final (target, old) = missing.single;
    final proposal = PktTrunkProposal._(
      file.hash,
      from.name,
      to.name,
      LabIpv4.text(sa.address),
      LabIpv4.text(da.address),
      target.device.name,
      target.port.name,
      vlan,
      old,
      path,
    );
    final label = '${proposal.device} ${proposal.port}';
    return PktTrunkRepairReview(
      'Both saved access ports use VLAN $vlan. Every other trunk end on the unique path permits it; $label omits it.',
      proposal: proposal,
    );
  }

  static bool _alternatePath(
    LabEvidence ev,
    String start,
    String stop,
    LabLink omitted,
  ) {
    final seen = {start};
    final queue = [start];
    final adjacency = <String, List<String>>{};
    for (final l in ev.links) {
      if (identical(l, omitted)) continue;
      adjacency.putIfAbsent(l.a, () => []).add(l.b);
      adjacency.putIfAbsent(l.b, () => []).add(l.a);
    }
    for (var i = 0; i < queue.length; i++) {
      for (final next in adjacency[queue[i]] ?? const <String>[]) {
        if (next == stop) return true;
        if (seen.add(next)) queue.add(next);
      }
    }
    return false;
  }

  static LabIpv4? _hostAddress(LabDevice host, String port, String? selected) {
    final row = host.savedPort(port);
    if (row == null) return null;
    final cidr = LabIpv4.cidrOf(
      row['ip']?.toString() ?? '',
      row['mask']?.toString() ?? '',
    );
    if (cidr == null) return null;
    final ip = LabIpv4.tryParse(cidr)!;
    if (selected != null && LabIpv4.tryParse(selected)?.address != ip.address) {
      return null;
    }
    return ip;
  }

  static List<String> _lines(LabInterface p) =>
      p.lines.map((e) => e.trim().toLowerCase()).toList();
  static bool _exactMode(LabInterface p, String value) {
    final modes = _lines(
      p,
    ).where((line) => line.startsWith('switchport mode ')).toList();
    return modes.length == 1 && modes.single == 'switchport mode $value';
  }

  static int? _vlan(String raw) {
    final n = int.tryParse(raw.trim());
    return n == null || n < 1 || n > 4094 ? null : n;
  }

  static int? _singleVlan(LabInterface p, String prefix, {int? defaultVlan}) {
    final rows = _lines(p).where((line) => line.startsWith(prefix)).toList();
    return rows.isEmpty
        ? defaultVlan
        : rows.length == 1
        ? _vlan(rows.single.substring(prefix.length))
        : null;
  }

  static int? _accessVlan(LabInterface p) =>
      _singleVlan(p, 'switchport access vlan ');
  static int? _native(LabInterface p) =>
      _singleVlan(p, 'switchport trunk native vlan ', defaultVlan: 1);

  static const _allowedPrefix = 'switchport trunk allowed vlan ';
  static Set<int>? _allowList(LabInterface p) {
    final rows = _lines(p).where((l) => l.startsWith(_allowedPrefix)).toList();
    if (rows.length != 1) return null;
    final value = rows.single.substring(_allowedPrefix.length);
    if (value == 'all') return {for (var v = 1; v <= 4094; v++) v};
    if (value == 'none') return {};
    final out = <int>{};
    for (final token in value.split(',')) {
      final m = RegExp(r'^(\d+)(?:-(\d+))?$').firstMatch(token.trim());
      if (m == null) return null;
      final first = _vlan(m[1]!), last = _vlan(m[2] ?? m[1]!);
      if (first == null || last == null || first > last) return null;
      for (var v = first; v <= last; v++) {
        out.add(v);
      }
    }
    return out;
  }

  /// Reverify the proposal against inspected bytes before and after making
  /// the isolated candidate; publish only after the original check improves.
  static Future<PktTrunkTrial> createTrial(
    LabFileInspection original,
    PktTrunkProposal proposal,
    Directory folder,
  ) async {
    final verified = await LabSubmissionService.inspectBytes(
      original.bytes,
      original.name,
    );
    PktAnalysisReply ping(LabFileInspection f) => _ping(
      f,
      proposal.source,
      proposal.destination,
      proposal.sourceIp,
      proposal.destinationIp,
    );
    final refreshed = review(
      verified,
      source: proposal.source,
      destination: proposal.destination,
      sourceIp: proposal.sourceIp,
      destinationIp: proposal.destinationIp,
    ).proposal;
    if (original.hash != verified.hash ||
        refreshed == null ||
        !proposal._same(refreshed)) {
      throw StateError(
        'The saved revision or exact trunk proposal has changed.',
      );
    }
    final before = ping(verified);
    final edited = await PktWorkspaceEditor.addAllowedTrunkVlan(
      verified,
      proposal.device,
      proposal.port,
      observed: proposal.beforeVlans,
      vlan: proposal.vlan,
    );
    final after = ping(edited);
    await _verifyDelta(verified, edited, proposal);
    if (before.pingStatus != PktPingStatus.blocked ||
        after.pingStatus != PktPingStatus.likelyReachable ||
        !listEquals(before.pingPath, proposal.path) ||
        !listEquals(after.pingPath, proposal.path)) {
      throw StateError(
        'The same offline ping did not improve on the same saved path. No trial was saved.',
      );
    }
    final file = await LabWorkingCopy.write(folder, edited.bytes);
    try {
      final disk = await LabSubmissionService.inspectFile(path: file.path);
      if (disk.hash != edited.hash ||
          ping(disk).pingStatus != PktPingStatus.likelyReachable) {
        throw StateError(
          'The reopened trial does not match the verified candidate.',
        );
      }
    } catch (_) {
      // Only delete the new uniquely named trial file that this call created.
      try {
        await file.delete();
      } on FileSystemException {
        /* best effort */
      }
      rethrow;
    }
    return PktTrunkTrial(file, before, after);
  }

  static Future<void> _verifyDelta(
    LabFileInspection old,
    LabFileInspection edited,
    PktTrunkProposal p,
  ) async {
    Never fail(String text) => throw StateError(
      'Unverified trunk-only delta: $text. No trial was saved.',
    );
    final a = old.evidence, b = edited.evidence;
    if (!PktWorkspaceEditor.supportsTopologyEdits(b) ||
        a.devices.length != b.devices.length) {
      fail('device inventory');
    }
    final target = canonicalInterface(p.port);
    // Keep every configuration line except the single allow-list of the
    // exact interface. Line-ending/indentation are not semantic changes.
    List<String> scrub(String raw) {
      final out = <String>[];
      var onTarget = false;
      for (final part in raw.split('\n')) {
        final line = part.trim();
        if (line.startsWith('interface ')) {
          onTarget =
              canonicalInterface(line.substring('interface '.length)) == target;
        } else if (line == '!' || line == 'exit' || line == 'end') {
          onTarget = false;
        }
        if (onTarget && line.startsWith(_allowedPrefix)) continue;
        if (line.isNotEmpty) out.add(line);
      }
      return out;
    }

    for (final d in a.devices) {
      final n = b.device(d.name);
      if (n == null ||
          d.type != n.type ||
          d.model != n.model ||
          d.configObserved != n.configObserved ||
          jsonEncode(d.ports) != jsonEncode(n.ports) ||
          jsonEncode(d.serviceStates) != jsonEncode(n.serviceStates) ||
          !setEquals(d.vlanIds.toSet(), n.vlanIds.toSet())) {
        fail('${d.name} inventory');
      }
      if (d.name != p.device) {
        if (d.config != n.config) fail('${d.name} configuration');
        continue;
      }
      final prior = d.parsed.interfaceNamed(p.port),
          next = n.parsed.interfaceNamed(p.port);
      if (prior == null ||
          next == null ||
          !setEquals(_allowList(prior), p.beforeVlans) ||
          !setEquals(_allowList(next), p.afterVlans) ||
          !listEquals(scrub(d.config), scrub(n.config))) {
        fail('${d.name} configuration');
      }
    }
    List<String> links(LabEvidence e) =>
        e.links
            .map((l) => jsonEncode([l.a, l.aIf, l.b, l.bIf, l.cable]))
            .toList()
          ..sort();
    if (!listEquals(links(a), links(b))) fail('cables');
    final beforeLayout = (await PktPlanImportService.fromBytesInBackground(
      old.bytes,
    )).intent.layout;
    final afterLayout = (await PktPlanImportService.fromBytesInBackground(
      edited.bytes,
    )).intent.layout;
    if (beforeLayout.isEmpty || !mapEquals(beforeLayout, afterLayout)) {
      fail('device coordinates');
    }
  }
}
