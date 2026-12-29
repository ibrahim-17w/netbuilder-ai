import 'dart:convert';
import 'dart:math' as math;

import '../models/network_intent.dart';
import 'dhcp_pool_plan.dart';
import 'modeled_flow_comparison.dart';
import 'network_tools.dart';
import 'offline_project_checks.dart';
import 'outage_impact.dart';
import 'project_checks.dart';

enum LocalCheckChange { unchanged, changed, unknown }

class LocalCheckComparison {
  const LocalCheckComparison(this.label, this.saved, this.draft, {this.note});

  final String label;
  final ModeledCheckOutcome saved, draft;
  final String? note;

  LocalCheckChange get change {
    if (saved == ModeledCheckOutcome.notEvaluated ||
        draft == ModeledCheckOutcome.notEvaluated) {
      return LocalCheckChange.unknown;
    }
    return saved == draft
        ? LocalCheckChange.unchanged
        : LocalCheckChange.changed;
  }
}

class LocalEditImpact {
  final List<String> changedClients,
      reconsiderClients,
      changedDhcp,
      changedRoutes,
      checksToRepeat;
  final bool checksAvailable, detailedEndpointComparison;
  final List<LocalCheckComparison> modeledChecks;
  final int undisplayedChecks;

  // A pre-save dialog must not repeat an entire verification suite on the
  // UI isolate. The complete Project Checks workflow is still available.
  static const maxModeledChecks = 12;
  static const maxListedChecks = 40;
  const LocalEditImpact(
    this.changedClients,
    this.reconsiderClients,
    this.changedDhcp,
    this.changedRoutes,
    this.checksToRepeat,
    this.checksAvailable,
    this.detailedEndpointComparison, {
    this.modeledChecks = const [],
    this.undisplayedChecks = 0,
  });
  bool get needsReview =>
      changedClients.isNotEmpty ||
      reconsiderClients.isNotEmpty ||
      changedDhcp.isNotEmpty ||
      changedRoutes.isNotEmpty ||
      checksToRepeat.isNotEmpty ||
      modeledChecks.isNotEmpty;

