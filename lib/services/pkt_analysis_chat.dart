import 'dart:convert';
import 'dart:io';

import 'config_explainer.dart';
import 'english_networking_help.dart';
import 'human_language.dart';
import 'labs/lab_evidence.dart';
import 'network_math.dart';
import 'network_tools.dart';
import 'offline_knowledge.dart';
import 'pkt/cli_output_diagnostics.dart';
import 'pkt/on_device_pkt_builder.dart';
import 'pkt/on_device_pkt_fixer.dart';
import 'pkt/pkt_compound_request.dart';
import 'pkt/pkt_edit_request_parser.dart';
import 'pkt/pkt_goal_recipes.dart';
import 'pkt_scan_diff.dart';
import 'semantic_intent_normalizer.dart';
import 'text_normalization_pipeline.dart';

/// A bounded, serializable snapshot of what the offline .pkt audit actually
/// read. Follow-up questions use this same evidence after a restart.
class PktAnalysisChat {
  const PktAnalysisChat._();

  static final _trafficPolicy = RegExp(
    r'^\s*(?:ip access-group|ipv6 traffic-filter|access-group|ip policy|switchport port-security|switchport protected|channel-group|spanning-tree bpduguard)\b',
    multiLine: true,
    caseSensitive: false,
  );

  static Map<String, dynamic> snapshot(
    Map<String, dynamic> report, {
    required String path,
    required String name,
    bool forPing = false,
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
        if (forPing) ...{
          'configObserved': d['configObserved'] == true,
          'hasTrafficPolicy': _trafficPolicy.hasMatch('${d['config'] ?? ''}'),
          'shutPorts': [
            for (final port in LabConfig.parse(
              '${d['config'] ?? ''}',
            ).interfaces.values)
              if (port.isShutdown) canonicalInterface(port.name),
          ],
        },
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
        if (d['routes'] is List && (d['routes'] as List).isNotEmpty)
          'routes': (d['routes'] as List)
              .whereType<Map>()
              .map((r) => Map<String, dynamic>.from(r))
              .toList(),
        if (d['switchports'] is List && (d['switchports'] as List).isNotEmpty)
          'switchports': (d['switchports'] as List)
              .whereType<Map>()
              .map((s) => Map<String, dynamic>.from(s))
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
    final linkRows = (report['links'] as List? ?? const []).whereType<Map>();
    final links = (forPing ? linkRows : linkRows.take(120))
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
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
      if (forPing) 'inventoryComplete': report['inventoryComplete'] == true,
      'devices': forPing ? devices : devices.take(80).toList(),
      'findings': findings.take(50).toList(),
      'interfaces': forPing ? interfaces : interfaces.take(160).toList(),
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

  /// Design checks are not faults: a save can be internally consistent and
  /// still not implement the request. These read the saved VLAN database,
  /// access ports and trunks and say what the file will actually do.
  ///
  /// They exist because of the 2026-12-07 export: a plan that asked for VLANs
  /// 10-50 produced every access port in VLAN 10, and the review said nothing
  /// had tripped the checks. "No fault found" is not "the design is right".
  static List<String> designChecks(Map<String, dynamic> analysis) {
    final notes = <String>[];
    final configured = <int>{};
    final accessPorts = <int, Set<String>>{};
    final roles = <String, String>{};
    for (final raw in (analysis['devices'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final name = '${raw['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      roles[name.toLowerCase()] = '${raw['type'] ?? ''}'.toLowerCase();
      if (!roles[name.toLowerCase()]!.contains('switch')) continue;
      for (final v in (raw['vlans'] as List?) ?? const []) {
        if (v is num) configured.add(v.toInt());
      }
      for (final rawPort in (raw['switchports'] as List?) ?? const []) {
        if (rawPort is! Map) continue;
        if ('${rawPort['mode'] ?? ''}'.toLowerCase() != 'access') continue;
        final vlan = rawPort['accessVlan'];
        if (vlan is num) {
          accessPorts.putIfAbsent(vlan.toInt(), () => <String>{}).add(name);
        }
      }
    }
    if (configured.length > 1 && accessPorts.length == 1) {
      final only = accessPorts.keys.first;
      final unused = (configured.toList()..sort())
          .where((vlan) => vlan != only)
          .toList();
      notes.add(
        'VLANs ${unused.join(', ')} exist in the VLAN database, but no access '
        'port uses them - every access port is in VLAN $only. If the request '
        'was one VLAN per group, this save does not segment the users yet.',
      );
    } else if (configured.length > 1 && accessPorts.isEmpty) {
      notes.add(
        'VLANs ${configured.toList()..sort()} exist, but no access port is '
        'assigned to any of them, so no user traffic reaches those VLANs.',
      );
    }
    // A trunk into a router is only useful when the router terminates it with
    // dot1Q subinterfaces. Without them, only the native VLAN is routed.
    final interfaceNames = <String, Set<String>>{};
    void addInterface(String device, String name) {
      if (device.isEmpty || name.isEmpty) return;
      interfaceNames
          .putIfAbsent(device.toLowerCase(), () => <String>{})
          .add(name.toLowerCase());
    }

    for (final raw in (analysis['interfaces'] as List?) ?? const []) {
      if (raw is! Map) continue;
      addInterface('${raw['device'] ?? ''}', '${raw['name'] ?? ''}');
    }
    // Snapshot rows are top-level, but a caller can hand the review the raw
    // per-device report; read both shapes so the check cannot silently miss.
    for (final raw in (analysis['devices'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final device = '${raw['name'] ?? ''}';
      for (final entry in (raw['interfaces'] as List?) ?? const []) {
        if (entry is Map) addInterface(device, '${entry['name'] ?? ''}');
      }
    }
    final reported = <String>{};
    for (final raw in (analysis['links'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final a = '${raw['a'] ?? ''}'.trim();
      final b = '${raw['b'] ?? ''}'.trim();
      final aIf = '${raw['aIf'] ?? raw['aPort'] ?? ''}'.trim();
      final bIf = '${raw['bIf'] ?? raw['bPort'] ?? ''}'.trim();
      for (final (swName, port, peer) in [(a, aIf, b), (b, bIf, a)]) {
        if (!(roles[swName.toLowerCase()] ?? '').contains('switch')) continue;
        if (!(roles[peer.toLowerCase()] ?? '').contains('router')) continue;
        if (port.isEmpty) continue;
        final switchDev = ((analysis['devices'] as List?) ?? const [])
            .whereType<Map>()
            .where(
              (d) => '${d['name'] ?? ''}'.toLowerCase() == swName.toLowerCase(),
            )
            .firstOrNull;
        final wanted = canonicalInterface(port).toLowerCase();
        final saved = ((switchDev?['switchports'] as List?) ?? const [])
            .whereType<Map>()
            .where(
              (p) =>
                  canonicalInterface('${p['interface'] ?? ''}').toLowerCase() ==
                  wanted,
            )
            .firstOrNull;
        if ('${saved?['mode'] ?? ''}'.toLowerCase() != 'trunk') continue;
        final hasSubinterface = (interfaceNames[peer.toLowerCase()] ?? const {})
            .any((name) => name.contains('.'));
        if (hasSubinterface) continue;
        if (!reported.add('$swName/$port')) continue;
        notes.add(
          '$swName $port is a trunk to $peer, but $peer has no dot1Q '
          'subinterface saved, so only the native VLAN is routed there. The '
          'other VLANs stay on the switch and cannot reach the router.',
        );
      }
    }
    return notes;
  }

  static String reportText(
    Map<String, dynamic> analysis, {
    List<String> planIssueLines = const [],
  }) {
    final findings = _findings(analysis);
    final design = designChecks(analysis);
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
          'Nothing in the saved configuration or topology tripped the fault '
          'checks this scan can run. That is not the same as "the design is '
          'right" - see the design checks below when there are any.',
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
    if (design.isNotEmpty) {
      b
        ..writeln()
        ..writeln('**Design checks (not faults)**')
        ..writeln();
      for (final note in design) {
        b.writeln('- $note');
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
    Map<String, dynamic>? previousAnalysis,
    bool allowCompound = true,
    Iterable<String> recentUserTurns = const [],
    bool answeringPingQuestion = false,
  }) {
    final stage = TextNormalizationPipeline.run(
      question,
      mode: NormalizationMode.pktEdit,
      keepQuestionMark: true,
    );
    final q = (stage.canonical.isEmpty ? question : stage.canonical)
        .trim()
        .toLowerCase();
    if (q.isEmpty) return null;
    if (q.startsWith('what if ')) return null;
    final cliDiag = CliOutputDiagnostics.analyze(question, analysis: analysis);
    if (cliDiag != null) {
      final fileName = '${analysis['name'] ?? 'capture.pkt'}';
      return PktAnalysisReply(
        cliDiag.text,
        actionSummary: cliDiag.summary,
        fixes: cliDiag.fixes,
        path: cliDiag.fixes.isEmpty ? '' : '${analysis['path'] ?? ''}',
        name: cliDiag.fixes.isEmpty ? '' : fileName,
      );
    }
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
      final design = designChecks(analysis);
      final designNote = design.isEmpty
          ? ''
          : '\n\n**Design checks (not faults)**\n\n'
                "${design.map((note) => '- $note').join('\n')}\n";
      return PktAnalysisReply(
        'Nothing failed the offline checks on `$fileName` '
        '(${_number(analysis['deviceCount'])} devices, '
        '${_number(analysis['linkCount'])} links), so there are no saved '
        'faults queued to fix first.$designNote\n'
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
    if (EnglishNetworkingHelp.applies(question)) {
      final contextualPing = _englishPingFollowup(
        question,
        analysis,
        recentUserTurns,
        answeringPingQuestion,
      );
      if (contextualPing != null) return contextualPing;
    }
    // "fix the plan" targets the conversation's active design plan rather
    // than the scanned .pkt capture, so hand off to EarlyRequestHandler.planRepair.
    if (RegExp(
      r'\b(?:fix|repair)\s+(?:the\s+|this\s+|my\s+)?plan\b',
    ).hasMatch(q)) {
      return null;
    }
    if (allowCompound && PktCompoundRequest.looksCompound(question)) {
      final compound = PktCompoundRequest.tryHandle(
        question,
        analysis,
        planIssueLines: planIssueLines,
        previousAnalysis: previousAnalysis,
      );
      if (compound != null) return compound;
    }
    final goalPlan = PktGoalRecipes.plan(question, analysis);
    if (goalPlan != null) {
      if (goalPlan.clarificationQuestion != null && goalPlan.fixes.isEmpty) {
        return PktAnalysisReply(goalPlan.clarificationQuestion!);
      }
      if (goalPlan.fixes.isNotEmpty) {
        final fileName = '${analysis['name'] ?? 'capture.pkt'}';
        return PktAnalysisReply(
          'I can apply this multi-device configuration to a new copy of '
          '`$fileName` while leaving untouched devices intact:\n\n'
          '${goalPlan.preview}\n\n'
          'Review the changes and approve **Create fixed copy** below. '
          'The original save stays untouched.',
          actionSummary: goalPlan.summary,
          fixes: goalPlan.fixes,
          path: '${analysis['path'] ?? ''}',
          name: fileName,
        );
      }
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
    final inventory = _answerInventoryQuery(
      q,
      analysis,
      previousAnalysis: previousAnalysis,
    );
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
    final firstCheck = EnglishNetworkingHelp.firstCheck(question);
    if (firstCheck != null) return PktAnalysisReply(firstCheck);
    if (_isQuestion(q)) {
      final general = OfflineKnowledge.answerFor(question);
      if (general != null) return PktAnalysisReply(general);
    }
    return null;
  }

  static PktAnalysisReply? _englishPingFollowup(
    String question,
    Map<String, dynamic> analysis,
    Iterable<String> recentUserTurns,
    bool answeringPingQuestion,
  ) {
    final names = [
      for (final row
          in (analysis['devices'] as List? ?? const []).whereType<Map>())
        if ('${row['name'] ?? ''}'.trim().isNotEmpty) '${row['name']}'.trim(),
    ];
    var pair = EnglishNetworkingHelp.namedPing(
      question,
      names,
      answeringPingQuestion: answeringPingQuestion,
    );
    final retry = EnglishNetworkingHelp.isRetry(question);
    final open = EnglishNetworkingHelp.isVaguePing(question);
    final recent = EnglishNetworkingHelp.previousRequest(
      question,
      recentUserTurns,
    );
    final recentWasPing =
        recent != null && EnglishNetworkingHelp.mentionsPing(recent);
    final previousPair = recent == null
        ? null
        : EnglishNetworkingHelp.previousPingPair(
            recent,
            names,
            recentUserTurns,
          );
    if (pair == null &&
        !open &&
        !(retry && (recentWasPing || previousPair != null))) {
      final check = retry && recent != null
          ? EnglishNetworkingHelp.followupCheck(recent)
          : null;
      return check == null ? null : PktAnalysisReply(check);
    }
    pair ??= previousPair;
    if (pair == null) {
      return PktAnalysisReply(
        EnglishNetworkingHelp.askForPingEndpoints(
          names,
          file: '${analysis['name'] ?? 'this file'}',
        ),
      );
    }
    // A diagnostic retry or shorthand should read the file without offering
    // a config change tied to a pronoun or an inferred endpoint.
    final answer = _checkSavedPath(analysis, pair.source, pair.destination);
    if (answer == null) return null;
    return PktAnalysisReply(
      retry
          ? '${answer.text}\n\nDoes the ping time out, or does it say “Destination host unreachable”?'
          : answer.text,
    );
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
      r'\b(?:(?:why\s+)?(?:can(?:not|[\x27\u2019]t)?|won[\x27\u2019]t|doesn[\x27\u2019]t|does\s+not)|can)\s+'
      r'([a-z0-9_.-]+)\s+(?:ping|reach)\s+([a-z0-9_.-]+)',
      caseSensitive: false,
    ).firstMatch(q);
    if (m == null) return null;
    return _checkSavedPath(analysis, m.group(1)!, m.group(2)!);
  }

  /// Uses the same saved-evidence checks as Chat, with explicit endpoints.
  static PktAnalysisReply checkPing(
    Map<String, dynamic> analysis, {
    required String source,
    required String destination,
    String? sourceIp,
    String? destinationIp,
  }) =>
      _checkSavedPath(
        analysis,
        source,
        destination,
        sourceIp: sourceIp,
        destinationIp: destinationIp,
        manual: true,
      ) ??
      const PktAnalysisReply('Choose two distinct devices in this save.');

  static PktAnalysisReply? _checkSavedPath(
    Map<String, dynamic> analysis,
    String source,
    String destination, {
    String? sourceIp,
    String? destinationIp,
    bool manual = false,
  }) {
    final rawDevices = [
      for (final d in (analysis['devices'] as List?) ?? const [])
        if (d is Map && '${d['name'] ?? ''}'.trim().isNotEmpty)
          Map<String, dynamic>.from(d),
    ];
    final devices = [for (final d in rawDevices) '${d['name']}'.trim()];
    final devMap = <String, Map<String, dynamic>>{
      for (final d in rawDevices) '${d['name']}'.trim().toLowerCase(): d,
    };

    String? resolve(String word) {
      final w = word.toLowerCase();
      for (final name in devices) {
        if (name.toLowerCase() == w) return name;
      }
      final stripped = w.replaceAll(RegExp(r'[?!.]+$'), '');
      for (final name in devices) {
        if (name.toLowerCase() == stripped) return name;
      }
      return null;
    }

    final from = resolve(source);
    final to = resolve(destination);
    if (from == null || to == null || (manual && from == to)) {
      return null;
    }
    if (manual &&
        devices.map((device) => device.toLowerCase()).toSet().length !=
            devices.length) {
      return const PktAnalysisReply(
        'Device names are duplicated in this save.',
      );
    }
    final filePath = '${analysis['path'] ?? ''}'.trim();
    final fileName = '${analysis['name'] ?? 'capture.pkt'}'.trim();
    final interfaces = [
      for (final row in (analysis['interfaces'] as List?) ?? const [])
        if (row is Map) Map<String, dynamic>.from(row),
    ];
    List<Map<String, dynamic>> rowsOf(String device) => interfaces
        .where(
          (r) => '${r['device'] ?? ''}'.toLowerCase() == device.toLowerCase(),
        )
        .toList();

    PktAnalysisReply noAddress(String device, List<Map<String, dynamic>> rows) {
      final names = rows
          .map((r) => '${r['name'] ?? ''}')
          .where((n) => n.isNotEmpty)
          .take(3)
          .join(', ');
      final dhcpMode = rows.any((r) => r['dhcp'] == true);
      if (dhcpMode) {
        return PktAnalysisReply(
          '$device is set to DHCP and has no configured address saved statically '
          'in this file${names.isEmpty ? '' : ' (interfaces: $names)'}. Dynamic '
          'leases are only handed out while Packet Tracer runs — open the lab '
          'and run `ipconfig /renew` (or confirm your DHCP pools and router '
          '`ip helper-address`).',
        );
      }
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
    Map<String, dynamic>? addressedRow(
      List<Map<String, dynamic>> rows,
      String? selectedIp,
    ) {
      final matches = rows.where((row) {
        final ip = '${row['ip'] ?? ''}'.trim();
        if (!manual) return ip.isNotEmpty;
        final address = NetworkTools.ipToInt(ip);
        return address != null &&
            address != 0 &&
            (selectedIp == null || selectedIp == ip);
      }).toList();
      if (matches.isEmpty || (manual && matches.length > 1)) return null;
      return matches.first;
    }

    final fromPrimary = addressedRow(fromRows, sourceIp);
    final toPrimary = addressedRow(toRows, destinationIp);
    if (fromPrimary == null || toPrimary == null) {
      final (name, rows) = fromPrimary == null
          ? (from, fromRows)
          : (to, toRows);
      if (manual &&
          rows.any((row) {
            final ip = NetworkTools.ipToInt('${row['ip'] ?? ''}');
            return ip != null && ip != 0;
          })) {
        return PktAnalysisReply(
          'Choose a single saved IPv4 address for $name.',
        );
      }
      return noAddress(name, rows);
    }

    final links = [
      for (final row in (analysis['links'] as List?) ?? const [])
        if (row is Map)
          (
            a: '${row['a'] ?? ''}'.trim(),
            b: '${row['b'] ?? ''}'.trim(),
            aIf: '${row['aIf'] ?? row['aPort'] ?? ''}'.trim(),
            bIf: '${row['bIf'] ?? row['bPort'] ?? ''}'.trim(),
          ),
    ];
    final neighbors = <String, Set<String>>{};
    for (final l in links) {
      if (l.a.isEmpty || l.b.isEmpty) continue;
      neighbors.putIfAbsent(l.a.toLowerCase(), () => {}).add(l.b);
      neighbors.putIfAbsent(l.b.toLowerCase(), () => {}).add(l.a);
    }
    final visited = {from.toLowerCase()};
    final parent = <String, String>{};
    final queue = [from];
    for (var index = 0; index < queue.length; index++) {
      final current = queue[index];
      if (!manual && current.toLowerCase() == to.toLowerCase()) break;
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

    final path = <String>[to];
    while (path.last != from) {
      path.add(parent[path.last]!);
    }
    final ordered = path.reversed.toList();
    path
      ..clear()
      ..addAll(ordered);
    if (manual &&
        (analysis['inventoryComplete'] != true ||
            links
                    .where((link) => visited.contains(link.a.toLowerCase()))
                    .length !=
                visited.length - 1)) {
      return PktAnalysisReply(
        'The saved cabling is incomplete or there are multiple paths through '
        'this part of the lab.',
        pingPath: path,
      );
    }
    PktAnalysisReply onPath(PktAnalysisReply reply, PktPingStatus status) =>
        manual
        ? PktAnalysisReply(
            reply.text,
            actionSummary: reply.actionSummary,
            fixes: reply.fixes,
            path: reply.path,
            name: reply.name,
            pingStatus: status,
            pingPath: path,
          )
        : reply;

    final hops = <({String a, String aIf, String b, String bIf})>[];
    for (var i = 0; i < path.length - 1; i++) {
      final hop = path[i].toLowerCase();
      final next = path[i + 1].toLowerCase();
      for (final l in links) {
        final isForward = l.a.toLowerCase() == hop && l.b.toLowerCase() == next;
        final isReverse = l.b.toLowerCase() == hop && l.a.toLowerCase() == next;
        if (!isForward && !isReverse) continue;
        hops.add(
          isForward
              ? (a: l.a, aIf: l.aIf, b: l.b, bIf: l.bIf)
              : (a: l.b, aIf: l.bIf, b: l.a, bIf: l.aIf),
        );
        for (final end in [
          (device: l.a, iface: l.aIf),
          (device: l.b, iface: l.bIf),
        ]) {
          final row = rowsOf(end.device).firstWhere(
            (r) =>
                '${r['name'] ?? ''}'.toLowerCase() == end.iface.toLowerCase(),
            orElse: () => const {},
          );
          final device = devMap[end.device.toLowerCase()];
          final configuredShut =
              manual &&
              (device?['shutPorts'] as List?)?.contains(
                    canonicalInterface(end.iface),
                  ) ==
                  true;
          if ('${row['status'] ?? ''}'.contains('down') || configuredShut) {
            final fixable =
                end.iface.isNotEmpty &&
                filePath.isNotEmpty &&
                (_roleOf(devMap[end.device.toLowerCase()]) == 'router' ||
                    _roleOf(devMap[end.device.toLowerCase()]) == 'switch');
            return onPath(
              PktAnalysisReply(
                '${end.device} ${end.iface} is administratively down in this '
                'file - the cable is there but the interface is switched off, '
                'so nothing crosses it. `no shutdown` on that interface and '
                'the link comes up.',
                actionSummary: fixable
                    ? 'Bring up ${end.device} ${end.iface} (no shutdown)'
                    : '',
                fixes: fixable
                    ? [
                        {
                          'device': end.device,
                          'fix_cli': ['interface ${end.iface}', 'no shutdown'],
                          'text': '${end.device} ${end.iface}: no shutdown',
                        },
                      ]
                    : const [],
                path: fixable ? filePath : '',
                name: fixable ? fileName : '',
              ),
              PktPingStatus.blocked,
            );
          }
        }
        break;
      }
    }

    final fromIp = '${fromPrimary['ip']}'.trim();
    final fromMask = '${fromPrimary['mask'] ?? ''}'.trim();
    final toIp = '${toPrimary['ip']}'.trim();
    final toMask = '${toPrimary['mask'] ?? ''}'.trim();
    final fromPrefix = NetworkMath.prefixFromMask(fromMask);
    final toPrefix = NetworkMath.prefixFromMask(toMask);
    final fromSub = fromPrefix == null
        ? null
        : NetworkTools.subnet('$fromIp/$fromPrefix');
    final toSub = toPrefix == null
        ? null
        : NetworkTools.subnet('$toIp/$toPrefix');
    final sameSubnet =
        fromSub != null &&
        toSub != null &&
        fromSub.network == toSub.network &&
        fromSub.prefix == toSub.prefix;

    // L2 Switchport / VLAN / Trunk checks along the path.
    final l2Issue = _checkL2PathVlans(
      path: path,
      hops: hops,
      devMap: devMap,
      sameSubnet: sameSubnet,
      filePath: filePath,
      fileName: fileName,
    );
    if (l2Issue != null) {
      return onPath(
        l2Issue,
        sameSubnet ? PktPingStatus.blocked : PktPingStatus.inconclusive,
      );
    }

    // L3 Gateway, transit subnet, and routing-table checks.
    final l3Findings = <String>[];
    if (!sameSubnet && fromSub != null && toSub != null) {
      final gwCheckFrom = _checkHostGateway(
        host: from,
        hostRow: fromPrimary,
        hostSub: fromSub,
        devMap: devMap,
        rowsOf: rowsOf,
        links: links,
        filePath: filePath,
        fileName: fileName,
      );
      if (gwCheckFrom != null) {
        return onPath(gwCheckFrom, PktPingStatus.inconclusive);
      }

      final gwCheckTo = _checkHostGateway(
        host: to,
        hostRow: toPrimary,
        hostSub: toSub,
        devMap: devMap,
        rowsOf: rowsOf,
        links: links,
        filePath: filePath,
        fileName: fileName,
      );
      if (gwCheckTo != null) {
        return onPath(gwCheckTo, PktPingStatus.inconclusive);
      }

      // Router-to-router transit subnet mismatch & missing static/OSPF routes.
      for (var i = 0; i < hops.length; i++) {
        final hop = hops[i];
        final roleA = _roleOf(devMap[hop.a.toLowerCase()]);
        final roleB = _roleOf(devMap[hop.b.toLowerCase()]);
        if (roleA == 'router' && roleB == 'router') {
          final rA = rowsOf(hop.a).firstWhere(
            (r) => '${r['name'] ?? ''}'.toLowerCase() == hop.aIf.toLowerCase(),
            orElse: () => const {},
          );
          final rB = rowsOf(hop.b).firstWhere(
            (r) => '${r['name'] ?? ''}'.toLowerCase() == hop.bIf.toLowerCase(),
            orElse: () => const {},
          );
          final ipA = '${rA['ip'] ?? ''}'.trim();
          final maskA = '${rA['mask'] ?? ''}'.trim();
          final ipB = '${rB['ip'] ?? ''}'.trim();
          final maskB = '${rB['mask'] ?? ''}'.trim();
          final prefA = NetworkMath.prefixFromMask(maskA);
          final prefB = NetworkMath.prefixFromMask(maskB);
          if (ipA.isNotEmpty &&
              ipB.isNotEmpty &&
              prefA != null &&
              prefB != null &&
              !NetworkTools.sameSubnet('$ipA/$prefA', '$ipB/$prefB')) {
            return onPath(
              PktAnalysisReply(
                'Transit subnet mismatch between **${hop.a} ${hop.aIf}** '
                '(`$ipA/$prefA`) and **${hop.b} ${hop.bIf}** (`$ipB/$prefB`). '
                'Adjacent router interfaces on a link must share the same IPv4 subnet.',
              ),
              PktPingStatus.inconclusive,
            );
          }
        }
      }

      // Check routing table forwarding + return path on every router along `path`.
      for (var i = 0; i < path.length; i++) {
        final devName = path[i];
        final dev = devMap[devName.toLowerCase()];
        if (_roleOf(dev) != 'router' || dev == null) continue;
        final routerIfs = rowsOf(devName);
        final nextRouterForward = _nextRouterHopIp(
          fromIndex: i,
          direction: 1,
          path: path,
          hops: hops,
          devMap: devMap,
          rowsOf: rowsOf,
        );
        if (!_routerHasRoute(
          dev: dev,
          routerIfs: routerIfs,
          targetSub: toSub,
          peerDev: nextRouterForward?.routerDev,
        )) {
          final nextIp = nextRouterForward?.peerIp ?? '';
          final canFix = nextIp.isNotEmpty && filePath.isNotEmpty;
          return onPath(
            PktAnalysisReply(
              'Router **$devName** has no saved route to destination subnet '
              '`${toSub.network}/${toSub.prefix}` ($to), so forward packets will '
              'be dropped there.',
              actionSummary: canFix
                  ? 'Add static route on $devName for ${toSub.network}/${toSub.prefix}'
                  : '',
              fixes: canFix
                  ? [
                      {
                        'device': devName,
                        'fix_cli': [
                          'ip route ${toSub.network} ${toSub.mask} $nextIp',
                        ],
                        'text':
                            '$devName: ip route ${toSub.network} ${toSub.mask} $nextIp',
                      },
                    ]
                  : const [],
              path: canFix ? filePath : '',
              name: canFix ? fileName : '',
            ),
            PktPingStatus.inconclusive,
          );
        }

        final nextRouterReverse = _nextRouterHopIp(
          fromIndex: i,
          direction: -1,
          path: path,
          hops: hops,
          devMap: devMap,
          rowsOf: rowsOf,
        );
        if (!_routerHasRoute(
          dev: dev,
          routerIfs: routerIfs,
          targetSub: fromSub,
          peerDev: nextRouterReverse?.routerDev,
        )) {
          final nextIp = nextRouterReverse?.peerIp ?? '';
          final canFix = nextIp.isNotEmpty && filePath.isNotEmpty;
          return onPath(
            PktAnalysisReply(
              'Router **$devName** has no saved return route back to '
              '`${fromSub.network}/${fromSub.prefix}` ($from), so echo replies '
              'from $to cannot return.',
              actionSummary: canFix
                  ? 'Add return static route on $devName for ${fromSub.network}/${fromSub.prefix}'
                  : '',
              fixes: canFix
                  ? [
                      {
                        'device': devName,
                        'fix_cli': [
                          'ip route ${fromSub.network} ${fromSub.mask} $nextIp',
                        ],
                        'text':
                            '$devName: ip route ${fromSub.network} ${fromSub.mask} $nextIp',
                      },
                    ]
                  : const [],
              path: canFix ? filePath : '',
              name: canFix ? fileName : '',
            ),
            PktPingStatus.inconclusive,
          );
        }
      }
      l3Findings.add(
        'default gateways, transit links, and router routes align',
      );
    } else if (sameSubnet) {
      l3Findings.add(
        'both endpoints share subnet `${fromSub.network}/${fromSub.prefix}`',
      );
    }

    final verifiedSummary = l3Findings.isEmpty
        ? 'An offline scan cannot prove a live ping - verify masks, default gateway, and `show ip route`.'
        : 'Offline checks verified that ${l3Findings.join(', ')}. '
              'Because Packet Tracer is not running live here, run `ping $toIp` on `$from` '
              'in Packet Tracer (and verify `show ip interface brief` / `show ip route`) to confirm runtime ICMP.';

    // Positive predictions require matching static addresses and a supported
    // path whose switchports explicitly carry the same VLAN.
    final likely =
        manual &&
        sameSubnet &&
        hops.length == path.length - 1 &&
        _canonicalPortEquals('${fromPrimary['name']}', hops.first.aIf) == 0 &&
        _canonicalPortEquals('${toPrimary['name']}', hops.last.bIf) == 0 &&
        hops.first.aIf.toLowerCase().contains('ethernet') &&
        hops.last.bIf.toLowerCase().contains('ethernet') &&
        [
          _roleOf(devMap[from.toLowerCase()]),
          _roleOf(devMap[to.toLowerCase()]),
        ].every((role) => const {'pc', 'laptop', 'server'}.contains(role)) &&
        fromPrimary['dhcp'] != true &&
        toPrimary['dhcp'] != true &&
        interfaces.where((row) => row['ip'] == fromIp).length == 1 &&
        interfaces.where((row) => row['ip'] == toIp).length == 1 &&
        _explicitVlanPath(path, hops, devMap);
    return onPath(
      PktAnalysisReply(
        'In this file, $from ($fromIp) and $to ($toIp) each have an address, '
        'a cable path exists (VIA ${path.join(' -> ')}), and no '
        'interface on the path is shut down. $verifiedSummary',
      ),
      likely ? PktPingStatus.likelyReachable : PktPingStatus.inconclusive,
    );
  }

  static String _roleOf(Map<String, dynamic>? dev) =>
      '${dev?['type'] ?? ''}'.trim().toLowerCase();

  static bool _explicitVlanPath(
    List<String> path,
    List<({String a, String aIf, String b, String bIf})> hops,
    Map<String, Map<String, dynamic>> devices,
  ) {
    if (path.length == 2) return true;
    final firstSwitch = devices[path[1].toLowerCase()];
    final access = _switchportFor(firstSwitch, hops.first.bIf);
    final vlan = access?['accessVlan'] ?? 1;
    if (access?['mode'] != 'access') return false;

    bool carries(Map<String, dynamic>? port) =>
        port?['mode'] == 'trunk' &&
        (port?['trunkAll'] == true ||
            (port?['allowedVlans'] as List?)?.contains(vlan) == true);

    int? previousNativeVlan;
    for (var index = 1; index < path.length - 1; index++) {
      final device = devices[path[index].toLowerCase()];
      if (_roleOf(device) != 'switch' ||
          device?['configObserved'] != true ||
          device?['hasTrafficPolicy'] == true ||
          (vlan != 1 && (device?['vlans'] as List?)?.contains(vlan) != true)) {
        return false;
      }
      final incoming = _switchportFor(device, hops[index - 1].bIf);
      final outgoing = _switchportFor(device, hops[index].aIf);
      if (index != 1 &&
          (!carries(incoming) ||
              (incoming?['nativeVlan'] ?? 1) != previousNativeVlan)) {
        return false;
      }
      if (index == path.length - 2) {
        return outgoing?['mode'] == 'access' &&
            (outgoing?['accessVlan'] ?? 1) == vlan;
      }
      if (!carries(outgoing)) return false;
      previousNativeVlan = (outgoing?['nativeVlan'] as num?)?.toInt() ?? 1;
    }
    return false;
  }

  static int? _canonicalPortEquals(String a, String b) =>
      a.toLowerCase() == b.toLowerCase() ||
          SemanticIntentNormalizer.normalizeInterfaceToken(a).toLowerCase() ==
              SemanticIntentNormalizer.normalizeInterfaceToken(b).toLowerCase()
      ? 0
      : null;

  static Map<String, dynamic>? _switchportFor(
    Map<String, dynamic>? swDev,
    String portName,
  ) {
    if (swDev == null || portName.isEmpty) return null;
    for (final raw in (swDev['switchports'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final iface = '${raw['interface'] ?? ''}'.trim();
      if (iface.isNotEmpty && _canonicalPortEquals(iface, portName) == 0) {
        return Map<String, dynamic>.from(raw);
      }
    }
    return null;
  }

  static PktAnalysisReply? _checkL2PathVlans({
    required List<String> path,
    required List<({String a, String aIf, String b, String bIf})> hops,
    required Map<String, Map<String, dynamic>> devMap,
    required bool sameSubnet,
    required String filePath,
    required String fileName,
  }) {
    for (var i = 1; i < path.length - 1; i++) {
      final swName = path[i];
      final swDev = devMap[swName.toLowerCase()];
      if (_roleOf(swDev) != 'switch' || swDev == null) continue;
      final inHop = hops[i - 1];
      final outHop = hops[i];
      final inPort = inHop.bIf;
      final outPort = outHop.aIf;
      if (inPort.isEmpty || outPort.isEmpty) continue;

      final spIn = _switchportFor(swDev, inPort);
      final spOut = _switchportFor(swDev, outPort);
      final modeIn = '${spIn?['mode'] ?? 'access'}'.toLowerCase();
      final modeOut = '${spOut?['mode'] ?? 'access'}'.toLowerCase();
      final vlanIn = (spIn?['accessVlan'] as num?)?.toInt() ?? 1;
      final vlanOut = (spOut?['accessVlan'] as num?)?.toInt() ?? 1;

      if (modeIn == 'access' && modeOut == 'access' && vlanIn != vlanOut) {
        final canFix = filePath.isNotEmpty;
        return PktAnalysisReply(
          'L2 VLAN mismatch on **$swName**: `$inPort` is in **VLAN $vlanIn** '
          'while `$outPort` is in **VLAN $vlanOut**, so frames on this switch '
          'cannot cross between `$inPort` and `$outPort`.',
          actionSummary: canFix
              ? 'Move $swName $outPort into VLAN $vlanIn'
              : '',
          fixes: canFix
              ? [
                  {
                    'device': swName,
                    'fix_cli': [
                      'interface $outPort',
                      'switchport mode access',
                      'switchport access vlan $vlanIn',
                    ],
                    'text': '$swName $outPort: switchport access vlan $vlanIn',
                  },
                ]
              : const [],
          path: canFix ? filePath : '',
          name: canFix ? fileName : '',
        );
      }

      if (modeIn == 'access' && modeOut == 'trunk' && spOut != null) {
        final allowed = [
          for (final v in (spOut['allowedVlans'] as List?) ?? const [])
            if (v is num) v.toInt(),
        ];
        final trunkAll = spOut['trunkAll'] == true;
        if (!trunkAll && allowed.isNotEmpty && !allowed.contains(vlanIn)) {
          final canFix = filePath.isNotEmpty;
          return PktAnalysisReply(
            'Trunk port **$swName $outPort** only allows VLANs `${allowed.join(',')}` '
            'and blocks **VLAN $vlanIn** used on `$inPort`.',
            actionSummary: canFix
                ? 'Allow VLAN $vlanIn on trunk $swName $outPort'
                : '',
            fixes: canFix
                ? [
                    {
                      'device': swName,
                      'fix_cli': [
                        'interface $outPort',
                        'switchport trunk allowed vlan add $vlanIn',
                      ],
                      'text':
                          '$swName $outPort: switchport trunk allowed vlan add $vlanIn',
                    },
                  ]
                : const [],
            path: canFix ? filePath : '',
            name: canFix ? fileName : '',
          );
        }
      }

      if (modeOut == 'access' && modeIn == 'trunk' && spIn != null) {
        final allowed = [
          for (final v in (spIn['allowedVlans'] as List?) ?? const [])
            if (v is num) v.toInt(),
        ];
        final trunkAll = spIn['trunkAll'] == true;
        if (!trunkAll && allowed.isNotEmpty && !allowed.contains(vlanOut)) {
          final canFix = filePath.isNotEmpty;
          return PktAnalysisReply(
            'Trunk port **$swName $inPort** only allows VLANs `${allowed.join(',')}` '
            'and blocks **VLAN $vlanOut** used on `$outPort`.',
            actionSummary: canFix
                ? 'Allow VLAN $vlanOut on trunk $swName $inPort'
                : '',
            fixes: canFix
                ? [
                    {
                      'device': swName,
                      'fix_cli': [
                        'interface $inPort',
                        'switchport trunk allowed vlan add $vlanOut',
                      ],
                      'text':
                          '$swName $inPort: switchport trunk allowed vlan add $vlanOut',
                    },
                  ]
                : const [],
            path: canFix ? filePath : '',
            name: canFix ? fileName : '',
          );
        }
      }
    }
    return null;
  }

  static PktAnalysisReply? _checkHostGateway({
    required String host,
    required Map<String, dynamic> hostRow,
    required SubnetInfo hostSub,
    required Map<String, Map<String, dynamic>> devMap,
    required List<Map<String, dynamic>> Function(String) rowsOf,
    required List<({String a, String aIf, String b, String bIf})> links,
    required String filePath,
    required String fileName,
  }) {
    final hostRole = _roleOf(devMap[host.toLowerCase()]);
    if (hostRole != 'pc' && hostRole != 'laptop' && hostRole != 'server') {
      return null;
    }
    final gw = '${hostRow['gateway'] ?? ''}'.trim();
    final lanRouter = _findLanRouterInterface(
      host,
      devMap: devMap,
      rowsOf: rowsOf,
      links: links,
      targetSub: hostSub,
    );
    final routerIp = lanRouter?.ip ?? '';

    if (gw.isEmpty) {
      final canFix = routerIp.isNotEmpty && filePath.isNotEmpty;
      return PktAnalysisReply(
        '**$host** (`${hostRow['ip']}/${hostSub.prefix}`) has no default gateway '
        'configured${lanRouter == null ? '' : ' (its LAN router interface is `${lanRouter.router} ${lanRouter.iface}` at `$routerIp`)'}, '
        'so it cannot send traffic outside `${hostSub.network}/${hostSub.prefix}`.',
        actionSummary: canFix ? 'Set $host default gateway to $routerIp' : '',
        fixes: canFix
            ? [
                {
                  'device': host,
                  'host_port': {'gateway': routerIp},
                  'text': '$host: set default gateway to $routerIp',
                },
              ]
            : const [],
        path: canFix ? filePath : '',
        name: canFix ? fileName : '',
      );
    }

    final gwInt = NetworkTools.ipToInt(gw);
    final inSubnet =
        gwInt != null &&
        NetworkTools.sameSubnet(
          '$gw/${hostSub.prefix}',
          '${hostSub.network}/${hostSub.prefix}',
        );
    if (!inSubnet || (routerIp.isNotEmpty && gw != routerIp)) {
      final canFix = routerIp.isNotEmpty && filePath.isNotEmpty;
      return PktAnalysisReply(
        '**$host** has default gateway `$gw`, which does not match '
        '${lanRouter != null ? 'its LAN router `${lanRouter.router} ${lanRouter.iface}` (`$routerIp`)' : 'subnet `${hostSub.network}/${hostSub.prefix}`'}.',
        actionSummary: canFix ? 'Fix $host default gateway to $routerIp' : '',
        fixes: canFix
            ? [
                {
                  'device': host,
                  'host_port': {'gateway': routerIp},
                  'text': '$host: set default gateway to $routerIp',
                },
              ]
            : const [],
        path: canFix ? filePath : '',
        name: canFix ? fileName : '',
      );
    }
    return null;
  }

  static ({String router, String iface, String ip})? _findLanRouterInterface(
    String host, {
    required Map<String, Map<String, dynamic>> devMap,
    required List<Map<String, dynamic>> Function(String) rowsOf,
    required List<({String a, String aIf, String b, String bIf})> links,
    required SubnetInfo targetSub,
  }) {
    final adj = <String, List<({String peer, String peerIf})>>{};
    for (final l in links) {
      adj.putIfAbsent(l.a.toLowerCase(), () => []).add((
        peer: l.b,
        peerIf: l.bIf,
      ));
      adj.putIfAbsent(l.b.toLowerCase(), () => []).add((
        peer: l.a,
        peerIf: l.aIf,
      ));
    }
    final visited = <String>{host.toLowerCase()};
    final queue = <String>[host];
    ({String router, String iface, String ip})? fallback;
    while (queue.isNotEmpty) {
      final cur = queue.removeAt(0);
      for (final edge in adj[cur.toLowerCase()] ?? const []) {
        final peerRole = _roleOf(devMap[edge.peer.toLowerCase()]);
        if (peerRole == 'router') {
          for (final row in rowsOf(edge.peer)) {
            final ip = '${row['ip'] ?? ''}'.trim();
            final mask = '${row['mask'] ?? ''}'.trim();
            final prefix = NetworkMath.prefixFromMask(mask);
            if (ip.isEmpty || prefix == null) continue;
            final ifName = '${row['name'] ?? ''}'.trim();
            if (NetworkTools.sameSubnet(
              '$ip/$prefix',
              '${targetSub.network}/${targetSub.prefix}',
            )) {
              return (router: edge.peer, iface: ifName, ip: ip);
            }
            if (edge.peerIf.isNotEmpty &&
                _canonicalPortEquals(ifName, edge.peerIf) == 0) {
              fallback ??= (router: edge.peer, iface: ifName, ip: ip);
            }
          }
          continue;
        }
        if (peerRole == 'switch' || peerRole == 'ap') {
          if (visited.add(edge.peer.toLowerCase())) {
            queue.add(edge.peer);
          }
        }
      }
    }
    return fallback;
  }

  static ({Map<String, dynamic> routerDev, String peerIp})? _nextRouterHopIp({
    required int fromIndex,
    required int direction,
    required List<String> path,
    required List<({String a, String aIf, String b, String bIf})> hops,
    required Map<String, Map<String, dynamic>> devMap,
    required List<Map<String, dynamic>> Function(String) rowsOf,
  }) {
    final nextIdx = fromIndex + direction;
    if (nextIdx < 0 || nextIdx >= path.length) return null;
    for (var j = nextIdx; j >= 0 && j < path.length; j += direction) {
      final candidate = path[j];
      final candDev = devMap[candidate.toLowerCase()];
      if (_roleOf(candDev) != 'router' || candDev == null) continue;
      final prevIdx = j - direction;
      final prevDev = path[prevIdx];
      for (final h in hops) {
        if (h.a.toLowerCase() == prevDev.toLowerCase() &&
            h.b.toLowerCase() == candidate.toLowerCase()) {
          final row = rowsOf(candidate).firstWhere(
            (r) => '${r['name'] ?? ''}'.toLowerCase() == h.bIf.toLowerCase(),
            orElse: () => const {},
          );
          final ip = '${row['ip'] ?? ''}'.trim();
          if (ip.isNotEmpty) return (routerDev: candDev, peerIp: ip);
        } else if (h.b.toLowerCase() == prevDev.toLowerCase() &&
            h.a.toLowerCase() == candidate.toLowerCase()) {
          final row = rowsOf(candidate).firstWhere(
            (r) => '${r['name'] ?? ''}'.toLowerCase() == h.aIf.toLowerCase(),
            orElse: () => const {},
          );
          final ip = '${row['ip'] ?? ''}'.trim();
          if (ip.isNotEmpty) return (routerDev: candDev, peerIp: ip);
        }
      }
      return (routerDev: candDev, peerIp: '');
    }
    return null;
  }

  static bool _routerHasRoute({
    required Map<String, dynamic> dev,
    required List<Map<String, dynamic>> routerIfs,
    required SubnetInfo targetSub,
    required Map<String, dynamic>? peerDev,
  }) {
    final targetIpInt = NetworkTools.ipToInt(targetSub.network);
    if (targetIpInt == null) return false;

    for (final row in routerIfs) {
      final ip = '${row['ip'] ?? ''}'.trim();
      final mask = '${row['mask'] ?? ''}'.trim();
      final prefix = NetworkMath.prefixFromMask(mask);
      if (ip.isEmpty || prefix == null) continue;
      if (NetworkTools.sameSubnet(
            '$ip/$prefix',
            '${targetSub.network}/${targetSub.prefix}',
          ) &&
          prefix == targetSub.prefix) {
        return true;
      }
    }

    final routes = [
      for (final r in (dev['routes'] as List?) ?? const [])
        if (r is Map) Map<String, dynamic>.from(r),
    ];

    for (final r in routes) {
      if ('${r['kind'] ?? ''}' != 'static') continue;
      final net = '${r['network'] ?? ''}'.trim();
      final mask = '${r['mask'] ?? ''}'.trim();
      if (net == '0.0.0.0' && mask == '0.0.0.0') return true;
      final prefix = NetworkMath.prefixFromMask(mask);
      if (prefix == null) continue;
      final netInt = NetworkTools.ipToInt(net);
      if (netInt == null) continue;
      final maskInt = prefix == 0
          ? 0
          : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
      if ((targetIpInt & maskInt) == (netInt & maskInt) &&
          targetSub.prefix >= prefix) {
        return true;
      }
    }

    final hasOspfHere = routes.any((r) => '${r['kind'] ?? ''}' == 'ospf');
    if (hasOspfHere) {
      if (peerDev == null) return true;
      final peerRoutes = (peerDev['routes'] as List?) ?? const [];
      if (peerRoutes.any((r) => r is Map && '${r['kind'] ?? ''}' == 'ospf')) {
        return true;
      }
    }
    return false;
  }

  static String? _answerInventoryQuery(
    String q,
    Map<String, dynamic> analysis, {
    Map<String, dynamic>? previousAnalysis,
  }) {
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
      'what changed',
      'what did we change',
      'show diff',
      'compare before and after',
      'changes so far',
      'diff with previous',
    ])) {
      if (previousAnalysis == null || previousAnalysis.isEmpty) {
        return 'No earlier snapshot of `$fileName` is saved in this conversation yet. '
            'Apply an edit or create a fixed copy first, then ask "what changed?".';
      }
      final diff = PktScanDiff.diff(previousAnalysis, analysis);
      final beforeName = '${previousAnalysis['name'] ?? 'before'}';
      return PktScanDiff.toMarkdown(
        diff,
        beforeName: beforeName,
        afterName: fileName,
      );
    }

    if (_containsAny(q, const [
          'what routes',
          'which routes',
          'show routes',
          'list routes',
          'routing table',
          'show routing',
        ]) ||
        (mentionedDevice != null &&
            RegExp(r'\broute[sd]?\b', caseSensitive: false).hasMatch(q))) {
      final routeLines = <String>[];
      for (final d in devices) {
        final devName = '${d['name'] ?? ''}';
        if (mentionedDevice != null &&
            devName.toLowerCase() != mentionedDevice.toLowerCase()) {
          continue;
        }
        final type = '${d['type'] ?? ''}'.toLowerCase();
        if (mentionedDevice == null && !type.contains('router')) continue;
        final devRoutes = ((d['routes'] as List?) ?? const [])
            .whereType<Map>()
            .map((r) => Map<String, dynamic>.from(r))
            .toList();
        final connected = <String>[];
        for (final row in ifaces) {
          if ('${row['device'] ?? ''}'.toLowerCase() != devName.toLowerCase()) {
            continue;
          }
          final ip = '${row['ip'] ?? ''}'.trim();
          final mask = '${row['mask'] ?? ''}'.trim();
          if (ip.isEmpty || ip == '0.0.0.0' || mask.isEmpty) continue;
          final prefix = NetworkMath.prefixFromMask(mask);
          final sub = prefix == null
              ? null
              : NetworkTools.subnet('$ip/$prefix');
          if (sub != null) {
            connected.add('${sub.network}/${sub.prefix} via ${row['name']}');
          }
        }
        if (devRoutes.isEmpty && connected.isEmpty) continue;
        final parts = <String>[
          for (final c in connected) 'C $c',
          for (final r in devRoutes) _formatSavedRoute(r),
        ];
        routeLines.add('- `$devName`: ${parts.join('; ')}');
      }
      if (routeLines.isEmpty) {
        return mentionedDevice == null
            ? 'No saved static, OSPF, or connected routes were recorded in `$fileName`.'
            : 'No saved routes or addressed interfaces were recorded on `$mentionedDevice` in `$fileName`.';
      }
      return '**Saved routes in `$fileName`**\n\n${routeLines.join('\n')}';
    }

    if (_containsAny(q, const [
      'show switchports',
      'list switchports',
      'which ports are trunks',
      'which ports are trunk',
      'trunk ports',
      'access ports',
      'switchport mode',
    ])) {
      final lines = <String>[];
      for (final d in devices) {
        final devName = '${d['name'] ?? ''}';
        if (mentionedDevice != null &&
            devName.toLowerCase() != mentionedDevice.toLowerCase()) {
          continue;
        }
        for (final rawSw in (d['switchports'] as List?) ?? const []) {
          if (rawSw is! Map) continue;
          final sw = Map<String, dynamic>.from(rawSw);
          final port = '${sw['port'] ?? sw['name'] ?? ''}'.trim();
          final mode = '${sw['mode'] ?? 'access'}'.trim();
          if (q.contains('trunk') &&
              !q.contains('switchport') &&
              !mode.toLowerCase().contains('trunk')) {
            continue;
          }
          if (q.contains('access port') &&
              !q.contains('trunk') &&
              mode.toLowerCase().contains('trunk')) {
            continue;
          }
          final accessVlan = sw['accessVlan'] ?? sw['vlan'];
          final nativeVlan = sw['nativeVlan'];
          final allowed = sw['trunkAllowed'] ?? sw['allowedVlans'];
          final details = <String>[
            'mode `$mode`',
            if (accessVlan != null && '$accessVlan'.isNotEmpty)
              'VLAN $accessVlan',
            if (nativeVlan != null && '$nativeVlan'.isNotEmpty)
              'native $nativeVlan',
            if (allowed != null && '$allowed'.isNotEmpty) 'allowed $allowed',
          ];
          lines.add('- `$devName` $port: ${details.join(' · ')}');
        }
      }
      if (lines.isEmpty) {
        return 'No matching switchport entries were recorded in `$fileName`.';
      }
      return '**Saved switchports in `$fileName`**\n\n${lines.join('\n')}';
    }

    if (_containsAny(q, const [
      'which ports are free',
      'what ports are free',
      'free ports',
      'unused ports',
      'available ports',
    ])) {
      final freeLines = <String>[];
      for (final d in devices) {
        final devName = '${d['name'] ?? ''}';
        if (mentionedDevice != null &&
            devName.toLowerCase() != mentionedDevice.toLowerCase()) {
          continue;
        }
        final type = '${d['type'] ?? ''}'.toLowerCase();
        final model = '${d['model'] ?? ''}'.toLowerCase();
        final candidatePorts = _standardPortsFor(type: type, model: model);
        if (candidatePorts.isEmpty) continue;
        final used = <String>{};
        for (final l in links) {
          if ('${l['a'] ?? ''}'.toLowerCase() == devName.toLowerCase()) {
            used.add(canonicalInterface('${l['aIf'] ?? ''}'));
          }
          if ('${l['b'] ?? ''}'.toLowerCase() == devName.toLowerCase()) {
            used.add(canonicalInterface('${l['bIf'] ?? ''}'));
          }
        }
        final free = candidatePorts
            .where((p) => !used.contains(canonicalInterface(p)))
            .toList();
        freeLines.add(
          '- `$devName`: ${free.isEmpty ? 'none' : '${free.length} free (${free.take(8).join(', ')}${free.length > 8 ? ', …' : ''})'}',
        );
      }
      if (freeLines.isEmpty) {
        return 'No matching device ports were found in `$fileName`.';
      }
      return '**Free ports in `$fileName`**\n\n${freeLines.join('\n')}';
    }

    if (_containsAny(q, const [
          'explain config',
          'explain configuration',
          'show running config',
          'what is configured on',
        ]) ||
        RegExp(
          r'\bexplain\b.{0,24}\bconfig(?:uration)?\b',
          caseSensitive: false,
        ).hasMatch(q)) {
      final explained = _explainSavedDeviceConfig(
        analysis,
        devices: devices,
        ifaces: ifaces,
        targetDevice: mentionedDevice,
      );
      if (explained != null) return explained;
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

  static String _formatSavedRoute(Map<String, dynamic> r) {
    final kind = '${r['kind'] ?? r['protocol'] ?? 'route'}'.toUpperCase();
    final net = '${r['network'] ?? r['prefix'] ?? ''}'.trim();
    final mask = '${r['mask'] ?? ''}'.trim();
    final nextHop = '${r['nextHop'] ?? r['gateway'] ?? ''}'.trim();
    final area = '${r['area'] ?? ''}'.trim();
    final prefix = mask.isEmpty ? null : NetworkMath.prefixFromMask(mask);
    final suffix = prefix != null ? '/$prefix' : '/$mask';
    final target = mask.isNotEmpty && !net.contains('/') ? '$net$suffix' : net;
    final via = nextHop.isNotEmpty
        ? ' via $nextHop'
        : area.isNotEmpty
        ? ' area $area'
        : '';
    return '$kind $target$via'.trim();
  }

  static List<String> _standardPortsFor({
    required String type,
    required String model,
  }) {
    if (type.contains('switch')) {
      return [
        for (var i = 1; i <= 24; i++) 'FastEthernet0/$i',
        'GigabitEthernet0/1',
        'GigabitEthernet0/2',
      ];
    }
    if (type.contains('router')) {
      if (model.contains('1941') || model.contains('4321')) {
        return const [
          'GigabitEthernet0/0',
          'GigabitEthernet0/1',
          'Serial0/0/0',
          'Serial0/0/1',
        ];
      }
      return const [
        'GigabitEthernet0/0',
        'GigabitEthernet0/1',
        'GigabitEthernet0/2',
        'Serial0/0/0',
        'Serial0/0/1',
      ];
    }
    if (type.contains('pc') ||
        type.contains('laptop') ||
        type.contains('server')) {
      return const ['FastEthernet0'];
    }
    return const [];
  }

  static String? _explainSavedDeviceConfig(
    Map<String, dynamic> analysis, {
    required List<Map<String, dynamic>> devices,
    required List<Map<String, dynamic>> ifaces,
    String? targetDevice,
  }) {
    final path = '${analysis['path'] ?? ''}'.trim();
    final chosenName =
        targetDevice ??
        devices
            .where(
              (d) =>
                  '${d['type'] ?? ''}'.toLowerCase().contains('router') ||
                  '${d['type'] ?? ''}'.toLowerCase().contains('switch'),
            )
            .map((d) => '${d['name'] ?? ''}')
            .firstOrNull;
    if (chosenName == null || chosenName.isEmpty) return null;

    if (path.isNotEmpty) {
      try {
        final file = File(path);
        if (file.existsSync()) {
          final bytes = file.readAsBytesSync();
          final report = OnDevicePktBuilder.auditReport(
            bytes,
            path: path,
            includeConfigs: true,
          );
          for (final rawDev in (report['devices'] as List?) ?? const []) {
            if (rawDev is! Map) continue;
            if ('${rawDev['name'] ?? ''}'.toLowerCase() !=
                chosenName.toLowerCase()) {
              continue;
            }
            final cfg = '${rawDev['config'] ?? ''}'.trim();
            if (cfg.isEmpty) break;
            final redacted = cfg
                .split('\n')
                .map(OnDevicePktFixer.redact)
                .join('\n');
            return ConfigExplainer.explain(
              redacted,
              device: '${rawDev['name']}',
            ).toMarkdown(readOnly: true);
          }
        }
      } catch (_) {}
    }

    // Snapshot fallback when no .pkt bytes are readable on disk.
    final dev = devices.cast<Map<String, dynamic>?>().firstWhere(
      (d) => '${d!['name'] ?? ''}'.toLowerCase() == chosenName.toLowerCase(),
      orElse: () => null,
    );
    if (dev == null) return null;
    final devIfs = ifaces
        .where(
          (r) =>
              '${r['device'] ?? ''}'.toLowerCase() == chosenName.toLowerCase(),
        )
        .toList();
    final b = StringBuffer()
      ..writeln('**Saved configuration summary for `$chosenName`**')
      ..writeln();
    if (devIfs.isNotEmpty) {
      b.writeln(
        '- Interfaces (${devIfs.length}): '
        '${devIfs.take(10).map((r) => '${r['name']} (${r['status']}${('${r['ip'] ?? ''}').isNotEmpty && r['ip'] != '0.0.0.0' ? ', ${r['ip']}' : ''})').join(', ')}',
      );
    }
    final routes = (dev['routes'] as List?) ?? const [];
    if (routes.isNotEmpty) {
      b.writeln(
        '- Routes: ${routes.whereType<Map>().map((r) => _formatSavedRoute(Map<String, dynamic>.from(r))).join('; ')}',
      );
    }
    final vlans = (dev['vlans'] as List?) ?? const [];
    if (vlans.isNotEmpty) {
      b.writeln('- VLANs: ${vlans.join(', ')}');
    }
    final pools = (dev['dhcpPools'] as List?) ?? const [];
    if (pools.isNotEmpty) {
      b.writeln('- DHCP pools: ${pools.length}');
    }
    return b.toString().trimRight();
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

enum PktPingStatus { likelyReachable, blocked, inconclusive }

class PktAnalysisReply {
  final String text;
  final String actionSummary;
  final List<Map<String, dynamic>> fixes;
  final String path;
  final String name;
  final PktPingStatus pingStatus;
  final List<String> pingPath;

  const PktAnalysisReply(
    this.text, {
    this.actionSummary = '',
    this.fixes = const [],
    this.path = '',
    this.name = '',
    this.pingStatus = PktPingStatus.inconclusive,
    this.pingPath = const [],
  });
}
