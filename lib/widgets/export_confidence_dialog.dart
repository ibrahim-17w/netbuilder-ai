import 'package:flutter/material.dart';

Future<bool?> showExportConfidenceDialog(
  BuildContext context, {
  required bool arabic,
  required bool isBound,
  required bool verified,
  required List<String> reviewFindings,
}) {
  String tr(String en, String ar) => arabic ? ar : en;
  return showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(
        tr('Export confidence checklist', 'قائمة التحقق قبل التصدير'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isBound
                  ? tr(
                      'Checked: saved file matches this build action.',
                      'تم التحقق: الملف المحفوظ مرتبط بعملية الإنشاء هذه.',
                    )
                  : tr(
                      'Not established: saved-file evidence is incomplete.',
                      'غير مؤكد: دليل الملف المحفوظ غير مكتمل.',
                    ),
            ),
            Text(
              verified
                  ? tr(
                      'Checked: all active requested requirements verified in the saved file.',
                      'تم التحقق من جميع المتطلبات النشطة في الملف.',
                    )
                  : tr(
                      'Review: not all requested requirements were verified in the saved file.',
                      'راجع المتطلبات: لم يتم التحقق منها كلها في الملف.',
                    ),
            ),
            for (final issue in reviewFindings.take(5)) Text('• $issue'),
            if (reviewFindings.length > 5)
              ExpansionTile(
                title: Text(
                  tr(
                    'Show remaining ${reviewFindings.length - 5}',
                    'تفاصيل إضافية: ${reviewFindings.length - 5}',
                  ),
                ),
                children: [
                  for (final extra in reviewFindings.skip(5))
                    SelectableText(extra),
                ],
              ),
            Text(
              tr(
                'Not tested here: actual Packet Tracer connectivity, services and version compatibility.',
                'لم يُختبر هنا: الاتصال والخدمات والتوافق مع إصدار Packet Tracer أثناء التشغيل.',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(tr('Keep local', 'احتفظ بالنسخة المحلية')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(tr('Continue to export', 'متابعة التصدير')),
        ),
      ],
    ),
  );
}
