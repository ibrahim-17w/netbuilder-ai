import 'dart:convert';

import 'human_language.dart';
import 'offline_knowledge.dart';
import 'pkt/pkt_edit_request_parser.dart';
import 'semantic_intent_normalizer.dart';

/// A bounded, serializable snapshot of what the offline .pkt audit actually
/// read. Follow-up questions use this same evidence after a restart.
class PktAnalysisChat {
  const PktAnalysisChat._();

  static Map<String, dynamic> snapshot(
    Map<String, dynamic> report, {
    required String path,
    required String name,
  }) {
    final devices = <Map<String, dynamic>>[];
    final findings = <Map<String, dynamic>>[];
    final interfaces = <Map<String, dynamic>>[];
    for (final raw in (report['devices'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final d = Map<String, dynamic>.from(raw);
      final device = '${d['name'] ?? ''}'.trim();
      if (device.isEmpty) continue;
      devices.add({
        'name': device,
        'type': '${d['type'] ?? ''}',
        if ('${d['model'] ?? ''}'.trim().isNotEmpty)
          'model': '${d['model'] ?? ''}'.trim(),
        if (d['vlans'] is List && (d['vlans'] as List).isNotEmpty)
          'vlans': (d['vlans'] as List)
              .whereType<num>()
              .map((v) => v.toInt())
              .toList(),
        if (d['services'] is List && (d['services'] as List).isNotEmpty)
          'services': (d['services'] as List).map((s) => '$s').toList(),
        if (d['dhcpPools'] is List && (d['dhcpPools'] as List).isNotEmpty)
          'dhcpPools': (d['dhcpPools'] as List)
              .whereType<Map>()
              .map((p) => Map<String, dynamic>.from(p))
              .toList(),
      });
      for (final rawIf in (d['interfaces'] as List?) ?? const []) {
        if (rawIf is! Map) continue;
        final row = Map<String, dynamic>.from(rawIf);
        final ifName = '${row['name'] ?? ''}'.trim();
        final ifIp = '${row['ip'] ?? ''}'.trim();
        if (ifName.isEmpty && (ifIp.isEmpty || ifIp == '0.0.0.0')) {
          continue;
        }
        final mask = '${row['mask'] ?? ''}'.trim();
        final gateway = '${row['gateway'] ?? ''}'.trim();
        interfaces.add({
          'device': device,
          'name': ifName,
          'status': '${row['status'] ?? ''}',
          'ip': ifIp,
          if (mask.isNotEmpty) 'mask': mask,
          if (gateway.isNotEmpty) 'gateway': gateway,
          if (row['dhcp'] is bool) 'dhcp': row['dhcp'],
        });
      }
      for (final rawFinding in (d['findings'] as List?) ?? const []) {
        if (rawFinding is! Map) continue;
        findings.add(_finding(rawFinding, device));
      }
    }
    // Report-level rows: the on-device audit reads duplicate addresses and
    // uncabled devices from the whole file, not from one device block, so its
    // findings have no per-device home. Without this loop the chat showed a
    // clean scan for a file the audit had already found faults in.
    for (final rawFinding in (report['findingRows'] as List?) ?? const []) {
      if (rawFinding is! Map) continue;
      findings.add(_finding(rawFinding, ''));
    }
    final summary = report['summary'] is Map
        ? Map<String, dynamic>.from(report['summary'] as Map)
        : <String, dynamic>{};
    final links =
        (report['links'] as List?)
            ?.whereType<Map>()
            .take(120)
            .map((row) => Map<String, dynamic>.from(row))
            .toList() ??
        <Map<String, dynamic>>[];
    return {
      'version': 1,
      'name': name,
      if ('${report['artifactHash'] ?? ''}'.isNotEmpty)
        'artifactHash': report['artifactHash'],
      // The local path is retained for a user-requested repair, but omitted
      // from the model context below.
      'path': path,
      'deviceCount':
          summary['device_count'] ?? summary['devices'] ?? devices.length,
      'linkCount': report['linkCount'] ?? summary['links'] ?? links.length,
      'devices': devices.take(80).toList(),
      'findings': findings.take(50).toList(),
      'interfaces': interfaces.take(160).toList(),
      'links': links,
      'note': '${report['note'] ?? ''}',
    };
  }

  /// One finding, normalised for the snapshot. [device] fills in when the
  /// finding came from a device block and does not repeat its own name.
  static Map<String, dynamic> _finding(Map f, String device) {
    final repairs =
        (f['repairs'] as List?)
            ?.whereType<Map>()
            .map((r) => Map<String, dynamic>.from(r))
            .toList() ??
        const <Map<String, dynamic>>[];
    final own = '${f['device'] ?? ''}'.trim();
    return {
      'id': '${f['id'] ?? ''}',
      'device': own.isEmpty ? device : own,
      'severity': '${f['severity'] ?? 'info'}',
      'kind': '${f['kind'] ?? ''}',
      'text': '${f['text'] ?? ''}',
      'fix_cli':
          (f['fix_cli'] as List?)?.map((line) => line.toString()).toList() ??
          const <String>[],
      'repairs': repairs,
      'evidence': f['evidence'] is Map
          ? Map<String, dynamic>.from(f['evidence'] as Map)
          : const <String, dynamic>{},
    };
  }

  static Map<String, dynamic>? decode(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final value = jsonDecode(raw);
      if (value is! Map || value['version'] != 1) return null;
      return Map<String, dynamic>.from(value);
    } catch (_) {
      return null;
    }
  }

  static String reportText(
    Map<String, dynamic> analysis, {
    List<String> planIssueLines = const [],
  }) {
    final findings = _findings(analysis);
    final labReview = '${analysis['labReview'] ?? ''}'.trim();
    final high = findings.where((f) => _severity(f) == 'high').length;
    final conditional = findings.where(_isConditional).length;
    final b = StringBuffer()
      ..writeln('**Offline review of `${analysis['name'] ?? 'capture'}`**')
      ..writeln()
      ..writeln(
        'The saved file has ${_number(analysis['deviceCount'])} devices and '
        '${_number(analysis['linkCount'])} links.',
      );
    if (findings.isEmpty && labReview.isEmpty) {
      b
        ..writeln()
        ..writeln(
          'Nothing in the saved configuration or topology tripped the checks '
          'this scan can run.',
        );
    } else if (findings.isNotEmpty) {
      b
        ..writeln(
          'I found ${HumanLanguage.count(findings.length, 'potential issue')}: '
          '$high high priority'
          '${conditional == 0 ? '' : ', $conditional conditional'}.',
        )
        ..writeln();
      for (var i = 0; i < findings.length && i < 12; i++) {
        final f = findings[i];
        final label = _isConditional(f)
            ? 'Check intent'
            : _severity(f).toUpperCase();
        b.writeln('${i + 1}. **$label** — ${f['device']}: ${f['text']}');
      }
      if (findings.length > 12) {
        b.writeln('- ${findings.length - 12} more findings are in the scan.');
      }
    }
    if (labReview.isNotEmpty) {
      b
        ..writeln()
        ..writeln('**Lab rubric review**')
        ..writeln()
        ..writeln(labReview);
    }
    if (planIssueLines.isNotEmpty) {
      b
        ..writeln()
        ..writeln('**Standing plan check**')
        ..writeln();
      for (final line in planIssueLines.take(8)) {
        b.writeln('- $line');
      }
      if (planIssueLines.length > 8) {
        b.writeln(
          '- …and ${planIssueLines.length - 8} more in Network Inspector.',
        );
      }
    }
    b
      ..writeln()
      ..writeln(
        'I only read the saved file; nothing changed and Packet Tracer never '
        'opened. That means this can\'t confirm live pings, service behavior '
        'or what you meant each link to do. Ask me to explain a finding, or '
        'name the change you want prepared.',
      );
    return b.toString().trimRight();
  }

  /// Flattened reviewable repair entries from an analyzed `.pkt` snapshot.
  static List<Map<String, dynamic>> safeRepairs(Map<String, dynamic> analysis) {
    final fixes = <Map<String, dynamic>>[];
    for (final finding in _findings(analysis)) {
      if (!_hasSafeRepair(finding)) continue;
      final related =
          (finding['repairs'] as List?)
              ?.whereType<Map>()
              .map((r) => Map<String, dynamic>.from(r))
              .where((r) => _commands(r).isNotEmpty)
              .toList() ??
          [];
      if (related.isNotEmpty) {
        fixes.addAll(
          related.map(
            (r) => {
              ...r,
              'id': '${finding['id'] ?? r['id'] ?? ''}',
              'severity': '${finding['severity'] ?? 'medium'}',
              'text': '${finding['text'] ?? r['text'] ?? ''}',
            },
          ),
        );
      } else {
        fixes.add({
          'id': '${finding['id'] ?? ''}',
          'device': '${finding['device'] ?? ''}',
          'severity': '${finding['severity'] ?? 'medium'}',
          'text': '${finding['text'] ?? ''}',
          'fix_cli': _commands(finding),
        });
      }
    }
    return fixes;
  }

  /// Context-aware follow-up chips that all resolve cleanly offline.
  static List<String> quickRepliesFor(Map<String, dynamic> analysis) {
    final findings = _findings(analysis);
    final repairs = safeRepairs(analysis);
    final hasDown = findings.any(_isConditional);
    final hasLabReview = '${analysis['labReview'] ?? ''}'.trim().isNotEmpty;
    final hasRouterOrServer = ((analysis['devices'] as List?) ?? const [])
        .whereType<Map>()
        .any((d) {
          final kind = '${d['type'] ?? ''}'.toLowerCase();
          return kind.contains('router') || kind.contains('server');
        });
    if (repairs.isNotEmpty) {
      return [
        'Fix all supported findings',
        if (hasDown) 'Why does shutdown matter here?',
        'What should I fix first?',
        'What can this scan prove?',
      ].take(4).toList();
    }
    if (hasLabReview) {
      return const [
        'What should I fix first?',
        'What can this scan prove?',
        'Use this file as my lab',
      ];
    }
    if (findings.isEmpty) {
      return [
        'Show devices',
        if (hasRouterOrServer) 'Troubleshoot DHCP' else 'Show links',
        'What can this scan prove?',
        'Use this file as my lab',
      ];
    }
    return [
      'What should I fix first?',
      'What can this scan prove?',
      if (hasRouterOrServer) 'Troubleshoot DHCP',
      'Use this file as my lab',
    ].take(4).toList();
  }

  /// Answer scan-related questions locally. Unrelated questions continue
  /// through the usual chat path with this snapshot included as context.
  static PktAnalysisReply? answer(
    String question,
    Map<String, dynamic> analysis, {
    List<String> planIssueLines = const [],
  }) {
    final normalizedQuestion = SemanticIntentNormalizer.normalize(
      question,
      keepQuestionMark: true,
    );
    final q = (normalizedQuestion.isEmpty ? question : normalizedQuestion)
        .trim()
        .toLowerCase();
    if (q.isEmpty) return null;
    if (q.startsWith('what if ')) return null;
    final findings = _findings(analysis);
    final explanatory = _isExplanatory(q);
    if (_asksScanLimits(q)) {
      return PktAnalysisReply(_scanLimitsText(analysis));
    }
    if (_asksWhatToFixFirst(q) &&
        findings.isEmpty &&
        '${analysis['labReview'] ?? ''}'.trim().isEmpty &&
        planIssueLines.isEmpty) {
      final fileName = '${analysis['name'] ?? 'this capture'}';
      return PktAnalysisReply(
        'Nothing failed the offline checks on `$fileName` '
        '(${_number(analysis['deviceCount'])} devices, '
        '${_number(analysis['linkCount'])} links), so there are no saved '
        'faults queued to fix first.\n\n'
        'To verify the topology live in Packet Tracer, test end-to-end pings, '
        'check routing/neighbor state (`show ip route`, `show ip ospf neighbor`), '
        'and confirm client addresses. You can also ask "show devices", '
        '"show links", or "show ips", or say "Use this file as my lab" to edit '
        'it as a plan.',
      );
    }
    if (_asksForOverview(q)) {
      return PktAnalysisReply(
        reportText(analysis, planIssueLines: planIssueLines),
      );
    }
    // A NAMED PAIR IS A REACHABILITY QUESTION, answered by walking THIS
    // FILE's rows - addresses, interface states, cable path - never the plan
    // on the table, which may be a different network entirely.
    final reachability = _reachability(q, analysis);
    if (reachability != null) return reachability;
    // "fix the plan" targets the conversation's active design plan rather
    // than the scanned .pkt capture, so hand off to EarlyRequestHandler.planRepair.
    if (RegExp(
      r'\b(?:fix|repair)\s+(?:the\s+|this\s+|my\s+)?plan\b',
    ).hasMatch(q)) {
      return null;
    }
    final surgicalEdit = PktEditRequestParser.parse(question, analysis);
    if (surgicalEdit != null) {
      final fileName = '${analysis['name'] ?? 'capture.pkt'}';
      return PktAnalysisReply(
        'I can apply these surgical changes directly to a new copy of '
        '`$fileName` while leaving all other devices untouched:\n\n'
        '${surgicalEdit.preview}\n\n'
        'Review the changes and approve **Create fixed copy** below. '
        'The original save stays untouched.',
        actionSummary: surgicalEdit.summary,
        fixes: surgicalEdit.fixes,
        path: '${analysis['path'] ?? ''}',
        name: fileName,
      );
    }
    final inventory = _answerInventoryQuery(q, analysis);
    if (inventory != null) return PktAnalysisReply(inventory);
    if (!explanatory && _isExplicitFix(q)) {
      return _prepareRepair(q, analysis, findings);
    }
    if (_mentionsVlanOne(q) && _mentionsShutdown(q)) {
      return PktAnalysisReply(
        'VLAN 1 is the switch\'s default management SVI; it is separate from '
        'the physical switch ports that carry user traffic. In this saved '
        'file it has no management IP, so leaving it shutdown is normal and '
        'avoids exposing unused management access. If you intend to manage '
        'the switch remotely, use a dedicated management VLAN where possible, '
        'assign its address and enable that SVI. The scan does not count an '
        'unaddressed VLAN 1 SVI as a fault.',
      );
    }
    if (_mentionsShutdown(q)) {
      return PktAnalysisReply(_shutdownExplanation(analysis, findings));
    }
    if (_containsAny(q, const ['first finding', 'first issue', 'first one']) &&
        findings.isNotEmpty) {
      return PktAnalysisReply(_explainFinding(findings.first));
    }
    final matching = _matchingFindings(q, findings);
    if (matching.isNotEmpty &&
        (_isQuestion(q) || _mentionsFinding(q, matching.first))) {
      return PktAnalysisReply(_explainFinding(matching.first));
    }
    if (_asksForExplanation(q)) {
      if (findings.length == 1) {
        return PktAnalysisReply(_explainFinding(findings.first));
      }
      return PktAnalysisReply(
        'I can explain it. This scan has ${findings.length} findings, so '
        'please name the device or interface (for example, “Router0 '
        'Serial0/2/1”) or paste the finding text you mean.',
      );
    }
    if (_isQuestion(q)) {
      final general = OfflineKnowledge.answerFor(question);
      if (general != null) return PktAnalysisReply(general);
    }
    return null;
  }

  static bool _asksScanLimits(String q) => _containsAny(q, const [
    'what can this scan prove',
    'what can the scan prove',
    'what does this scan prove',
    'what does this scan check',
    'what can this check prove',
    'what can an offline scan prove',
    'what can offline scan prove',
    'what can you prove',
    'what can it prove',
    'limits of this scan',
    'what does offline review prove',
  ]);

  static String _scanLimitsText(Map<String, dynamic> analysis) {
    final name = '${analysis['name'] ?? 'this saved file'}';
    final hasRubric = '${analysis['labReview'] ?? ''}'.trim().isNotEmpty;
    final rubricNote = hasRubric
        ? ' Because this file came from a graded lab, the offline scan also '
              'checks the saved configuration against the lab rubric objectives.'
        : '';
    return '**What this offline scan of `$name` can prove**\n\n'
        'It reads the decrypted `.pkt` save directly, so it can verify saved '
        'device inventory and models, cabled ports and link types, saved '
        'running-config lines, VLAN database entries, static interface '
        'addresses, DHCP pools, and enabled service panel flags.$rubricNote\n\n'
        '**What it cannot prove without Packet Tracer**\n\n'
        'Packet Tracer never runs during this scan, so it cannot verify live '
        'ICMP pings, dynamic DHCP leases, OSPF or STP runtime convergence, '
        'live service replies, or whether a `shutdown` spare port was '
        'intentionally disabled. Verify runtime behavior in Packet Tracer '
        'after making changes.';
  }

  /// "Why can't PC1 ping PC2?", answered from the scan's own rows.
  ///
  /// The rungs, first blocker first: an endpoint with no address on any
  /// interface, an administratively down interface on the cable path, no
  /// cable path at all - and when the file gives both an address and a path,
  /// the honest limit: an offline scan cannot prove a live ping, so the
  /// answer says what to run instead of claiming success.
  static PktAnalysisReply? _reachability(
    String q,
    Map<String, dynamic> analysis,
  ) {
    final m = RegExp(
      "\\b(?:why\\s+)?(?:can(?:not|'t)|won't|doesn't|does\\s+not)\\s+"
      '([a-z0-9_.-]+)\\s+ping\\s+([a-z0-9_.-]+)',
    ).firstMatch(q);
    if (m == null) return null;
    final devices = [
      for (final d in (analysis['devices'] as List?) ?? const [])
        if (d is Map) '${d['name'] ?? ''}'.trim(),
    ].where((name) => name.isNotEmpty).toList();
    String? resolve(String word) {
      final w = word.toLowerCase();
      for (final name in devices) {
        if (name.toLowerCase() == w) return name;
      }
      // "ping pc2?" - the trailing punctuation was not stripped by the regex.
      for (final name in devices) {
        if (name.toLowerCase() == w.replaceAll(RegExp(r'[?!.]+$'), '')) {
          return name;
        }
      }
      return null;
    }

    final from = resolve(m.group(1)!);
    final to = resolve(m.group(2)!);
    if (from == null || to == null) {
      // A ping question about something that is not a device in THIS file
      // ("cannot ping the internet") is somebody else's answer.
      return null;
    }

    final interfaces = [
      for (final row in (analysis['interfaces'] as List?) ?? const [])
        if (row is Map) Map<String, dynamic>.from(row),
    ];
    List<Map<String, dynamic>> rowsOf(String device) => interfaces
        .where(
          (r) => '${r['device'] ?? ''}'.toLowerCase() == device.toLowerCase(),
        )
        .toList();

    PktAnalysisReply noAddress(String device) {
      final names = rowsOf(device)
          .map((r) => '${r['name'] ?? ''}')
          .where((n) => n.isNotEmpty)
          .take(3)
          .join(', ');
      return PktAnalysisReply(
        '$device has no configured address on any interface in this file'
        '${names.isEmpty ? '' : ' (its interfaces: $names)'}. Without an IP '
        'it has nothing to send a ping from. Give it an address - on a PC '
        'that is Desktop > IP Configuration, on a router an `ip address` on '
        'the interface - and read the scan again.',
      );
    }

    final fromRows = rowsOf(from);
    final toRows = rowsOf(to);
    if (fromRows.isEmpty ||
        fromRows.every((r) => '${r['ip'] ?? ''}'.trim().isEmpty)) {
      return noAddress(from);
    }
    if (toRows.isEmpty ||
        toRows.every((r) => '${r['ip'] ?? ''}'.trim().isEmpty)) {
      return noAddress(to);
    }

    // The cable path between them, from THIS file's link rows.
    final links = [
      for (final row in (analysis['links'] as List?) ?? const [])
        if (row is Map)
          (
            a: '${row['a'] ?? ''}'.trim(),
            b: '${row['b'] ?? ''}'.trim(),
            aIf: '${row['aIf'] ?? ''}'.trim(),
            bIf: '${row['bIf'] ?? ''}'.trim(),
          ),
    ];
    final neighbors = <String, Set<String>>{};
    for (final l in links) {
      neighbors.putIfAbsent(l.a.toLowerCase(), () => {}).add(l.b);
      neighbors.putIfAbsent(l.b.toLowerCase(), () => {}).add(l.a);
    }
    final visited = {from.toLowerCase()};
    final parent = <String, String>{};
    final queue = [from];
    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      if (current.toLowerCase() == to.toLowerCase()) break;
      for (final next in neighbors[current.toLowerCase()] ?? const {}) {
        if (visited.contains(next.toLowerCase())) continue;
        visited.add(next.toLowerCase());
        parent[next] = current;
        queue.add(next);
      }
    }
    if (!visited.contains(to.toLowerCase())) {
      String wiredTo(String device) {
        final peers = (neighbors[device.toLowerCase()] ?? const {}).toList()
          ..sort();
        return peers.isEmpty
            ? '$device has no cable at all in this file'
            : '$device is cabled to ${peers.join(', ')}';
      }

      return PktAnalysisReply(
        'There is no cable path between $from and $to in this file - a ping '
        'has no road to travel. ${wiredTo(from)}; ${wiredTo(to)}. Cable a '
        'path between them (switch to switch, or each to a shared switch) '
        'and read the scan again.',
      );
    }

    // Rebuild the path and check each interface along it for admin-down.
    final path = <String>[to];
    while (path.last != from) {
      path.add(parent[path.last]!);
    }
    final ordered = path.reversed.toList();
    path
      ..clear()
      ..addAll(ordered);
    for (var i = 0; i < path.length - 1; i++) {
      for (final l in links) {
        final hop = path[i].toLowerCase();
        final next = path[i + 1].toLowerCase();
        final isHop =
            (l.a.toLowerCase() == hop && l.b.toLowerCase() == next) ||
            (l.b.toLowerCase() == hop && l.a.toLowerCase() == next);
        if (!isHop) continue;
        for (final end in [
          (device: l.a, iface: l.aIf),
          (device: l.b, iface: l.bIf),
        ]) {
          final row = rowsOf(end.device).firstWhere(
            (r) =>
                '${r['name'] ?? ''}'.toLowerCase() == end.iface.toLowerCase(),
            orElse: () => const {},
          );
          if (row.isEmpty) continue;
          if ('${row['status'] ?? ''}'.contains('down')) {
            return PktAnalysisReply(
              '${end.device} ${end.iface} is administratively down in this '
              'file - the cable is there but the interface is switched off, '
              'so nothing crosses it. `no shutdown` on that interface and '
              'the link comes up.',
            );
          }
        }
      }
    }

    // Both addressed, a cable path exists, nothing admin-down: the file is
    // as good as an offline scan can prove. Say the limit and name the run.
    final fromIp = fromRows
        .map((r) => '${r['ip'] ?? ''}'.trim())
        .firstWhere((ip) => ip.isNotEmpty);
    final toIp = toRows
        .map((r) => '${r['ip'] ?? ''}'.trim())
        .firstWhere((ip) => ip.isNotEmpty);
    return PktAnalysisReply(
      'In this file, $from ($fromIp) and $to ($toIp) each have an address, '
      'a cable path exists (VIA ${path.join(' -> ')}), and no '
      'interface on the path is shut down. An offline scan cannot prove a '
      'live ping - masks, the default gateway and the routing table are what '
      'to check next: on each device `show ip interface brief` for the mask, '
      'on the PCs the Desktop > IP Configuration gateway, and `show ip '
      'route` for a route to $toIp\'s network. If all of those look right, '
      'run the ping in Packet Tracer and tell me what it printed.',
    );
  }

