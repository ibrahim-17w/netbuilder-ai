import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/modeled_check_details.dart';
import '../services/modeled_route_decision.dart';
import '../services/project_checks.dart';

class NamedProjectCheckDialog extends StatefulWidget {
  const NamedProjectCheckDialog({super.key, required this.plan});
  final NetworkIntent plan;

  @override
  State<NamedProjectCheckDialog> createState() =>
      _NamedProjectCheckDialogState();
}

class _NamedProjectCheckDialogState extends State<NamedProjectCheckDialog> {
  String kind = modeledAdminCheck;
  String name = '', address = '';
  String? node, port;
  bool allow = true;
  bool explain = false;
  bool get route => kind == modeledRouteCheck;

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final devices = plan.nodes
        .where(
          (n) =>
              plan.nodes.where((x) => x.name == n.name).length == 1 &&
              (!route || {'router', 'firewall'}.contains(n.type)),
        )
        .map((n) => n.name)
        .toList();
    final options = node == null
        ? <String>[]
        : ModeledCheckDetails.ports(plan, node!);
    final ready =
        name.trim().isNotEmpty &&
        node != null &&
        port != null &&
        (!route || ModeledCheckDetails.validSubject(kind, address));
    return AlertDialog(
      title: const Text('Add named offline check'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Saved design only. These checks do not run in Packet Tracer.',
              ),
              TextField(
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Check name'),
                onChanged: (value) => setState(() => name = value),
              ),
              DropdownButtonFormField<String>(
                initialValue: kind,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Check type'),
                items: const [
                  DropdownMenuItem(
                    value: modeledAdminCheck,
                    child: Text('Interface administrative setting'),
                  ),
                  DropdownMenuItem(
                    value: modeledRouteCheck,
                    child: Text('IPv4 route egress'),
                  ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    kind = value;
                    node = null;
                    port = null;
                    explain = false;
                  });
                },
              ),
              DropdownButtonFormField<String>(
                key: ValueKey(kind),
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: route ? 'Routing device' : 'Device',
                ),
                items: [
                  for (final item in devices)
                    DropdownMenuItem(value: item, child: Text(item)),
                ],
                onChanged: (value) => setState(() {
                  node = value;
                  port = null;
                  explain = false;
                }),
              ),
              if (route)
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'IPv4 destination',
                  ),
                  maxLength: 15,
                  onChanged: (value) => setState(() {
                    address = value;
                    explain = false;
                  }),
                ),
              DropdownButtonFormField<String>(
                key: ValueKey((kind, node)),
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: route ? 'Expected egress interface' : 'Interface',
                ),
                items: [
                  for (final item in options)
                    DropdownMenuItem(value: item, child: Text(item)),
                ],
                onChanged: options.isEmpty
                    ? null
                    : (value) => setState(() {
                        port = value;
                      }),
              ),
              if (!route)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    allow
                        ? 'Expect explicitly enabled'
                        : 'Expect explicitly shut down',
                  ),
                  value: allow,
                  onChanged: (value) => setState(() => allow = value),
                ),
              if (route)
                TextButton(
                  onPressed:
                      node != null &&
                          ModeledCheckDetails.validSubject(kind, address)
                      ? () => setState(() => explain = true)
                      : null,
                  child: const Text('Explain route selection'),
                ),
              if (route && explain && node != null)
                Text(
                  ModeledRouteDecision.explain(
                    plan,
                    node!,
                    address,
                  ).explanation,
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: ready
              ? () => Navigator.pop(
                  context,
                  ProjectChecks.createNamed(
                    plan,
                    name: name,
                    kind: kind,
                    device: node!,
                    subject: route ? address : port!,
                    expectedPort: route ? port! : '',
                    allow: allow,
                  ),
                )
              : null,
          child: const Text('Save named check'),
        ),
      ],
    );
  }
}
