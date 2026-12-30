import '../l10n/localized_label.dart';
import 'dart:convert';
import 'dart:typed_data';

import '../services/file_dialogs.dart';
import 'package:flutter/material.dart';

import '../services/engineering_doc_export_service.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import 'app_dialogs.dart';

enum _DocFormat {
  markdown('HLD / LLD Markdown', 'md'),
  ipamCsv('IPAM CSV', 'csv'),
  cablingCsv('Cabling CSV', 'csv'),
  mermaid('Mermaid Diagram', 'mmd'),
  svg('SVG Topology', 'svg'),
  html('HTML Report', 'html');

  final String label;
  final String ext;
  const _DocFormat(this.label, this.ext);
}

/// Shows an interactive engineering documentation export preview dialog with
/// copy & file-save actions across all 5 generated formats.
Future<void> showEngineeringDocsDialog(
  BuildContext context,
  EngineeringDocBundle bundle,
) => showDialog<void>(
  context: context,
  builder: (_) => _EngineeringDocsDialog(bundle: bundle),
);

class _EngineeringDocsDialog extends StatefulWidget {
  final EngineeringDocBundle bundle;
  const _EngineeringDocsDialog({required this.bundle});

  @override
  State<_EngineeringDocsDialog> createState() => _EngineeringDocsDialogState();
}

class _EngineeringDocsDialogState extends State<_EngineeringDocsDialog> {
  _DocFormat _selected = _DocFormat.markdown;

  String _contentFor(_DocFormat f) => switch (f) {
    _DocFormat.markdown => widget.bundle.hldLldMarkdown,
    _DocFormat.ipamCsv => widget.bundle.ipamCsv,
    _DocFormat.cablingCsv => widget.bundle.cablingCsv,
    _DocFormat.mermaid => widget.bundle.mermaidDiagram,
    _DocFormat.svg => widget.bundle.svgDiagram,
    _DocFormat.html => widget.bundle.htmlReport,
  };

  Future<void> _saveToFile() async {
    final text = _contentFor(_selected);
    final slug = widget.bundle.projectName.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9_-]+'),
      '-',
    );
    final fileName = '$slug-${_selected.name}.${_selected.ext}';
    final bytes = utf8.encode(text);
    try {
      final uri = await FileDialogs.instance.saveFile(
        dialogTitle: 'Save ${_selected.label}',
        fileName: fileName,
        bytes: Uint8List.fromList(bytes),
      );
      final path = fileDialogPath(uri);
      if (path == null) return;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message('Saved {0}', 'حُفظ {0}', [
            '$fileName',
          ]),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Could not save file: {0}',
            'تعذّر حفظ الملف — {0}',
            ['$e'],
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _contentFor(_selected);
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: LocalizedLabel.message(
        '{0} — Engineering Docs',
        '{0} — المستندات الهندسية',
        ['${widget.bundle.projectName}'],
      ),
      content: SizedBox(
        width: 720,
        height: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppTheme.s6,
              runSpacing: AppTheme.s6,
              children: [
                for (final f in _DocFormat.values)
                  ChoiceChip(
                    label: Text(f.label),
                    selected: _selected == f,
                    onSelected: (_) => setState(() => _selected = f),
                  ),
              ],
            ),
            const SizedBox(height: AppTheme.s10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(AppTheme.s12),
                decoration: BoxDecoration(
                  color: AppPalette.panelAlt(scheme),
                  borderRadius: BorderRadius.circular(AppTheme.rMd),
                  border: Border.all(color: AppPalette.hairline(scheme)),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    content,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const LocalizedLabel('Close', 'إغلاق'),
        ),
        OutlinedButton.icon(
          onPressed: _saveToFile,
          icon: const Icon(Icons.save_alt, size: 18),
          label: LocalizedLabel.message('Save .{0}', 'حفظ بصيغة ‎.{0}', [
            '${_selected.ext}',
          ]),
        ),
        FilledButton.icon(
          onPressed: () =>
              copyText(context, content, message: 'Copied ${_selected.label}'),
          icon: const Icon(Icons.copy_all_outlined, size: 18),
          label: const LocalizedLabel('Copy', 'نسخ'),
        ),
      ],
    );
  }
}