  static String? _answerInventoryQuery(
    String q,
    Map<String, dynamic> analysis,
  ) {
    final devices = ((analysis['devices'] as List?) ?? const [])
        .whereType<Map>()
        .map((d) => Map<String, dynamic>.from(d))
        .toList();
    final links = ((analysis['links'] as List?) ?? const [])
        .whereType<Map>()
        .map((l) => Map<String, dynamic>.from(l))
        .toList();
    final ifaces = ((analysis['interfaces'] as List?) ?? const [])
        .whereType<Map>()
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    final fileName = '${analysis['name'] ?? 'this file'}';
    final queryWords = _words(q);
    String? mentionedDevice;
    for (final d in devices) {
      final name = '${d['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      if (queryWords.contains(name.toLowerCase()) ||
          RegExp(
            '(?<![a-z0-9_-])${RegExp.escape(name.toLowerCase())}(?:[\'’]s)?(?![a-z0-9_-])',
          ).hasMatch(q)) {
        mentionedDevice = name;
        break;
      }
    }

    if (_containsAny(q, const [
      'show dhcp',
      'list dhcp',
      'what dhcp pools',
      'which dhcp pools',
      'what dhcp pool',
      'view dhcp',
      'configured dhcp',
    ])) {
      final poolLines = <String>[];
      for (final d in devices) {
        final devName = '${d['name'] ?? ''}';
        if (mentionedDevice != null &&
            devName.toLowerCase() != mentionedDevice.toLowerCase()) {
          continue;
        }
        for (final rawPool in (d['dhcpPools'] as List?) ?? const []) {
          if (rawPool is! Map) continue;
          final pool = Map<String, dynamic>.from(rawPool);
          final enabled = pool['enabled'] == false ? ' (disabled)' : '';
          poolLines.add(
            '- `$devName` pool `${pool['name'] ?? 'LAN'}`$enabled: '
            'network `${pool['network'] ?? ''}` / `${pool['mask'] ?? ''}`, '
            'start `${pool['startIp'] ?? ''}`, gateway `${pool['gateway'] ?? ''}`',
          );
        }
      }
      if (poolLines.isEmpty) {
        return mentionedDevice == null
            ? 'No saved DHCP pools were recorded in `$fileName`.'
            : 'No saved DHCP pools were recorded on `$mentionedDevice` in `$fileName`.';
      }
      return '**Saved DHCP pools in `$fileName` (${poolLines.length})**\n\n'
          '${poolLines.join('\n')}';
    }

    if (_containsAny(q, const [
      'which pcs use dhcp',
      'which hosts use dhcp',
      'which devices use dhcp',
      'static or dhcp',
      'dhcp or static',
      'using dhcp',
    ])) {
      final dhcpHosts = <String>{};
      final staticHosts = <String>{};
      for (final row in ifaces) {
        final dev = '${row['device'] ?? ''}'.trim();
        final dhcp = row['dhcp'];
        if (dev.isEmpty || dhcp is! bool) continue;
        if (dhcp) {
          dhcpHosts.add(dev);
        } else {
          staticHosts.add(dev);
        }
      }
      if (dhcpHosts.isEmpty && staticHosts.isEmpty) {
        return 'No endpoint DHCP/static flags were recorded in `$fileName`.';
      }
      final b = StringBuffer()
        ..writeln('**Saved host IP modes in `$fileName`**')
        ..writeln();
      if (dhcpHosts.isNotEmpty) {
        b.writeln(
          '- DHCP clients (${dhcpHosts.length}): ${dhcpHosts.take(20).join(', ')}',
        );
      } else {
        b.writeln('- DHCP clients: none');
      }
      if (staticHosts.isNotEmpty) {
        b.writeln(
          '- Static IP hosts (${staticHosts.length}): ${staticHosts.take(20).join(', ')}',
        );
      }
      return b.toString().trimRight();
    }

    if (_containsAny(q, const [
      'show vlans',
      'list vlans',
      'what vlans',
      'which vlans',
      'vlans in',
    ])) {
      final vlanLines = <String>[];
      for (final d in devices) {
        final vlans = (d['vlans'] as List?) ?? const [];
        if (vlans.isEmpty) continue;
        vlanLines.add('- `${d['name']}`: VLANs ${vlans.join(', ')}');
      }
      if (vlanLines.isEmpty) {
        return 'No non-default VLAN definitions were recorded in `$fileName`.';
      }
      return '**Saved VLAN database entries in `$fileName`**\n\n'
          '${vlanLines.join('\n')}';
    }

    if (_containsAny(q, const [
      'show services',
      'what services',
      'which services',
      'enabled services',
    ])) {
      final svcLines = <String>[];
      for (final d in devices) {
        final svcs = (d['services'] as List?) ?? const [];
        if (svcs.isEmpty) continue;
        svcLines.add('- `${d['name']}`: ${svcs.join(', ')}');
      }
      if (svcLines.isEmpty) {
        return 'No enabled server services were recorded in `$fileName`.';
      }
      return '**Enabled services in `$fileName`**\n\n${svcLines.join('\n')}';
    }

    if (mentionedDevice != null &&
        (_containsAny(q, const [
              'tell me about',
              'describe',
              'inspect',
              'configured on',
              'details of',
              'details for',
              'info about',
              'info on',
            ]) ||
            (q.contains('gateway') &&
                !RegExp(
                  r'^(?:set|change|modify|update)\b',
                  caseSensitive: false,
                ).hasMatch(q)))) {
      final dev = devices.firstWhere(
        (d) =>
            '${d['name'] ?? ''}'.toLowerCase() ==
            mentionedDevice!.toLowerCase(),
      );
      final devIfs = ifaces
          .where(
            (r) =>
                '${r['device'] ?? ''}'.toLowerCase() ==
                mentionedDevice!.toLowerCase(),
          )
          .toList();
      final devLinks = links
          .where(
            (l) =>
                '${l['a'] ?? ''}'.toLowerCase() ==
                    mentionedDevice!.toLowerCase() ||
                '${l['b'] ?? ''}'.toLowerCase() ==
                    mentionedDevice.toLowerCase(),
          )
          .toList();
      final model = '${dev['model'] ?? ''}'.trim();
      final b = StringBuffer()
        ..writeln(
          '**`$mentionedDevice`** (${dev['type']}'
          '${model.isEmpty ? '' : ' · $model'})',
        )
        ..writeln();
      if (devIfs.isNotEmpty) {
        b.writeln('**Interfaces:**');
        for (final r in devIfs) {
          final ip = '${r['ip'] ?? ''}'.trim();
          final mask = '${r['mask'] ?? ''}'.trim();
          final gw = '${r['gateway'] ?? ''}'.trim();
          final dhcp = r['dhcp'] == true ? ' · DHCP' : '';
          final ipPart = ip.isNotEmpty && ip != '0.0.0.0'
              ? ' · IP `$ip${mask.isEmpty ? '' : ' / $mask'}`'
              : '';
          final gwPart = gw.isNotEmpty ? ' · gateway `$gw`' : '';
          b.writeln(
            '- ${'${r['name'] ?? ''}'.isEmpty ? 'Port' : r['name']} '
            '(${r['status']})$ipPart$gwPart$dhcp',
          );
        }
      }
      final svcs = (dev['services'] as List?) ?? const [];
      if (svcs.isNotEmpty) {
        b.writeln('- **Services enabled:** ${svcs.join(', ')}');
      }
      final pools = (dev['dhcpPools'] as List?) ?? const [];
      if (pools.isNotEmpty) {
        b.writeln('- **DHCP pools:** ${pools.length}');
      }
      final vlans = (dev['vlans'] as List?) ?? const [];
      if (vlans.isNotEmpty) {
        b.writeln('- **VLANs:** ${vlans.join(', ')}');
      }
      if (devLinks.isNotEmpty) {
        b.writeln('- **Links:** ${devLinks.length}');
        for (final l in devLinks.take(8)) {
          b.writeln('  - `${l['a']}` ${l['aIf']} <-> `${l['b']}` ${l['bIf']}');
        }
      }
      return b.toString().trimRight();
    }

    if (_containsAny(q, const [
      'list devices',
      'show devices',
      'what devices',
      'which devices',
      'show topology',
      'devices in this',
      'devices in it',
    ])) {
      if (devices.isEmpty) {
        return 'No device entries were found in `$fileName`.';
      }
      final b = StringBuffer()
        ..writeln('**Devices in `$fileName` (${devices.length} total)**')
        ..writeln();
      for (final d in devices.take(40)) {
        b.writeln('- `${d['name']}` (${d['type']})');
      }
      if (devices.length > 40) {
        b.writeln('- …and ${devices.length - 40} more devices.');
      }
      return b.toString().trimRight();
    }

    if (_containsAny(q, const [
      'show links',
      'list links',
      'show cables',
      'what is connected',
      'whats connected',
      "what's connected",
      'connections',
      'cabled to',
      'connected to',
    ])) {
      final filtered = mentionedDevice == null
          ? links
          : links
                .where(
                  (l) =>
                      '${l['a'] ?? ''}'.toLowerCase() ==
                          mentionedDevice!.toLowerCase() ||
                      '${l['b'] ?? ''}'.toLowerCase() ==
                          mentionedDevice.toLowerCase(),
                )
                .toList();
      if (filtered.isEmpty) {
        return mentionedDevice == null
            ? 'No cabled links were saved in `$fileName`.'
            : 'No saved cable connects to `$mentionedDevice` in `$fileName`.';
      }
      final b = StringBuffer()
        ..writeln(
          mentionedDevice == null
              ? '**Saved links in `$fileName` (${filtered.length})**'
              : '**Saved connections for `$mentionedDevice` (${filtered.length})**',
        )
        ..writeln();
      for (final l in filtered.take(40)) {
        b.writeln('- `${l['a']}` ${l['aIf']} <-> `${l['b']}` ${l['bIf']}');
      }
      return b.toString().trimRight();
    }

    if (_containsAny(q, const [
      'show ips',
      'show ip',
      'what ips',
      'configured ips',
      'show interfaces',
      'list interfaces',
    ])) {
      final filtered = mentionedDevice == null
          ? ifaces
          : ifaces
                .where(
                  (r) =>
                      '${r['device'] ?? ''}'.toLowerCase() ==
                      mentionedDevice!.toLowerCase(),
                )
                .toList();
      final useful = filtered.where((r) {
        final name = '${r['name'] ?? ''}'.trim();
        final ip = '${r['ip'] ?? ''}'.trim();
        return name.isNotEmpty || (ip.isNotEmpty && ip != '0.0.0.0');
      }).toList();
      if (useful.isEmpty) {
        return mentionedDevice == null
            ? 'No named or addressed interfaces were recorded in `$fileName`.'
            : 'No named or addressed interfaces were recorded for `$mentionedDevice` in `$fileName`.';
      }
      final b = StringBuffer()
        ..writeln(
          mentionedDevice == null
              ? '**Saved interfaces in `$fileName`**'
              : '**Saved interfaces on `$mentionedDevice`**',
        )
        ..writeln();
      for (final r in useful.take(40)) {
        final ip = '${r['ip'] ?? ''}'.trim();
        final ipPart = ip.isNotEmpty && ip != '0.0.0.0' ? ' · IP `$ip`' : '';
        b.writeln('- `${r['device']}` ${r['name']} (${r['status']})$ipPart');
      }
      return b.toString().trimRight();
    }
    return null;
  }

