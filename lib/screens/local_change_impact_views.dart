import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/local_change_impact.dart';
import '../services/network_tools.dart';
import '../services/offline_project_checks.dart';
import '../services/outage_impact.dart';

Future<bool> showLocalChangeImpact(
  BuildContext context,
  LocalEditImpact report,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Review edit impact'),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Compare the draft with the saved plan. This review does not change devices or run live checks.',
            ),
            _list(
              'Clients with changed plan inputs',
              report.changedClients,
              'Confirm address, mask, gateway and VLAN.',
            ),
            _list(
              'Other clients to recheck',
              report.reconsiderClients,
              'Connectivity impact is possible, not demonstrated.',
            ),
            _list(
              'Changed generated DHCP',
              report.changedDhcp,
              'Review pool ranges, gateway and excluded addresses.',
            ),
            _list(
              'Changed routing configuration',
              report.changedRoutes,
              'Inspect forward and return routes.',
            ),
            _list(
              'Checks whose evidence will become stale',
              report.checksToRepeat,
              'Rerun from Project Checks after saving.',
            ),
            if (report.modeledChecks.isNotEmpty) _ModeledCheckPreview(report),
            if (!report.detailedEndpointComparison)
              const Text(
                'For large plans, the review compares saved input rows rather than recalculating every client’s generated IP configuration.',
              ),
            if (!report.checksAvailable)
              const Text(
                'Saved check evidence was not available for this project.',
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Continue to save'),
          ),
        ],
      ),
    ) ??
    false;
Widget _list(String title, List<String> rows, String next) {
  if (rows.isEmpty) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$title (${rows.length})',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        Text(rows.take(8).join(', ')),
        if (rows.length > 8) Text('… and ${rows.length - 8} more'),
        Text(next),
      ],
    ),
  );
}

class _ModeledCheckPreview extends StatelessWidget {
  const _ModeledCheckPreview(this.report);

  final LocalEditImpact report;

  String _outcome(ModeledCheckOutcome outcome) => switch (outcome) {
    ModeledCheckOutcome.matches => 'Matches expectation',
    ModeledCheckOutcome.differs => 'Differs from expectation',
    ModeledCheckOutcome.notEvaluated => 'Unknown',
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Saved project check expectations',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const Text(
            'Offline model only: no packets were sent and no live service was verified. '
            'A modeled block does not establish that the intended isolation policy works.',
          ),
          for (final (change, title) in [
            (LocalCheckChange.changed, 'Changed'),
            (LocalCheckChange.unknown, 'Unknown'),
            (LocalCheckChange.unchanged, 'Unchanged'),
          ])
            _group(change, title),
          if (report.undisplayedChecks > 0)
            Text(
              '${report.undisplayedChecks} additional checks were not previewed.',
            ),
        ],
      ),
    );
  }

  Widget _group(LocalCheckChange change, String title) {
    final checks = report.modeledChecks
        .where((row) => row.change == change)
        .toList();
    if (checks.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$title (${checks.length})',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          for (final check in checks.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${check.label}\nSaved: ${_outcome(check.saved)} · Draft: ${_outcome(check.draft)}'
                '${check.note == null ? '' : '\n${check.note}'}',
              ),
            ),
          if (checks.length > 4) Text('And ${checks.length - 4} more.'),
        ],
      ),
    );
  }
}

class CidrMapScreen extends StatefulWidget {
  const CidrMapScreen({super.key, required this.plan});
  final NetworkIntent plan;
  @override
  State<CidrMapScreen> createState() => _CidrMapState();
}

