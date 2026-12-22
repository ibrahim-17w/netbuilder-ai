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
        title: const Text('Filter topology'),
        content: SizedBox(
          width: 400,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Uses explicit site and VLAN settings only. Unspecified devices are not inferred as members.',
              ),
              DropdownButtonFormField<String>(
                initialValue: index.sites.contains(site) ? site : '',
                decoration: const InputDecoration(labelText: 'Site'),
                isExpanded: true,
                items: [
                  const DropdownMenuItem(value: '', child: Text('All sites')),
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
                  const DropdownMenuItem(value: 0, child: Text('All VLANs')),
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
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, (site: null, vlan: null)),
            child: const Text('Clear filters'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, (site: site, vlan: vlan)),
            child: const Text('Apply filters'),
          ),
        ],
      ),
    ),
  );
}
