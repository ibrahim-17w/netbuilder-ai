import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/department_service_matrix.dart';
import '../services/offline_project_checks.dart';
import '../services/project_checks.dart';

class DepartmentServiceMatrixScreen extends StatefulWidget {
  const DepartmentServiceMatrixScreen({super.key, required this.plan});
  final NetworkIntent plan;

  @override
  State<DepartmentServiceMatrixScreen> createState() => _MatrixState();
}

class _MatrixState extends State<DepartmentServiceMatrixScreen> {
  late final servers = [
    for (final n in widget.plan.nodes)
      if (n.type == 'server' &&
          widget.plan.nodes.where((d) => d.name == n.name).length == 1)
        n,
  ];
  String? target;
  List<DepartmentServiceRow> rows = const [];

  @override
  Widget build(BuildContext context) {
    final server = servers.where((n) => n.name == target).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Department service matrix')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Saved design revision ${widget.plan.revision}'),
          const Text(
            'Departments use explicit site ownership. ICMP path estimates, saved service configuration, and live operation are separate. Nothing is sent to the network.',
          ),
          if (servers.isEmpty)
            const Text('No uniquely named server in this plan.')
          else
            DropdownButtonFormField<String>(
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Server to review'),
              items: [
                for (final n in servers)
                  DropdownMenuItem(value: n.name, child: Text(n.name)),
              ],
              onChanged: (value) => setState(() {
                target = value;
                rows = value == null
                    ? const []
                    : DepartmentServiceMatrix.inspect(widget.plan, value);
              }),
            ),
          if (server != null) ...[
            Text(
              'Saved service configuration for ${server.name}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final service in ['dhcp', 'dns', 'http'])
              Text(
                '${service.toUpperCase()}: ${(server.serviceRules[service] is Map && (server.serviceRules[service] as Map)['on'] == false)
                    ? 'explicitly disabled'
                    : server.services.contains(service)
                    ? 'declared in plan'
                    : 'not declared in plan'}',
              ),
            const Text(
              'Runtime unverified: no DHCP lease, DNS response, HTTP response, or actual ping was tested.',
            ),
            if (rows.isEmpty)
              const Text('No modeled client devices to review.'),
            for (final row in rows)
              Card(
                child: ExpansionTile(
                  title: Text(row.site ?? 'Unassigned department'),
                  subtitle: Text(
                    '${row.clients.length} clients · ICMP path: ${row.matches} predicted, ${row.blocked} blocked, ${row.unknown} unknown${row.omitted == 0 ? '' : ', ${row.omitted} not evaluated (limit)'}',
                  ),
                  children: [
                    for (final client in row.clients.take(40))
                      ListTile(title: Text(client)),
                    if (row.clients.length > 40)
                      const ListTile(
                        title: Text('Additional names not listed.'),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class LocalTeacherRubricScreen extends StatelessWidget {
  LocalTeacherRubricScreen({
    super.key,
    required NetworkIntent plan,
    required List<ProjectCheck> checks,
  }) : rubric = reviewLocalRubric(plan, checks);

  final LocalRubric rubric;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Teacher rubric')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Evaluated saved revision ${rubric.revision}'),
        const Text(
          'This is a design rubric, not a live grade. Each saved expectation is evaluated separately. An unknown result does not earn a match.',
        ),
        if (rubric.rows.isEmpty)
          const Text('Add saved project checks before reviewing this rubric.'),
        for (final row in rubric.rows)
          Card(
            child: ListTile(
              title: Text(row.check.label),
              subtitle: Text(switch (row.outcome) {
                ModeledCheckOutcome.matches => 'Matches saved expectation',
                ModeledCheckOutcome.differs => 'Differs from saved expectation',
                ModeledCheckOutcome.notEvaluated =>
                  'Not evaluated: model evidence is missing or insufficient',
              }),
            ),
          ),
      ],
    ),
  );
}
