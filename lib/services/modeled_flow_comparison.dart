import '../models/network_intent.dart';
import 'topology_dependency_edits.dart';
import 'topology_reasoner.dart';

typedef ModeledHop = ({String from, String to, bool ok});
typedef ModeledHopChange = ({
  int number,
  ModeledHop? before,
  ModeledHop? after,
});

class ModeledFlowComparison {
  final ReachabilityVerdict? before;
  final ReachabilityVerdict? after;
  final ModeledHopChange? firstHopChange;

  ModeledFlowComparison._(this.before, this.after, this.firstHopChange);

  static ReachabilityVerdict? exact(
    NetworkIntent plan,
    String from,
    String to,
  ) {
    if (from == to ||
        plan.nodes.where((n) => n.name == from).length != 1 ||
        plan.nodes.where((n) => n.name == to).length != 1) {
      return null;
    }
    return TopologyReasoner.explain(
      plan: plan,
      from: from,
      to: to,
      target: 'Offline modeled flow',
    );
  }

  static ModeledFlowComparison run(
    NetworkIntent before,
    NetworkIntent after,
    String from,
    String to,
  ) {
    final a = exact(before, from, to);
    final b = exact(after, from, to);
    final x = a?.hopEdges ?? const <ModeledHop>[];
    final y = b?.hopEdges ?? const <ModeledHop>[];
    for (var i = 0; i < x.length || i < y.length; i++) {
      final l = i < x.length ? x[i] : null;
      final r = i < y.length ? y[i] : null;
      if (l != r) {
        return ModeledFlowComparison._(a, b, (
          number: i + 1,
          before: l,
          after: r,
        ));
      }
    }
    return ModeledFlowComparison._(a, b, null);
  }

  static NetworkIntent withoutCable(NetworkIntent plan, int index) =>
      plan.copyWith(
        links: [
          for (var i = 0; i < plan.links.length; i++)
            if (i != index) plan.links[i],
        ],
      );

  static NetworkIntent withoutDevice(NetworkIntent plan, String name) =>
      TopologyDependencyEdits.remove(plan, {name});
}
