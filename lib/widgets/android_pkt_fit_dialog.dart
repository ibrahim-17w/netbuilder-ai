import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/network_intent.dart';
import '../services/android_pkt_fit.dart';
import '../services/validator_service.dart';
import 'pkt_review_profile_card.dart';

Future<NetworkIntent?> showAndroidPktFit(
  BuildContext context,
  NetworkIntent design, {
  String? projectScope,
}) {
  final validation = ValidatorService.validate(
    design,
    target: 'packet-tracer',
    offlineBuild: true,
  ).where((issue) => issue.severity != 'info').toList();
  final ar = Localizations.localeOf(context).languageCode == 'ar';
  String t(String en, String arabic) => ar ? arabic : en;
  final count = design.nodes.length;
  String text = '';
  AndroidSample? sample;
  return showDialog<NetworkIntent>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (_, update) => AlertDialog(
        title: Text(t('Android .pkt capacity', 'سعة ملف أندرويد')),
        content: SizedBox(
          width: 490,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('$count modeled devices', '$count جهازاً في المخطط')),
                const SizedBox(height: 8),
                Text(
                  t(
                    'No fixed device-count limit applies to offline .pkt generation. Ports, addressing, supported models and available storage still matter. This is not a guarantee that your version of Packet Tracer can open the file.',
                    'لا يوجد حد ثابت لعدد الأجهزة عند إنشاء الملف محلياً. تظل المنافذ والعناوين والطرازات المدعومة والسعة المتاحة مهمة. لا يضمن هذا أن إصدار باكيت تريسر لديك سيقرأ الملف.',
                  ),
                ),
                PktReviewProfileCard(
                  scope: projectScope,
                  workflow: PktReviewProfile.android,
                ),
                if (validation.isNotEmpty)
                  ExpansionTile(
                    title: Text(
                      t(
                        'Offline export review (${validation.length})',
                        'مراجعة التصدير دون اتصال (${validation.length})',
                      ),
                    ),
                    children: [
                      for (final issue in validation.take(12))
                        ListTile(
                          dense: true,
                          leading: Icon(
                            issue.blocks ? Icons.block : Icons.info_outline,
                          ),
                          title: Text(issue.message),
                        ),
                      if (validation.length > 12)
                        Text(
                          t(
                            'Open the full plan validation for all findings.',
                            'افتح التحقق الكامل من المخطط للاطلاع على جميع النتائج.',
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 12),
                if (count > 1) ...[
                  Text(
                    t(
                      'Optional: choose how many devices to keep in a separate practice sample. The original will not change.',
                      'اختياري: اختر عدد الأجهزة في عينة تدريبية مستقلة. لن يتغيّر المخطط الأصلي.',
                    ),
                  ),
                  TextField(
                    key: const Key('android-sample-size'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (value) {
                      text = value;
                      if (sample != null) update(() => sample = null);
                    },
                    decoration: InputDecoration(
                      labelText: t(
                        'Target sample device count',
                        'عدد أجهزة العينة المطلوبة',
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('preview-android-sample'),
                    onPressed: () => update(() {
                      sample = makeAndroidSample(
                        design,
                        targetCount: int.tryParse(text) ?? 0,
                      );
                    }),
                    child: Text(t('Preview sample', 'عاين العينة')),
                  ),
                ],
                if (sample?.plan case final companion?) ...[
                  Text(
                    t(
                      '${companion.nodes.length} devices in the sample. The original infrastructure and modeled policies are kept.',
                      '${companion.nodes.length} جهازاً في العينة. تبقى البنية التحتية والسياسات المعروفة.',
                    ),
                  ),
                  Text(
                    t(
                      'Omitted clients (${sample!.omitted.length}):',
                      'العملاء المحذوفون من العينة (${sample!.omitted.length}):',
                    ),
                  ),
                  SelectableText(sample!.omitted.join(', ')),
                  Text(
                    t(
                      'A sample cannot prove full-scale load or native compatibility.',
                      'لا تثبت العينة الحمل الكامل أو التوافق مع التطبيق الأصلي.',
                    ),
                  ),
                ] else if (sample != null)
                  Text(
                    t(
                      'No safe sample could be made at this size. Keep the full design or try a larger sample.',
                      'لا يمكن إنشاء عينة آمنة بهذا الحجم. احتفظ بالمخطط الكامل أو جرّب عينة أكبر.',
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(t('Close', 'إغلاق')),
          ),
          if (sample?.plan case final companion?)
            FilledButton(
              key: const Key('review-android-sample'),
              onPressed: () => Navigator.pop(dialog, companion),
              child: Text(t('Open separate sample', 'افتح عينة مستقلة')),
            ),
        ],
      ),
    ),
  );
}
