import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/local_change_impact.dart';
import '../services/network_tools.dart';
import '../services/offline_project_checks.dart';
import '../services/outage_impact.dart';

Future<bool> showLocalChangeImpact(
  BuildContext context,
  LocalEditImpact report,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const LocalizedLabel('Review edit impact', 'مراجعة أثر التعديل'),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const LocalizedLabel(
              'Compare the draft with the saved plan. This review does not change devices or run live checks.',
              'قارن المسودة بالمخطط المحفوظ. لا تعدّل المراجعة الأجهزة ولا تشغّل فحوصًا مباشرة.',
            ),
            _list(
              'Clients with changed plan inputs',
              report.changedClients,
              'Confirm address, mask, gateway and VLAN.',
            ),
            _list(
              'Other clients to recheck',
              report.reconsiderClients,
              'Connectivity impact is possible, not demonstrated.',
            ),
            _list(
              'Changed generated DHCP',
              report.changedDhcp,
              'Review pool ranges, gateway and excluded addresses.',
            ),
            _list(
              'Changed routing configuration',
              report.changedRoutes,
              'Inspect forward and return routes.',
            ),
            _list(
              'Checks whose evidence will become stale',
              report.checksToRepeat,
              'Rerun from Project Checks after saving.',
            ),
            if (report.modeledChecks.isNotEmpty) _ModeledCheckPreview(report),
            if (!report.detailedEndpointComparison)
              const LocalizedLabel(
                'For large plans, the review compares saved input rows rather than recalculating every client’s generated IP configuration.',
                'في المخططات الكبيرة تُقارن صفوف الإدخال المحفوظة دون إعادة حساب إعدادات IP لكل عميل.',
              ),
            if (!report.checksAvailable)
              const LocalizedLabel(
                'Saved check evidence was not available for this project.',
                'لم تتوفر أدلة الفحوص المحفوظة لهذا المشروع.',
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const LocalizedLabel('Keep editing', 'متابعة التعديل'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const LocalizedLabel('Continue to save', 'متابعة الحفظ'),
          ),
        ],
      ),
    ) ??
    false;
Widget _list(String title, List<String> rows, String next) {
  if (rows.isEmpty) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$title (${rows.length})',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        Text(rows.take(8).join(', ')),
        if (rows.length > 8)
          LocalizedLabel.message('… and {0} more', '… و{0} إضافية', [
            '${rows.length - 8}',
          ]),
        Text(next),
      ],
    ),
  );
}

class _ModeledCheckPreview extends StatelessWidget {
  const _ModeledCheckPreview(this.report);

  final LocalEditImpact report;

  String _outcome(ModeledCheckOutcome outcome) => switch (outcome) {
    ModeledCheckOutcome.matches => 'Matches expectation',
    ModeledCheckOutcome.differs => 'Differs from expectation',
    ModeledCheckOutcome.notEvaluated => 'Unknown',
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LocalizedLabel(
            'Saved project check expectations',
            'التوقعات المحفوظة لفحوص المشروع',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const LocalizedLabel(
            'Offline model only: no packets were sent and no live service was verified. A modeled block does not establish that the intended isolation policy works.',
            'محاكاة محلية فقط دون إرسال حزم أو التحقق من خدمة فعلية. لا يثبت الحظر المحاكى نجاح سياسة العزل المقصودة.',
          ),
          for (final (change, title) in [
            (LocalCheckChange.changed, 'Changed'),
            (LocalCheckChange.unknown, 'Unknown'),
            (LocalCheckChange.unchanged, 'Unchanged'),
          ])
            _group(change, title),
          if (report.undisplayedChecks > 0)
            LocalizedLabel.message(
              '{0} additional checks were not previewed.',
              'لم تُعرض معاينة {0} فحوص إضافية.',
              ['${report.undisplayedChecks}'],
            ),
        ],
      ),
    );
  }

  Widget _group(LocalCheckChange change, String title) {
    final checks = report.modeledChecks
        .where((row) => row.change == change)
        .toList();
    if (checks.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$title (${checks.length})',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          for (final check in checks.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${check.label}\nSaved: ${_outcome(check.saved)} · Draft: ${_outcome(check.draft)}'
                '${check.note == null ? '' : '\n${check.note}'}',
              ),
            ),
          if (checks.length > 4)
            LocalizedLabel.message('And {0} more.', 'و{0} إضافية.', [
              '${checks.length - 4}',
            ]),
        ],
      ),
    );
  }
}

