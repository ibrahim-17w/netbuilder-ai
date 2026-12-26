import 'package:flutter/material.dart';

import '../services/modeled_flow_comparison.dart';
import '../services/topology_reasoner.dart';

class ModeledFlowResult extends StatelessWidget {
  const ModeledFlowResult({
    super.key,
    required this.result,
    this.beforeLabel = 'A',
    this.afterLabel = 'B',
  });
  final ModeledFlowComparison result;
  final String beforeLabel, afterLabel;

  String _hop(ModeledHop? hop) => hop == null
      ? 'No modeled hop at this position'
      : '${hop.from} → ${hop.to}${hop.ok ? '' : ' (not confirmed)'}';

  String _verdict(ReachabilityVerdict? verdict) {
    if (verdict == null) return 'Endpoint absent or ambiguous';
    final outcome = switch (verdict.reachable) {
      true => 'Passes model checks',
      false => 'Blocked in model',
      null => 'Unknown from this plan',
    };
    final last = verdict.ladder.lastOrNull;
    return last == null ? outcome : '$outcome — ${last.check}: ${last.detail}';
  }

  @override
  Widget build(BuildContext context) {
    final change = result.firstHopChange;
    final valid = result.before != null && result.after != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              change != null && valid
                  ? 'First differing modeled hop: ${change.number}'
                  : !valid
                  ? 'Cannot compare hops without both endpoints'
                  : (result.before!.hopEdges.isEmpty &&
                        result.after!.hopEdges.isEmpty)
                  ? 'Neither model establishes a hop sequence'
                  : 'No difference in reported modeled hops',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (change != null && valid) ...[
              Text('$beforeLabel: ${_hop(change.before)}'),
              Text('$afterLabel: ${_hop(change.after)}'),
              const Divider(),
            ],
            Text('$beforeLabel: ${_verdict(result.before)}'),
            Text('$afterLabel: ${_verdict(result.after)}'),
          ],
        ),
      ),
    );
  }
}
