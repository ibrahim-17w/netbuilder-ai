import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/scoped_port_preview.dart';

class ScopedPortScreen extends StatefulWidget {
  const ScopedPortScreen({super.key, required this.plan});
  final NetworkIntent plan;
  @override
  State<ScopedPortScreen> createState() => _State();
}

class _State extends State<ScopedPortScreen> {
  String? scope;
  String description = '';
  ScopedPortPreview? preview;
  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final sites = {
      for (final n in plan.nodes)
        if (n.siteId?.isNotEmpty == true) n.siteId!,
    }.toList()..sort();
    final vlans = {
      for (final p in plan.interfaces)
        if (p.mode == 'access' && p.accessVlan != null) p.accessVlan!,
    }.toList()..sort();
    final delta = preview;
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedLabel(
          'Bulk label access ports',
          'تسمية منافذ الوصول دفعة واحدة',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const LocalizedLabel(
            'Edit descriptions in this local plan only. Only explicitly configured access ports are included. Trunks are excluded. One Undo reverses the entire batch.',
            'عدّل الأوصاف في المخطط المحلي فقط. يشمل ذلك منافذ الوصول المهيأة صراحةً ويستثني المنافذ الجذعية. تراجع مرة واحدة لعكس الدفعة كاملة.',
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: scope,
            decoration: const InputDecoration(
              label: LocalizedLabel('Department or VLAN', 'القسم أو VLAN'),
            ),
            items: [
              for (final s in sites)
                DropdownMenuItem(
                  value: 's:$s',
                  child: LocalizedLabel.message(
                    'Department: {0}',
                    'القسم — {0}',
                    ['$s'],
                  ),
                ),
              for (final v in vlans)
                DropdownMenuItem(
                  value: 'v:$v',
                  child: LocalizedLabel.message(
                    'Access VLAN {0}',
                    'شبكة الوصول VLAN {0}',
                    ['$v'],
                  ),
                ),
            ],
            onChanged: (v) => setState(() {
              scope = v;
              preview = null;
            }),
          ),
          TextField(
            maxLength: 64,
            decoration: const InputDecoration(
              label: LocalizedLabel(
                'New port description',
                'الوصف الجديد للمنفذ',
              ),
            ),
            onChanged: (v) => setState(() {
              description = v;
              preview = null;
            }),
          ),
          OutlinedButton(
            onPressed:
                scope == null ||
                    description.trim().isEmpty ||
                    RegExp(r'[\x00-\x1f\x7f]').hasMatch(description)
                ? null
                : () => setState(() {
                    final s = scope!;
                    preview = ScopedPortPreview.preview(
                      plan,
                      site: s.startsWith('s:') ? s.substring(2) : null,
                      vlan: s.startsWith('v:')
                          ? int.parse(s.substring(2))
                          : null,
                      description: description,
                    );
                  }),
            child: const LocalizedLabel('Preview changes', 'معاينة التغييرات'),
          ),
          if (delta != null) ...[
            LocalizedLabel.message(
              '{0} access ports would change',
              'عدد منافذ الوصول التي ستتغير {0}',
              ['${delta.rows.length}'],
            ),
            for (final i in delta.rows)
              ListTile(
                title: Text(
                  '${plan.interfaces[i].device} · ${plan.interfaces[i].iface}',
                ),
                subtitle: Text(
                  '${plan.interfaces[i].description ?? "(no label)"} → ${delta.description}',
                ),
              ),
            FilledButton(
              onPressed: delta.rows.isEmpty
                  ? null
                  : () => Navigator.pop(context, delta.apply()),
              child: const LocalizedLabel(
                'Apply to local plan',
                'تطبيق على المخطط المحلي',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