class _CidrMapState extends State<CidrMapScreen> {
  late final scope = TextEditingController(
    text: widget.plan.addressing.firstOrNull?.ipCidr ?? '',
  );
  CidrOccupation? map;
  bool submitted = false;
  @override
  void dispose() {
    scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = map, colors = Theme.of(context).colorScheme;
    String text(CidrUse use) => switch (use) {
      CidrUse.unlisted => 'Unlisted',
      CidrUse.occupied => 'One recorded subnet',
      CidrUse.overlapping => 'Different recorded subnets overlap',
    };
    Color color(CidrUse use) => switch (use) {
      CidrUse.unlisted => colors.surfaceContainerHighest,
      CidrUse.occupied => colors.primary,
      CidrUse.overlapping => colors.error,
    };
    void scan() => setState(() {
      submitted = true;
      map = CidrOccupation.inspect(widget.plan, scope.text);
    });
    return Scaffold(
      appBar: AppBar(title: const Text('IPv4 allocation map')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Map a parent range against recorded interface subnets. Unlisted is a candidate for review, not proof an address is free in DHCP, another network, or on a live device.',
          ),
          TextField(
            controller: scope,
            onSubmitted: (_) => scan(),
            decoration: const InputDecoration(labelText: 'Parent IPv4 CIDR'),
          ),
          OutlinedButton(
            onPressed: scan,
            child: const Text('Show allocation map'),
          ),
          if (submitted && m == null)
            const Text('Enter a valid IPv4 CIDR, such as 192.168.1.0/24.'),
          if (m != null) ...[
            Text(m.network, style: Theme.of(context).textTheme.titleMedium),
            ExcludeSemantics(
              child: SizedBox(
                height: 24,
                child: Row(
                  children: [
                    for (final s in m.spans)
                      Expanded(
                        flex: s.end - s.start + 1,
                        child: ColoredBox(color: color(s.use)),
                      ),
                  ],
                ),
              ),
            ),
            for (final s in m.spans)
              ListTile(
                leading: Icon(Icons.circle, color: color(s.use)),
                title: Text(text(s.use)),
                subtitle: Text(
                  '${NetworkTools.intToIp(s.start)} to ${NetworkTools.intToIp(s.end)}',
                ),
              ),
            const Divider(),
            for (final e in m.owners.entries)
              ListTile(title: Text(e.key), subtitle: Text(e.value.join(', '))),
          ],
        ],
      ),
    );
  }
}

class BackupOutageScreen extends StatefulWidget {
  const BackupOutageScreen({super.key, required this.plan});
  final NetworkIntent plan;
  @override
  State<BackupOutageScreen> createState() => _BackupOutageState();
}

class _BackupOutageState extends State<BackupOutageScreen> {
  String? from, to;
  OutageCase? primary, backup;
  BackupOutage? result;
  late final cases = OutageImpact(
    widget.plan,
  ).cases.where((c) => c.linkIndex != null).toList();
  late final names = widget.plan.nodes.map((n) => n.name).toList()..sort();
  Widget field<T>(
    String label,
    T? value,
    List<T> options,
    String Function(T) title,
    ValueChanged<T?> update,
  ) => DropdownButtonFormField<T>(
    isExpanded: true,
    initialValue: value,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final c in options)
        DropdownMenuItem(
          value: c,
          child: Text(title(c), overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (v) => setState(() {
      update(v);
      result = null;
    }),
  );
  String state(bool? value) => value == true
      ? 'Modeled reachable'
      : value == false
      ? 'Modeled blocked'
      : 'Unknown';
  @override
  Widget build(BuildContext context) {
    final valid =
        cases.length >= 2 &&
        from != null &&
        to != null &&
        from != to &&
        primary != null &&
        backup != null &&
        primary != backup;
    final r = result;
    return Scaffold(
      appBar: AppBar(title: const Text('Primary and backup uplinks')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Declare a flow expected to survive loss of the primary cable. The test only masks existing uplinks on scratch copies; it does not send packets, reconfigure links, or measure protocol convergence.',
          ),
          if (cases.length < 2)
            const Text(
              'This exercise needs two eligible uplinks in a supported plan.',
            ),
          if (cases.length >= 2) ...[
            field('Flow source', from, names, (n) => n, (v) => from = v),
            field('Flow destination', to, names, (n) => n, (v) => to = v),
            field(
              'Primary uplink',
              primary,
              cases,
              (c) => c.label,
              (v) => primary = v,
            ),
            field(
              'Backup uplink',
              backup,
              cases,
              (c) => c.label,
              (v) => backup = v,
            ),
            FilledButton(
              onPressed: valid
                  ? () => setState(() {
                      result = testBackupIntent(
                        widget.plan,
                        primary: primary!,
                        backup: backup!,
                        from: from!,
                        to: to!,
                      );
                    })
                  : null,
              child: const Text('Compare modeled outage'),
            ),
            if (r != null) ...[
              ListTile(
                title: const Text('Baseline'),
                subtitle: Text(state(r.baseline)),
              ),
              ListTile(
                title: const Text('Primary out'),
                subtitle: Text(state(r.withoutPrimary)),
              ),
              ListTile(
                title: const Text('Primary and backup out'),
                subtitle: Text(state(r.withoutEither)),
              ),
              Text(
                r.backupSeen
                    ? 'The modeled surviving path includes the selected backup hop.'
                    : 'Use of the selected backup was not proven. A different path may still work.',
              ),
              if (r.baseline != true)
                const Text(
                  'The baseline flow was not established; the failover expectation is inconclusive.',
                ),
            ],
          ],
        ],
      ),
    );
  }
}
