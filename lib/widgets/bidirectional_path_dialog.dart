import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/topology_reasoner.dart';

/// Two independent questions about the saved/local design, not a live probe.
class BidirectionalPathDialog extends StatelessWidget {
  const BidirectionalPathDialog({
    super.key,
    required this.plan,
    required this.from,
    required this.to,
  });

  final NetworkIntent plan;
  final String from;
  final String to;

  ReachabilityVerdict _evaluate(String source, String target) =>
      TopologyReasoner.explain(
        plan: plan,
        from: source,
        to: target,
        target: 'Can $source reach $target?',
      );

  Widget _direction(String label, ReachabilityVerdict verdict) {
    final findings = verdict.ladder;
    final status = switch (verdict.reachable) {
      true => 'Passes model checks',
      false => 'Blocked in model',
      null => 'Unknown from this plan',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$label: ${verdict.from} → ${verdict.to}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(status),
            if (findings.isNotEmpty)
              Text('${findings.last.check}: ${findings.last.detail}'),
            if (verdict.reachable == true && verdict.hopNodes.length > 1)
              Text('Modeled path: ${verdict.hopNodes.join(' → ')}'),
            if (verdict.reachable != true &&
                findings.isNotEmpty &&
                findings.last.atDevice != null)
              Text('Finding concerns: ${findings.last.atDevice}'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Forward & reply paths'),
    scrollable: true,
    content: SizedBox(
      width: 480,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Offline model only. Each direction is evaluated separately. '
            'This is not a measured packet trace or a guarantee of ping.',
          ),
          _direction('Forward', _evaluate(from, to)),
          _direction('Reply', _evaluate(to, from)),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
    ],
  );
}
