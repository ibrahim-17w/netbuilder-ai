import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/department_handout.dart';
import '../services/outage_impact.dart';
import 'local_change_impact_views.dart';

DropdownMenuItem<T> _choice<T>(T value, String label) => DropdownMenuItem<T>(
  value: value,
  child: Text(
    label,
    textDirection: TextDirection.ltr,
    overflow: TextOverflow.ellipsis,
  ),
);

class OutageImpactScreen extends StatefulWidget {
  final NetworkIntent plan;
  final bool arabic;
  const OutageImpactScreen({
    super.key,
    required this.plan,
    required this.arabic,
  });
  @override
  State<OutageImpactScreen> createState() => _OutageImpactScreenState();
}

class _OutageImpactScreenState extends State<OutageImpactScreen> {
  late final model = OutageImpact(widget.plan);
  late final choices = model.cases;
  OutageCase? outage;
  String? reference;
  List<OutageRow>? rows;

  String t(String en, String ar) => widget.arabic ? ar : en;
  String title(OutageDifference difference) => switch (difference) {
    OutageDifference.newlyBlocked => t('Newly blocked', 'تعطّل بسبب السيناريو'),
    OutageDifference.stillReachable => t(
      'Still reachable',
      'لا يزال قابلًا للوصول',
    ),
    OutageDifference.alreadyBlocked => t(
      'Already blocked',
      'متعطّل قبل السيناريو',
    ),
    OutageDifference.unknown => t('Not proven', 'غير محسوم'),
  };

