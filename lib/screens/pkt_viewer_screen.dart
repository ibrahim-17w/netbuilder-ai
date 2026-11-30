import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/labs/lab_compatibility.dart';
import '../services/labs/lab_submission_service.dart';
import '../services/pkt_plan_import_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/pkt_compatibility_panel.dart';
import '../widgets/topology_canvas.dart';

/// A read-only view of the saved file, with an explicitly labeled plan fallback.
class PktViewerScreen extends StatefulWidget {
  /// The built file this viewer is looking at - named in the header so a
  /// viewer opened for `office-lab.pkt` can be told apart from one opened
  /// for an earlier build.
  final String filePath;

  /// The plan the conversation holds (restored with the session, so a
  /// reopened chat still has it).
  final NetworkIntent? intent;

  /// The as-built canvas positions the engine echoed back
  /// (`layout.positions`, `[x, y]` per device name). Null or partial is
  /// fine: the canvas lays out whatever is missing.
  final Map<String, Offset>? positions;
  final List<String> buildWarnings;

  const PktViewerScreen({
    super.key,
    required this.filePath,
    required this.intent,
    this.positions,
    this.buildWarnings = const [],
  });

  @override
  State<PktViewerScreen> createState() => _PktViewerScreenState();
}

class _PktViewerScreenState extends State<PktViewerScreen> {
  late Future<
    ({LabFileInspection file, ImportedPktPlan? drawing, String? drawingError})
  >
  _read;

  @override
  void initState() {
    super.initState();
    _read = _readFile();
  }

  @override
  void didUpdateWidget(covariant PktViewerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filePath != widget.filePath) _read = _readFile();
  }

  Future<
    ({LabFileInspection file, ImportedPktPlan? drawing, String? drawingError})
  >
  _readFile() async {
    final file = await LabSubmissionService.inspectFile(path: widget.filePath);
    try {
      final drawing = await PktPlanImportService.fromBytesInBackground(
        file.bytes,
        projectName: file.name,
      );
      return (file: file, drawing: drawing, drawingError: null);
    } on Object catch (error) {
      // A readable save can still have a topology the viewer cannot draw.
      // Keep the decoded file (and its compatibility facts) and say what
      // failed instead of replacing both with a read error.
      return (file: file, drawing: null, drawingError: '$error');
    }
  }

  String get _fileName => widget.filePath.split(RegExp(r'[\\/]')).last;

  void _showReport(PktCompatibilityReport report) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.s16,
            0,
            AppTheme.s16,
            AppTheme.s16,
          ),
          child: PktCompatibilityPanel(report: report),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _read,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return Scaffold(
          appBar: AppBar(
            title: Text(_fileName.isEmpty ? 'Network viewer' : _fileName),
          ),
          body: const Center(child: CircularProgressIndicator()),
        );
      }
      final result = snapshot.data;
      final failure = snapshot.error;
      final report = result != null
          ? PktCompatibilityReport.fromInspection(
              result.file,
              extraLimitations: [
                if (result.drawingError != null)
                  'The saved file decoded, but the built-in viewer could not '
                      'draw its topology: ${result.drawingError}. The version '
                      'and inventory above still describe the decoded bytes.',
              ],
            )
          : failure is LabSubmitError
          ? PktCompatibilityReport.rejected(
              fileName: _fileName,
              kind: failure.kind,
              message: failure.message,
            )
          : null;
      final intent = result?.drawing?.intent ?? widget.intent;
      final evidence = result?.file.evidence;
      final devices = evidence?.devices.length ?? intent?.nodes.length;
      final links = evidence?.links.length ?? intent?.links.length;
      final warnings = {
        ...widget.buildWarnings,
        if (evidence != null && !evidence.inventoryComplete)
          'Some saved records could not be decoded. Counts include the records the reader could identify.',
        if (evidence != null &&
            (intent?.nodes.length != devices || intent?.links.length != links))
          'Some decoded devices or links are omitted from the diagram.',
        if (result?.drawingError case final error?)
          'The file decoded, but its topology could not be drawn: $error. The compatibility report still describes the decoded bytes.',
        if (result != null)
          for (final entry
              in (result.file.audit['findings'] as List? ?? const []).take(10))
            entry.toString(),
      };
      return Scaffold(
        appBar: AppBar(
          title: Text(_fileName.isEmpty ? 'Network viewer' : _fileName),
          actions: [
            if (report != null)
              IconButton(
                tooltip: 'File compatibility',
                onPressed: () => _showReport(report),
                icon: const Icon(Icons.fact_check_outlined),
              ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppTheme.s12),
              child: Wrap(
                spacing: AppTheme.s8,
                runSpacing: AppTheme.s8,
                children: [
                  AppTag(
                    label: evidence != null ? 'Decoded file' : 'Plan preview',
                    tone: evidence != null ? AppTone.accent : AppTone.warning,
                  ),
                  if (report != null)
                    AppTag(
                      label: 'Packet Tracer ${report.displayVersion}',
                      tone: report.hasVersion ? AppTone.info : AppTone.warning,
                      icon: Icons.tag,
                      mono: true,
                    ),
                  if (report?.isPartial == true)
                    const AppTag(
                      label: 'Partly readable',
                      tone: AppTone.warning,
                      icon: Icons.report_outlined,
                    ),
                  if (devices != null) AppTag(label: '$devices devices'),
                  if (links != null) AppTag(label: '$links cables'),
                ],
              ),
            ),
            if (evidence == null)
              AppBanner(
                tone: AppTone.warning,
                message:
                    report?.problem ??
                    'The saved file could not be read. Counts and the diagram come from the available plan.',
              ),
            if (warnings.isNotEmpty)
              ExpansionTile(
                title: Text('File and build findings (${warnings.length})'),
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final warning in warnings)
                          ListTile(title: Text(warning)),
                      ],
                    ),
                  ),
                ],
              ),
            Expanded(
              child: intent == null || intent.nodes.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppTheme.s16),
                        child: Text(
                          result?.drawingError != null
                              ? 'The file decoded, but its topology could not be drawn. Open File compatibility for the version, inventory and limitations that were read.'
                              : 'Open a readable .pkt to view its topology.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.all(AppTheme.s8),
                      child: TopologyCanvas(
                        intent: intent,
                        layout: evidence == null
                            ? widget.positions
                            : intent.layout,
                        allowNodeDrag: false,
                      ),
                    ),
            ),
          ],
        ),
      );
    },
  );
}