  static PktAnalysisReply _prepareRepair(
    String q,
    Map<String, dynamic> analysis,
    List<Map<String, dynamic>> findings,
  ) {
    final all = _containsAny(q, const [
      'all',
      'every',
      'everything',
      'them',
      'these',
      'supported',
      'auto fix',
      'autofix',
    ]);
    final allRepairable = findings.where(_hasSafeRepair).toList();
    var candidates = all ? allRepairable : _matchingFindings(q, allRepairable);
    var batchAll = all;
    if (!all && candidates.isEmpty && allRepairable.isNotEmpty) {
      final named = _matchingFindings(q, findings);
      final devices = ((analysis['devices'] as List?) ?? const [])
          .whereType<Map>()
          .map((d) => '${d['name'] ?? ''}'.trim().toLowerCase())
          .where((n) => n.isNotEmpty)
          .toList();
      final mentionsDevice = devices.any(
        (name) => _words(q).contains(name) || q.contains(name),
      );
      if (named.isEmpty && !mentionsDevice) {
        candidates = allRepairable;
        batchAll = true;
      }
    }
    if (candidates.isEmpty) {
      final named = _matchingFindings(q, findings);
      if (named.isNotEmpty) {
        return PktAnalysisReply(
          'I found the item you named, but the saved file does not provide a '
          'safe, complete repair for it. ${_explainFinding(named.first)} Tell '
          'me the intended addressing or link behavior and I can narrow down '
          'a change.',
        );
      }
      if (findings.isEmpty) {
        final fileName = '${analysis['name'] ?? 'the file'}';
        final labReview = '${analysis['labReview'] ?? ''}'.trim();
        if (labReview.isNotEmpty) {
          return PktAnalysisReply(
            'Automatic one-click `.pkt` patching only applies to structural '
            'scan findings, not full graded lab builds, so `$fileName` has no '
            'auto-repairable patch.\n\n'
            'Configure the missing lab objectives on the devices in Packet '
            'Tracer (or say “Use this file as my lab” to edit it as a plan):\n\n'
            '$labReview',
          );
        }
        return PktAnalysisReply(
          'The offline scan found no auto-repairable faults in `$fileName`. '
          'Name a specific change or interface you want prepared, or say '
          '“Use this file as my lab” to edit it as a plan.',
        );
      }
      return PktAnalysisReply(
        'I can prepare a repair, but I need the device or interface name so '
        'I do not change the wrong part of `${analysis['name'] ?? 'the file'}`. '
        'Ask “what should I fix first?” to review the findings.',
      );
    }
    if (!batchAll && candidates.length > 1) {
      return PktAnalysisReply(
        'I found ${candidates.length} repairable matches. Please name one '
        'device and interface (for example, “fix Router0 Serial0/2/1”), or '
        'say “fix all supported findings” to prepare them together.',
      );
    }
    final selected = batchAll ? candidates : [candidates.first];
    final fixes = <Map<String, dynamic>>[];
    for (final finding in selected) {
      final related =
          (finding['repairs'] as List?)
              ?.whereType<Map>()
              .map((r) => Map<String, dynamic>.from(r))
              .where((r) => _commands(r).isNotEmpty)
              .toList() ??
          [];
      if (related.isNotEmpty) {
        fixes.addAll(
          related.map(
            (r) => {
              ...r,
              'id': '${finding['id'] ?? r['id'] ?? ''}',
              'severity': '${finding['severity'] ?? 'medium'}',
              'text': '${finding['text'] ?? r['text'] ?? ''}',
            },
          ),
        );
      } else {
        fixes.add({
          'id': '${finding['id'] ?? ''}',
          'device': '${finding['device'] ?? ''}',
          'severity': '${finding['severity'] ?? 'medium'}',
          'text': '${finding['text'] ?? ''}',
          'fix_cli': _commands(finding),
        });
      }
    }
    final commands = fixes
        .map((f) => '${f['device']}: ${_commands(f).join(' ; ')}')
        .join('\n');
    final summary = batchAll
        ? 'Prepare ${HumanLanguage.count(fixes.length, 'supported change')} in one new copy'
        : 'Prepare the requested change in a new copy';
    return PktAnalysisReply(
      'I can prepare this change from your request:\n$commands\n\n'
      'This changes only the named saved configuration. It does not configure '
      'missing IP addressing or prove end-to-end connectivity. Review the '
      'commands, then choose **Create fixed copy** to apply them. The original '
      'file stays untouched.',
      actionSummary: summary,
      fixes: fixes,
      path: '${analysis['path'] ?? ''}',
      name: '${analysis['name'] ?? 'capture.pkt'}',
    );
  }

