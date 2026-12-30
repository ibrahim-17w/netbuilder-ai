import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

import '../models/pkt_verification.dart';
import '../services/pkt_semantic_verifier.dart' as semantic;

/// Independent evidence stages. A generated or decoded file is not proof that
/// Packet Tracer opened it or that any live connectivity test passed.
class PktVerificationStatus extends StatelessWidget {
  final PktVerificationSummary? verification;
  final String exportStatus;
  final List<String> missingDevices;
  final List<String> missingLinks;
  final bool? diskVerified;

  const PktVerificationStatus({
    super.key,
    required this.verification,
    this.exportStatus = '',
    this.missingDevices = const [],
    this.missingLinks = const [],
    this.diskVerified,
  });

  static String _t(BuildContext context, String en, String ar) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

  @override
  Widget build(BuildContext context) {
    final summary = verification;
    final theme = Theme.of(context);
    final normalizedExport = exportStatus.trim().toUpperCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            _t(
              context,
              'Model reasoning, saved-file inspection and runtime tests are separate. A user-reported check does not count as a recorded NetBuilder run.',
              'تحليل النموذج وفحص الملف المحفوظ واختبار التشغيل أدلة منفصلة. لا تُحتسب إفادة المستخدم على أنها اختبار سجّله NetBuilder.',
            ),
            style: theme.textTheme.bodySmall,
          ),
        ),
        if (normalizedExport.isNotEmpty) _exportRow(context, normalizedExport),
        if (diskVerified != null)
          _check(
            context,
            'disk-write',
            _t(context, 'Disk write check', 'فحص الكتابة إلى التخزين'),
            diskVerified!
                ? PktVerificationCheckState.passed
                : PktVerificationCheckState.failed,
          ),
        _check(
          context,
          'generated',
          _t(context, 'Generated', 'تم الإنشاء'),
          summary?.generatedState,
        ),
        _check(
          context,
          'read-back',
          _t(context, 'File read-back checked', 'فحص إعادة قراءة الملف'),
          summary?.readBackState,
        ),
        _check(
          context,
          'plan-match',
          _t(
            context,
            'Saved file matches the approved plan',
            'مطابقة الملف المحفوظ للمخطط المعتمد',
          ),
          summary?.planMatchState,
        ),
        if (summary?.planMatch case final report?)
          _planComparison(context, report),
        _check(
          context,
          'native-open',
          _t(context, 'Opened in Packet Tracer', 'الفتح في Packet Tracer'),
          summary?.nativeOpenState,
        ),
        _check(
          context,
          'connectivity',
          _t(context, 'Connectivity tested', 'اختبار الاتصال'),
          summary?.connectivityState,
        ),
        if (missingDevices.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Missing devices: ${missingDevices.join(', ')}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        if (missingLinks.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Missing cables: ${missingLinks.join(', ')}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        if (summary != null &&
            (summary.passed +
                    summary.failed +
                    summary.skipped +
                    summary.manual >
                0))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Recorded runtime probes: ${summary.passed} passed, ${summary.failed} failed, '
              '${summary.skipped} skipped, ${summary.manual} manual. '
              'Skipped or manual checks are not passes.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (summary != null && summary.nativeVersion.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Native evidence: Packet Tracer ${summary.nativeVersion}. '
              'Only the recorded checks apply to this release; no cross-version guarantee.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (summary == null || summary.nativeVersion.isEmpty)
          Text(
            _t(
              context,
              'No runtime release recorded. Version-specific support remains unknown.',
              'لم يُسجّل إصدار للتشغيل؛ يبقى التوافق مع إصدار محدد غير معروف.',
            ),
            style: theme.textTheme.bodySmall,
          ),
        if (summary != null && summary.nativeError.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              summary.nativeError,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }

  Widget _planComparison(
    BuildContext context,
    semantic.PktSemanticReport report,
  ) {
    final style = Theme.of(context).textTheme.bodySmall;
    final different = report.checks
        .where((item) => item.status != semantic.PktVerificationStatus.verified)
        .toList();
    final mismatches = different
        .where((item) => item.status == semantic.PktVerificationStatus.mismatch)
        .length;
    final unknown = different.length - mismatches;
    final matching = report.checks.length - different.length;
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ar
              ? 'مطابق: $matching · مختلف: $mismatches · غير متحقق: $unknown'
              : '$matching matched · $mismatches different · $unknown not verified',
          style: style,
        ),
        if (different.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 6),
            title: Text(
              _t(context, 'Show saved-file findings', 'عرض نتائج فحص الملف'),
            ),
            children: [
              for (final item in different.take(20))
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      [
                        item.label,
                        _t(
                          context,
                          item.status == semantic.PktVerificationStatus.mismatch
                              ? 'Different'
                              : 'Not verified',
                          item.status == semantic.PktVerificationStatus.mismatch
                              ? 'مختلف'
                              : 'غير متحقق',
                        ),
                        if (item.expected case final value?)
                          ar ? 'المتوقع: $value' : 'Expected: $value',
                        if (item.actual case final value?)
                          ar ? 'في الملف: $value' : 'In file: $value',
                      ].join(' · '),
                      style: style,
                    ),
                  ),
                ),
              if (different.length > 20)
                Text(
                  _t(
                    context,
                    'Showing the first 20 findings.',
                    'تظهر أول ٢٠ نتيجة.',
                  ),
                  style: style,
                ),
            ],
          ),
      ],
    );
  }

  Widget _exportRow(BuildContext context, String status) {
    final theme = Theme.of(context);
    final color = switch (status) {
      'VALID' => theme.colorScheme.primary,
      'VALID_WITH_WARNINGS' => theme.colorScheme.tertiary,
      _ => theme.colorScheme.error,
    };
    return Semantics(
      key: const ValueKey('pkt-export-status'),
      container: true,
      label: 'Export status: $status',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LocalizedLabel(
                'Export status',
                'حالة التصدير',
                style: theme.textTheme.bodySmall,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              status,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _check(
    BuildContext context,
    String id,
    String label,
    PktVerificationCheckState? value,
  ) {
    final state = value ?? PktVerificationCheckState.notChecked;
    final theme = Theme.of(context);
    final text = switch (state) {
      PktVerificationCheckState.notChecked => _t(
        context,
        'NOT CHECKED',
        'لم يُفحص',
      ),
      PktVerificationCheckState.passed => _t(context, 'PASSED', 'نجح'),
      PktVerificationCheckState.failed => _t(context, 'FAILED', 'فشل'),
      PktVerificationCheckState.partial => _t(context, 'PARTIAL', 'جزئي'),
      PktVerificationCheckState.stale => _t(context, 'STALE', 'قديم'),
    };
    final color = switch (state) {
      PktVerificationCheckState.passed => theme.colorScheme.primary,
      PktVerificationCheckState.failed => theme.colorScheme.error,
      PktVerificationCheckState.partial ||
      PktVerificationCheckState.stale => theme.colorScheme.tertiary,
      PktVerificationCheckState.notChecked =>
        theme.colorScheme.onSurfaceVariant,
    };
    final status = Text(
      text,
      style: theme.textTheme.labelSmall?.copyWith(
        color: color,
        fontWeight: FontWeight.w700,
      ),
    );
    return Semantics(
      key: ValueKey('pkt-verification-$id'),
      container: true,
      label: '$label: $text',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final title = Text(label, style: theme.textTheme.bodySmall);
            // Large text gets the same stacked layout as a narrow phone card.
            if (constraints.maxWidth <
                300 * MediaQuery.textScalerOf(context).scale(1)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, status],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: title),
                const SizedBox(width: 12),
                status,
              ],
            );
          },
        ),
      ),
    );
  }
}
