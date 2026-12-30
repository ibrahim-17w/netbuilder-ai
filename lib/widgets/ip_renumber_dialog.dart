import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/ip_renumber_review.dart';

class IpRenumberDialog extends StatefulWidget {
  const IpRenumberDialog({
    required this.plan,
    this.initial,
    this.ipv6 = false,
    super.key,
  });
  final NetworkIntent plan;
  final InterfaceAddr? initial;
  final bool ipv6;

  @override
  State<IpRenumberDialog> createState() => _IpRenumberDialogState();
}

class _IpRenumberDialogState extends State<IpRenumberDialog> {
  final _cidr = TextEditingController();
  InterfaceAddr? _source;
  var _ipv6 = false;
  IpRenumberReview? _review;

  @override
  void initState() {
    super.initState();
    _source = widget.initial;
    _ipv6 = widget.ipv6;
  }

  @override
  void dispose() {
    _cidr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const LocalizedLabel(
      'IP renumber preview',
      'معاينة إعادة ترقيم عناوين IP',
    ),
    scrollable: true,
    content: SizedBox(
      width: 470,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LocalizedLabel(
            'Changes one interface in the local design only. Stored references are not edited automatically; unmodeled references cannot be checked. No commands are sent.',
            'يغيّر واجهة واحدة في التصميم المحلي. لا تُعدّل المراجع تلقائيًا ولا يمكن فحص المراجع خارج النموذج. لن تُرسل أوامر.',
          ),
          DropdownButtonFormField<InterfaceAddr>(
            initialValue: widget.initial,
            isExpanded: true,
            decoration: const InputDecoration(
              label: LocalizedLabel('Interface', 'الواجهة'),
            ),
            items: [
              for (final row in widget.plan.addressing)
                DropdownMenuItem(
                  value: row,
                  child: Text('${row.node} ${row.iface}'),
                ),
            ],
            onChanged: widget.initial != null
                ? null
                : (row) => setState(() {
                    _source = row;
                    _review = null;
                  }),
          ),
          SwitchListTile(
            title: const Text('IPv6'),
            value: _ipv6,
            onChanged: widget.initial != null
                ? null
                : (value) => setState(() {
                    _ipv6 = value;
                    _review = null;
                  }),
          ),
          if (_source != null)
            LocalizedLabel.message('Current: {0}', 'الحالي — {0}', [
              '${(_ipv6 ? _source!.ip6Cidr : _source!.ipCidr) ?? 'unassigned'}',
            ]),
          TextField(
            controller: _cidr,
            decoration: const InputDecoration(
              label: LocalizedLabel(
                'New address/prefix',
                'العنوان والبادئة الجديدان',
              ),
            ),
            onChanged: (_) => setState(() => _review = null),
          ),
          if (_review != null) ...[
            for (final error in _review!.result.errors) Text(error),
            for (final row in _review!.result.changes) Text(row),
            if (_review!.result.plan != null) ...[
              const LocalizedLabel(
                'Review separately (unchanged):',
                'راجع هذه العناصر بشكل مستقل دون تعديل',
              ),
              if (_review!.evidence.isEmpty)
                const LocalizedLabel(
                  'No explicit references found.',
                  'لم يُعثر على مراجع صريحة.',
                ),
              for (final hit in _review!.evidence) Text(hit),
            ] else if (_review!.result.errors.isEmpty)
              const LocalizedLabel(
                'Nothing to change.',
                'لا يوجد ما يلزم تغييره.',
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
      OutlinedButton(
        onPressed: _source == null
            ? null
            : () => setState(
                () => _review = IpRenumberReview.inspect(
                  widget.plan,
                  _source!,
                  _cidr.text,
                  ipv6: _ipv6,
                ),
              ),
        child: const LocalizedLabel(
          'Review renumbering',
          'مراجعة إعادة الترقيم',
        ),
      ),
      FilledButton(
        onPressed: _review?.result.plan == null
            ? null
            : () => Navigator.pop(context, _review!.result.plan),
        child: const LocalizedLabel(
          'Apply interface change',
          'تطبيق تغيير الواجهة',
        ),
      ),
    ],
  );
}
