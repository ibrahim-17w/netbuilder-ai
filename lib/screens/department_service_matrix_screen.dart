import '../l10n/localized_label.dart';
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
      appBar: AppBar(
        title: const LocalizedLabel(
          'Department service matrix',
          'مصفوفة خدمات الأقسام',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          LocalizedLabel.message(
            'Saved design revision {0}',
            'نسخة التصميم المحفوظة {0}',
            ['${widget.plan.revision}'],
          ),
          const LocalizedLabel(
            'Departments use explicit site ownership. ICMP path estimates, saved service configuration, and live operation are separate. Nothing is sent to the network.',
            'تتبع الأقسام للمواقع المحددة صراحةً. تقديرات مسارات ICMP وإعدادات الخدمات المحفوظة والتشغيل الفعلي نتائج مستقلة. لا تُرسل بيانات إلى الشبكة.',
          ),
          if (servers.isEmpty)
            const LocalizedLabel(
              'No uniquely named server in this plan.',
              'لا يوجد خادم باسم فريد في هذا المخطط.',
            )
          else
            DropdownButtonFormField<String>(
              isExpanded: true,
              decoration: const InputDecoration(
                label: LocalizedLabel(
                  'Server to review',
                  'الخادم المراد مراجعته',
                ),
              ),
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
            LocalizedLabel.message(
              'Saved service configuration for {0}',
              'إعدادات الخدمات المحفوظة للجهاز {0}',
              ['${server.name}'],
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
            const LocalizedLabel(
              'Runtime unverified: no DHCP lease, DNS response, HTTP response, or actual ping was tested.',
              'لم يُتحقق من التشغيل الفعلي أو تأجير DHCP أو استجابة DNS أو HTTP أو اختبار الاتصال الفعلي.',
            ),
            if (rows.isEmpty)
              const LocalizedLabel(
                'No modeled client devices to review.',
                'لا توجد أجهزة عميلة في النموذج للمراجعة.',
              ),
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
                        title: LocalizedLabel(
                          'Additional names not listed.',
                          'توجد أسماء إضافية غير مدرجة.',
                        ),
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
    appBar: AppBar(
      title: const LocalizedLabel('Teacher rubric', 'معايير تقييم المدرّس'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        LocalizedLabel.message(
          'Evaluated saved revision {0}',
          'تقييم النسخة المحفوظة {0}',
          ['${rubric.revision}'],
        ),
        const LocalizedLabel(
          'This is a design rubric, not a live grade. Each saved expectation is evaluated separately. An unknown result does not earn a match.',
          'يقيّم هذا المعيار التصميم فقط. يُفحص كل توقع محفوظ على حدة، ولا تُحتسب النتيجة المجهولة كتطابق.',
        ),
        if (rubric.rows.isEmpty)
          const LocalizedLabel(
            'Add saved project checks before reviewing this rubric.',
            'أضف فحوصًا محفوظة للمشروع قبل مراجعة معايير التقييم.',
          ),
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