  static String _shutdownExplanation(
    Map<String, dynamic> analysis,
    List<Map<String, dynamic>> findings,
  ) {
    final down = findings.where(_isConditional).toList();
    final b = StringBuffer()
      ..writeln(
        '`shutdown` administratively disables an interface, so it '
        'cannot pass traffic. `no shutdown` enables it.',
      )
      ..writeln()
      ..writeln(
        'That does not mean every shut interface needs changing. An unused '
        'spare port should usually stay shut, and VLAN 1 with no management '
        'address is commonly left disabled. Enabling unused ports can expose '
        'unneeded access.',
      );
    if (down.isNotEmpty) {
      b
        ..writeln()
        ..writeln(
          'In `${analysis['name'] ?? 'this file'}`, the scan found '
          '${HumanLanguage.count(down.length, 'cabled link')} with a '
          'saved-down endpoint:',
        );
      for (final f in down.take(8)) {
        b.writeln('- ${f['text']}');
      }
      b.writeln(
        'If those links should carry traffic, enable the cabled endpoints '
        'and check their IP addressing; for serial, confirm which end is DCE '
        'and has a clock rate. If a link is intentionally unused, leave it '
        'shut. The offline file cannot determine intent or prove live state.',
      );
    } else {
      b
        ..writeln()
        ..writeln(
          'This scan did not find a cabled interface saved down. It does not '
          'flag unused ports just because they are shutdown.',
        );
    }
    return b.toString().trimRight();
  }

