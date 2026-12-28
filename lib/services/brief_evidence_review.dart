import '../models/network_intent.dart';
import '../models/request_coverage.dart';
import '../models/request_requirement.dart';
import '../models/typed_plan_config.dart';
import 'dhcp_pool_plan.dart';
import 'request_understanding/coverage_checker.dart';
import 'request_understanding/normalizer.dart';

enum BriefEvidenceState { modeled, mismatch, unproven, unsupported }

class BriefEvidenceRow {
  final String requirement;
  final BriefEvidenceState state;
  final List<String> objects;
  const BriefEvidenceRow(
    this.requirement,
    this.state, [
    this.objects = const [],
  ]);
}

/// Read-only evidence about an existing plan, never about a built artifact.
class BriefEvidenceReview {
  static List<BriefEvidenceRow> check(NetworkIntent plan, String input) {
    final text = NetworkIntent.redactSecrets(input.trim());
    if (text.isEmpty) return const [];
    final rows = <BriefEvidenceRow>[];
    for (final raw in text.split(RegExp(r'[\n;]+')).take(24)) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final exact = _explicit(plan, line);
      if (exact != null) {
        rows.add(exact);
        continue;
      }
      final parsed = RequestInterpretationAdapter.adapt(
        originalText: line,
        projectName: plan.projectName,
        turnId: 'review',
        conversationId: 'review',
        projectId: 'review',
      );
      final rules = parsed.requirements.where(
        (r) =>
            r.strength == RequirementStrength.explicit &&
            r.origin == RequirementOrigin.currentExplicit &&
            r.state != RequirementState.superseded &&
            r.sourceSpans.isNotEmpty,
      );
      if (rules.isEmpty) {
        rows.add(BriefEvidenceRow(line, BriefEvidenceState.unproven));
        continue;
      }
      for (final r in rules) {
        final property = RequirementPlanFacts.propertyKey(
          r.property,
          subject: r.subject,
        );
        final label = r.sourceSpans.first.excerpt.trim().isEmpty
            ? line
            : r.sourceSpans.first.excerpt;
        if (property != 'devicecount') {
          rows.add(BriefEvidenceRow(label, BriefEvidenceState.unsupported));
          continue;
        }
        try {
          final wanted = RequirementPlanFacts.kind(r.subject);
          final nodes = RequirementPlanFacts.nodesInScope(plan, r.scope);
          final matches = nodes.where(
            (n) => wanted == '' || n.type.toLowerCase() == wanted,
          );
          final status = CoverageChecker.check(
            plan: plan,
            requirements: [r],
            target: 'packet_tracer',
          ).requirements.single.planning;
          rows.add(
            BriefEvidenceRow(label, switch (status) {
              PlanningStatus.satisfied => BriefEvidenceState.modeled,
              PlanningStatus.violated => BriefEvidenceState.mismatch,
              PlanningStatus.unsupported => BriefEvidenceState.unsupported,
              _ => BriefEvidenceState.unproven,
            }, matches.map((n) => n.name).toList(growable: false)),
          );
        } on FormatException {
          rows.add(BriefEvidenceRow(label, BriefEvidenceState.unproven));
        }
      }
      for (final unresolved in parsed.unresolvedFragments) {
        rows.add(
          BriefEvidenceRow(unresolved.text, BriefEvidenceState.unproven),
        );
      }
    }
    return rows;
  }

  static BriefEvidenceRow? _explicit(NetworkIntent plan, String line) {
    // A receipt must show the binding that made a stated interface address
    // true/false. Missing or ambiguous bindings are not a runtime failure.
    final binding = RegExp(
      r'^(?:interface\s+)?(\S+)\s+(\S+)\s+(?:uses|has|=)\s+(\d{1,3}(?:\.\d{1,3}){3}/\d{1,2})\.?$',
      caseSensitive: false,
    ).firstMatch(line);
    if (binding != null) {
      final ip = binding[3]!.split('/');
      if (ip.first.split('.').any((v) => int.parse(v) > 255) ||
          int.parse(ip.last) > 32) {
        return BriefEvidenceRow(line, BriefEvidenceState.unproven);
      }
      final rows = plan.addressing
          .where(
            (a) =>
                a.node.toLowerCase() == binding[1]!.toLowerCase() &&
                a.iface.toLowerCase() == binding[2]!.toLowerCase(),
          )
          .toList();
      return BriefEvidenceRow(
        line,
        rows.length != 1
            ? BriefEvidenceState.unproven
            : rows.single.ipCidr == binding[3]
            ? BriefEvidenceState.modeled
            : BriefEvidenceState.mismatch,
        [for (final a in rows) '${a.node} · ${a.iface} · ${a.ipCidr}'],
      );
    }
    final vlan = RegExp(
      r'^(?:department|site)\s+(.+?)\s+(?:uses|on)\s+VLAN\s+(\d+)\.?$',
      caseSensitive: false,
    ).firstMatch(line);
    if (vlan != null) {
      final site = vlan[1]!.trim();
      final id = int.tryParse(vlan[2]!);
      if (id == null || id < 1 || id > 4094) {
        return BriefEvidenceRow(line, BriefEvidenceState.unproven);
      }
      final wanted = RequirementPlanFacts.canonicalSite(site);
      final clients = plan.nodes
          .where(
            (n) =>
                const {
                  'pc',
                  'laptop',
                  'server',
                  'printer',
                  'phone',
                }.contains(n.type) &&
                n.siteId != null &&
                RequirementPlanFacts.canonicalSite(n.siteId!) == wanted,
          )
          .toList();
      final evidence = <String>[];
      for (final node in clients) {
        final ports = <InterfaceConfig>[];
        for (final l in plan.links) {
          final peer = l.a == node.name
              ? (l.b, l.bIf)
              : l.b == node.name
              ? (l.a, l.aIf)
              : null;
          if (peer == null) continue;
          ports.addAll(
            plan.interfaces.where(
              (i) =>
                  i.device.toLowerCase() == peer.$1.toLowerCase() &&
                  i.iface.toLowerCase() == peer.$2.toLowerCase() &&
                  i.mode == 'access' &&
                  i.shutdown != true,
            ),
          );
        }
        if (ports.length == 1 && ports.single.accessVlan == id) {
          evidence.add(
            '${node.name} → ${ports.single.device}:${ports.single.iface} · VLAN $id',
          );
        }
      }
      return BriefEvidenceRow(
        line,
        clients.isNotEmpty &&
                evidence.length == clients.length &&
                plan.vlans.contains(id)
            ? BriefEvidenceState.modeled
            : BriefEvidenceState.unproven,
        evidence,
      );
    }
    final dhcp = RegExp(
      r'^DHCP\s+pool\s+([^\s]+)\s+on\s+([^\s]+?)[.]?$',
      caseSensitive: false,
    ).firstMatch(line);
    if (dhcp != null) {
      final candidates = plan.nodes.where(
        (n) => n.name.toLowerCase() == dhcp[2]!.toLowerCase(),
      );
      final evidence = <String>[];
      if (candidates.length == 1) {
        final node = candidates.single;
        final pools = DhcpPoolPlan.configFor(plan, node.name)?['pools'];
        if (pools is List) {
          for (final pool in pools.whereType<Map>()) {
            final name = '${pool['poolName'] ?? ''}';
            if (name.toLowerCase() != dhcp[1]!.toLowerCase() ||
                (pool['gateway'] ?? '').toString().isEmpty ||
                (pool['mask'] ?? '').toString().isEmpty) {
              continue;
            }
            evidence.add(
              '${node.name} · $name · ${pool['gateway']} / ${pool['mask']}',
            );
          }
        }
      }
      return BriefEvidenceRow(
        line,
        evidence.length == 1
            ? BriefEvidenceState.modeled
            : BriefEvidenceState.unproven,
        evidence,
      );
    }
    final service = RegExp(
      r'^(?:central\s+)?(DNS|HTTP|NTP|DHCP|email|FTP)\s+(?:service\s+)?on\s+([^\s]+?)[.]?$',
      caseSensitive: false,
    ).firstMatch(line);
    if (service != null) {
      final role = service[1]!.toLowerCase();
      final candidates = plan.nodes
          .where((n) => n.name.toLowerCase() == service[2]!.toLowerCase())
          .toList();
      final host =
          candidates.length == 1 &&
              candidates.single.services.any(
                (s) => s.trim().toLowerCase() == role,
              )
          ? candidates.single.name
          : null;
      // A host role does not prove every department reaches a central host.
      final central = line.toLowerCase().startsWith('central ');
      return BriefEvidenceRow(
        line,
        host == null || central
            ? BriefEvidenceState.unproven
            : BriefEvidenceState.modeled,
        host == null ? [] : ['$host · ${role.toUpperCase()}'],
      );
    }
    return null;
  }
}
