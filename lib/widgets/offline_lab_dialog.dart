import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/offline_service_checks.dart';
import '../services/topology_reasoner.dart';

class OfflineLabDialog extends StatefulWidget {
  const OfflineLabDialog({
    super.key,
    required this.plan,
    required this.from,
    required this.to,
    required this.linkReplay,
  });
  final NetworkIntent plan;
  final String from;
  final String to;
  final bool linkReplay;
  @override
  State<OfflineLabDialog> createState() => _OfflineLabDialogState();
}

class _OfflineLabDialogState extends State<OfflineLabDialog> {
  var _link = 0;
  var _kind = OfflineService.dhcp;
  var _record = '';
  String? _output;

  String _describe(ReachabilityVerdict verdict) {
    final state = switch (verdict.reachable) {
      true => 'Reachable in this model',
      false => 'Not reachable in this model',
      null => 'Unknown in this model',
    };
    final hops = verdict.hopNodes.join(' → ');
    return hops.isEmpty ? state : '$state: $hops';
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.linkReplay ? 'Replay link loss' : 'Check modeled service',
    ),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${widget.from} → ${widget.to}'),
          const Text(
            'Offline only. No traffic is sent and the saved plan stays unchanged.',
          ),
          if (widget.linkReplay)
            DropdownButton<int>(
              isExpanded: true,
              value: _link,
              items: [
                for (final (i, l) in widget.plan.links.indexed)
                  DropdownMenuItem(
                    value: i,
                    child: Text('${l.a} ${l.aIf} ↔ ${l.b} ${l.bIf}'),
                  ),
              ],
              onChanged: (value) => setState(() {
                _link = value ?? 0;
                _output = null;
              }),
            )
          else ...[
            DropdownButton<OfflineService>(
              value: _kind,
              items: [
                for (final kind in OfflineService.values)
                  DropdownMenuItem(
                    value: kind,
                    child: Text(kind.name.toUpperCase()),
                  ),
              ],
              onChanged: (kind) => setState(() {
                _kind = kind ?? _kind;
                _output = null;
              }),
            ),
            if (_kind == OfflineService.dns)
              TextField(
                decoration: const InputDecoration(labelText: 'DNS hostname'),
                onChanged: (value) => setState(() {
                  _record = value;
                  _output = null;
                }),
              ),
          ],
          if (_output != null) SelectableText(_output!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
      FilledButton(
        onPressed: () {
          setState(() {
            if (widget.linkReplay) {
              final result = replayOfflineLinkLoss(
                plan: widget.plan,
                from: widget.from,
                to: widget.to,
                linkIndex: _link,
              );
              _output =
                  'Baseline: ${_describe(result.baseline)}\n'
                  'Without selected link: ${_describe(result.replay)}';
            } else {
              final result = checkOfflineService(
                plan: widget.plan,
                source: widget.from,
                target: widget.to,
                service: _kind,
                record: _record,
              );
              final tag = switch (result.evidence) {
                OfflineEvidence.modeled => 'Modeled evidence',
                OfflineEvidence.absent => 'Not present in plan',
                OfflineEvidence.unknown => 'Unknown / not modeled',
              };
              _output = '$tag\n${result.detail}';
            }
          });
        },
        child: Text(widget.linkReplay ? 'Compare paths' : 'Check evidence'),
      ),
    ],
  );
}
