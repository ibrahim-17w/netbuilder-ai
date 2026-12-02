import 'package:flutter/material.dart';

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
                        label: const Text('Save .pkt'),
                      )
                    else if (failed || cancelled)
                      IconButton(
                        tooltip: 'Retry build',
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
                        tooltip: 'Dismiss build notice',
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