class CidrMapScreen extends StatefulWidget {
  const CidrMapScreen({super.key, required this.plan});
  final NetworkIntent plan;
  @override
  State<CidrMapScreen> createState() => _CidrMapState();
}

class _CidrMapState extends State<CidrMapScreen> {
  late final scope = TextEditingController(
    text: widget.plan.addressing.firstOrNull?.ipCidr ?? '',
  );
  CidrOccupation? map;
  bool submitted = false;
  @override
  void dispose() {
    scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = map, colors = Theme.of(context).colorScheme;
    String text(CidrUse use) => switch (use) {
      CidrUse.unlisted => 'Unlisted',
      CidrUse.occupied => 'One recorded subnet',
      CidrUse.overlapping => 'Different recorded subnets overlap',
    };
    Color color(CidrUse use) => switch (use) {
      CidrUse.unlisted => colors.surfaceContainerHighest,
      CidrUse.occupied => colors.primary,
      CidrUse.overlapping => colors.error,
    };
    void scan() => setState(() {
      submitted = true;
      map = CidrOccupation.inspect(widget.plan, scope.text);
    });
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedLabel('IPv4 allocation map', 'خريطة تخصيص IPv4'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const LocalizedLabel(
            'Map a parent range against recorded interface subnets. Unlisted is a candidate for review, not proof an address is free in DHCP, another network, or on a live device.',
            'قارن النطاق الرئيسي بشبكات الواجهات المسجلة. راجع العناوين غير المدرجة فقد تكون مستخدمة في DHCP أو شبكة أخرى أو جهاز فعلي.',
          ),
          TextField(
            controller: scope,
            onSubmitted: (_) => scan(),
            decoration: const InputDecoration(
              label: LocalizedLabel(
                'Parent IPv4 CIDR',
                'نطاق IPv4 الرئيسي بصيغة CIDR',
              ),
            ),
          ),
          OutlinedButton(
            onPressed: scan,
            child: const LocalizedLabel(
              'Show allocation map',
              'عرض خريطة التخصيص',
            ),
          ),
          if (submitted && m == null)
            const LocalizedLabel(
              'Enter a valid IPv4 CIDR, such as 192.168.1.0/24.',
              'أدخل نطاق IPv4 صالحًا بصيغة CIDR مثل ‎192.168.1.0/24.',
            ),
          if (m != null) ...[
            Text(m.network, style: Theme.of(context).textTheme.titleMedium),
            ExcludeSemantics(
              child: SizedBox(
                height: 24,
                child: Row(
                  children: [
                    for (final s in m.spans)
                      Expanded(
                        flex: s.end - s.start + 1,
                        child: ColoredBox(color: color(s.use)),
                      ),
                  ],
                ),
              ),
            ),
            for (final s in m.spans)
              ListTile(
                leading: Icon(Icons.circle, color: color(s.use)),
                title: Text(text(s.use)),
                subtitle: Text(
                  '${NetworkTools.intToIp(s.start)} to ${NetworkTools.intToIp(s.end)}',
                ),
              ),
            const Divider(),
            for (final e in m.owners.entries)
              ListTile(title: Text(e.key), subtitle: Text(e.value.join(', '))),
          ],
        ],
      ),
    );
  }
}

class BackupOutageScreen extends StatefulWidget {
  const BackupOutageScreen({super.key, required this.plan});
  final NetworkIntent plan;
  @override
  State<BackupOutageScreen> createState() => _BackupOutageState();
}

