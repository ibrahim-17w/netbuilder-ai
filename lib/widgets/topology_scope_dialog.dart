import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/topology_scope.dart';

Future<TopologyScope?> chooseTopologyScope(
  BuildContext context,
  NetworkIntent plan,
  TopologyScope scope,
) {
  final index = TopologyScopeIndex(plan);
  var site = scope.site;
  var vlan = scope.vlan;
  return showDialog<TopologyScope>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, refresh) => AlertDialog(
        scrollable: true,
        title: const LocalizedLabel('Filter topology', 'تصفية مخطط الشبكة'),
        content: SizedBox(
          width: 400,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const LocalizedLabel(
                'Uses explicit site and VLAN settings only. Unspecified devices are not inferred as members.',
                'تُستخدم إعدادات الموقع وVLAN الصريحة فقط دون افتراض انتماء أجهزة أخرى.',
              ),
              DropdownButtonFormField<String>(
                initialValue: index.sites.contains(site) ? site : '',
                decoration: const InputDecoration(
                  label: LocalizedLabel('Site', 'الموقع'),
                ),
                isExpanded: true,
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: LocalizedLabel('All sites', 'كل المواقع'),
                  ),
                  for (final item in index.sites)
                    DropdownMenuItem(value: item, child: Text(item)),
                ],
                onChanged: (value) =>
                    refresh(() => site = value == '' ? null : value),
              ),
              DropdownButtonFormField<int>(
                initialValue: index.vlans.contains(vlan) ? vlan : 0,
                decoration: const InputDecoration(labelText: 'VLAN'),
                isExpanded: true,
                items: [
                  const DropdownMenuItem(
                    value: 0,
                    child: LocalizedLabel('All VLANs', 'كل شبكات VLAN'),
                  ),
                  for (final item in index.vlans)
                    DropdownMenuItem(value: item, child: Text('VLAN $item')),
                ],
                onChanged: (value) =>
                    refresh(() => vlan = value == 0 ? null : value),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, (site: null, vlan: null)),
            child: const LocalizedLabel('Clear filters', 'مسح عوامل التصفية'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, (site: site, vlan: vlan)),
            child: const LocalizedLabel('Apply filters', 'تطبيق عوامل التصفية'),
          ),
        ],
      ),
    ),
  );
}
