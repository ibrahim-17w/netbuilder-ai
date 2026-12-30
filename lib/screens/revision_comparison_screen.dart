import '../l10n/localized_label.dart';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/build_record.dart';
import '../models/network_intent.dart';
import '../services/design_comparison.dart';
import '../services/memory_service.dart';
import '../services/packet_tracer/catalog.dart';
import '../services/packet_tracer/hardware_check.dart';
import '../services/plan_version_service.dart';
import '../widgets/saved_plan_fields_panel.dart';
import '../services/modeled_flow_comparison.dart';
import '../widgets/modeled_flow_result.dart';

typedef _Revision = ({BuildRecord record, NetworkIntent plan});
typedef PortHeadroom = ({int spare, int knownDevices, int unknownDevices});

/// Only report catalog ports with definite assignments. A generic device,
/// inferred connector, missing cable assignment or ambiguous model is unknown.
PortHeadroom revisionPortHeadroom(NetworkIntent plan) {
  var spare = 0, known = 0, unknown = 0;
  for (final node in plan.nodes) {
    final variants = PtHardwareCheck.variantsForNode(node);
    if (node.model?.trim().isNotEmpty != true || variants.length != 1) {
      unknown++;
      continue;
    }
    final variant = variants.single;
    final ports = <String>{
      for (final port in variant.ports)
        if (!port.inferred &&
            const {
              'copper',
              'fiber',
              'serial',
              'coaxial',
            }.contains(port.medium))
          ptPortName(port.name),
    };
    final assigned = <String>[
      for (final link in plan.links) ...[
        if (link.a == node.name) ptPortName(link.aIf),
        if (link.b == node.name) ptPortName(link.bIf),
      ],
    ];
    if (ports.isEmpty ||
        assigned.any((port) => !ports.contains(port)) ||
        assigned.toSet().length != assigned.length) {
      unknown++;
      continue;
    }
    known++;
    spare += ports.length - assigned.length;
  }
  return (spare: spare, knownDevices: known, unknownDevices: unknown);
}

/// Read-only comparison of existing project revisions. No restore or clone.
class RevisionComparisonScreen extends StatefulWidget {
  const RevisionComparisonScreen({
    super.key,
    required this.memory,
    required this.anchor,
  });
  final MemoryService memory;
  final BuildRecord anchor;

  @override
  State<RevisionComparisonScreen> createState() => _RevisionComparisonState();
}

class _RevisionComparisonState extends State<RevisionComparisonScreen> {
  late final Future<List<_Revision>> _versions = _read();
  int? _left, _right;
  String? _from, _to;

  Future<List<_Revision>> _read() async {
    final records = await PlanVersionService.timeline(
      widget.memory,
      projectKey: PlanVersionService.projectKeyOf(widget.anchor),
    );
    return [
      for (final record in records.reversed)
        if (_decode(record) case final NetworkIntent plan)
          (record: record, plan: plan),
    ];
  }

  NetworkIntent? _decode(BuildRecord record) {
    try {
      final value = jsonDecode(record.intentJson);
      if (value is! Map<String, dynamic> || value['nodes'] is! List) {
        return null;
      }
      return NetworkIntent.fromJson(value);
    } catch (_) {
      return null;
    }
  }

  String _status(DesignPath path) => switch (path.status) {
    DesignPathStatus.modeledPass => 'Passes model checks',
    DesignPathStatus.modeledBlock => 'Blocked in model',
    DesignPathStatus.unknown => 'Unknown from this plan',
    DesignPathStatus.missingEndpoint => 'Endpoint absent',
  };