  static String _explainFinding(Map<String, dynamic> f) {
    final text = '${f['text'] ?? ''}';
    final kind = '${f['kind'] ?? ''}';
    final low = text.toLowerCase();
    if (kind == 'connected_interface_down') {
      return 'The audit found this cabled link saved down: $text\n\n'
          'An enabled physical link still needs correct interface settings. '
          'For serial, one end may need a clock rate; routing also requires '
          'addresses and routes. This file alone cannot prove what you intended.';
    }
    if (kind == 'vlan_undefined_access') {
      return '$text\n\nA switch port assigned to an undefined VLAN drops '
          'frames until that VLAN exists in the VLAN database (`vlan <id>`).';
    }
    if (kind == 'vlan_trunk_mismatch') {
      return '$text\n\nIf two connected switch ports disagree on trunk mode or '
          'allowed VLANs, tagged traffic for the missing VLAN is dropped '
          'between switches.';
    }
    if (kind == 'acl_reference_missing') {
      return '$text\n\nPacket Tracer cannot filter with an undefined ACL name or '
          'number. Define the matching `access-list` / `ip access-list` rules '
          'before applying them.';
    }
    if (kind == 'nat_missing_direction') {
      return '$text\n\nNAT only translates traffic crossing between at least '
          'one `ip nat inside` interface and one `ip nat outside` interface.';
    }
    if (kind == 'link_subnet_mismatch') {
      return '$text\n\nTwo directly cabled routed interfaces must share the '
          'same IPv4 subnet and prefix length before ARP or routing protocols '
          'can talk across the link.';
    }
    if (kind == 'ospf_area_mismatch') {
      return '$text\n\nDirectly connected OSPF neighbors only form an adjacency '
          'when both interfaces belong to the exact same OSPF area.';
    }
    if (kind == 'dhcp_relay_missing') {
      return '$text\n\nDHCP Discover broadcasts stop at a Layer-3 boundary '
          'unless the client gateway interface forwards them with '
          '`ip helper-address <server-ip>`.';
    }
    if (kind == 'gateway_subnet_mismatch') {
      return '$text\n\nA host cannot reach a default gateway outside its own '
          'subnet. Set the host gateway to the router interface IP on its LAN.';
    }
    if (kind == 'duplex_mismatch') {
      return '$text\n\nHalf/full duplex mismatches across a copper Ethernet link '
          'cause severe packet loss; match both ends to `duplex full`.';
    }
    if (kind == 'dhcp_empty_pools' || kind == 'dns_empty_records') {
      return '$text\n\nEnabling the server tab alone is not enough — add the '
          'matching pool or DNS host records on the server Services tab.';
    }
    if (kind == 'config_port_ip_mismatch' ||
        (low.contains('ip address') && low.contains('saved port'))) {
      return '$text\n\nThe CLI config and saved interface record disagree. '
          'Packet Tracer may reopen with the interface missing its address, '
          'so hosts or routes that depend on it can fail. Confirm the intended '
          'address and mask before changing it.';
    }
    if (low.contains('cable')) {
      return '$text\n\nCable type affects the physical link before IP or '
          'routing settings matter. A wrong cable can keep the connected '
          'ports down and prevent traffic from crossing.';
    }
    if (low.contains('gateway') || low.contains('route')) {
      return '$text\n\nWithout the expected next hop, devices may communicate '
          'on their local subnet but fail to reach remote networks. Confirm '
          'the intended subnet and routing design before applying a route.';
    }
    if (low.contains('dns')) {
      return '$text\n\nDNS translates names into IP addresses. If a needed '
          'record or server is missing, name-based access can fail even when '
          'a direct IP connection works.';
    }
    if (low.contains('dhcp')) {
      return '$text\n\nDHCP supplies a client address and network settings. '
          'A saved pool warning does not prove a client obtained a lease; that '
          'needs a runtime test in Packet Tracer.';
    }
    return '$text\n\nThis is evidence from the saved `.pkt` file. It can matter '
        'if another device, route, or service depends on this setting. The '
        'offline scan cannot establish live connectivity; tell me the intended '
        'behavior if you want me to check whether a change is needed.';
  }