  factory LocalEditImpact.compare(
    NetworkIntent original,
    NetworkIntent draft, {
    List<ProjectCheck>? checks,
  }) {
    final names = {
      for (final n in [...original.nodes, ...draft.nodes]) n.name,
    };
    final inputsA = original.toPlannerJson(), inputsB = draft.toPlannerJson();
    Set<String> changedRows(String key, String owner) {
      Map<String, List<dynamic>> grouped(Map<String, dynamic> data) {
        final groups = <String, List<dynamic>>{};
        for (final row in (data[key] as List?) ?? const []) {
          if (row is Map && row[owner] is String) {
            final value = key == 'interfaces'
                ? (Map.of(row)..remove('description'))
                : row;
            (groups[row[owner] as String] ??= []).add(value);
          }
        }
        return groups;
      }

      final a = grouped(inputsA), b = grouped(inputsB);
      return {
        for (final n in {...a.keys, ...b.keys})
          if (jsonEncode(a[n]) != jsonEncode(b[n])) n,
      };
    }

    final addrChanges = changedRows('addressing', 'node');
    final routeChanges = changedRows('routingInstances', 'device');
    final linkChanges = changedRows(
      'links',
      'a',
    ).union(changedRows('links', 'b'));
    final interfaceChanges = changedRows('interfaces', 'device');
    final endpointTypes = {
      'pc',
      'laptop',
      'server',
      'printer',
      'phone',
      'tablet',
      'smartphone',
    };
    final originalNames = {for (final n in original.nodes) n.name};
    final draftNames = {for (final n in draft.nodes) n.name};
    final endpoints = {
      for (final n in [...original.nodes, ...draft.nodes])
        if (endpointTypes.contains(n.type)) n.name,
    };
    final serverCandidates = {
      for (final n in [...original.nodes, ...draft.nodes])
        if (n.services.any((s) => s.toLowerCase() == 'dhcp')) n.name,
    };
    final direct = <String>{};
    final dnsOrDhcpChanges = <String>{};
    for (final name in endpoints) {
      if (addrChanges.contains(name) ||
          interfaceChanges.contains(name) ||
          linkChanges.contains(name) ||
          originalNames.contains(name) != draftNames.contains(name)) {
        direct.add(name);
      }
      if (endpoints.length <= 80 &&
          jsonEncode(DhcpPoolPlan.endpointIpConfig(original, name)) !=
              jsonEncode(DhcpPoolPlan.endpointIpConfig(draft, name))) {
        direct.add(name);
      }
    }
    for (final name in serverCandidates) {
      if (jsonEncode(DhcpPoolPlan.configFor(original, name)) !=
          jsonEncode(DhcpPoolPlan.configFor(draft, name))) {
        dnsOrDhcpChanges.add(name);
      }
    }
    final revisited = <String>{};
    if (routeChanges.isNotEmpty ||
        dnsOrDhcpChanges.isNotEmpty ||
        addrChanges.any((n) => !endpoints.contains(n)) ||
        linkChanges.any((n) => !endpoints.contains(n)) ||
        interfaceChanges.any((n) => !endpoints.contains(n))) {
      for (final name in endpoints) {
        if (!direct.contains(name)) revisited.add(name);
      }
    }
    final savedRevision = original.revision;
    final revisionChanged = savedRevision != draft.revision;
    final savedChecks = checks ?? const <ProjectCheck>[];
    final checked = [
      if (revisionChanged)
        for (final c in savedChecks)
          if (c.testedRevision == savedRevision) c.label,
    ];
    final modeled = <LocalCheckComparison>[];
    if (revisionChanged && savedChecks.isNotEmpty) {
      final canModel =
          _withinModelBudget(original) && _withinModelBudget(draft);
      var evaluated = 0;
      for (final check in savedChecks.take(maxListedChecks)) {
        if (!check.isPing && !check.isNamed) {
          modeled.add(
            _unknown(check, 'This check type has no offline preview.'),
          );
        } else if (!canModel) {
          modeled.add(
            _unknown(check, 'Plan is too large for the pre-save model.'),
          );
        } else if (evaluated >= maxModeledChecks) {
          modeled.add(_unknown(check, 'Pre-save comparison limit reached.'));
        } else {
          evaluated++;
          final saved = OfflineProjectChecks.evaluate(check, original);
          final candidate = OfflineProjectChecks.evaluate(check, draft);
          modeled.add(
            LocalCheckComparison(
              check.label,
              saved,
              candidate,
              note:
                  saved == ModeledCheckOutcome.notEvaluated ||
                      candidate == ModeledCheckOutcome.notEvaluated
                  ? 'The model cannot establish the expectation on one or both plans.'
                  : null,
            ),
          );
        }
      }
    }
    List<String> sorted(Iterable<String> values) => values.toList()..sort();
    return LocalEditImpact(
      sorted(direct),
      sorted(revisited),
      sorted(dnsOrDhcpChanges),
      sorted(routeChanges.intersection(names)),
      checked,
      checks != null,
      endpoints.length <= 80,
      modeledChecks: List.unmodifiable(modeled),
      undisplayedChecks: revisionChanged
          ? math.max(0, savedChecks.length - maxListedChecks)
          : 0,
    );
  }

  static LocalCheckComparison _unknown(ProjectCheck check, String note) =>
      LocalCheckComparison(
        check.label,
        ModeledCheckOutcome.notEvaluated,
        ModeledCheckOutcome.notEvaluated,
        note: note,
      );

  static bool _withinModelBudget(NetworkIntent plan) {
    if (plan.nodes.length > 80 || plan.links.length > 160) return false;
    var rows =
        plan.addressing.length +
        plan.interfaces.length +
        plan.routingInstances.length +
        plan.accessLists.length +
        plan.natRules.length;
    const maxRows = 600;
    if (rows > maxRows) return false;
    for (final router in plan.routingInstances) {
      rows +=
          router.staticRoutes.length +
          router.ipv6StaticRoutes.length +
          router.networks.length +
          router.ospfInterfaceAreas.length +
          router.ospfPassive.length +
          router.neighbors.length;
      if (rows > maxRows) return false;
    }
    for (final acl in plan.accessLists) {
      rows += acl.rules.length;
      if (rows > maxRows) return false;
    }
    return true;
  }
}

