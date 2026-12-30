import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/config_auditor_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';

/// Opens the one-tap security & cross-device audit result for a saved lab or a
/// pasted configuration. The dialog is read-only: it shows the score, the
/// severity mix, every finding with its redacted evidence, and offers the
/// remediation CLI as a copyable block.
Future<void> showConfigAuditDialog(
  BuildContext context,
  ConfigAuditReport report, {
  String? title,
}) => showDialog<void>(
  context: context,
  builder: (_) => _ConfigAuditDialog(report: report, title: title),
);

class _ConfigAuditDialog extends StatelessWidget {
  final ConfigAuditReport report;
  final String? title;

  const _ConfigAuditDialog({required this.report, this.title});

  AppTone _toneFor(AuditSeverity s) => switch (s) {
    AuditSeverity.critical => AppTone.danger,
    AuditSeverity.high => AppTone.warning,
    AuditSeverity.medium => AppTone.info,
    AuditSeverity.info => AppTone.neutral,
  };

  String _labelFor(AuditSeverity s) => switch (s) {
    AuditSeverity.critical => 'critical',
    AuditSeverity.high => 'high',
    AuditSeverity.medium => 'medium',
    AuditSeverity.info => 'info',
  };

  String _vendorLabel(ConfigVendor v) => switch (v) {
    ConfigVendor.ciscoIos => 'Cisco IOS',
    ConfigVendor.mikrotik => 'MikroTik RouterOS',
    ConfigVendor.fortigate => 'FortiGate FortiOS',
    ConfigVendor.junos => 'Juniper Junos',
    ConfigVendor.unknown => 'Mixed / Unknown',
  };

  Future<void> _copyRemediation(BuildContext context) async {
    await Clipboard.setData(
      ClipboardData(text: report.remediationScript.trim()),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: LocalizedLabel(
          'Remediation CLI copied',
          'نُسخت أوامر الإصلاح',
        ),
      ),
    );
  }

  Widget _findingCard(BuildContext context, ConfigAuditFinding f) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppTheme.s10),
      decoration: BoxDecoration(
        color: AppPalette.panelAlt(scheme),
        borderRadius: BorderRadius.circular(AppTheme.rMd),
        border: Border.all(color: AppPalette.hairline(scheme)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppTag(
                label: _labelFor(f.severity).toUpperCase(),
                tone: _toneFor(f.severity),
              ),
              const SizedBox(width: AppTheme.s6),
              Expanded(
                child: Text(
                  f.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.s4),
          Text(
            '${f.device} · ${f.explanation}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (f.evidence.isNotEmpty) ...[
            const SizedBox(height: AppTheme.s4),
            Text(
              f.evidence,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: AppPalette.mutedText(scheme),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasRemediation = report.remediationScript.trim().isNotEmpty;
    return AlertDialog(
      title: Text(
        title == null ? 'Security & mismatch audit' : 'Audit — $title',
      ),
      content: SizedBox(
        width: 720,
        height: 470,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.s12,
                    vertical: AppTheme.s8,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.panelAlt(scheme),
                    borderRadius: BorderRadius.circular(AppTheme.rMd),
                    border: Border.all(color: AppPalette.hairline(scheme)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${report.score}/100',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      LocalizedLabel(
                        'Score',
                        'النتيجة',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppTheme.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${report.devicesAudited.length} device(s) · '
                        '${_vendorLabel(report.vendor)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: AppTheme.s6),
                      Wrap(
                        spacing: AppTheme.s6,
                        runSpacing: AppTheme.s6,
                        children: [
                          for (final s in AuditSeverity.values)
                            AppTag(
                              label:
                                  '${report.countBySeverity(s)} '
                                  '${_labelFor(s)}',
                              tone: _toneFor(s),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.s10),
            Expanded(
              child: report.findings.isEmpty
                  ? Center(
                      child: LocalizedLabel(
                        'No security weaknesses or cross-device mismatches were detected in the inspected configuration.',
                        'لم يكشف الفحص نقاط ضعف أمنية أو اختلافات بين إعدادات الأجهزة.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppPalette.mutedText(scheme)),
                      ),
                    )
                  : SingleChildScrollView(
                      child: Column(
                        children: [
                          for (final f in report.findings)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppTheme.s8,
                              ),
                              child: _findingCard(context, f),
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        if (hasRemediation)
          OutlinedButton.icon(
            onPressed: () => _copyRemediation(context),
            icon: const Icon(Icons.copy_all_outlined, size: 18),
            label: const LocalizedLabel(
              'Copy remediation CLI',
              'نسخ أوامر الإصلاح',
            ),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const LocalizedLabel('Close', 'إغلاق'),
        ),
      ],
    );
  }
}
