import 'dart:convert';
import 'dart:io';

import '../models/network_intent.dart';
import 'config_explainer.dart';
import 'english_networking_help.dart';
import 'human_language.dart';
import 'labs/lab_evidence.dart';
import 'topology_reasoner.dart';
import 'network_math.dart';
import 'network_tools.dart';
import 'offline_knowledge.dart';
import 'pkt/cli_output_diagnostics.dart';
import 'pkt/on_device_pkt_builder.dart';
import 'pkt/on_device_pkt_fixer.dart';
import 'pkt/pkt_compound_request.dart';
import 'pkt/pkt_edit_request_parser.dart';
import 'pkt/pkt_goal_recipes.dart';
import 'pkt/saved_gateway_edit.dart';
import 'pkt_scan_diff.dart';
import 'pkt/pkt_route_evidence.dart';
import 'saved_lab_inventory_wording.dart';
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
      // For-ping evidence is parsed once here, from the same saved config
      // the shut-port list already came from: ACL rules and where they are
      // applied, routing protocols, declared VLANs, and switchport rows for
      // ports the audit's own switchport pass did not cover. A port with no
      // switchport row at all still has a meaning downstream (the Packet
      // Tracer default: access VLAN 1) - but only once its config was read.
      final cfgText = '${d['config'] ?? ''}';
      final router = _isRoutingDevice(d);
      final parsedCfg = forPing || (router && d['configObserved'] == true)
          ? LabConfig.parse(cfgText)
          : LabConfig.empty;
      final routerVlans = router
          ? _savedRouterVlanInterfaces(d)
          : const <Map<String, dynamic>>[];
      final aclEvidence = forPing ? _parseAclEvidence(cfgText) : null;
      final mergedSwitchports = forPing
          ? _mergedSwitchports(d, parsedCfg)
          : const <Map<String, dynamic>>[];
      final mergedVlans = <int>{
        for (final v in (d['vlans'] as List?) ?? const [])
          if (v is num) v.toInt(),
        ...parsedCfg.declaredVlans,
      };
      devices.add({
        'name': device,
        'type': '${d['type'] ?? ''}',
        if (router && d['configObserved'] == true) 'configObserved': true,
        if (d.containsKey('routerVlanInterfaces') ||
            (router &&
                cfgText.trim().isNotEmpty &&
                d['configObserved'] == true))
          'routerVlanInterfaces': routerVlans.take(256).toList(),
        if (forPing) ...{
          'configObserved': d['configObserved'] == true,
          'hasTrafficPolicy': _trafficPolicy.hasMatch(cfgText),
          'shutPorts': [
            for (final port in parsedCfg.interfaces.values)
              if (port.isShutdown) canonicalInterface(port.name),
          ],
          'aclRules': aclEvidence!.rules,
          'appliedAcls': aclEvidence.applied,
          'routingProtocols': _routingProtocolsOf(cfgText),
          'vlans': (mergedVlans.toList()..sort()),
          'switchports': mergedSwitchports,
        },
        if ('${d['model'] ?? ''}'.trim().isNotEmpty)
          'model': '${d['model'] ?? ''}'.trim(),
        if (!forPing && d['vlans'] is List && (d['vlans'] as List).isNotEmpty)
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
        if (!forPing &&
            d['switchports'] is List &&
            (d['switchports'] as List).isNotEmpty)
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
  static List<Map<String, dynamic>> _savedRouterVlanInterfaces(
    Map<String, dynamic> device,
  ) {
    final cached = device['routerVlanInterfaces'];
    if (cached is List) {
      return cached.whereType<Map<String, dynamic>>().toList();
    }
    if (device['configObserved'] != true) return const [];
    final config = '${device['config'] ?? ''}';
    return config.isEmpty
        ? const []
        : LabConfig.parse(
            config,
            mergeInterfaceStanzas: true,
          ).routerVlanInterfaces;
  }

  static List<String> designChecks(Map<String, dynamic> analysis) {
    final notes = <String>[...PktRouteEvidence.warnings(analysis)];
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
    // Use only evidence from the router port that actually owns the trunk.
    final devicesByName = {
      for (final raw in (analysis['devices'] as List?) ?? const [])
        if (raw is Map)
          '${raw['name'] ?? ''}'.toLowerCase(): Map<String, dynamic>.from(raw),
    };
    final reported = <String>{};
    for (final raw in (analysis['links'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final a = '${raw['a'] ?? ''}'.trim();
      final b = '${raw['b'] ?? ''}'.trim();
      final aIf = '${raw['aIf'] ?? raw['aPort'] ?? ''}'.trim();
      final bIf = '${raw['bIf'] ?? raw['bPort'] ?? ''}'.trim();
      for (final (swName, port, peer, routerPort) in [
        (a, aIf, b, bIf),
        (b, bIf, a, aIf),
      ]) {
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
        final routerDev = devicesByName[peer.toLowerCase()];
        if (!reported.add('$swName/$port')) continue;
        if (routerPort.isEmpty ||
            routerDev == null ||
            routerDev['configObserved'] != true ||
            (!routerDev.containsKey('routerVlanInterfaces') &&
                '${routerDev['config'] ?? ''}'.trim().isEmpty)) {
          notes.add(
            '$swName $port is a trunk to $peer, but the saved evidence '
            'does not show the router port and its VLAN configuration. '
            'Review the router interface before changing it.',
          );
          continue;
        }
        final logical = _savedRouterVlanInterfaces(routerDev);
        final parent = canonicalInterface(routerPort);
        final facing = logical.where((row) => row['parentPort'] == parent);
        final switched = _effSwitchport(
          switchDev == null ? null : Map<String, dynamic>.from(switchDev),
          port,
        );
        final attached = facing.where((row) {
          final vlan = row['dot1qVlan'];
          if (vlan is! int) return false;
          return (switched.allowed?.contains(vlan) ?? true) &&
              (row['dot1qNative'] == (vlan == switched.native));
        });
        final terminations = attached.map((row) => row['dot1qVlan']).toSet();
        final activeAccessVlans = <int>{};
        for (final other in (analysis['links'] as List?) ?? const []) {
          if (other is! Map) continue;
          final attachedPort =
              '${other['a']}'.toLowerCase() == swName.toLowerCase()
              ? '${other['aIf'] ?? other['aPort'] ?? ''}'
              : '${other['b']}'.toLowerCase() == swName.toLowerCase()
              ? '${other['bIf'] ?? other['bPort'] ?? ''}'
              : '';
          if (attachedPort.isEmpty ||
              canonicalInterface(attachedPort) == wanted) {
            continue;
          }
          final access = _effSwitchport(
            switchDev == null ? null : Map<String, dynamic>.from(switchDev),
            attachedPort,
          );
          if (access.hasRow && access.mode == 'access') {
            activeAccessVlans.add(access.vlan);
          }
        }
        if (terminations.isNotEmpty) {
          final unmatched =
              activeAccessVlans
                  .where(
                    (vlan) =>
                        !terminations.contains(vlan) && vlan != switched.native,
                  )
                  .toList()
                ..sort();
          if (unmatched.isNotEmpty) {
            notes.add(
              '$swName $port is a trunk to $peer $routerPort, but locally '
              'used access VLANs ${unmatched.join(', ')} have no matching '
              'tagged router termination on this link.',
            );
          }
          continue;
        }
        notes.add(
          '$swName $port is a trunk to $peer $routerPort, but no saved '
          'dot1Q subinterface on that router port matches the trunk VLANs '
          'and native tagging. Check the required VLANs on that link.',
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
    // Specific before/after requests must never fall through to a generic
    // repair or extract one of these IP literals as the host's own address.
    final gateway = SavedGatewayEdit.review(question, analysis);
    if (gateway != null) {
      final fix = gateway.fix;
      if (fix == null) return PktAnalysisReply(gateway.message);
      final path = '${analysis['path'] ?? ''}';
      if (path.trim().isEmpty) {
        return PktAnalysisReply(
          '${gateway.message}\n\nOpen the saved file to create a fixed copy.',
        );
      }
      return PktAnalysisReply(
        '${gateway.message}\n\nReview and create a separate fixed copy. '
        'This checks the saved setting, not live reachability.',
        actionSummary: 'Create fixed copy (gateway only)',
        fixes: [fix],
        path: path,
        name: '${analysis['name'] ?? 'capture.pkt'}',
      );
    }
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
    final deviceNames = ((analysis['devices'] as List?) ?? const [])
        .whereType<Map>()
        .map((d) => '${d['name'] ?? ''}'.trim());
    final unknown = SavedLabInventoryWording.missingDevice(
      question,
      deviceNames,
    );
    if (unknown != null) {
      final file = '${analysis['name'] ?? 'this file'}';
      return PktAnalysisReply(
        'Device `$unknown` was not found in the saved snapshot of `$file`. '
        'Check the exact device label or ask to list devices.',
      );
    }
    final inventoryIntent = SavedLabInventoryWording.resolve(
      question,
      deviceNames,
    );
    if (inventoryIntent != null) {
      if (_asksScanLimits(inventoryIntent)) {
        return PktAnalysisReply(_scanLimitsText(analysis));
      }
      final answer = _answerInventoryQuery(
        inventoryIntent,
        analysis,
        previousAnalysis: previousAnalysis,
      );
      if (answer != null) return PktAnalysisReply(answer);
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
    final pair = SavedLabInventoryWording.pair(question, deviceNames);
    if (pair != null) {
      final check = _checkSavedPath(analysis, pair.$1, pair.$2);
      if (check != null) return PktAnalysisReply(check.text);
    }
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
    if (from == null || to == null || from.toLowerCase() == to.toLowerCase()) {
      return null;
    }
    final labels = <String>{};
    final duplicates = <String>{};
    for (final name in devices) {
      final label = name.toLowerCase();
      if (!labels.add(label)) duplicates.add(label);
    }
    if (duplicates.isNotEmpty) {
      return PktAnalysisReply(
        'Device names are duplicated in this save: ${duplicates.join(', ')}. '
        'I cannot distinguish the saved devices for this check. '
        'No packets were sent.',
      );
    }
    final filePath = '${analysis['path'] ?? ''}'.trim();
    final fileName = '${analysis['name'] ?? 'capture.pkt'}'.trim();
    final interfaces = [
      for (final row in (analysis['interfaces'] as List?) ?? const [])
        if (row is Map) Map<String, dynamic>.from(row),
    ];
    final physicalInterfaceKeys = {
      for (final row in interfaces)
        (
          '${row['device'] ?? ''}'.toLowerCase(),
          canonicalInterface('${row['name'] ?? ''}'),
        ),
    };
    final savedLogical = <Map<String, dynamic>>[
      for (final device in rawDevices)
        for (final row in _savedRouterVlanInterfaces(device))
          if (row['ip'] is String &&
              !physicalInterfaceKeys.contains((
                '${device['name']}'.toLowerCase(),
                canonicalInterface('${row['name']}'),
              )))
            {...row, 'device': device['name']},
    ];
    interfaces.addAll(savedLogical);
    List<Map<String, dynamic>> rowsOf(String device) => interfaces
        .where(
          (r) => '${r['device'] ?? ''}'.toLowerCase() == device.toLowerCase(),
        )
        .toList();

    // Links and the shortest cable path are computed before the addressing
    // verdicts, so a blocked answer (no IP, DHCP with no server, ...) still
    // carries pingPath for trace stepping when the cables themselves exist.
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
    final earlyPath = _pathBetween(from, to, links);
    const pingFooter =
        '\n\nNo packets were sent: this is an offline check of the saved '
        'file, and runtime ICMP in Packet Tracer is the final confirmation.';
    PktAnalysisReply withPath(PktAnalysisReply reply, PktPingStatus status) =>
        manual
        ? PktAnalysisReply(
            reply.text.contains('No packets were sent')
                ? reply.text
                : '${reply.text}$pingFooter',
            actionSummary: reply.actionSummary,
            fixes: reply.fixes,
            path: reply.path,
            name: reply.name,
            pingStatus: status,
            pingPath: earlyPath,
          )
        : reply;

    ({PktAnalysisReply reply, PktPingStatus status}) noAddressVerdict(
      String device,
      List<Map<String, dynamic>> rows,
    ) {
      final names = rows
          .map((r) => '${r['name'] ?? ''}')
          .where((n) => n.isNotEmpty)
          .take(3)
          .join(', ');
      final ifaceNote = names.isEmpty ? '' : ' (interfaces: $names)';
      final inventoryKnown = analysis['inventoryComplete'] == true;
      // A device with no decoded interface rows at all is missing evidence,
      // not a proven fault - whatever its role.
      if (rows.isEmpty) {
        return (
          reply: PktAnalysisReply(
            '$device has no configured address in this file - no interface '
            'rows for it were decoded, so its saved addressing (and whether '
            'it is set to DHCP) cannot be told from this scan.',
          ),
          status: PktPingStatus.inconclusive,
        );
      }
      final role = _roleOf(devMap[device.toLowerCase()]);
      final isHost = const {'pc', 'laptop', 'server', 'printer'}.contains(role);
      if (!isHost) {
        return (
          reply: PktAnalysisReply(
            '$device has no configured address on any interface in this file'
            '${names.isEmpty ? '' : ' (its interfaces: $names)'}. Without an '
            'IP it cannot send or forward the ping. Give it an address - on '
            'a router an `ip address` on the interface - and read the scan '
            'again.',
          ),
          status: PktPingStatus.blocked,
        );
      }
      final dhcpFlag = rows.any((r) => r['dhcp'] == true)
          ? true
          : rows.any((r) => r['dhcp'] == false)
          ? false
          : null;
      // Subnets a DHCP pool would have to serve for THIS device: its own
      // segment's subnet (the router interface facing it, or the other
      // endpoint's subnet when they share a segment with no router between).
      final server = _dhcpServerForDevice(
        device: device,
        path: earlyPath,
        links: links,
        devMap: devMap,
        rowsOf: rowsOf,
        devices: rawDevices,
      );
      if (dhcpFlag == true) {
        if (server != null) {
          // A pool exists whose subnet is this device's segment. Whether a
          // lease was ever handed out - and to this host - is runtime state
          // a saved file cannot prove either way.
          return (
            reply: PktAnalysisReply(
              '$device is set to DHCP and has no configured address saved '
              'statically in this file$ifaceNote. A DHCP pool for '
              '${server.cidr} is saved on ${server.device}, but dynamic '
              'leases are only handed out while Packet Tracer runs and an '
              'offline scan cannot prove this host took one - open the lab '
              'and run `ipconfig /renew` (or confirm your DHCP pools and '
              'router `ip helper-address`).',
            ),
            status: PktPingStatus.inconclusive,
          );
        }
        return (
          reply: PktAnalysisReply(
            '$device is set to DHCP and has no configured address saved '
            'statically in this file$ifaceNote, and no DHCP server or pool '
            'for its subnet is saved in this file - DHCP would fail: no '
            'server. Dynamic leases are only handed out while Packet Tracer '
            'runs; add a DHCP pool for its subnet (or give it a static '
            'address) and read the scan again.',
          ),
          status: manual && !inventoryKnown
              ? PktPingStatus.inconclusive
              : PktPingStatus.blocked,
        );
      }
      if (dhcpFlag == false) {
        return (
          reply: PktAnalysisReply(
            '$device has no configured address on any interface in this file'
            '$ifaceNote, and it is not set to DHCP. Without an IP it has '
            'nothing to send a ping from (no IP - DHCP would not help a host '
            'that is not asking). Give it an address - on a PC that is '
            'Desktop > IP Configuration, on a server the same panel - and '
            'read the scan again.',
          ),
          status: PktPingStatus.blocked,
        );
      }
      // DHCP status itself was not saved for this host. With a complete
      // inventory and no pool for its subnet saved anywhere, no address can
      // appear at runtime either way - static or DHCP - so that is proven.
      // With a pool saved it might lease, which only runtime can prove.
      if (server != null) {
        return (
          reply: PktAnalysisReply(
            '$device has no configured address on any interface in this file'
            '$ifaceNote, and whether it is set to DHCP was not saved. A DHCP '
            'pool for ${server.cidr} is saved on ${server.device}, but an '
            'offline scan cannot prove a lease (or that this host requests '
            'one) - confirm on the host in Packet Tracer (`ipconfig`) after '
            'running the lab, or give it a static address on Desktop > IP '
            'Configuration.',
          ),
          status: PktPingStatus.inconclusive,
        );
      }
      return (
        reply: PktAnalysisReply(
          '$device has no configured address on any interface in this file'
          '$ifaceNote. Without an IP it has nothing to send a ping from, and '
          'no DHCP server or pool for its subnet is saved in this file '
          '(DHCP would fail: no server) - its DHCP status was not saved '
          'either. Give it an address - on a PC that is Desktop > IP '
          'Configuration, on a router an `ip address` on the interface - '
          'and read the scan again.',
        ),
        status: manual && !inventoryKnown
            ? PktPingStatus.inconclusive
            : PktPingStatus.blocked,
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
        return withPath(
          PktAnalysisReply('Choose a single saved IPv4 address for $name.'),
          PktPingStatus.inconclusive,
        );
      }
      final verdict = noAddressVerdict(name, rows);
      return withPath(verdict.reply, verdict.status);
    }

    // The cable path itself was already walked above (earlyPath) for the
    // addressing verdicts; reuse it. A missing cable path is a proven
    // blocker when the cabling inventory is complete, and only an
    // inconclusive gap when the saved inventory itself is incomplete.
    // An extra/redundant cable elsewhere does not downgrade a proven
    // path: the walk above is the shortest path, and it is the one
    // traced below regardless of any other cabling in the file.
    if (earlyPath.isEmpty) {
      final neighbors = <String, Set<String>>{};
      for (final l in links) {
        if (l.a.isEmpty || l.b.isEmpty) continue;
        neighbors.putIfAbsent(l.a.toLowerCase(), () => {}).add(l.b);
        neighbors.putIfAbsent(l.b.toLowerCase(), () => {}).add(l.a);
      }
      String wiredTo(String device) {
        final peers = (neighbors[device.toLowerCase()] ?? const {}).toList()
          ..sort();
        return peers.isEmpty
            ? '$device has no cable at all in this file'
            : '$device is cabled to ${peers.join(', ')}';
      }

      return withPath(
        PktAnalysisReply(
          'There is no cable path between $from and $to in this file - a '
          'ping has no road to travel. ${wiredTo(from)}; ${wiredTo(to)}. '
          'Cable a path between them (switch to switch, or each to a '
          'shared switch) and read the scan again.',
        ),
        manual && analysis['inventoryComplete'] != true
            ? PktPingStatus.inconclusive
            : PktPingStatus.blocked,
      );
    }
    final path = earlyPath;
    PktAnalysisReply onPath(PktAnalysisReply reply, PktPingStatus status) =>
        manual
        ? PktAnalysisReply(
            reply.text.contains('No packets were sent')
                ? reply.text
                : '${reply.text}$pingFooter',
            actionSummary: reply.actionSummary,
            fixes: reply.fixes,
            path: reply.path,
            name: reply.name,
            pingStatus: status,
            pingPath: path,
          )
        : reply;

    // Evidence gaps found below (an interface whose saved state is not
    // decoded, a switch whose config was not read, an applied ACL whose
    // rules were not parsed, ...). Any one of them makes a reachable
    // verdict inconclusive; a proven blocker found first still wins, so
    // these are only consulted at the reachable stage.
    final incompleteReasons = <String>[];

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
          // Not shut is proven here; UP needs positive evidence for a
          // conclusive reachable verdict: a saved up status, or (for an
          // IOS device whose config was read) the absence of `shutdown`
          // in that config - interface blocks default to up.
          final statusText = '${row['status'] ?? ''}'.trim().toLowerCase();
          final iosRole = _isIosDevice(device);
          final upProven =
              (statusText.isNotEmpty &&
                  statusText != 'unknown' &&
                  !statusText.contains('down')) ||
              (iosRole && device?['configObserved'] == true);
          if (!upProven && end.iface.isNotEmpty) {
            incompleteReasons.add(
              '${end.device} ${end.iface}: saved interface state is not '
              'decoded (status "${row['status'] ?? ''}")',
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

    // ACLs that deny this ICMP flow on a path device are a proven blocker
    // (an explicit matching deny, or the implicit deny at the end of an
    // ACL applied on a path interface that permits no ICMP). An applied
    // ACL whose rules could not be parsed is only an evidence gap.
    if (hops.length == path.length - 1) {
      final acl = _aclIcmpVerdict(
        devMap: devMap,
        path: path,
        hops: hops,
        sourceIp: fromIp,
        destinationIp: toIp,
      );
      if (acl.blocked != null) {
        return onPath(acl.blocked!, PktPingStatus.blocked);
      }
      incompleteReasons.addAll(acl.unknown);
    } else {
      incompleteReasons.add(
        'the saved links for the cable path are incomplete',
      );
    }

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
      // A VLAN/trunk mismatch proven from saved switchport rows blocks the
      // frames whatever the addressing says - conclusive, not a gap.
      return onPath(l2Issue, PktPingStatus.blocked);
    }

    // Segment-level L2 proof the per-switch check above cannot see: the
    // access VLANs at both ends of a switched segment must agree, every
    // trunk in between must carry that VLAN, native VLANs must agree where
    // the segment VLAN would travel untagged, and a router ending a
    // segment must hold an address in the segment's subnet.
    String? alternatePathGap;
    final segmentProof = _l2SegmentProof(
      onUnaddressedHop: (router, neighbor, port) {
        final alternate = _pathBetween(from, to, [
          for (final link in links)
            if (!((link.a == router &&
                    link.b == neighbor &&
                    canonicalInterface(link.aIf) == port) ||
                (link.b == router &&
                    link.a == neighbor &&
                    canonicalInterface(link.bIf) == port)))
              link,
        ]);
        if (alternate.isEmpty) return false;
        alternatePathGap =
            'The shortest saved cable path enters $router '
            'through $port toward $neighbor, but no matching subnet is '
            'saved on that attachment. Another cable path exists. '
            'The active forwarding path and cause of a failed ping are not '
            'confirmed from saved cable geometry.';
        return true;
      },
      path: path,
      hops: hops,
      devMap: devMap,
      rowsOf: rowsOf,
      fromSub: fromSub,
      toSub: toSub,
      filePath: filePath,
      fileName: fileName,
    );
    if (segmentProof.blocked != null) {
      return onPath(segmentProof.blocked!, PktPingStatus.blocked);
    }
    if (alternatePathGap case final reason?) {
      return onPath(
        PktAnalysisReply('Inconclusive: $reason'),
        PktPingStatus.inconclusive,
      );
    }
    incompleteReasons.addAll(segmentProof.incomplete);

    // L3 Gateway, transit subnet, and routing-table checks.
    final l3Findings = <String>[];
    final routersOnPath = [
      for (final name in path)
        if (_isRoutingDevice(devMap[name.toLowerCase()])) name,
    ];
    if (!sameSubnet && fromSub != null && toSub != null) {
      if (routersOnPath.isEmpty) {
        // Different subnets on one layer-2 segment with no router on the
        // cable path: proven from the two saved masks alone.
        return onPath(
          PktAnalysisReply(
            'Blocked: $from (`$fromIp/${fromSub.prefix}`) and $to '
            '(`$toIp/${toSub.prefix}`) are in different subnets '
            '(`${fromSub.network}/${fromSub.prefix}` vs '
            '`${toSub.network}/${toSub.prefix}`), but no router or firewall '
            'sits on the cable path ${path.join(' -> ')} - a switch cannot '
            'route between subnets, so there is no gateway for either host '
            'to reach the other. Add a router between them (or put both in '
            'the same subnet/VLAN) and read the scan again.',
          ),
          PktPingStatus.blocked,
        );
      }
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
        // The saved gateway row itself is the blocker (missing, or a
        // gateway outside the host subnet / not the LAN router): proven.
        return onPath(gwCheckFrom, PktPingStatus.blocked);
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
        return onPath(gwCheckTo, PktPingStatus.blocked);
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
              PktPingStatus.blocked,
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
            // No saved route in a config that WAS decoded is a proven
            // drop point; an undecoded router config could still hold one.
            manual && !_configEvidenceComplete(dev)
                ? PktPingStatus.inconclusive
                : PktPingStatus.blocked,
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
            manual && !_configEvidenceComplete(dev)
                ? PktPingStatus.inconclusive
                : PktPingStatus.blocked,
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

    // Every proven blocker above has already returned. What remains is the
    // reachable decision: conclusive only when the static proof is
    // complete (below), inconclusive exactly when evidence is missing.
    final reasons = <String>{
      ...incompleteReasons,
      if (manual && analysis['inventoryComplete'] != true)
        'the saved cabling inventory is incomplete in this scan '
            '(inventoryComplete is not true)',
      if (fromPrefix == null)
        'no saved subnet mask for $from ($fromIp), so its subnet cannot be '
            'computed offline',
      if (toPrefix == null)
        'no saved subnet mask for $to ($toIp), so its subnet cannot be '
            'computed offline',
      if (hops.length != path.length - 1)
        'a saved link on the cable path ${path.join(' -> ')} is missing '
            'from the decoded links',
    }.toList();

    // A duplicate of an endpoint address on another path device is a
    // proven ARP blocker (the reasoner's Duplicates rung, checked here
    // against the saved rows so it names the exact address).
    for (final ip in [fromIp, toIp]) {
      final owners = [
        for (final row in interfaces)
          if ('${row['ip'] ?? ''}'.trim() == ip &&
              path.any(
                (n) =>
                    n.toLowerCase() ==
                    '${row['device'] ?? ''}'.trim().toLowerCase(),
              ))
            '${row['device']} ${row['name']}'.trim(),
      ];
      if (owners.length > 1) {
        return onPath(
          PktAnalysisReply(
            'Blocked: address $ip is used more than once on the cable '
            'path (${owners.join(', ')}), so ARP replies for it are '
            'ambiguous - give the duplicated device a different address.',
          ),
          PktPingStatus.blocked,
        );
      }
    }

    // Corroborate the routing layer with TopologyReasoner's ladder over an
    // intent rebuilt from this same saved evidence (the importer shapes:
    // nodes, links, addressing rows). The checks above are the stronger,
    // saved-file ones - routes were read from the configs - so a reasoner
    // step that only restates a plan-declaration gap (its Routing rung
    // wants a declared protocol; a single router with both LANs directly
    // connected needs none) downgrades to a stated reason, never silently
    // overrides a saved-route proof. Its Duplicates/Cables/Gateway rungs,
    // where the saved rows confirm them, keep their blocked verdicts.
    var reasonerReachable = false;
    if (manual && fromPrefix != null && toPrefix != null) {
      try {
        final verdict = TopologyReasoner.explain(
          plan: _reasonerIntent(
            devices: rawDevices,
            links: links,
            interfaces: interfaces,
            fromIp: fromIp,
            toIp: toIp,
          ),
          from: from,
          to: to,
          target: 'Check ping from $from to $to',
        );
        if (verdict.reachable == true) {
          reasonerReachable = true;
        } else if (verdict.reachable == false) {
          final blockedStep = verdict.ladder
              .where((s) => s.blocked)
              .firstOrNull;
          final check = blockedStep?.check ?? '';
          if (check == 'Duplicates' &&
              blockedStep != null &&
              (blockedStep.detail.contains(fromIp) ||
                  blockedStep.detail.contains(toIp))) {
            return onPath(
              PktAnalysisReply('Blocked: ${blockedStep.detail}'),
              PktPingStatus.blocked,
            );
          }
          if (check == 'Cables' && blockedStep != null) {
            return onPath(
              PktAnalysisReply('Blocked: ${blockedStep.detail}'),
              PktPingStatus.blocked,
            );
          }
          if (check == 'Gateway' && blockedStep != null) {
            bool savedGatewayOwned(
              Map<String, dynamic> hostRow,
              SubnetInfo? sub,
            ) {
              final gw = '${hostRow['gateway'] ?? ''}'.trim();
              if (sub == null || gw.isEmpty) return false;
              if (!NetworkTools.contains('${sub.network}/${sub.prefix}', gw)) {
                return false;
              }
              return interfaces.any((r) => '${r['ip'] ?? ''}'.trim() == gw);
            }

            final gatewayProven =
                savedGatewayOwned(fromPrimary, fromSub) ||
                savedGatewayOwned(toPrimary, toSub);
            if (!gatewayProven) {
              return onPath(
                PktAnalysisReply('Blocked: ${blockedStep.detail}'),
                PktPingStatus.blocked,
              );
            }
          } else if (blockedStep != null) {
            reasons.add(
              'TopologyReasoner ladder stops at ${blockedStep.check}: '
              '${blockedStep.detail}',
            );
          }
        } else {
          final gap = verdict.ladder.where((s) => s.cannotTell).firstOrNull;
          reasons.add(
            gap == null
                ? 'TopologyReasoner cannot tell whether $from reaches $to '
                      'from the rebuilt intent'
                : 'TopologyReasoner cannot tell: ${gap.detail}',
          );
        }
      } catch (_) {
        reasons.add(
          'the routing/gateway ladder could not be evaluated over the '
          'rebuilt intent',
        );
      }
    }

    if (!manual) {
      // Chat reachability answers keep their established wording: the
      // checks that ran are summarised, with the offline limit stated.
      return onPath(
        PktAnalysisReply(
          'In this file, $from ($fromIp) and $to ($toIp) each have an '
          'address, a cable path exists (VIA ${path.join(' -> ')}), and no '
          'interface on the path is shut down. $verifiedSummary',
        ),
        PktPingStatus.inconclusive,
      );
    }

    if (reasons.isNotEmpty) {
      return onPath(
        PktAnalysisReply(
          'Inconclusive: $from ($fromIp) and $to ($toIp) each have an '
          'address and a cable path exists (VIA ${path.join(' -> ')}), no '
          'proven blocker was found on that path, but the saved evidence '
          'is incomplete: ${reasons.join('; ')}. An offline scan cannot '
          'prove a live ping from incomplete evidence - re-read the scan '
          'once the missing evidence is saved, or run `ping $toIp` on '
          '`$from` in Packet Tracer.',
        ),
        PktPingStatus.inconclusive,
      );
    }

    final proofParts = <String>[
      'both endpoints are addressed ($from $fromIp, $to $toIp)',
      if (l3Findings.isNotEmpty) l3Findings.join(', '),
      'a cable path exists (VIA ${path.join(' -> ')})',
      'no interface on the path is shut down',
      ...segmentProof.proofs,
      'no ACL on the path devices denies ICMP for this flow',
      if (reasonerReachable)
        'the gateway/routing ladder over the rebuilt intent passes',
    ];
    return onPath(
      PktAnalysisReply(
        'Likely Reachable: the saved evidence supports a path for '
        '$from ($fromIp) to ping $to ($toIp). '
        'Evidence: ${proofParts.join('; ')}. An offline scan cannot '
        'prove a live ping by itself - run `ping $toIp` on `$from` in '
        'Packet Tracer as the final runtime ICMP confirmation.',
      ),
      PktPingStatus.likelyReachable,
    );
  }

  static String _roleOf(Map<String, dynamic>? dev) =>
      '${dev?['type'] ?? ''}'.trim().toLowerCase();

  static bool _isRoutingDevice(Map<String, dynamic>? dev) {
    final role = _roleOf(dev);
    return role.contains('router') ||
        role.contains('firewall') ||
        role == 'asa';
  }

  static bool _isSwitchDevice(Map<String, dynamic>? dev) =>
      _roleOf(dev).contains('switch');

  static bool _isIosDevice(Map<String, dynamic>? dev) =>
      _isRoutingDevice(dev) || _isSwitchDevice(dev);

  /// The device's saved configuration was actually read (or its routes were
  /// handed to us explicitly), so an absence in it is evidence, not a gap.
  static bool _configEvidenceComplete(Map<String, dynamic>? dev) =>
      dev != null &&
      (dev['configObserved'] == true || dev.containsKey('routes'));

  /// Shortest cable path over [links], or empty when there is none.
  static List<String> _pathBetween(
    String from,
    String to,
    List<({String a, String aIf, String b, String bIf})> links,
  ) {
    if (from.toLowerCase() == to.toLowerCase()) return [from];
    final adj = <String, List<String>>{};
    void addEdge(String a, String b) {
      if (a.isEmpty || b.isEmpty) return;
      final list = adj.putIfAbsent(a.toLowerCase(), () => []);
      if (!list.any((n) => n.toLowerCase() == b.toLowerCase())) list.add(b);
    }

    for (final l in links) {
      addEdge(l.a, l.b);
      addEdge(l.b, l.a);
    }
    final visited = {from.toLowerCase()};
    final parent = <String, String>{};
    final queue = [from];
    for (var i = 0; i < queue.length; i++) {
      final current = queue[i];
      if (current.toLowerCase() == to.toLowerCase()) break;
      for (final next in adj[current.toLowerCase()] ?? const <String>[]) {
        if (visited.add(next.toLowerCase())) {
          parent[next.toLowerCase()] = current;
          queue.add(next);
        }
      }
    }
    if (!visited.contains(to.toLowerCase())) return const [];
    final path = [to];
    while (path.last.toLowerCase() != from.toLowerCase()) {
      final prev = parent[path.last.toLowerCase()];
      if (prev == null) return const [];
      path.add(prev);
    }
    return path.reversed.toList();
  }

  static String? _poolSubnetCidr(Map pool) {
    String? fromIpMask(String ip, String mask) {
      final prefix = NetworkMath.prefixFromMask(mask);
      if (prefix == null || NetworkTools.ipToInt(ip) == null) return null;
      final sub = NetworkTools.subnet('$ip/$prefix');
      return sub == null ? null : '${sub.network}/${sub.prefix}';
    }

    final network = '${pool['network'] ?? ''}'.trim();
    final mask = '${pool['mask'] ?? ''}'.trim();
    if (network.isNotEmpty && mask.isNotEmpty) {
      final cidr = fromIpMask(network, mask);
      if (cidr != null) return cidr;
    }
    final startIp = '${pool['startIp'] ?? ''}'.trim();
    if (startIp.isNotEmpty && mask.isNotEmpty) {
      return fromIpMask(startIp, mask);
    }
    return null;
  }

  /// The DHCP pool (if any) saved for the subnet of [device]'s own segment:
  /// the facing router interface's subnet, or the other endpoint's subnet
  /// when no router sits between them on the path.
  static ({String device, String cidr})? _dhcpServerForDevice({
    required String device,
    required List<String> path,
    required List<({String a, String aIf, String b, String bIf})> links,
    required Map<String, Map<String, dynamic>> devMap,
    required List<Map<String, dynamic>> Function(String) rowsOf,
    required List<Map<String, dynamic>> devices,
  }) {
    final candidates = <String>{};
    SubnetInfo? subOf(Map<String, dynamic> row) {
      final ip = '${row['ip'] ?? ''}'.trim();
      final prefix = NetworkMath.prefixFromMask('${row['mask'] ?? ''}');
      if (prefix == null || NetworkTools.ipToInt(ip) == null) return null;
      return NetworkTools.subnet('$ip/$prefix');
    }

    final idx = path.indexWhere((n) => n.toLowerCase() == device.toLowerCase());
    if (idx >= 0 && path.length >= 2) {
      final step = idx == 0 ? 1 : -1;
      var routingFound = false;
      for (var j = idx + step; j >= 0 && j < path.length; j += step) {
        final node = path[j];
        if (!_isRoutingDevice(devMap[node.toLowerCase()])) continue;
        routingFound = true;
        final prev = path[j - step];
        String? facingPort;
        for (final l in links) {
          final pair = {l.a.toLowerCase(), l.b.toLowerCase()};
          if (pair.length == 2 &&
              pair.contains(node.toLowerCase()) &&
              pair.contains(prev.toLowerCase())) {
            facingPort = l.a.toLowerCase() == node.toLowerCase()
                ? l.aIf
                : l.bIf;
            break;
          }
        }
        for (final row in rowsOf(node)) {
          final name = canonicalInterface('${row['name'] ?? ''}');
          final onFacing =
              facingPort != null &&
              facingPort.isNotEmpty &&
              (name == canonicalInterface(facingPort) ||
                  name.startsWith('${canonicalInterface(facingPort)}.'));
          if (!onFacing) continue;
          final sub = subOf(row);
          if (sub != null) candidates.add('${sub.network}/${sub.prefix}');
        }
        break;
      }
      if (!routingFound) {
        final other = idx == 0 ? path.last : path.first;
        for (final row in rowsOf(other)) {
          final sub = subOf(row);
          if (sub != null) candidates.add('${sub.network}/${sub.prefix}');
        }
      }
    }
    for (final dev in devices) {
      for (final rawPool in (dev['dhcpPools'] as List?) ?? const []) {
        if (rawPool is! Map) continue;
        final enabled = rawPool['enabled'];
        if (enabled == false ||
            enabled == 0 ||
            enabled == 'false' ||
            enabled == '0') {
          continue;
        }
        final cidr = _poolSubnetCidr(rawPool);
        if (cidr != null &&
            candidates.any((c) => NetworkTools.sameSubnet(cidr, c))) {
          return (device: '${dev['name'] ?? ''}', cidr: cidr);
        }
      }
    }
    return null;
  }

  static List<String> _routingProtocolsOf(String configText) {
    final found = <String>[];
    final pattern = RegExp(
      r'^router\s+(ospf|eigrp|bgp|rip)\b',
      caseSensitive: false,
    );
    for (final raw in configText.split('\n')) {
      final m = pattern.firstMatch(raw.trim());
      if (m != null) {
        final protocol = m.group(1)!.toLowerCase();
        if (!found.contains(protocol)) found.add(protocol);
      }
    }
    return found;
  }

  /// Numbered and named ACL rules plus where they are applied, parsed from
  /// one saved config. Rules keep config order (first match decides) and
  /// the raw line, so a verdict can quote the exact line it matched.
  static ({
    List<Map<String, dynamic>> rules,
    List<Map<String, dynamic>> applied,
  })
  _parseAclEvidence(String configText) {
    final rules = <Map<String, dynamic>>[];
    final applied = <Map<String, dynamic>>[];
    String? namedAcl;
    var currentIface = '';
    final ifaceLine = RegExp(r'^interface\s+(\S+)', caseSensitive: false);
    final namedLine = RegExp(
      r'^ip\s+access-list\s+(?:extended|standard)\s+(\S+)',
      caseSensitive: false,
    );
    final namedRule = RegExp(
      r'^(permit|deny)\s+(\S+)\s+(.+)$',
      caseSensitive: false,
    );
    final numberedRule = RegExp(
      r'^access-list\s+(\d+)\s+(permit|deny)\s+(\S+)\s+(.+)$',
      caseSensitive: false,
    );
    final appliedLine = RegExp(
      r'^(?:ip\s+)?access-group\s+(\S+)\s+(in|out)\b',
      caseSensitive: false,
    );
    for (final raw in configText.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final lower = line.toLowerCase();
      if (lower == '!' || lower == 'exit' || lower == 'end') {
        namedAcl = null;
        currentIface = '';
        continue;
      }
      final iface = ifaceLine.firstMatch(line);
      if (iface != null) {
        currentIface = iface.group(1)!;
        namedAcl = null;
        continue;
      }
      final named = namedLine.firstMatch(line);
      if (named != null) {
        namedAcl = named.group(1)!;
        continue;
      }
      if (namedAcl != null) {
        final rule = namedRule.firstMatch(line);
        if (rule != null) {
          rules.add({
            'acl': namedAcl,
            'action': rule.group(1)!.toLowerCase(),
            'protocol': rule.group(2)!.toLowerCase(),
            'rest': rule.group(3)!,
            'line': line,
          });
        }
        continue;
      }
      final numbered = numberedRule.firstMatch(line);
      if (numbered != null) {
        rules.add({
          'acl': numbered.group(1)!,
          'action': numbered.group(2)!.toLowerCase(),
          'protocol': numbered.group(3)!.toLowerCase(),
          'rest': numbered.group(4)!,
          'line': line,
        });
        continue;
      }
      final appliedMatch = appliedLine.firstMatch(line);
      if (appliedMatch != null) {
        applied.add({
          'acl': appliedMatch.group(1)!,
          'iface': currentIface,
          'direction': appliedMatch.group(2)!.toLowerCase(),
        });
      }
    }
    return (rules: rules, applied: applied);
  }

  static ({bool Function(String) matches, int next})? _addressSpec(
    List<String> tokens,
    int start,
  ) {
    if (start >= tokens.length) return null;
    final token = tokens[start];
    if (token.toLowerCase() == 'any') {
      return (matches: (_) => true, next: start + 1);
    }
    if (token.toLowerCase() == 'host') {
      if (start + 1 >= tokens.length) return null;
      final ip = tokens[start + 1];
      if (NetworkTools.ipToInt(ip) == null) return null;
      return (matches: (a) => a == ip, next: start + 2);
    }
    final net = NetworkTools.ipToInt(token);
    if (net == null || start + 1 >= tokens.length) return null;
    final wildcard = NetworkTools.ipToInt(tokens[start + 1]);
    if (wildcard == null) return null;
    final mask = (~wildcard) & 0xFFFFFFFF;
    return (
      matches: (a) {
        final value = NetworkTools.ipToInt(a);
        return value != null && (value & mask) == (net & mask);
      },
      next: start + 2,
    );
  }

  static bool _specMatches(
    String rest,
    String sourceIp,
    String destinationIp, {
    bool isReply = false,
  }) {
    final tokens = rest
        .trim()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final src = _addressSpec(tokens, 0);
    if (src == null) return false;
    final dst = _addressSpec(tokens, src.next);
    if (dst == null) return false;
    if (!src.matches(sourceIp) || !dst.matches(destinationIp)) return false;
    // An ICMP type after the address specs narrows the match: `permit icmp
    // any any echo-reply` passes replies, never the echo request itself.
    // Other trailing tokens (log, ttl, ...) do not narrow it.
    if (dst.next < tokens.length) {
      final type = tokens[dst.next].toLowerCase();
      const replyTypes = {'echo-reply', 'echoreply'};
      const requestTypes = {'echo', 'echo-request', 'echorequest', 'request'};
      const otherTypes = {
        'unreachable',
        'time-exceeded',
        'packet-too-big',
        'timestamp',
        'timestamp-reply',
        'mask-request',
        'mask-reply',
        'parameter-problem',
        'source-quench',
        'redirect',
        'router-advertisement',
        'router-solicitation',
      };
      if (otherTypes.contains(type) ||
          (replyTypes.contains(type) && !isReply) ||
          (requestTypes.contains(type) && isReply)) {
        return false;
      }
      if (int.tryParse(type) case final code?) {
        // Numeric ICMP type: 8 is echo-request, 0 is echo-reply.
        if (code == 8 && isReply) return false;
        if (code == 0 && !isReply) return false;
        if (code != 0 && code != 8) return false;
      }
    }
    return true;
  }

  /// ACLs on path devices, evaluated for this ICMP flow in both directions.
  /// An explicit matching deny blocks; so does the implicit deny at the end
  /// of an ACL applied on a path interface that permits no ICMP for the
  /// flow. Rules defined but nowhere applied deny nothing. Without any
  /// application information (a hand-built snapshot), an explicit matching
  /// deny still counts and a non-match proves nothing.
  static ({PktAnalysisReply? blocked, List<String> unknown}) _aclIcmpVerdict({
    required Map<String, Map<String, dynamic>> devMap,
    required List<String> path,
    required List<({String a, String aIf, String b, String bIf})> hops,
    required String sourceIp,
    required String destinationIp,
  }) {
    final unknown = <String>[];
    final deviceIfaces = <String, Set<String>>{};
    for (final hop in hops) {
      deviceIfaces
          .putIfAbsent(hop.a.toLowerCase(), () => {})
          .add(canonicalInterface(hop.aIf));
      deviceIfaces
          .putIfAbsent(hop.b.toLowerCase(), () => {})
          .add(canonicalInterface(hop.bIf));
    }

    for (final name in path) {
      final dev = devMap[name.toLowerCase()];
      if (dev == null) continue;
      List<Map<String, dynamic>>? rules;
      List<Map<String, dynamic>>? applied;
      var known = false;
      if (dev['aclRules'] is List) {
        rules = [
          for (final r in (dev['aclRules'] as List).whereType<Map>())
            Map<String, dynamic>.from(r),
        ];
        applied = [
          for (final a in (dev['appliedAcls'] as List?) ?? const [])
            if (a is Map)
              {'acl': '${a['acl'] ?? ''}', 'iface': '${a['iface'] ?? ''}'}
            else if (a is String)
              {'acl': a, 'iface': ''},
        ];
        known = true;
      } else if ('${dev['config'] ?? ''}'.trim().isNotEmpty) {
        final parsed = _parseAclEvidence('${dev['config']}');
        rules = parsed.rules;
        applied = parsed.applied;
        known = true;
      }
      if (!known || rules == null) {
        if (dev['hasTrafficPolicy'] == true) {
          unknown.add(
            '$name has an applied traffic policy (ip access-group or '
            'similar) but its saved ACL rules were not parsed',
          );
        }
        continue;
      }
      List<Map<String, dynamic>> relevant;
      final relevantIds = <String>{};
      if (applied == null) {
        relevant = rules;
      } else {
        final onPath = applied.where((entry) {
          final iface = '${entry['iface'] ?? ''}'.trim();
          return iface.isEmpty ||
              (deviceIfaces[name.toLowerCase()] ?? const {}).contains(
                canonicalInterface(iface),
              );
        }).toList();
        final pathPorts = deviceIfaces[name.toLowerCase()] ?? const <String>{};
        if (applied.any((entry) {
          final child = canonicalInterface('${entry['iface'] ?? ''}');
          return pathPorts.any((port) => child.startsWith('$port.'));
        })) {
          unknown.add(
            '$name has a policy on a logical interface of a path port; '
            'the saved evidence does not prove the policy verdict',
          );
        }
        if (onPath.isEmpty) continue;
        for (final entry in onPath) {
          relevantIds.add('${entry['acl'] ?? ''}');
        }
        relevant = [
          for (final rule in rules)
            if (relevantIds.contains('${rule['acl'] ?? ''}')) rule,
        ];
        for (final id in relevantIds) {
          if (!rules.any((r) => '${r['acl'] ?? ''}' == id)) {
            unknown.add(
              '$name ACL $id is applied on a path interface but no saved '
              'rules for it were parsed',
            );
          }
        }
        if (relevant.isEmpty) continue;
      }
      for (final rule in relevant) {
        relevantIds.add('${rule['acl'] ?? ''}');
      }
      for (final flow in [
        (sourceIp, destinationIp, false),
        (destinationIp, sourceIp, true),
      ]) {
        String? decision;
        Map<String, dynamic>? decisionRule;
        var sawIcmpOrIp = false;
        for (final rule in relevant) {
          final protocol = '${rule['protocol'] ?? ''}'.toLowerCase();
          if (protocol != 'icmp' && protocol != 'ip') continue;
          sawIcmpOrIp = true;
          if (_specMatches(
            '${rule['rest'] ?? ''}',
            flow.$1,
            flow.$2,
            isReply: flow.$3,
          )) {
            decision = '${rule['action'] ?? ''}'.toLowerCase();
            decisionRule = rule;
            break;
          }
        }
        if (decision == 'deny') {
          return (
            blocked: PktAnalysisReply(
              'Blocked: ACL on **$name** denies ICMP for this ping '
              '`${decisionRule?['line'] ?? ''}` - ${flow.$1} -> ${flow.$2} '
              'is dropped at $name, so no echo (or no echo reply) crosses '
              'it. Remove or re-order the deny (a matching permit icmp '
              'before it) and read the scan again.',
            ),
            unknown: unknown,
          );
        }
        if (decision == null && applied != null && sawIcmpOrIp) {
          return (
            blocked: PktAnalysisReply(
              'Blocked: the ACL applied on $name '
              '(${relevantIds.join(', ')}) permits no ICMP for '
              '${flow.$1} -> ${flow.$2} - it hits the ACL implicit deny at '
              '$name. Permit icmp for this flow before the end of the ACL '
              'and read the scan again.',
            ),
            unknown: unknown,
          );
        }
        if (decision == null && applied != null && !sawIcmpOrIp) {
          unknown.add(
            '$name has an applied ACL (${relevantIds.join(', ')}) with no '
            'ICMP/IP rules parsed for this flow',
          );
        }
      }
    }
    return (blocked: null, unknown: unknown);
  }

  /// Audit switchport rows, completed from the parsed config for ports the
  /// audit pass did not cover (a config-only fixture, or a port whose only
  /// switchport line the pass skipped). Existing rows win: they carry the
  /// native VLAN the LabConfig parser does not read.
  static List<Map<String, dynamic>> _mergedSwitchports(
    Map<String, dynamic> device,
    LabConfig parsed,
  ) {
    final rows = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final raw in (device['switchports'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final row = Map<String, dynamic>.from(raw);
      seen.add(canonicalInterface('${row['interface'] ?? row['name'] ?? ''}'));
      rows.add(row);
    }
    for (final iface in parsed.interfaces.values) {
      final canon = canonicalInterface(iface.name);
      if (seen.contains(canon)) continue;
      final mode = iface.isTrunk
          ? 'trunk'
          : (iface.isAccessMode || iface.accessVlan != null ? 'access' : null);
      if (mode == null) continue;
      final allowed = iface.trunkAllowed;
      rows.add({
        'interface': iface.name,
        'mode': mode,
        if (iface.accessVlan != null) 'accessVlan': iface.accessVlan,
        if (mode == 'trunk' && allowed != null)
          'allowedVlans': (allowed.toList()..sort()),
        if (mode == 'trunk' && allowed == null) 'trunkAll': true,
      });
      seen.add(canon);
    }
    return rows;
  }

  static Set<int>? _parseVlanSpec(String spec) {
    final out = <int>{};
    for (final token in spec.split(RegExp(r'[\s,]+'))) {
      final word = token.trim().toLowerCase();
      if (word.isEmpty) continue;
      if (word == 'all') return null;
      if (word == 'none') return <int>{};
      final range = RegExp(r'^(\d+)-(\d+)$').firstMatch(word);
      if (range != null) {
        final from = int.tryParse(range.group(1)!);
        final to = int.tryParse(range.group(2)!);
        if (from != null && to != null && to >= from && to - from < 4096) {
          for (var v = from; v <= to; v++) {
            out.add(v);
          }
        }
        continue;
      }
      final id = int.tryParse(word);
      if (id != null && id >= 1 && id <= 4094) out.add(id);
    }
    return out;
  }

  /// One switch port as the saved evidence describes it. A port with no
  /// switchport row is Packet Tracer's default access port in VLAN 1 -
  /// the caller decides whether that default is proven (config read) or
  /// only assumed.
  static ({String mode, int vlan, int native, Set<int>? allowed, bool hasRow})
  _effSwitchport(Map<String, dynamic>? dev, String port) {
    final row = _switchportFor(dev, port);
    if (row == null) {
      return (mode: 'access', vlan: 1, native: 1, allowed: null, hasRow: false);
    }
    var mode = '${row['mode'] ?? ''}'.trim().toLowerCase();
    final accessVlan = (row['accessVlan'] as num?)?.toInt();
    final native = (row['nativeVlan'] as num?)?.toInt() ?? 1;
    Set<int>? allowed;
    var allowedKnown = false;
    final rawAllowed = row['allowedVlans'] ?? row['trunkAllowed'];
    if (row['trunkAll'] == true) {
      allowed = null;
      allowedKnown = true;
    } else if (rawAllowed is List) {
      allowed = {
        for (final v in rawAllowed)
          ?int.tryParse(v is num ? '${v.toInt()}' : '$v'),
      };
      allowedKnown = true;
    } else if (rawAllowed is String && rawAllowed.trim().isNotEmpty) {
      allowed = _parseVlanSpec(rawAllowed);
      allowedKnown = true;
    }
    if (mode.isEmpty) {
      mode = accessVlan != null
          ? 'access'
          : (allowedKnown || row['nativeVlan'] != null ? 'trunk' : 'access');
    }
    if (mode == 'trunk' && !allowedKnown) allowed = null;
    return (
      mode: mode,
      vlan: accessVlan ?? 1,
      native: native,
      allowed: allowed,
      hasRow: true,
    );
  }

  /// Segment-level L2 proof (see the call site). Segments are the maximal
  /// sub-paths between routing devices; inside one, only layer 2 forwards.
  static ({
    PktAnalysisReply? blocked,
    List<String> incomplete,
    List<String> proofs,
  })
  _l2SegmentProof({
    required bool Function(String, String, String) onUnaddressedHop,
    required List<String> path,
    required List<({String a, String aIf, String b, String bIf})> hops,
    required Map<String, Map<String, dynamic>> devMap,
    required List<Map<String, dynamic>> Function(String) rowsOf,
    required SubnetInfo? fromSub,
    required SubnetInfo? toSub,
    required String filePath,
    required String fileName,
  }) {
    final incomplete = <String>[];
    final proofs = <String>[];
    if (path.length < 2 || hops.length != path.length - 1) {
      return (
        blocked: null,
        incomplete: ['the saved links for the cable path are incomplete'],
        proofs: proofs,
      );
    }
    Map<String, dynamic>? devOf(String name) => devMap[name.toLowerCase()];
    SubnetInfo? rowSubnet(Map<String, dynamic> row) {
      final ip = '${row['ip'] ?? ''}'.trim();
      final prefix = NetworkMath.prefixFromMask('${row['mask'] ?? ''}');
      if (prefix == null || NetworkTools.ipToInt(ip) == null) return null;
      return NetworkTools.subnet('$ip/$prefix');
    }

    SubnetInfo? ifaceSubnet(String device, String iface) {
      final wanted = canonicalInterface(iface);
      for (final row in rowsOf(device)) {
        final name = canonicalInterface('${row['name'] ?? ''}');
        if (name == wanted || name.startsWith('$wanted.')) {
          final sub = rowSubnet(row);
          if (sub != null) return sub;
        }
      }
      return null;
    }

    PktAnalysisReply trunkBlocked(
      String swName,
      String port,
      Set<int> allowed,
      int vlan,
      String segment,
    ) {
      final sorted = allowed.toList()..sort();
      final canFix = filePath.isNotEmpty;
      return PktAnalysisReply(
        'Trunk port **$swName $port** only allows VLANs '
        '`${sorted.join(',')}` and blocks **VLAN $vlan** used on segment '
        '$segment.',
        actionSummary: canFix ? 'Allow VLAN $vlan on trunk $swName $port' : '',
        fixes: canFix
            ? [
                {
                  'device': swName,
                  'fix_cli': [
                    'interface $port',
                    'switchport trunk allowed vlan add $vlan',
                  ],
                  'text':
                      '$swName $port: switchport trunk allowed vlan add $vlan',
                },
              ]
            : const [],
        path: canFix ? filePath : '',
        name: canFix ? fileName : '',
      );
    }

    final boundaries = <int>{0, path.length - 1};
    for (var i = 1; i < path.length - 1; i++) {
      if (_isRoutingDevice(devOf(path[i]))) boundaries.add(i);
    }
    final sortedBoundaries = boundaries.toList()..sort();

    for (var s = 0; s + 1 < sortedBoundaries.length; s++) {
      final segStart = sortedBoundaries[s];
      final segEnd = sortedBoundaries[s + 1];
      final startName = path[segStart];
      final endName = path[segEnd];
      final startRouting = _isRoutingDevice(devOf(startName));
      final endRouting = _isRoutingDevice(devOf(endName));

      // The segment subnet, for the router-addressing check below. A host
      // end defines it; two routing ends define it from their facing
      // interfaces (and must agree).
      SubnetInfo? segSub;
      if (!startRouting && segStart == 0) segSub = fromSub;
      if (!endRouting && segEnd == path.length - 1) segSub = toSub;
      if (startRouting && endRouting && segEnd > segStart) {
        final startSub = ifaceSubnet(startName, hops[segStart].aIf);
        final endSub = ifaceSubnet(endName, hops[segEnd - 1].bIf);
        if (startSub != null &&
            endSub != null &&
            (startSub.network != endSub.network ||
                startSub.prefix != endSub.prefix)) {
          return (
            blocked: PktAnalysisReply(
              'Transit subnet mismatch between **$startName '
              '${hops[segStart].aIf}** '
              '(`${startSub.network}/${startSub.prefix}`) and **$endName '
              '${hops[segEnd - 1].bIf}** '
              '(`${endSub.network}/${endSub.prefix}`). Adjacent routing '
              'interfaces on a segment must share the same IPv4 subnet.',
            ),
            incomplete: incomplete,
            proofs: proofs,
          );
        }
        segSub = startSub ?? endSub;
      }

      // The access VLAN at each end of the segment, where the saved
      // switchports prove one. A trunk facing a routing device carries
      // tagged VLANs (or the native one on a physical interface), so it
      // proves no single VLAN here; a trunk facing a host proves the
      // native VLAN its untagged traffic lands in.
      int? startVlan;
      int? endVlan;
      String? endSwitch;
      String? endSwitchPort;
      var hasSwitchInterior = false;
      if (segEnd - segStart >= 2) {
        final firstInterior = path[segStart + 1];
        if (_isSwitchDevice(devOf(firstInterior))) {
          hasSwitchInterior = true;
          final eff = _effSwitchport(devOf(firstInterior), hops[segStart].bIf);
          if (eff.mode == 'access') {
            startVlan = eff.vlan;
          } else if (!startRouting) {
            startVlan = eff.native;
          }
        }
        final lastInterior = path[segEnd - 1];
        if (_isSwitchDevice(devOf(lastInterior))) {
          hasSwitchInterior = true;
          final eff = _effSwitchport(devOf(lastInterior), hops[segEnd - 1].aIf);
          if (eff.mode == 'access') {
            endVlan = eff.vlan;
          } else if (!endRouting) {
            endVlan = eff.native;
          }
          endSwitch = lastInterior;
          endSwitchPort = hops[segEnd - 1].aIf;
        }
      }
      if (startVlan != null && endVlan != null && startVlan != endVlan) {
        final canFix =
            endSwitch != null && endSwitchPort != null && filePath.isNotEmpty;
        return (
          blocked: PktAnalysisReply(
            'VLAN mismatch across segment $startName-$endName: the access '
            'port toward $startName is in **VLAN $startVlan** while the '
            'access port toward $endName is in **VLAN $endVlan**, so frames '
            'cannot cross between the two VLANs on the way '
            '$startName -> $endName.',
            actionSummary: canFix
                ? 'Move $endSwitch $endSwitchPort into VLAN $startVlan'
                : '',
            fixes: canFix
                ? [
                    {
                      'device': endSwitch,
                      'fix_cli': [
                        'interface $endSwitchPort',
                        'switchport mode access',
                        'switchport access vlan $startVlan',
                      ],
                      'text':
                          '$endSwitch $endSwitchPort: switchport access vlan $startVlan',
                    },
                  ]
                : const [],
            path: canFix ? filePath : '',
            name: canFix ? fileName : '',
          ),
          incomplete: incomplete,
          proofs: proofs,
        );
      }
      final segVlan = startVlan ?? endVlan;
      for (final entry in [
        (idx: segStart, routing: startRouting),
        (idx: segEnd, routing: endRouting),
      ]) {
        if (!entry.routing || segSub == null) continue;
        final name = path[entry.idx];
        final first = entry.idx == segStart;
        final facing = canonicalInterface(
          first ? hops[segStart].aIf : hops[segEnd - 1].bIf,
        );
        final neighbor = first ? path[segStart + 1] : path[segEnd - 1];
        final switchPort = first ? hops[segStart].bIf : hops[segEnd - 1].aIf;
        final segSubnet = segSub;
        final facingRows = rowsOf(name).where((row) {
          final port = canonicalInterface('${row['name'] ?? ''}');
          return facing.isNotEmpty &&
              (port == facing || port.startsWith('$facing.'));
        });
        final matching = facingRows.where((row) {
          final sub = rowSubnet(row);
          return sub != null &&
              sub.network == segSubnet.network &&
              sub.prefix == segSubnet.prefix;
        });
        final attachment = _isSwitchDevice(devOf(neighbor))
            ? _effSwitchport(devOf(neighbor), switchPort)
            : null;
        if (matching.any((row) {
          final vlan = row['dot1qVlan'];
          if (vlan is! int ||
              attachment == null ||
              (!attachment.hasRow &&
                  devOf(neighbor)?['configObserved'] != true)) {
            return true;
          }
          final native = row['dot1qNative'] == true;
          if (attachment.mode == 'access') {
            return native && vlan == attachment.vlan;
          }
          return (segVlan == null || segVlan == vlan) &&
              (attachment.allowed?.contains(vlan) ?? true) &&
              (native == (attachment.native == vlan));
        })) {
          continue;
        }
        if (matching.isNotEmpty) {
          return (
            blocked: PktAnalysisReply(
              'Blocked: router $name $facing has the subnet '
              '${segSubnet.network}/${segSubnet.prefix} configured, but its '
              'saved dot1Q VLAN or native tagging does not match the path '
              'through $neighbor $switchPort.',
            ),
            incomplete: incomplete,
            proofs: proofs,
          );
        }
        final evidenceComplete =
            facing.isNotEmpty &&
            (facingRows.isNotEmpty || devOf(name)?['configObserved'] == true);
        if (evidenceComplete) {
          if (onUnaddressedHop(name, neighbor, facing)) continue;
          return (
            blocked: PktAnalysisReply(
              'Blocked: router **$name** has no saved IPv4 address in '
              '`${segSubnet.network}/${segSubnet.prefix}` on **$facing** '
              'or a subinterface of that port toward $neighbor '
              '(unaddressed router hop in segment $startName-$endName). '
              'Check the routed interface and VLAN before changing it.',
            ),
            incomplete: incomplete,
            proofs: proofs,
          );
        }
        incomplete.add(
          '$name: no decoded interface address in '
          '${segSubnet.network}/${segSubnet.prefix} for segment '
          '$startName-$endName',
        );
      }
      if (segVlan != null) {
        proofs.add('segment $startName-$endName is in VLAN $segVlan');
      } else if (hasSwitchInterior) {
        incomplete.add(
          'no single access VLAN is proven for segment '
          '$startName-$endName from the saved switchports',
        );
      }

      // Every switch inside the segment must forward segVlan, and its
      // saved configuration must actually have been read (or both of its
      // path ports described explicitly) for its ports to be proven.
      for (var idx = segStart + 1; idx < segEnd; idx++) {
        final swName = path[idx];
        final swDev = devOf(swName);
        if (!_isSwitchDevice(swDev)) continue;
        final inPort = hops[idx - 1].bIf;
        final outPort = hops[idx].aIf;
        final effIn = _effSwitchport(swDev, inPort);
        final effOut = _effSwitchport(swDev, outPort);
        if (segVlan != null) {
          for (final entry in [
            (port: inPort, eff: effIn),
            (port: outPort, eff: effOut),
          ]) {
            final eff = entry.eff;
            if (eff.mode == 'trunk' &&
                eff.allowed != null &&
                !eff.allowed!.contains(segVlan)) {
              return (
                blocked: trunkBlocked(
                  swName,
                  entry.port,
                  eff.allowed!,
                  segVlan,
                  '$startName-$endName',
                ),
                incomplete: incomplete,
                proofs: proofs,
              );
            }
            if (eff.mode == 'access' && eff.vlan != segVlan) {
              return (
                blocked: PktAnalysisReply(
                  'VLAN mismatch on **$swName**: `$entry.port` is in '
                  '**VLAN ${eff.vlan}** while segment $startName-$endName '
                  'runs in **VLAN $segVlan**, so frames for this ping '
                  'cannot cross $swName.',
                ),
                incomplete: incomplete,
                proofs: proofs,
              );
            }
          }
        }
        final evidenceComplete =
            swDev?['configObserved'] == true || (effIn.hasRow && effOut.hasRow);
        if (!evidenceComplete) {
          incomplete.add(
            '$swName: saved switchport configuration for $inPort/'
            '$outPort was not decoded',
          );
        }
        final vlans = swDev?['vlans'];
        if (segVlan != null &&
            segVlan != 1 &&
            vlans is List &&
            !vlans.any(
              (v) => v is num ? v.toInt() == segVlan : '$v' == '$segVlan',
            )) {
          incomplete.add(
            'VLAN $segVlan is not in the saved VLAN database of $swName',
          );
        }
      }

      // Native VLAN agreement on switch-to-switch trunks, for the one
      // VLAN that travels untagged across them.
      if (segVlan != null) {
        for (var idx = segStart + 1; idx + 1 < segEnd; idx++) {
          final aName = path[idx];
          final bName = path[idx + 1];
          if (!_isSwitchDevice(devOf(aName)) ||
              !_isSwitchDevice(devOf(bName))) {
            continue;
          }
          final effA = _effSwitchport(devOf(aName), hops[idx].aIf);
          final effB = _effSwitchport(devOf(bName), hops[idx].bIf);
          if (effA.mode == 'trunk' &&
              effB.mode == 'trunk' &&
              ((effA.native == segVlan) != (effB.native == segVlan))) {
            return (
              blocked: PktAnalysisReply(
                'Native VLAN mismatch between **$aName ${hops[idx].aIf}** '
                '(native VLAN ${effA.native}) and **$bName '
                '${hops[idx].bIf}** (native VLAN ${effB.native}): VLAN '
                '$segVlan would travel untagged on one side of the trunk '
                'only, so it lands in the wrong VLAN on the other side.',
              ),
              incomplete: incomplete,
              proofs: proofs,
            );
          }
        }
      }
    }
    return (blocked: null, incomplete: incomplete, proofs: proofs);
  }

  static String _intentType(String rawType) {
    final t = rawType.trim().toLowerCase();
    if (t.contains('wireless') && t.contains('router')) {
      return 'wireless-router';
    }
    if (t.contains('router')) return 'router';
    if (t.contains('firewall') || t == 'asa') return 'firewall';
    if (t.contains('switch')) return 'switch';
    if (t == 'pc' || t.contains('desktop')) return 'pc';
    if (t.contains('laptop')) return 'laptop';
    if (t.contains('server')) return 'server';
    if (t.contains('printer')) return 'printer';
    if (t.contains('wireless') || t.contains('accesspoint') || t == 'ap') {
      return 'wireless';
    }
    return t.isEmpty ? 'unknown' : t;
  }

  /// The saved snapshot rebuilt in the importer's intent shape, for
  /// TopologyReasoner.explain. Addressing rows keep their saved interface
  /// names; the routing declaration follows the saved evidence (a dynamic
  /// protocol when one is saved, otherwise static - the importer's own
  /// default, and the declaration the caller has already backed with the
  /// saved connected/static routes before this ladder runs).
  static NetworkIntent _reasonerIntent({
    required List<Map<String, dynamic>> devices,
    required List<({String a, String aIf, String b, String bIf})> links,
    required List<Map<String, dynamic>> interfaces,
    required String fromIp,
    required String toIp,
  }) {
    final nodes = [
      for (final d in devices)
        NetNode(
          name: '${d['name'] ?? ''}'.trim(),
          type: _intentType('${d['type'] ?? ''}'),
          model: '${d['model'] ?? ''}'.trim().isEmpty
              ? null
              : '${d['model']}'.trim(),
        ),
    ];
    final addressing = <InterfaceAddr>[];
    final seen = <String>{};
    for (final row in interfaces) {
      final ip = '${row['ip'] ?? ''}'.trim();
      final prefix = NetworkMath.prefixFromMask('${row['mask'] ?? ''}');
      final ipInt = NetworkTools.ipToInt(ip);
      if (prefix == null || ipInt == null || ipInt == 0) continue;
      final node = '${row['device'] ?? ''}'.trim();
      var iface = '${row['name'] ?? ''}'.trim();
      if (iface.isEmpty) iface = 'FastEthernet0';
      if (!seen.add('$node|$iface|$ip')) continue;
      addressing.add(
        InterfaceAddr(node: node, iface: iface, ipCidr: '$ip/$prefix'),
      );
    }
    final protocols = <String>{};
    for (final d in devices) {
      for (final p in (d['routingProtocols'] as List?) ?? const []) {
        protocols.add('$p'.toLowerCase());
      }
      for (final r in (d['routes'] as List?) ?? const []) {
        if (r is Map && '${r['kind'] ?? ''}'.toLowerCase() == 'ospf') {
          protocols.add('ospf');
        }
      }
    }
    final routing = protocols.contains('ospf')
        ? 'ospf'
        : protocols.contains('eigrp')
        ? 'eigrp'
        : protocols.contains('bgp')
        ? 'bgp'
        : protocols.contains('rip')
        ? 'rip'
        : 'static';
    // The reasoner reads an endpoint's first addressing row, so the rows
    // the user actually selected (a multi-homed router endpoint may hold
    // several addresses) must lead their device's rows.
    final orderedAddressing = [
      for (final row in addressing)
        if (row.ipCidr.split('/').first == fromIp ||
            row.ipCidr.split('/').first == toIp)
          row,
      for (final row in addressing)
        if (row.ipCidr.split('/').first != fromIp &&
            row.ipCidr.split('/').first != toIp)
          row,
    ];
    return NetworkIntent(
      projectName: 'imported-ping-check',
      nodes: nodes,
      links: [
        for (final l in links) NetLink(a: l.a, aIf: l.aIf, b: l.b, bIf: l.bIf),
      ],
      addressing: orderedAddressing,
      routing: routing,
      security: SecurityIntent(
        interVlanRouting: interfaces.any(
          (r) => '${r['name'] ?? ''}'.contains('.'),
        ),
      ),
    );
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
            if (row['parentPort'] != null &&
                row['parentPort'] != canonicalInterface(edge.peerIf)) {
              continue;
            }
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
    // Dynamic protocols the audit's route pass does not expand (EIGRP,
    // BGP, RIP `router` blocks): a shared protocol with the next routing
    // hop is the saved evidence that a route can be learned there.
    final protocolsHere = {
      for (final p in (dev['routingProtocols'] as List?) ?? const [])
        '$p'.toLowerCase(),
    };
    if (protocolsHere.isNotEmpty) {
      if (peerDev == null) return true;
      final peerProtocols = {
        for (final p in (peerDev['routingProtocols'] as List?) ?? const [])
          '$p'.toLowerCase(),
      };
      if (protocolsHere.intersection(peerProtocols).isNotEmpty) return true;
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
      bool partial(Map<String, dynamic> snapshot) {
        for (final (countKey, recordsKey) in [
          ('deviceCount', 'devices'),
          ('linkCount', 'links'),
        ]) {
          final total = snapshot[countKey];
          final entries = snapshot[recordsKey];
          if (total is num && entries is List && total > entries.length) {
            return true;
          }
        }
        return false;
      }

      if (partial(previousAnalysis) || partial(analysis)) {
        return 'At least one saved snapshot contains only part of the design. '
            'I cannot tell which devices or links were removed just because '
            'they are missing from the snapshot.';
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
          final port = '${sw['interface'] ?? sw['port'] ?? sw['name'] ?? ''}'
              .trim();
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
      'which computers use dhcp',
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
        if (mentionedDevice != null && dev != mentionedDevice) continue;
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
        if (mentionedDevice != null && d['name'] != mentionedDevice) continue;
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
        if (mentionedDevice != null && d['name'] != mentionedDevice) continue;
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
      final total = analysis['deviceCount'] is num
          ? (analysis['deviceCount'] as num).toInt()
          : devices.length;
      final b = StringBuffer()
        ..writeln('**Devices in `$fileName` ($total total)**')
        ..writeln();
      if (total > devices.length) {
        b.writeln(
          'This saved chat snapshot contains ${devices.length} of those device records.',
        );
      }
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
      final reportedLinkCount = analysis['linkCount'];
      final partialNote =
          reportedLinkCount is num && reportedLinkCount > links.length
          ? 'The saved snapshot of `$fileName` contains only ${links.length} '
                'of $reportedLinkCount reported link records. Connections may be missing below.'
          : null;
      if (filtered.isEmpty) {
        if (partialNote != null) return partialNote;
        return mentionedDevice == null
            ? 'No cabled links were saved in `$fileName`.'
            : 'No saved cable connects to `$mentionedDevice` in `$fileName`.';
      }
      final b = StringBuffer()
        ..writeln(
          mentionedDevice == null
              ? '**Saved links in `$fileName` (${filtered.length} shown in snapshot)**'
              : '**Saved connections for `$mentionedDevice` (${filtered.length} shown in snapshot)**',
        )
        ..writeln();
      if (partialNote != null) b.writeln(partialNote);
      for (final l in filtered.take(40)) {
        b.writeln('- `${l['a']}` ${l['aIf']} <-> `${l['b']}` ${l['bIf']}');
      }
      if (filtered.length > 40) b.writeln('Showing the first 40 links.');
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
