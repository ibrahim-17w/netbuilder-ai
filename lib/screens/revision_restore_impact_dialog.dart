import 'package:flutter/material.dart';

import '../models/build_record.dart';
import '../services/revision_restore_impact.dart';

Future<bool> confirmRevisionRestore(
  BuildContext context,
  BuildRecord original,
  RevisionRestoreImpact impact,
) async {
  final ar = Localizations.localeOf(context).languageCode == 'ar';
  String t(String en, String arabic) => ar ? arabic : en;
  return await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(t('Review revision restore', 'مراجعة استعادة النسخة')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t(
                    'Restore #${original.id ?? '?'} as a new local plan. Both existing revisions stay in history.',
                    'استعد النسخة #${original.id ?? '?'} كمخطط محلي جديد. تبقى النسختان في السجل.',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    '${impact.restoredNotes} notes from the selected plan come back. ${impact.latestOnlyNotes} notes unique to the latest plan stay there.',
                    'تعود ${impact.restoredNotes} من ملاحظات المخطط المحدد. تبقى ${impact.latestOnlyNotes} من ملاحظات أحدث مخطط فيه.',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  impact.savedChecks == null
                      ? t(
                          'Saved checks could not be read. No evidence will be copied.',
                          'تعذّرت قراءة الفحوص المحفوظة. لن يُنسخ أي دليل.',
                        )
                      : t(
                          '${impact.savedChecks} saved check definitions remain in the project. Stale results for the restored plan: ${impact.staleChecks}.',
                          'تبقى ${impact.savedChecks} من الفحوص المحفوظة في المشروع. لا تطابق ${impact.staleChecks} من النتائج المخطط المستعاد.',
                        ),
                ),
                for (final label in impact.staleCheckLabels)
                  Text(
                    label,
                    textDirection: TextDirection.ltr,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (impact.hasModeledRun)
                  Text(
                    impact.modeledRunStale
                        ? t(
                            'The last offline check run belongs to another plan revision.',
                            'آخر تشغيل للفحوص دون اتصال يخص نسخة أخرى.',
                          )
                        : t(
                            'The last offline check run matches the selected plan contents. This restore does not rerun it.',
                            'يطابق آخر تشغيل دون اتصال محتوى النسخة المحددة، لكن الاستعادة لا تعيد الاختبار.',
                          ),
                  ),
                if (impact.restoresRequest)
                  Text(
                    t(
                      'The selected revision’s original request is retained with the plan.',
                      'يُحتفظ بطلب النسخة المحددة مع المخطط.',
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  t(
                    'Saved lab cases, pasted evidence and .pkt files are not changed or reverified.',
                    'لا تتغيّر المختبرات المحفوظة أو الأدلة الملصقة أو ملفات .pkt ولا يُعاد التحقق منها.',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(t('Cancel', 'إلغاء')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(t('Restore as new plan', 'استعادة كمخطط جديد')),
            ),
          ],
        ),
      ) ??
      false;
}
