import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/topology_editor_batch.dart';
import '../services/local_plan_preflight.dart';

typedef ClashAction = ({ClashPort target, bool edit});

Future<AddWireOption?> chooseAddWire(BuildContext context, AddWireDraft draft) {
  var selected = draft.options.firstOrNull;
  return showDialog<AddWireOption>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) => AlertDialog(
        scrollable: true,
        title: const LocalizedLabel(
          'Review Add & Wire',
          'مراجعة الإضافة والتوصيل',
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LocalizedLabel.message(
                'Add {0} ({1}) and one cable to the local plan. No addresses are assigned.',
                'إضافة {0} ({1}) وكابل واحد إلى المخطط المحلي دون تخصيص عناوين.',
                ['${draft.node.name}', '${draft.node.model}'],
              ),
              const SizedBox(height: 10),
              if (selected == null)
                const LocalizedLabel(
                  'No free, confirmed compatible port pair. No device will be added.',
                  'لا يوجد زوج منافذ متاح ومؤكد التوافق. لن يُضاف جهاز.',
                )
              else ...[
                DropdownButtonFormField<AddWireOption>(
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    label: LocalizedLabel(
                      'Compatible port pair',
                      'زوج منافذ متوافق',
                    ),
                  ),
                  items: [
                    for (final option in draft.options)
                      DropdownMenuItem(
                        value: option,
                        child: Text(
                          '${option.link.aIf} to ${option.link.bIf} · ${option.label}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => refresh(() => selected = v),
                ),
                LocalizedLabel.message(
                  'Preview: {0} {1} → {2} {3}',
                  'معاينة {0} {1} → {2} {3}',
                  [
                    '${selected!.link.a}',
                    '${selected!.link.aIf}',
                    '${selected!.link.b}',
                    '${selected!.link.bIf}',
                  ],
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
            onPressed: selected == null
                ? null
                : () => Navigator.pop(context, selected),
            child: const LocalizedLabel(
              'Add device and wire',
              'إضافة جهاز وتوصيله',
            ),
          ),
        ],
      ),
    ),
  );
}