class _BackupOutageState extends State<BackupOutageScreen> {
  String? from, to;
  OutageCase? primary, backup;
  BackupOutage? result;
  late final cases = OutageImpact(
    widget.plan,
  ).cases.where((c) => c.linkIndex != null).toList();
  late final names = widget.plan.nodes.map((n) => n.name).toList()..sort();
  Widget field<T>(
    String label,
    T? value,
    List<T> options,
    String Function(T) title,
    ValueChanged<T?> update,
  ) => DropdownButtonFormField<T>(
    isExpanded: true,
    initialValue: value,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final c in options)
        DropdownMenuItem(
          value: c,
          child: Text(title(c), overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (v) => setState(() {
      update(v);
      result = null;
    }),
  );
  String state(bool? value) => value == true
      ? 'Modeled reachable'
      : value == false
      ? 'Modeled blocked'
      : 'Unknown';
  @override
  Widget build(BuildContext context) {
    final valid =
        cases.length >= 2 &&
        from != null &&
        to != null &&
        from != to &&
        primary != null &&
        backup != null &&
        primary != backup;
    final r = result;
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedLabel(
          'Primary and backup uplinks',
          'وصلتا الربط الأساسية والاحتياطية',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const LocalizedLabel(
            'Declare a flow expected to survive loss of the primary cable. The test only masks existing uplinks on scratch copies; it does not send packets, reconfigure links, or measure protocol convergence.',
            'حدد تدفقًا يُفترض استمراره بعد انقطاع الكابل الأساسي. تُعطّل الوصلات في نسخ مؤقتة فقط دون إرسال حزم أو تغيير الإعدادات أو قياس زمن تقارب البروتوكولات.',
          ),
          if (cases.length < 2)
            const LocalizedLabel(
              'This exercise needs two eligible uplinks in a supported plan.',
              'يتطلب التمرين وصلتين صاعدتين مؤهلتين في مخطط مدعوم.',
            ),
          if (cases.length >= 2) ...[
            field('Flow source', from, names, (n) => n, (v) => from = v),
            field('Flow destination', to, names, (n) => n, (v) => to = v),
            field(
              'Primary uplink',
              primary,
              cases,
              (c) => c.label,
              (v) => primary = v,
            ),
            field(
              'Backup uplink',
              backup,
              cases,
              (c) => c.label,
              (v) => backup = v,
            ),
            FilledButton(
              onPressed: valid
                  ? () => setState(() {
                      result = testBackupIntent(
                        widget.plan,
                        primary: primary!,
                        backup: backup!,
                        from: from!,
                        to: to!,
                      );
                    })
                  : null,
              child: const LocalizedLabel(
                'Compare modeled outage',
                'مقارنة الانقطاع المحاكى',
              ),
            ),
            if (r != null) ...[
              ListTile(
                title: const LocalizedLabel('Baseline', 'الحالة الأساسية'),
                subtitle: Text(state(r.baseline)),
              ),
              ListTile(
                title: const LocalizedLabel(
                  'Primary out',
                  'تعطل الوصلة الأساسية',
                ),
                subtitle: Text(state(r.withoutPrimary)),
              ),
              ListTile(
                title: const LocalizedLabel(
                  'Primary and backup out',
                  'تعطل الوصلتين الأساسية والاحتياطية',
                ),
                subtitle: Text(state(r.withoutEither)),
              ),
              Text(
                r.backupSeen
                    ? 'The modeled surviving path includes the selected backup hop.'
                    : 'Use of the selected backup was not proven. A different path may still work.',
              ),
              if (r.baseline != true)
                const LocalizedLabel(
                  'The baseline flow was not established; the failover expectation is inconclusive.',
                  'لم يثبت التدفق الأساسي، لذا تعذر حسم نتيجة التحويل الاحتياطي.',
                ),
            ],
          ],
        ],
      ),
    );
  }
}
