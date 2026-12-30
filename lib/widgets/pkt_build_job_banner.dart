import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

import '../models/build_record.dart';
import '../screens/build_workspace_screen.dart';
import '../services/adapters/packet_tracer_adapter.dart';

import '../services/pkt_build_job_service.dart';
import 'pkt_verification_status.dart';

/// A small, persistent notice for phone builds that outlive their screen.
class PktBuildJobBanner extends StatefulWidget {
  final VoidCallback onSave;

  const PktBuildJobBanner({super.key, required this.onSave});

  @override
  State<PktBuildJobBanner> createState() => _PktBuildJobBannerState();
}

class _PktBuildJobBannerState extends State<PktBuildJobBanner> {
  /// The four evidence stages are one tap away rather than always on show.
  /// At a laptop-sized window the always-open list took almost a third of the
  /// column and left the conversation itself with fifteen pixels to draw in.
  bool _details = false;

  Future<void> _recover(PktBuildJobEntry entry) async {
    final plan = entry.recoverPlan();
    if (plan == null) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const LocalizedLabel(
            'Open the original project',
            'فتح المشروع الأصلي',
          ),
          content: const LocalizedLabel(
            'This job has no usable saved plan. Reopen the original project to start a new build. No file was overwritten.',
            'لا تتوفر لهذه المهمة خطة محفوظة صالحة. أعد فتح المشروع الأصلي للبناء مجددًا. لم يُستبدل أي ملف.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const LocalizedLabel('Close', 'إغلاق'),
            ),
          ],
        ),
      );
      return;
    }
    // This copy is not a new version of the original project. No build runs
    // on navigation: the ordinary workspace still requires an explicit review.
    final record = BuildRecord(
      projectName: plan.projectName,
      projectKey: 'recovery-draft:${entry.id}',
      instruction:
          'Recovered local plan. Review the configuration and re-enter any credentials before building a new copy.',
      intentJson: entry.planJson,
      target: 'packet-tracer',
      success: false,
      status: 'planned',
      createdAt: DateTime.now(),
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: const LocalizedLabel('Recovered plan', 'المخطط المستعاد'),
          ),
          body: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(12),
                child: LocalizedLabel(
                  'Review this snapshot before building a new file. Passwords are not restored; nothing was saved or published automatically.',
                  'راجع هذه اللقطة قبل بناء ملف جديد. لم تُستعد كلمات المرور ولم يُحفظ أو يُنشر شيء تلقائيًا.',
                ),
              ),
              Expanded(
                child: BuildWorkspaceScreen(
                  record: record,
                  intent: plan,
                  configText: PacketTracerAdapter.deviceConfigs(
                    plan,
                  ).values.join('\n'),
                  monitorSidecar: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final jobs = PktBuildJobService.instance;
    return ListenableBuilder(
      listenable: jobs,
      builder: (context, _) {
        final status = jobs.status;
        if (status == PktBuildJobStatus.idle) return const SizedBox.shrink();

        final theme = Theme.of(context);
        final running = status == PktBuildJobStatus.running;
        final ready = status == PktBuildJobStatus.ready;
        final failed = status == PktBuildJobStatus.failed;
        final saved = status == PktBuildJobStatus.saved;
        final cancelled = status == PktBuildJobStatus.cancelled;
        final entry = jobs.currentEntry;
        final exportStatus = entry?.exportStatus ?? '';
        final incompleteExport = exportStatus == 'EXPORT_INCOMPLETE';
        final icon = running
            ? Icons.memory_rounded
            : failed
            ? Icons.error_outline_rounded
            : incompleteExport
            ? Icons.warning_amber_rounded
            : ready
            ? Icons.check_circle_outline_rounded
            : saved
            ? Icons.task_alt_rounded
            : Icons.cancel_outlined;
        final color = failed
            ? theme.colorScheme.error
            : incompleteExport
            ? theme.colorScheme.tertiary
            : ready || saved
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant;

        return Material(
          color: theme.colorScheme.surfaceContainerLow,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Icon(icon, color: color, size: 21),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            jobs.project,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge,
                          ),
                          Text(
                            jobs.error.isNotEmpty
                                ? jobs.error
                                : incompleteExport
                                ? 'Incomplete export ($exportStatus) — '
                                      '${entry?.missingDevices.isNotEmpty == true ? 'missing devices: ${entry!.missingDevices.join(', ')}' : 'missing cables: ${entry?.missingLinks.join(', ') ?? ''}'}'
                                : saved && jobs.savedLocation.isNotEmpty
                                ? 'Saved to ${jobs.savedLocation}'
                                : jobs.stage,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: failed
                                  ? theme.colorScheme.error
                                  : incompleteExport
                                  ? theme.colorScheme.tertiary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (running)
                      IconButton(
                        tooltip: jobs.cancelRequested
                            ? 'Cancelling build'
                            : 'Cancel build',
                        visualDensity: VisualDensity.compact,
                        onPressed: jobs.cancelRequested ? null : jobs.cancel,
                        icon: const Icon(Icons.close_rounded),
                      )
                    else if (ready)
                      TextButton.icon(
                        onPressed: widget.onSave,
                        icon: const Icon(Icons.save_alt_rounded, size: 18),
                        label: const LocalizedLabel(
                          'Save .pkt',
                          'حفظ ملف ‎.pkt',
                        ),
                      )
                    else if (entry != null && entry.interrupted)
                      TextButton(
                        onPressed: () => _recover(entry),
                        child: const LocalizedLabel(
                          'Recover plan',
                          'استعادة المخطط',
                        ),
                      )
                    else if (failed || cancelled)
                      IconButton(
                        tooltip: localizedCopy(
                          context,
                          'Retry build',
                          'إعادة محاولة البناء',
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: jobs.retry,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    if (ready || saved)
                      IconButton(
                        tooltip: _details
                            ? 'Hide build details'
                            : 'Build details',
                        visualDensity: VisualDensity.compact,
                        isSelected: _details,
                        onPressed: () => setState(() => _details = !_details),
                        icon: const Icon(Icons.fact_check_outlined, size: 19),
                      ),
                    if (!running)
                      IconButton(
                        tooltip: localizedCopy(
                          context,
                          'Dismiss build notice',
                          'إخفاء إشعار البناء',
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: jobs.dismiss,
                        icon: const Icon(Icons.close_rounded, size: 19),
                      ),
                  ],
                ),
              ),
              if (_details && (ready || saved))
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
                  child: PktVerificationStatus(
                    verification: jobs.currentVerification,
                    exportStatus: exportStatus,
                    missingDevices: entry?.missingDevices ?? const [],
                    missingLinks: entry?.missingLinks ?? const [],
                    diskVerified: entry?.diskVerified,
                  ),
                ),
              if (running)
                LinearProgressIndicator(
                  value: jobs.progress,
                  minHeight: 2,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
            ],
          ),
        );
      },
    );
  }
}
