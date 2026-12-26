import '../models/network_intent.dart';
import 'offline_project_checks.dart';
import 'project_checks.dart';
import 'topology_reasoner.dart';

typedef DepartmentServiceRow = ({
  String? site,
  List<String> clients,
  int matches,
  int blocked,
  int unknown,
  int omitted,
});

abstract final class DepartmentServiceMatrix {
  static const maxEvaluations = 40;
  static List<DepartmentServiceRow> inspect(NetworkIntent plan, String target) {
    final server = plan.nodes.where(
      (n) => n.name == target && n.type == 'server',
    );
    if (server.length != 1 ||
        plan.nodes.where((n) => n.name == target).length != 1) {
      return const [];
    }
    final clients = <String?, List<String>>{};
    final counts = <String, int>{};
    for (final node in plan.nodes) {
      counts.update(node.name, (v) => v + 1, ifAbsent: () => 1);
      if (node.name != target &&
          {
            'pc',
            'laptop',
            'tablet',
            'phone',
            'workstation',
          }.contains(node.type)) {
        final id = node.siteId?.trim() ?? '';
        (clients[id.isEmpty ? null : id] ??= []).add(node.name);
      }
    }
    final sites = clients.keys.toList()
      ..sort((a, b) => (a ?? '\uffff').compareTo(b ?? '\uffff'));
    var budget = maxEvaluations;
    return [
      for (final site in sites)
        (() {
          final names = clients[site]!..sort();
          var matches = 0, blocked = 0, unknown = 0, omitted = 0;
          for (final name in names) {
            if (budget <= 0) {
              omitted++;
              continue;
            }
            budget--;
            final outcome = counts[name] != 1
                ? null
                : TopologyReasoner.explain(
                    plan: plan,
                    from: name,
                    to: target,
                    target: '',
                  ).reachable;
            switch (outcome) {
              case true:
                matches++;
              case false:
                blocked++;
              case null:
                unknown++;
            }
          }
          return (
            site: site,
            clients: List<String>.unmodifiable(names),
            matches: matches,
            blocked: blocked,
            unknown: unknown,
            omitted: omitted,
          );
        })(),
    ];
  }
}

typedef LocalRubricRow = ({ProjectCheck check, ModeledCheckOutcome outcome});
typedef LocalRubric = ({String revision, List<LocalRubricRow> rows});

LocalRubric reviewLocalRubric(NetworkIntent plan, List<ProjectCheck> checks) =>
    (
      revision: plan.revision,
      rows: List.unmodifiable([
        for (final check in checks)
          (check: check, outcome: OfflineProjectChecks.evaluate(check, plan)),
      ]),
    );