  static List<Map<String, dynamic>> _matchingFindings(
    String q,
    List<Map<String, dynamic>> findings,
  ) {
    final query = _words(q);
    final scored = <({int score, Map<String, dynamic> finding})>[];
    for (final f in findings) {
      final evidence = f['evidence'] is Map
          ? (f['evidence'] as Map).values.join(' ')
          : '';
      final repairText =
          (f['repairs'] as List?)
              ?.whereType<Map>()
              .map(
                (r) => '${r['device']} ${(r['fix_cli'] as List?)?.join(' ')}',
              )
              .join(' ') ??
          '';
      final words = _words('${f['device']} ${f['text']} $evidence $repairText');
      final score = query
          .intersection(words)
          .fold<int>(0, (sum, word) => sum + (word.length >= 5 ? 2 : 1));
      if (score > 0) scored.add((score: score, finding: f));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    if (scored.isEmpty) return const [];
    final best = scored.first.score;
    return scored
        .where((row) => row.score == best)
        .map((r) => r.finding)
        .toList();
  }

  static List<Map<String, dynamic>> _findings(Map<String, dynamic> a) =>
      ((a['findings'] as List?) ?? const [])
          .whereType<Map>()
          .map((f) => Map<String, dynamic>.from(f))
          .toList();

  static List<String> _commands(Map<String, dynamic> f) =>
      ((f['fix_cli'] as List?) ?? const [])
          .map((line) => line.toString().trim())
          .where((line) => line.isNotEmpty)
          .toList();

  static bool _hasSafeRepair(Map<String, dynamic> f) =>
      _commands(f).isNotEmpty ||
      ((f['repairs'] as List?) ?? const []).any(
        (r) => r is Map && _commands(Map<String, dynamic>.from(r)).isNotEmpty,
      );

  static bool _isConditional(Map<String, dynamic> f) =>
      '${f['kind'] ?? ''}' == 'connected_interface_down';

  static String _severity(Map<String, dynamic> f) =>
      '${f['severity'] ?? 'info'}'.toLowerCase();

  static int _number(dynamic n) =>
      n is num ? n.toInt() : int.tryParse('$n') ?? 0;

  static Set<String> _words(String text) {
    var normalized = text.toLowerCase();
    for (final p in const [
      '?',
      '.',
      ',',
      ':',
      ';',
      '(',
      ')',
      '[',
      ']',
      '{',
      '}',
      '!',
      '"',
      "'",
    ]) {
      normalized = normalized.replaceAll(p, ' ');
    }
    const stop = {
      'the',
      'and',
      'for',
      'with',
      'from',
      'this',
      'that',
      'what',
      'when',
      'where',
      'which',
      'why',
      'how',
      'does',
      'did',
      'can',
      'could',
      'should',
      'would',
      'will',
      'are',
      'was',
      'were',
      'have',
      'has',
      'had',
      'about',
      'fix',
      'repair',
      'please',
      'tell',
      'explain',
      'important',
      'issue',
      'problem',
      'finding',
      'findings',
      'report',
      'scan',
      'file',
      'capture',
    };
    return normalized
        .split(' ')
        .map((w) => w.trim())
        .where(
          (w) =>
              (w.length > 2 ||
                  (w.length == 2 &&
                      w.codeUnits.any((c) => c >= 48 && c <= 57))) &&
              !stop.contains(w),
        )
        .toSet();
  }

  static bool _containsAny(String text, List<String> values) =>
      values.any((v) => text.contains(v));

  static bool _mentionsShutdown(String q) =>
      q.contains('shutdown') ||
      q.contains('shut down') ||
      q.contains('no shut');

  static bool _mentionsVlanOne(String q) =>
      q.contains('vlan 1') || q.contains('vlan1');

  static bool _isQuestion(String q) =>
      q.contains('?') ||
      _containsAny(q, const [
        'why ',
        'what ',
        'how ',
        'when ',
        'where ',
        'which ',
        'explain ',
        'tell me ',
        'should i ',
        'does it ',
        'is this ',
      ]);

  static bool _isExplanatory(String q) => _containsAny(q, const [
    'why ',
    'what does ',
    'what is ',
    'how ',
    'explain ',
    'tell me why ',
    'should i ',
    'is it ',
    'does it ',
    'what should i ',
    'what do i ',
    'what to ',
  ]);

  static bool _isExplicitFix(String q) =>
      _startsWithAny(q, const [
        'fix ',
        'repair ',
        'correct ',
        'apply ',
        'change ',
        'enable ',
        'disable ',
        'configure ',
      ]) ||
      _startsWithAny(q, const [
        'can you fix',
        'could you fix',
        'would you fix',
        'can you repair',
        'could you repair',
        'i want you to fix',
        'go ahead and fix',
      ]) ||
      RegExp(
        r'^(?:please\s+)?(?:can|could|would)\s+(?:you|tou|u)\s+(?:fix|repair)\b',
      ).hasMatch(q) ||
      RegExp(
        r'^(?:please\s+)?(?:fix|repair)\s+(?:it|this|this file)\b',
      ).hasMatch(q) ||
      q.contains(', fix ') ||
      q.contains(' and fix ');

  static bool _startsWithAny(String text, List<String> values) =>
      values.any(text.startsWith);

  static bool _asksWhatToFixFirst(String q) => _containsAny(q, const [
    'what should i fix',
    'what do i fix',
    'what to fix',
    'fix first',
  ]);

  static bool _asksForOverview(String q) {
    if (RegExp(r'\b(?:this|the|my)\s+plan\b').hasMatch(q)) return false;
    if (_containsAny(q, const [
      'what is wrong',
      'whats wrong',
      "what's wrong",
      'what issues',
      'any issues',
      'issues in it',
      'issues in this',
      'issues with it',
      'issues with this',
      'what problems',
      'any problems',
      'problems in it',
      'problems with it',
      'what error',
      'what errors',
      'any error',
      'any errors',
      'error in this',
      'error in it',
      'errors in this',
      'errors in it',
      'errors with',
      'what warning',
      'what warnings',
      'any warning',
      'any warnings',
      'warnings in',
      'what fault',
      'what faults',
      'any faults',
      'what mistake',
      'what mistakes',
      'any mistakes',
      'what bugs',
      'any bugs',
      'what is broken',
      "what's broken",
      'whats broken',
      'what needs fixing',
      'what needs to be fixed',
      'what is missing',
      'what should i fix',
      'what do i fix',
      'what to fix',
      'fix first',
      'priority',
      'priorities',
      'summarize',
      'summarise',
      'overview',
      'list the issues',
      'list the errors',
      'show the errors',
      'show errors',
      'find errors',
      'check for errors',
      'check errors',
      'check this file',
      'audit this file',
      'show the findings',
    ])) {
      return true;
    }
    return !_isExplanatory(q) &&
        RegExp(
          r'\b(?:what|any|are\s+there|show|list|find|check|tell\s+me)\b.*\b(?:errors?|issues?|problems?|faults?|warnings?|mistakes?|bugs?|findings?)\b',
        ).hasMatch(q);
  }

  static bool _asksForExplanation(String q) => _containsAny(q, const [
    'explain more',
    'explain this',
    'tell me more',
    'what does this mean',
    'what does it mean',
    'what does that mean',
    'why is this an issue',
    'why is this a problem',
    'why does this matter',
  ]);

  static bool _mentionsFinding(String q, Map<String, dynamic> f) =>
      _words(q).intersection(_words('${f['device']} ${f['text']}')).isNotEmpty;
}

class PktAnalysisReply {
  final String text;
  final String actionSummary;
  final List<Map<String, dynamic>> fixes;
  final String path;
  final String name;

  const PktAnalysisReply(
    this.text, {
    this.actionSummary = '',
    this.fixes = const [],
    this.path = '',
    this.name = '',
  });
}
