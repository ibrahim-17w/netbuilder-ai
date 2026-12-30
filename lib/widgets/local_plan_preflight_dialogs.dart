import '../l10n/localized_label.dart';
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
      title: const LocalizedLabel(
        'Offline hardware preflight',
        'الفحص المحلي المسبق للعتاد',
      ),
      scrollable: true,
      content: SizedBox(
        width: 510,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LocalizedLabel(
              'Checks the modeled catalog, module and cable data, and the app’s offline size limit. It does not inspect any simulator or physical device.',
              'يفحص بيانات الدليل والوحدات والكابلات وحد الحجم المحلي للتطبيق دون فحص محاكي أو جهاز فعلي.',
            ),
            if (findings.isEmpty)
              const ListTile(
                title: LocalizedLabel(
                  'No catalog or cable conflicts found in the checked fields.',
                  'لم تُكتشف تعارضات في الدليل أو الكابلات ضمن الحقول المفحوصة.',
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
          child: const LocalizedLabel('Close', 'إغلاق'),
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
      title: const LocalizedLabel(
        'Reserve IP / VLAN ranges',
        'حجز نطاقات IP وVLAN',
      ),
      content: SizedBox(
        width: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LocalizedLabel(
              'Planning only. Reservations do not change any address, VLAN, command or device.',
              'للتخطيط فقط. لا تغيّر الحجوزات العناوين أو شبكات VLAN أو الأوامر أو الأجهزة.',
            ),
            DropdownButtonFormField<String>(
              initialValue: _kind,
              items: const [
                DropdownMenuItem(
                  value: 'ip',
                  child: LocalizedLabel(
                    'Network CIDR (IPv4 or IPv6)',
                    'نطاق الشبكة بصيغة CIDR لإصدار IPv4 أو IPv6',
                  ),
                ),
                DropdownMenuItem(
                  value: 'vlan',
                  child: LocalizedLabel('VLAN range', 'نطاق VLAN'),
                ),
              ],
              onChanged: (value) => setState(() => _kind = value ?? 'ip'),
            ),
            TextField(
              maxLength: 64,
              decoration: InputDecoration(
                label: LocalizedLabel('Reservation range', 'نطاق الحجز'),
                hintText: _kind == 'ip' ? 'e.g. 192.168.3.0/24' : 'e.g. 20-35',
              ),
              onChanged: (value) => setState(() => _range = value),
            ),
            TextField(
              maxLength: 80,
              decoration: const InputDecoration(
                label: LocalizedLabel('Purpose', 'الغرض'),
              ),
              onChanged: (value) => setState(() => _label = value),
            ),
            if (_range.trim().isNotEmpty && next.bounds == null)
              const LocalizedLabel(
                'Enter a canonical network CIDR or an ascending VLAN range (1–4094).',
                'أدخل نطاق شبكة صالحًا بصيغة CIDR أو نطاق VLAN تصاعديًا بين 1 و4094.',
              ),
            for (final warning in warnings.take(12))
              Text(warning, key: ValueKey('reservation-proposed-$warning')),
            if (warnings.length > 12)
              LocalizedLabel.message(
                '+{0} additional conflicts.',
                'و{0} تعارضات إضافية.',
                ['${warnings.length - 12}'],
              ),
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
          child: const LocalizedLabel('Cancel', 'إلغاء'),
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
          child: const LocalizedLabel('Apply reservations', 'تطبيق الحجوزات'),
        ),
      ],
    );
  }
}
