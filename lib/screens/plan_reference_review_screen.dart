import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/plan_reference_review.dart';

typedef ReferenceFocusTarget = ({String device, String? port});

class PlanReferenceReviewScreen extends StatelessWidget {
  const PlanReferenceReviewScreen({
    super.key,
    required this.plan,
    this.packetTracerHardware = true,
  });
  final NetworkIntent plan;
  final bool packetTracerHardware;

  String _t(BuildContext c, String en, String ar) =>
      Localizations.localeOf(c).languageCode == 'ar' ? ar : en;

  String _title(BuildContext c, ReferenceProblem p) => switch (p) {
    ReferenceProblem.duplicateDevice => _t(
      c,
      'Duplicate device name',
      'اسم جهاز مكرّر',
    ),
    ReferenceProblem.missingDevice => _t(
      c,
      'Missing referenced device',
      'الجهاز المشار إليه غير موجود',
    ),
    ReferenceProblem.ambiguousDevice => _t(
      c,
      'Ambiguous device reference',
      'مرجع جهاز ملتبس',
    ),
    ReferenceProblem.deviceSpelling => _t(
      c,
      'Different device spelling',
      'اختلاف تهجئة اسم الجهاز',
    ),
    ReferenceProblem.absentInterface => _t(
      c,
      'Interface absent from modeled hardware',
      'الواجهة غير موجودة في العتاد المحدد',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final issues = PlanReferenceReview.inspect(
      plan,
      packetTracerHardware: packetTracerHardware,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(_t(context, 'Plan references', 'مراجع المخطط')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            _t(
              context,
              'Read-only review of the saved plan revision. No configuration was changed.',
              'مراجعة لإصدار المخطط المحفوظ للقراءة فقط. لم يتغيّر أي إعداد.',
            ),
          ),
          SelectableText(plan.revision, textDirection: TextDirection.ltr),
          if (issues.isEmpty)
            Text(
              _t(
                context,
                'No broken references observed.',
                'لم تظهر مراجع غير صالحة.',
              ),
            ),
          for (final (index, row) in issues.indexed)
            ListTile(
              key: ValueKey('broken-reference-$index'),
              leading: const Icon(Icons.link_off),
              title: Text(_title(context, row.problem)),
              subtitle: Text(
                '${row.field}: ${row.value}',
                textDirection: TextDirection.ltr,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final target = await Navigator.of(context)
                    .push<ReferenceFocusTarget>(
                      MaterialPageRoute(
                        builder: (context) => _detail(context, row),
                      ),
                    );
                if (target != null && context.mounted) {
                  Navigator.of(context).pop(target);
                }
              },
            ),
        ],
      ),
    );
  }

  Widget _detail(BuildContext c, PlanReferenceFinding row) => Scaffold(
    appBar: AppBar(title: Text(_t(c, 'Reference details', 'تفاصيل المرجع'))),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(_title(c, row.problem), style: Theme.of(c).textTheme.titleLarge),
        const SizedBox(height: 8),
        SelectableText(
          '${row.field}: ${row.value}',
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: 12),
        if (row.deviceRows.isNotEmpty)
          Text(_t(c, 'Exact matching inventory rows', 'صفوف الجرد المطابقة')),
        for (final i in row.deviceRows)
          ListTile(
            title: LocalizedLabel.message(
              'nodes[{0}]: {1}',
              'العقدة [{0}] — {1}',
              ['$i', '${plan.nodes[i].name}'],
              textDirection: TextDirection.ltr,
            ),
            subtitle: Text(
              '${plan.nodes[i].type} / ${plan.nodes[i].model ?? ""}',
              textDirection: TextDirection.ltr,
            ),
          ),
        Text(switch (row.problem) {
          ReferenceProblem.duplicateDevice ||
          ReferenceProblem.ambiguousDevice => _t(
            c,
            'Resolve the named inventory rows separately before retargeting this reference. The app will not guess which device you meant.',
            'صحّح أسماء صفوف الجرد المحددة قبل إعادة توجيه المرجع. لن يخمّن التطبيق الجهاز المقصود.',
          ),
          ReferenceProblem.absentInterface => _t(
            c,
            'Inspect the interface setting and the chosen model or modules. Use a confirmed port before repeating the check.',
            'افحص إعداد الواجهة والطراز أو الوحدات، ثم استخدم منفذاً مؤكداً وأعد التحقق.',
          ),
          ReferenceProblem.missingDevice ||
          ReferenceProblem.deviceSpelling => _t(
            c,
            'Check the shown field against the correct device name in the topology. Nothing was retargeted.',
            'قارن الحقل المعروض باسم الجهاز الصحيح في المخطط. لم يُعد توجيه أي مرجع.',
          ),
        }),
        if (row.focusDevice != null)
          TextButton.icon(
            onPressed: () => Navigator.of(
              c,
            ).pop((device: row.focusDevice!, port: row.focusPort)),
            icon: const Icon(Icons.settings_ethernet),
            label: Text(
              _t(c, 'Inspect existing device', 'افحص الجهاز الموجود'),
            ),
          ),
      ],
    ),
  );
}
