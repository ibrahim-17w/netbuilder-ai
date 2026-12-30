import '../l10n/localized_label.dart';
import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'runtime_ping.dart';
import '../services/request_understanding/artifact_evidence_service.dart';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../services/pkt_build_job_service.dart';
import '../services/pkt_handoff_receipt.dart';
import '../screens/lab_file_workspace.dart';
import '../services/pkt/pkt_export_service.dart';
import '../models/build_record.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import 'pkt_verification_status.dart';

/// Recent generated .pkt files live beside the existing Packet Tracer file
/// tools, so history is easy to find without adding another navigation item.
class PktBuildHistoryPanel extends StatefulWidget {
  final ValueChanged<BuildRecord>? onOpenPlan;
  final Widget? empty;

  const PktBuildHistoryPanel({super.key, this.onOpenPlan, this.empty});

  @override
  State<PktBuildHistoryPanel> createState() => _PktBuildHistoryPanelState();
}

class _PktBuildHistoryPanelState extends State<PktBuildHistoryPanel> {
  bool _showAll = false;
  final Set<String> _saving = {};

  @override
  void initState() {
    super.initState();
    unawaited(PktBuildJobService.instance.loadHistory());
  }

  Future<void> _saveCopy(PktBuildJobEntry entry) async {
    if (entry.filePath.isEmpty) return;
    final file = File(entry.filePath);
    if (!await file.exists()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: LocalizedLabel(
            'This generated file is no longer on this device.',
            'لم يعد الملف المولّد موجودًا على الجهاز.',
          ),
        ),
      );
      return;
    }
    setState(() => _saving.add(entry.id));
    try {
      final snapshot = await pktReadReviewedSnapshot(file, entry.artifactHash);
      if (!mounted) return;
      if (snapshot == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: LocalizedLabel(
              'The reviewed revision is not available. Open the file as a new inspection instead.',
              'النسخة المراجعة غير متاحة. افتح الملف لفحص جديد.',
            ),
          ),
        );
        return;
      }
      final result = await PktExportService.saveToChosenFolder(
        file,
        suggestedName: p.basename(entry.filePath),
        exactSnapshot: snapshot,
      );
      if (!mounted) return;
      if (!result.failed && !result.cancelled && result.path.isNotEmpty) {
        PktBuildJobService.instance.markHistoryItemSaved(entry.id, result.path);
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Could not save this file: {0}',
            'تعذّر حفظ الملف — {0}',
            ['$error'],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving.remove(entry.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final jobs = PktBuildJobService.instance;
    return ListenableBuilder(
      listenable: jobs,
      builder: (context, _) {
        if (!jobs.historyLoaded) {
          return const AppPanel(
            icon: Icons.history,
            title: 'Recent builds',
            children: [LinearProgressIndicator(minHeight: 2)],
          );
        }
        if (jobs.history.isEmpty) {
          return widget.empty ?? const SizedBox.shrink();
        }
        final shown = _showAll ? jobs.history : jobs.history.take(5).toList();
        return AppPanel(
          icon: Icons.inventory_2_outlined,
          title: 'Generated .pkt files',
          subtitle:
              'Each file stays linked to the plan version that produced it.',
          actions: jobs.history.length > 5
              ? [
                  TextButton(
                    onPressed: () => setState(() => _showAll = !_showAll),
                    child: Text(_showAll ? 'Show fewer' : 'Show all'),
                  ),
                ]
              : const [],
          children: [for (final entry in shown) _row(context, entry)],
        );
      },
    );
  }

  Widget _row(BuildContext context, PktBuildJobEntry entry) {
    final exists =
        entry.filePath.isNotEmpty && File(entry.filePath).existsSync();
    final theme = Theme.of(context);
    final statusTone = switch (entry.status) {
      PktBuildJobStatus.ready || PktBuildJobStatus.saved => AppTone.success,
      PktBuildJobStatus.failed => AppTone.danger,
      PktBuildJobStatus.cancelled => AppTone.warning,
      _ => AppTone.neutral,
    };
    final statusText = switch (entry.status) {
      PktBuildJobStatus.ready => 'Ready',
      PktBuildJobStatus.saved => 'Saved',
      PktBuildJobStatus.failed => 'Failed',
      PktBuildJobStatus.cancelled => 'Cancelled',
      PktBuildJobStatus.running => 'Interrupted',
      PktBuildJobStatus.idle => 'Unknown',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppTag(
                label: statusText.toUpperCase(),
                tone: statusTone,
                mono: true,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.project,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge,
                    ),
                    Text(
                      entry.error.isNotEmpty
                          ? entry.error
                          : entry.filePath.isNotEmpty
                          ? '${p.basename(entry.filePath)} · ${entry.deviceCount} devices · ${entry.linkCount} cables${entry.planRevision.isEmpty ? '' : ' · plan ${entry.planRevision.substring(0, entry.planRevision.length > 8 ? 8 : entry.planRevision.length)}'}'
                          : entry.stage,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: entry.error.isNotEmpty
                            ? AppPalette.danger(theme.colorScheme)
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (ArtifactEvidenceService.validHash(entry.artifactHash))
            Text(
              'Recorded proof for file revision ${entry.artifactHash.substring(0, 12)}. '
              'It does not apply to a replaced file.',
              style: theme.textTheme.bodySmall,
            )
          else
            const LocalizedLabel(
              'No file revision was recorded for this build.',
              'لم تُسجّل نسخة ملف لهذا البناء.',
            ),
          PktVerificationStatus(
            verification: entry.verification,
            exportStatus: entry.exportStatus,
            missingDevices: entry.missingDevices,
            missingLinks: entry.missingLinks,
            diskVerified: entry.diskVerified,
          ),
          if ((entry.planJson.isNotEmpty && widget.onOpenPlan != null) ||
              exists)
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 4,
                children: [
                  if (entry.planJson.isNotEmpty && widget.onOpenPlan != null)
                    TextButton.icon(
                      onPressed: () => widget.onOpenPlan!(
                        BuildRecord(
                          id: entry.sourceRecordId,
                          projectName: entry.project,
                          instruction:
                              'Open linked plan from generated .pkt history',
                          intentJson: entry.planJson,
                          target: entry.target,
                          success: false,
                          status: 'planned',
                          createdAt: entry.updatedAt,
                        ),
                      ),
                      icon: const Icon(Icons.account_tree_outlined, size: 17),
                      label: Text(
                        entry.status == PktBuildJobStatus.failed ||
                                entry.status == PktBuildJobStatus.cancelled
                            ? 'Resume from plan (restart export)'
                            : 'Open plan',
                      ),
                    ),
                  if (exists &&
                      entry.planJson.isNotEmpty &&
                      ArtifactEvidenceService.validHash(entry.artifactHash))
                    TextButton.icon(
                      icon: const Icon(Icons.network_check),
                      label: Text(
                        Localizations.localeOf(context).languageCode == 'ar'
                            ? 'فحص اتصال مباشر'
                            : 'Check live ping',
                      ),
                      onPressed: () {
                        final addresses = <String>{};
                        try {
                          final data = jsonDecode(entry.planJson);
                          if (data is Map && data['addressing'] is List) {
                            for (final row in data['addressing']) {
                              if (row is Map && row['ipCidr'] is String) {
                                addresses.add(
                                  (row['ipCidr'] as String).split('/').first,
                                );
                              }
                            }
                          }
                        } on FormatException {
                          /* Legacy record without a plan. */
                        }
                        if (addresses.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: LocalizedLabel(
                                'No planned IPv4 addresses available.',
                                'لا توجد عناوين IPv4 مخططة.',
                              ),
                            ),
                          );
                          return;
                        }
                        checkRuntimePing(context, entry, addresses);
                      },
                    ),
                  if (exists &&
                      ArtifactEvidenceService.validHash(entry.artifactHash))
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => LabFileWorkspace(
                            initialPath: entry.filePath,
                            initialHash: entry.artifactHash,
                            arabic:
                                Localizations.localeOf(context).languageCode ==
                                'ar',
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.description_outlined, size: 17),
                      label: const LocalizedLabel(
                        'Inspect reviewed file',
                        'فحص الملف المُراجع',
                      ),
                    ),
                  if (exists &&
                      ArtifactEvidenceService.validHash(entry.artifactHash))
                    TextButton.icon(
                      onPressed: _saving.contains(entry.id)
                          ? null
                          : () => _saveCopy(entry),
                      icon: _saving.contains(entry.id)
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_alt, size: 17),
                      label: const LocalizedLabel('Save copy', 'حفظ نسخة'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