  @override
  Widget build(BuildContext context) {
    final selected = outage;
    final destination = reference;
    final result = rows;
    final groups = <String?, List<OutageRow>>{};
    for (final row in result ?? const <OutageRow>[]) {
      groups.putIfAbsent(row.site, () => []).add(row);
    }
    String totals(List<OutageRow> items) => OutageDifference.values
        .map(
          (status) =>
              '${title(status)}: ${items.where((i) => i.result == status).length}',
        )
        .join(' • ');
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          actions: [
            IconButton(
              tooltip: localizedCopy(
                context,
                'Primary and backup uplinks',
                'وصلتا الربط الأساسية والاحتياطية',
              ),
              icon: const Icon(Icons.alt_route),
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => BackupOutageScreen(plan: widget.plan),
                ),
              ),
            ),
          ],
          title: Text(t('Offline outage impact', 'أثر الانقطاع في النموذج')),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                t(
                  'Compare modeled endpoint paths to one reference device before and after masking one switch or uplink. No packets are sent. This never applies or saves changes.',
                  'قارن مسارات الأجهزة إلى جهاز مرجعي قبل استبعاد مبدّل أو وصلة صاعدة واحدة وبعده. لا تُرسل حزم ولا تُحفظ تغييرات.',
                ),
              ),
              if (!model.supported)
                Text(
                  t(
                    'The plan is too large for this local exercise or has duplicate names.',
                    'المخطط أكبر من حدود هذا التمرين أو يحتوي أسماء مكررة.',
                  ),
                )
              else if (choices.isEmpty)
                Text(
                  t(
                    'This plan has no eligible switch or wired uplink.',
                    'لا يوجد مبدّل أو وصلة سلكية صاعدة مناسبة في المخطط.',
                  ),
                )
              else ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<OutageCase>(
                  key: const Key('outage-choice'),
                  isExpanded: true,
                  initialValue: selected,
                  decoration: InputDecoration(
                    labelText: t(
                      'Switch or uplink',
                      'المبدّل أو الوصلة الصاعدة',
                    ),
                  ),
                  items: choices
                      .map((item) => _choice(item, item.label))
                      .toList(),
                  onChanged: (value) => setState(() {
                    outage = value;
                    reference = null;
                    rows = null;
                  }),
                ),
                const SizedBox(height: 12),
                if (selected != null)
                  DropdownButtonFormField<String>(
                    key: ValueKey(('outage-reference', selected)),
                    isExpanded: true,
                    initialValue: destination,
                    decoration: InputDecoration(
                      labelText: t('Reference destination', 'الوجهة المرجعية'),
                    ),
                    items: model
                        .references(selected)
                        .map((name) => _choice(name, name))
                        .toList(),
                    onChanged: (name) => setState(() {
                      reference = name;
                      rows = null;
                    }),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: selected == null || destination == null
                      ? null
                      : () => setState(
                          () => rows = model.evaluate(selected, destination),
                        ),
                  child: Text(t('Compare offline', 'مقارنة دون اتصال')),
                ),
                if (result != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    t('Endpoints by result', 'الأجهزة حسب النتيجة'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(totals(result), key: const Key('outage-totals')),
                  for (final group in groups.entries)
                    ExpansionTile(
                      title: Text(
                        group.key ?? t('Unassigned site', 'موقع غير محدد'),
                      ),
                      subtitle: Text(totals(group.value)),
                      children: [
                        for (final endpoint in group.value)
                          ListTile(
                            title: Text(
                              endpoint.name,
                              textDirection: TextDirection.ltr,
                            ),
                            subtitle: Text(title(endpoint.result)),
                          ),
                      ],
                    ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class DepartmentHandoutScreen extends StatefulWidget {
  final NetworkIntent plan;
  final bool arabic;
  const DepartmentHandoutScreen({
    super.key,
    required this.plan,
    required this.arabic,
  });
  @override
  State<DepartmentHandoutScreen> createState() =>
      _DepartmentHandoutScreenState();
}

class _DepartmentHandoutScreenState extends State<DepartmentHandoutScreen> {
  late final handout = DepartmentHandout(widget.plan);
  String? site;
  String t(String en, String ar) => widget.arabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final selected = site;
    final facts = selected == null ? null : handout.read(selected);
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(t('Department handout', 'ورقة القسم'))),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                t(
                  'Read-only facts for the selected department. Planned values are not live or saved-file verification.',
                  'عرض للقراءة فقط لبيانات القسم المحدد. القيم من المخطط وليست تحققًا حيًا أو من ملف محفوظ.',
                ),
              ),
              const SizedBox(height: 12),
              if (handout.departments.isEmpty)
                Text(
                  t(
                    'No department is explicitly assigned in this plan.',
                    'لا يوجد قسم محدد صراحةً في المخطط.',
                  ),
                )
              else
                DropdownButtonFormField<String>(
                  key: const Key('handout-department'),
                  initialValue: selected,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: t('Department', 'القسم'),
                  ),
                  items: handout.departments
                      .map((name) => _choice(name, name))
                      .toList(),
                  onChanged: (value) => setState(() => site = value),
                ),
              if (facts != null) ...[
                const SizedBox(height: 12),
                Text(
                  t('Endpoint addressing', 'عناوين الأجهزة'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final row in facts.endpoints)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(row.name, textDirection: TextDirection.ltr),
                          if (row.dhcp)
                            Text(
                              t(
                                'DHCP requested in plan; no lease observed.',
                                'يطلب المخطط DHCP؛ لم يُرصد عنوان مؤجّر.',
                              ),
                            )
                          else if (row.addresses.isEmpty)
                            Text(
                              t(
                                'No planned IPv4 address shown.',
                                'لا يظهر عنوان IPv4 في المخطط.',
                              ),
                            )
                          else ...[
                            Text(
                              t(
                                'Planned IPv4 (address rows)',
                                'عنوان IPv4 (من سجلات المخطط)',
                              ),
                            ),
                            Text(
                              row.addresses.join(', '),
                              textDirection: TextDirection.ltr,
                            ),
                            if (row.derivedGateway case final gateway?) ...[
                              Text(
                                t(
                                  'Gateway derived from plan links and IPs',
                                  'البوابة مستنتجة من الوصلات والعناوين',
                                ),
                              ),
                              Text(gateway, textDirection: TextDirection.ltr),
                            ] else
                              Text(
                                t(
                                  'No single planned gateway identified.',
                                  'لم تُحدّد بوابة واحدة من المخطط.',
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  t(
                    'Uplinks (plan cable rows)',
                    'الوصلات الصاعدة (من سجلات المخطط)',
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (facts.uplinks.isEmpty)
                  Text(
                    t(
                      'No scoped uplink shown.',
                      'لا تظهر وصلة صاعدة لهذا القسم.',
                    ),
                  ),
                for (final link in facts.uplinks)
                  Text(link, textDirection: TextDirection.ltr),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