enum CidrUse { unlisted, occupied, overlapping }

typedef CidrSpan = ({int start, int end, CidrUse use});

class CidrOccupation {
  final String network;
  final int start, end;
  final List<CidrSpan> spans;
  final Map<String, List<String>> owners;
  const CidrOccupation(
    this.network,
    this.start,
    this.end,
    this.spans,
    this.owners,
  );

  static CidrOccupation? inspect(NetworkIntent plan, String scope) {
    final range = NetworkTools.parseCidr(scope.trim());
    final subnet = NetworkTools.subnet(scope.trim());
    if (range == null || subnet == null) return null;
    final first = NetworkTools.ipToInt(subnet.network);
    final last = NetworkTools.ipToInt(subnet.broadcast);
    if (first == null || last == null) return null;
    final owners = <String, List<String>>{};
    final deltas = <int, int>{first: 0, last + 1: 0};
    for (final a in plan.addressing) {
      final s = NetworkTools.subnet(a.ipCidr);
      if (s == null) continue;
      final x = NetworkTools.ipToInt(s.network),
          y = NetworkTools.ipToInt(s.broadcast);
      if (x == null || y == null || x > last || y < first) continue;
      final cidr = '${s.network}/${s.prefix}';
      if (!owners.containsKey(cidr)) {
        final low = math.max(first, x), high = math.min(last, y) + 1;
        deltas.update(low, (n) => n + 1, ifAbsent: () => 1);
        deltas.update(high, (n) => n - 1, ifAbsent: () => -1);
      }
      (owners[cidr] ??= []).add('${a.node} ${a.iface}');
    }
    final sorted = deltas.keys.toList()..sort();
    var count = 0;
    return CidrOccupation('${subnet.network}/${subnet.prefix}', first, last, [
      for (var i = 0; i < sorted.length - 1; i++)
        (
          start: sorted[i],
          end: sorted[i + 1] - 1,
          use: switch (count += deltas[sorted[i]]!) {
            0 => CidrUse.unlisted,
            1 => CidrUse.occupied,
            _ => CidrUse.overlapping,
          },
        ),
    ], owners);
  }
}

typedef BackupOutage = ({
  bool? baseline,
  bool? withoutPrimary,
  bool? withoutEither,
  bool backupSeen,
});
BackupOutage? testBackupIntent(
  NetworkIntent plan, {
  required OutageCase primary,
  required OutageCase backup,
  required String from,
  required String to,
}) {
  final candidates = OutageImpact(plan).cases;
  final x = primary.linkIndex, y = backup.linkIndex;
  if (from == to ||
      x == null ||
      y == null ||
      x == y ||
      !candidates.contains(primary) ||
      !candidates.contains(backup)) {
    return null;
  }
  final withoutPrimary = ModeledFlowComparison.withoutCable(plan, x);
  final withoutEither = plan.copyWith(
    links: [
      for (final (i, l) in plan.links.indexed)
        if (i != x && i != y) l,
    ],
  );
  final after = ModeledFlowComparison.exact(withoutPrimary, from, to);
  final cable = plan.links[y];
  final parallel =
      withoutPrimary.links
          .where(
            (l) =>
                (l.a == cable.a && l.b == cable.b) ||
                (l.a == cable.b && l.b == cable.a),
          )
          .length >
      1;
  return (
    baseline: ModeledFlowComparison.exact(plan, from, to)?.reachable,
    withoutPrimary: after?.reachable,
    withoutEither: ModeledFlowComparison.exact(
      withoutEither,
      from,
      to,
    )?.reachable,
    backupSeen:
        !parallel &&
        (after?.hopEdges.any(
              (h) =>
                  h.ok &&
                  ((h.from == cable.a && h.to == cable.b) ||
                      (h.from == cable.b && h.to == cable.a)),
            ) ??
            false),
  );
}