  Widget _result(NetworkIntent plan) {
    final metrics = DesignMetrics.read(plan);
    final ports = revisionPortHeadroom(plan);
    final from = _from, to = _to;
    final path = from != null && to != null && from != to
        ? DesignComparison.path(plan, from, to)
        : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LocalizedLabel.message('Devices: {0}', 'الأجهزة — {0}', [
              '${metrics.deviceCount}',
            ]),
            LocalizedLabel.message('Cables: {0}', 'الكابلات — {0}', [
              '${metrics.cableCount}',
            ]),
            LocalizedLabel.message(
              'Spare known wired ports: {0}',
              'المنافذ السلكية المتاحة المعروفة — {0}',
              ['${ports.knownDevices == 0 ? "Unknown" : ports.spare}'],
            ),
            LocalizedLabel.message(
              'Port coverage: {0} known / {1} unknown',
              'تغطية المنافذ — {0} معروفة و{1} غير معروفة',
              ['${ports.knownDevices}', '${ports.unknownDevices}'],
            ),
            if (path != null) ...[
              const Divider(),
              Text(_status(path)),
              if (path.detail.isNotEmpty) Text(path.detail),
            ],
          ],
        ),
      ),
    );
  }

  Widget _endpoint(
    String label,
    String? selected,
    List<String> names,
    ValueChanged<String?> onChanged,
  ) => Expanded(
    child: DropdownButtonFormField<String>(
      key: ValueKey('$label:$selected:${names.join(":")}'),
      isExpanded: true,
      initialValue: names.contains(selected) ? selected : null,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final name in names)
          DropdownMenuItem(
            value: name,
            child: Text(name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    ),
  );

  Widget _side(
    String label,
    int selected,
    int other,
    List<_Revision> versions,
    ValueChanged<int> onChanged,
  ) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: DropdownButton<int>(
            key: ValueKey(label),
            value: selected,
            isExpanded: true,
            items: [
              for (var i = 0; i < versions.length; i++)
                DropdownMenuItem(
                  enabled: i != other,
                  value: i,
                  child: Text(
                    '$label #${versions[i].record.id ?? i + 1}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (i) {
              if (i != null) onChanged(i);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(6),
          child: Text(
            MaterialLocalizations.of(
              context,
            ).formatShortDate(versions[selected].record.createdAt.toLocal()),
          ),
        ),
        _result(versions[selected].plan),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const LocalizedLabel(
        'Compare saved revisions',
        'مقارنة النسخ المحفوظة',
      ),
    ),
    body: FutureBuilder<List<_Revision>>(
      future: _versions,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Center(
            child: LocalizedLabel(
              'Saved revisions could not be read.',
              'تعذرت قراءة النسخ المحفوظة.',
            ),
          );
        }
        final versions = snapshot.data ?? const <_Revision>[];
        if (versions.length < 2) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: LocalizedLabel(
                'Save at least two versions of this project to compare them.',
                'احفظ نسختين على الأقل من المشروع للمقارنة.',
              ),
            ),
          );
        }
        final anchor = versions.indexWhere(
          (row) => row.record.id == widget.anchor.id,
        );
        final a = _left ?? (anchor < 0 ? 0 : anchor);
        final b = _right ?? (a == 0 ? 1 : 0);
        final names = {
          for (final node in versions[a].plan.nodes) node.name,
          for (final node in versions[b].plan.nodes) node.name,
        }.toList()..sort();
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Text(
              widget.anchor.projectName,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const LocalizedLabel(
              'Saved versions of this project only. Nothing is changed. Port totals count only known catalog hardware and cable assignments. Path results are offline design checks, not live tests.',
              'مقارنة نسخ هذا المشروع المحفوظة دون تغييرها. يشمل عدد المنافذ العتاد المعروف في الدليل والكابلات المعينة فقط. تُفحص المسارات محليًا.',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _endpoint(
                  'Path source',
                  _from,
                  names,
                  (v) => setState(() => _from = v),
                ),
                const SizedBox(width: 8),
                _endpoint(
                  'Path target',
                  _to,
                  names,
                  (v) => setState(() => _to = v),
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _side(
                  'A',
                  a,
                  b,
                  versions,
                  (i) => setState(() {
                    _left = i;
                    _right = b;
                    _from = _to = null;
                  }),
                ),
                _side(
                  'B',
                  b,
                  a,
                  versions,
                  (i) => setState(() {
                    _left = a;
                    _right = i;
                    _from = _to = null;
                  }),
                ),
              ],
            ),
            if (_from != null && _to != null && _from != _to)
              ModeledFlowResult(
                result: ModeledFlowComparison.run(
                  versions[a].plan,
                  versions[b].plan,
                  _from!,
                  _to!,
                ),
              ),
            const SizedBox(height: 16),
            SavedPlanFieldsPanel(
              key: ValueKey(
                'field-diff-${versions[a].record.id}-${versions[b].record.id}',
              ),
              before: versions[a].plan,
              after: versions[b].plan,
            ),
          ],
        );
      },
    ),
  );
}
