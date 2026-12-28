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
      appBar: AppBar(title: const Text('Bulk label access ports')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Edit descriptions in this local plan only. Only explicitly configured access ports are included. Trunks are excluded. One Undo reverses the entire batch.',
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: scope,
            decoration: const InputDecoration(labelText: 'Department or VLAN'),
            items: [
              for (final s in sites)
                DropdownMenuItem(value: 's:$s', child: Text('Department: $s')),
              for (final v in vlans)
                DropdownMenuItem(value: 'v:$v', child: Text('Access VLAN $v')),
            ],
            onChanged: (v) => setState(() {
              scope = v;
              preview = null;
            }),
          ),
          TextField(
            maxLength: 64,
            decoration: const InputDecoration(
              labelText: 'New port description',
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
            child: const Text('Preview changes'),
          ),
          if (delta != null) ...[
            Text('${delta.rows.length} access ports would change'),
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
              child: const Text('Apply to local plan'),
            ),
          ],
        ],
      ),
    );
  }
}
