import 'package:flutter/material.dart';

import '../services/labs/lab_compatibility.dart';
import '../screens/local_objective_alternative.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';

/// What NetBuilder read out of one Packet Tracer file, what it could not,
/// and which claims are still unchecked.
///
/// [onRepair] is only called when the report says a specific, verified edit
/// exists. Scores and objective rows disappear while [PktCompatibilityReport]
/// [examActive] is true, so a timed exam cannot be read off this card.
class PktCompatibilityPanel extends StatelessWidget {
  final PktCompatibilityReport report;
  final bool arabic;
  final VoidCallback? onRepair;
  final bool showMatrix;
  final bool showJudgement;

  const PktCompatibilityPanel({
    super.key,
    required this.report,
    this.arabic = false,
    this.onRepair,
    this.showMatrix = true,
    this.showJudgement = true,
  });

  bool get _rtl => arabic;

  String _t(String en, String ar) => _rtl ? ar : en;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rejected = report.state == PktCompatibilityState.rejected;
    final tone = rejected
        ? AppTone.danger
        : report.isPartial
        ? AppTone.warning
        : AppTone.success;
    return AppPanel(
      title: rejected
          ? _t('File could not be read', 'تعذّر قراءة الملف')
          : _t('File compatibility', 'توافق الملف'),
      subtitle: '${report.fileName} · ${_size(report.byteSize)}',
      icon: rejected ? Icons.report_outlined : Icons.fact_check_outlined,
      tone: tone,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            AppTag(
              label: switch (report.state) {
                PktCompatibilityState.readable => _t('Readable', 'قُرئ الملف'),
                PktCompatibilityState.partial => _t(
                  'Partly readable',
                  'مقروء جزئياً',
                ),
                PktCompatibilityState.rejected => _t(
                  'Not readable',
                  'غير مقروء',
                ),
              },
              tone: tone,
              icon: rejected ? Icons.block : Icons.check_circle_outline,
            ),
            AppTag(
              label: 'Packet Tracer ${report.displayVersion}',
              tone: report.hasVersion ? AppTone.info : AppTone.warning,
              icon: Icons.tag,
              mono: true,
            ),
            if (report.formatRoot.isNotEmpty)
              AppTag(
                label: report.formatRoot,
                tone: AppTone.neutral,
                mono: true,
              ),
          ],
        ),
        if (report.problem != null) ...[
          const SizedBox(height: AppTheme.s10),
          Text(
            report.problem!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
        const SizedBox(height: AppTheme.s12),
        _Fact(
          label: _t('Packet Tracer version', 'إصدار Packet Tracer'),
          value: report.hasVersion
              ? _t(
                  '${report.savedVersion} · read from the save',
                  '${report.savedVersion} · مقروء من الملف',
                )
              : _t(
                  'Unknown · the save has no VERSION metadata',
                  'غير معروف · لا تحتوي الحفظة على بيانات VERSION',
                ),
        ),
        _Fact(
          label: _t('Decoded inventory', 'المحتوى المقروء'),
          value: report.decoded
              ? '${report.inventoryLine} · ${_t(report.inventoryComplete ? 'complete' : 'incomplete', report.inventoryComplete ? 'كامل' : 'غير كامل')}'
              : _t('Not read', 'لم يُقرأ'),
        ),
        _Fact(
          label: _t('Saved configuration', 'الإعداد المحفوظ'),
          value: report.decoded
              ? '${report.configRead} / ${report.configCapable} ${_t('router/switch records read', 'سجلات راوتر/سويتش مقروءة')}'
              : _t('Not read', 'لم يُقرأ'),
        ),
        if (showJudgement)
          _Fact(
            label: _t('Grading', 'التقييم'),
            value: report.examActive
                ? _t(
                    'Not checked · locked until the timed exam finishes',
                    'لم يُفحص · مخفي حتى ينتهي الاختبار الموقوت',
                  )
                : report.grade == null
                ? _t(
                    'Not checked · no rubric selected',
                    'لم يُفحص · لم تُحدد معايير',
                  )
                : report.grade!.summary,
          ),
        _Fact(
          label: _t('Runtime evidence', 'دليل التشغيل الحي'),
          value: _t(
            'Not checked · saved configuration only; traffic, leases and adjacencies need Packet Tracer',
            'لم يُفحص · الإعداد المحفوظ فقط؛ التمرير والإيجارات والجيرات تحتاج Packet Tracer',
          ),
        ),
        if (showJudgement)
          _Fact(
            label: _t('Repair', 'الإصلاح'),
            value: report.examActive
                ? _t(
                    'Not offered · locked until the timed exam finishes',
                    'غير متاح · مخفي حتى ينتهي الاختبار الموقوت',
                  )
                : !report.repair.available
                ? _t(
                    'Not offered · no specific supported edit was found',
                    'غير متاح · لم يُعثر على تعديل محدد مدعوم',
                  )
                : _t(
                    'Available · ${report.repair.edits.length} verified edits · writes ${report.repair.copyName}',
                    'متاح · ${report.repair.edits.length} تعديلات متحقق منها · يكتب ${report.repair.copyName}',
                  ),
          ),
        if (showJudgement && report.repair.available && !report.examActive) ...[
          const SizedBox(height: AppTheme.s8),
          if (onRepair != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                onPressed: onRepair,
                icon: const Icon(Icons.build_outlined),
                label: Text(
                  _t(
                    'Create verified repair copy',
                    'أنشئ نسخة إصلاح تم التحقق منها',
                  ),
                ),
              ),
            ),
          const SizedBox(height: AppTheme.s4),
          Text(
            _t(
              'Saved as a separate copy; the original stays untouched.',
              'تُحفظ نسخة منفصلة؛ يبقى الأصل دون تغيير.',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppPalette.mutedText(theme.colorScheme),
            ),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            title: Text(
              _t(
                'Edits this repair will make',
                'التعديلات التي سيجريها الإصلاح',
              ),
            ),
            children: [
              for (final edit in report.repair.edits)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s6),
                  child: Text('• $edit'),
                ),
            ],
          ),
        ],
        if (showJudgement && report.grade != null && !report.examActive) ...[
          const SizedBox(height: AppTheme.s8),
          Text(
            _t('Objective results', 'نتائج الأهداف'),
            style: theme.textTheme.labelMedium,
          ),
          for (final row in report.grade!.objectives)
            Padding(
              padding: const EdgeInsets.only(top: AppTheme.s6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    switch (row.status) {
                      PktCompatibilityCheck.passed => Icons.check_circle,
                      PktCompatibilityCheck.missed => Icons.cancel,
                      PktCompatibilityCheck.notChecked => Icons.help_outline,
                    },
                    size: 18,
                    color: switch (row.status) {
                      PktCompatibilityCheck.passed => AppPalette.success(
                        theme.colorScheme,
                      ),
                      PktCompatibilityCheck.missed => AppPalette.danger(
                        theme.colorScheme,
                      ),
                      PktCompatibilityCheck.notChecked => AppPalette.mutedText(
                        theme.colorScheme,
                      ),
                    },
                  ),
                  const SizedBox(width: AppTheme.s6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_rtl ? row.titleAr : row.title} · ${_status(row.status)}',
                        ),
                        if (row.status == PktCompatibilityCheck.notChecked)
                          if (LocalObjectiveAlternative.supportedFor(
                                row.requirementType,
                              )
                              case final alternative?)
                            TextButton(
                              onPressed: () => showLocalObjectiveAlternative(
                                context,
                                alternative: alternative,
                                original: _rtl ? row.titleAr : row.title,
                                arabic: _rtl,
                              ),
                              child: Text(
                                _t(
                                  'Try simulator-only practice',
                                  'جرّب التدريب بالمحاكاة فقط',
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (report.limitations.isNotEmpty) ...[
          const SizedBox(height: AppTheme.s8),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            title: Text(_t('Limitations', 'القيود')),
            children: [
              for (final limitation in report.limitations)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• '),
                      Expanded(child: Text(limitation)),
                    ],
                  ),
                ),
            ],
          ),
        ],
        if (showMatrix &&
            !rejected &&
            !report.examActive &&
            report.savedModels.isNotEmpty)
          ExpansionTile(
            key: const ValueKey('pkt-saved-model-matrix'),
            tilePadding: EdgeInsets.zero,
            title: Text(
              _t('Device and feature evidence', 'أدلة الأجهزة والميزات'),
            ),
            subtitle: Text(
              _t(
                'Observed in this saved revision. Not a model or runtime support promise.',
                'ما ظهر في هذه النسخة المحفوظة فقط، وليس ضماناً لدعم الطراز أو عمل الشبكة.',
              ),
            ),
            children: [
              for (final row in report.savedModels.take(40))
                ListTile(
                  dense: true,
                  title: Text(
                    '${row.model.isEmpty ? _t('Unknown model', 'الطراز غير معروف') : row.model} '
                    '· ${row.type} · ×${row.deviceCount}',
                  ),
                  subtitle: Text(
                    '${row.readableConfigs}/${row.deviceCount} '
                    '${_t('saved configurations read', 'تهيئات محفوظة مقروءة')}\n'
                    '${row.features.isEmpty ? _t('No listed feature observed', 'لم تظهر أي من الميزات المدرجة') : row.features.map(_featureText).join(' · ')}',
                  ),
                ),
              if (report.savedModels.length > 40)
                Text(
                  _t(
                    'Only the first 40 model groups are shown.',
                    'تُعرض أول 40 مجموعة من الطرازات فقط.',
                  ),
                ),
            ],
          ),
        if (showMatrix && !rejected) ...[
          const SizedBox(height: AppTheme.s4),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            title: Text(_t('Version matrix', 'جدول الإصدارات')),
            subtitle: Text(
              _t(
                'Decoding, inventory, grading and simulator checks are separate claims.',
                'فك الترميز والمحتوى والتقييم وفحص المحاكي ادعاءات منفصلة.',
              ),
            ),
            children: [
              for (final row in PktCompatibilityReport.matrix)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(row.version, style: theme.textTheme.titleSmall),
                      const SizedBox(height: AppTheme.s4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _matrixTag('Decode', row.decoding),
                          _matrixTag('Inventory', row.inventory),
                          _matrixTag('Grade', row.grading),
                          _matrixTag('Packet Tracer', row.native),
                        ],
                      ),
                      const SizedBox(height: AppTheme.s4),
                      Text(
                        row.note,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppPalette.mutedText(theme.colorScheme),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  String _featureText(PktSavedFeature feature) => switch (feature) {
    PktSavedFeature.ipv4 => _t('IPv4 addressing', 'عناوين IPv4'),
    PktSavedFeature.vlans => _t('VLAN declarations', 'تعريفات VLAN'),
    PktSavedFeature.trunks => _t('Trunk port settings', 'إعدادات منافذ Trunk'),
    PktSavedFeature.dot1q => _t(
      '802.1Q subinterfaces',
      'واجهات 802.1Q الفرعية',
    ),
    PktSavedFeature.dhcpPools => _t('DHCP pools', 'نطاقات DHCP'),
    PktSavedFeature.ospf => _t('OSPF configuration', 'إعدادات OSPF'),
    PktSavedFeature.ipv4StaticRoute => _t(
      'Static IPv4 routes',
      'مسارات IPv4 ثابتة',
    ),
  };

  Widget _matrixTag(String label, String value) {
    final verified = value.startsWith('Verified') || value.startsWith('Read');
    return AppTag(
      label: '$label: $value',
      tone: verified ? AppTone.success : AppTone.neutral,
    );
  }

  String _status(PktCompatibilityCheck status) => switch (status) {
    PktCompatibilityCheck.passed => _t('Passed', 'تحقّق'),
    PktCompatibilityCheck.missed => _t('Missed', 'لم يتحقق'),
    PktCompatibilityCheck.notChecked => _t('Not checked', 'لم يُفحص'),
  };

  String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;

  const _Fact({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppPalette.mutedText(theme.colorScheme),
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(value),
        ],
      ),
    );
  }
}