Future<ClashAction?> chooseAddressClash(
  BuildContext context,
  NetworkIntent plan,
) {
  final clashes = listAddressClashes(plan);
  return showDialog<ClashAction>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const LocalizedLabel('Address clashes', 'تعارض العناوين'),
      content: SizedBox(
        width: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LocalizedLabel(
              'Repeated interface addresses in this local plan. Intentionally isolated sites can reuse addresses; nothing changes without your review.',
              'توجد عناوين واجهات متكررة في المخطط. قد تتشارك المواقع المعزولة عمدًا العناوين. لن يتغير شيء قبل المراجعة.',
            ),
            if (clashes.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LocalizedLabel(
                  'No repeated interface addresses found.',
                  'لم تُكتشف عناوين واجهات مكررة.',
                ),
              ),
            for (final clash in clashes) ...[
              const Divider(),
              Text(
                clash.address,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final port in clash.ports)
                ListTile(
                  title: Text('${port.row.node} ${port.row.iface}'),
                  subtitle: Text(
                    port.ipv6 ? (port.row.ip6Cidr ?? '') : port.row.ipCidr,
                  ),
                  onTap: () =>
                      Navigator.pop(context, (target: port, edit: false)),
                  trailing: IconButton(
                    tooltip:
                        'Edit address on ${port.row.node} ${port.row.iface}',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () =>
                        Navigator.pop(context, (target: port, edit: true)),
                  ),
                ),
            ],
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

class BulkAccessVlanDialog extends StatefulWidget {
  const BulkAccessVlanDialog({
    required this.plan,
    required this.selectedDevices,
    super.key,
  });
  final NetworkIntent plan;
  final Set<String> selectedDevices;

  @override
  State<BulkAccessVlanDialog> createState() => _BulkAccessVlanDialogState();
}

class _BulkAccessVlanDialogState extends State<BulkAccessVlanDialog> {
  final _chosen = <VlanTarget>{};
  int? _vlan;
  AccessVlanReview? _review;

  @override
  Widget build(BuildContext context) {
    final vlanIds =
        widget.plan.vlans.where((id) => id >= 1 && id <= 4094).toSet().toList()
          ..sort();
    final rows = widget.plan.interfaces
        .where(
          (r) =>
              widget.selectedDevices.isEmpty ||
              widget.selectedDevices.contains(r.device),
        )
        .toList();
    return AlertDialog(
      scrollable: true,
      title: const LocalizedLabel(
        'Bulk access VLAN',
        'تعيين VLAN لمجموعة منافذ وصول',
      ),
      content: SizedBox(
        width: 465,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LocalizedLabel(
              'Only explicitly configured access ports can change. Selecting a trunk, routed or unconfirmed port blocks the whole batch.',
              'يمكن تعديل منافذ الوصول المهيأة صراحةً فقط. اختيار منفذ جذعي أو موجّه أو غير مؤكد يوقف الدفعة كلها.',
            ),
            if (rows.isEmpty)
              const LocalizedLabel(
                'No configured interfaces match the selection.',
                'لا توجد واجهات معدّة تطابق التحديد.',
              ),
            DropdownButtonFormField<int>(
              initialValue: _vlan,
              decoration: const InputDecoration(
                label: LocalizedLabel('Destination VLAN', 'شبكة VLAN الوجهة'),
              ),
              items: [
                for (final v in vlanIds)
                  DropdownMenuItem(value: v, child: Text('VLAN $v')),
              ],
              onChanged: (v) => setState(() {
                _vlan = v;
                _review = null;
              }),
            ),
            SizedBox(
              height: 180,
              child: ListView(
                children: [
                  for (final row in rows)
                    CheckboxListTile(
                      title: Text('${row.device} ${row.iface}'),
                      subtitle: Text(row.mode ?? 'Unconfirmed mode'),
                      value: _chosen.contains((
                        device: row.device,
                        port: row.iface,
                      )),
                      onChanged: (selected) => setState(() {
                        final port = (device: row.device, port: row.iface);
                        if (selected ?? false) {
                          _chosen.add(port);
                        } else {
                          _chosen.remove(port);
                        }
                        _review = null;
                      }),
                    ),
                ],
              ),
            ),
            if (_vlan != null)
              for (final reserve in PlanReservation.of(widget.plan))
                if (PlanReservation('vlan', '$_vlan', '').overlaps(reserve))
                  LocalizedLabel.message(
                    'VLAN {0} is in planned reserve {1} ({2}).',
                    'شبكة VLAN {0} ضمن الحجز المخطط {1} ({2}).',
                    ['$_vlan', '${reserve.range}', '${reserve.label}'],
                  ),
            if (_review != null) ...[
              if (_review!.errors.isNotEmpty) ...[
                const LocalizedLabel('Batch blocked', 'تعذر تطبيق الدفعة'),
                for (final error in _review!.errors) Text(error),
              ] else ...[
                LocalizedLabel.message(
                  '{0} access ports to change',
                  'عدد منافذ الوصول المراد تغييرها {0}',
                  ['${_review!.changes.length}'],
                ),
                for (final line in _review!.changes) Text(line),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const LocalizedLabel('Cancel', 'إلغاء'),
        ),
        OutlinedButton(
          onPressed: _vlan == null || _chosen.isEmpty
              ? null
              : () => setState(
                  () => _review = AccessVlanReview.inspect(
                    widget.plan,
                    _chosen,
                    _vlan,
                  ),
                ),
          child: const LocalizedLabel(
            'Preview VLAN changes',
            'معاينة تغييرات VLAN',
          ),
        ),
        FilledButton(
          onPressed: _review?.plan == null
              ? null
              : () => Navigator.pop(context, _review!.plan),
          child: const LocalizedLabel(
            'Apply VLAN changes',
            'تطبيق تغييرات VLAN',
          ),
        ),
      ],
    );
  }
}
