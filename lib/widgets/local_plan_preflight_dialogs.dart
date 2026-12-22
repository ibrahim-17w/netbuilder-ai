import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/local_plan_preflight.dart';

Future<HardwareTarget?> showLocalHardwarePreflight(
  BuildContext context,
  NetworkIntent plan,
) {
  final findings = localHardwarePreflight(plan);
  return showDialog<HardwareTarget>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Offline hardware preflight'),
      scrollable: true,
      content: SizedBox(
        width: 510,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Checks the modeled catalog, module and cable data, and the app’s offline size limit. It does not inspect any simulator or physical device.',
            ),
            if (findings.isEmpty)
              const ListTile(
                title: Text(
                  'No catalog or cable conflicts found in the checked fields.',
                ),
              ),
            for (final finding in findings)
              ListTile(
                subtitle: finding.target == null
                    ? null
                    : Text(
                        finding.target!.port == null
                            ? 'Inspect ${finding.target!.device}'
                            : 'Inspect ${finding.target!.device} ${finding.target!.port}',
                      ),
                title: Text(finding.message),
                trailing: finding.target == null
                    ? null
                    : const Icon(Icons.chevron_right),
                onTap: finding.target == null
                    ? null
                    : () => Navigator.pop(context, finding.target),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

class ReservationPlanner extends StatefulWidget {
  const ReservationPlanner({required this.plan, super.key});
  final NetworkIntent plan;
  @override
  State<ReservationPlanner> createState() => _ReservationPlannerState();
}

class _ReservationPlannerState extends State<ReservationPlanner> {
  late final _rows = PlanReservation.of(widget.plan);
  var _kind = 'ip', _range = '', _label = '';
  var _dirty = false;
  @override
  Widget build(BuildContext context) {
    final next = PlanReservation(_kind, _range.trim(), _label.trim());
    final warnings = next.warnings(widget.plan, _rows);
    final good =
        next.bounds != null &&
        next.label.isNotEmpty &&
        next.label.length <= 80 &&
        _rows.length < 50;
    return AlertDialog(
      scrollable: true,
      title: const Text('Reserve IP / VLAN ranges'),
      content: SizedBox(
        width: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Planning only. Reservations do not change any address, VLAN, command or device.',
            ),
            DropdownButtonFormField<String>(
              initialValue: _kind,
              items: const [
                DropdownMenuItem(
                  value: 'ip',
                  child: Text('Network CIDR (IPv4 or IPv6)'),
                ),
                DropdownMenuItem(value: 'vlan', child: Text('VLAN range')),
              ],
              onChanged: (value) => setState(() => _kind = value ?? 'ip'),
            ),
            TextField(
              maxLength: 64,
              decoration: InputDecoration(
                labelText: 'Reservation range',
                hintText: _kind == 'ip' ? 'e.g. 192.168.3.0/24' : 'e.g. 20-35',
              ),
              onChanged: (value) => setState(() => _range = value),
            ),
            TextField(
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Purpose'),
              onChanged: (value) => setState(() => _label = value),
            ),
            if (_range.trim().isNotEmpty && next.bounds == null)
              const Text(
                'Enter a canonical network CIDR or an ascending VLAN range (1–4094).',
              ),
            for (final warning in warnings.take(12))
              Text(warning, key: ValueKey('reservation-proposed-$warning')),
            if (warnings.length > 12)
              Text('+${warnings.length - 12} additional conflicts.'),
            TextButton(
              onPressed: good
                  ? () => setState(() {
                      if (!_rows.any((r) => r.encode() == next.encode())) {
                        _rows.add(next);
                        _dirty = true;
                      }
                    })
                  : null,
              child: Text(
                warnings.isEmpty ? 'Add reservation' : 'Add with warnings',
              ),
            ),
            const Divider(),
            for (final row in _rows) ...[
              ListTile(
                title: Text('${row.range} · ${row.label}'),
                trailing: IconButton(
                  tooltip: 'Remove ${row.range}',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() {
                    _rows.remove(row);
                    _dirty = true;
                  }),
                ),
              ),
              for (final warning in row.warnings(widget.plan, _rows).take(8))
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Text(warning),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: !_dirty
              ? null
              : () => Navigator.pop(
                  context,
                  widget.plan.copyWith(
                    notes: [
                      for (final raw in widget.plan.notes)
                        if (PlanReservation.decode(raw) == null) raw,
                      for (final row in _rows) row.encode(),
                    ],
                  ),
                ),
          child: const Text('Apply reservations'),
        ),
      ],
    );
  }
}
