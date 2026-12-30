import '../l10n/localized_label.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/file_dialogs.dart';
import '../services/lab_handout.dart';

Future<void> showLabHandoutDialog(BuildContext context, LabHandout documents) =>
    showDialog<void>(
      context: context,
      builder: (_) => _LabHandoutDialog(documents),
    );

class _LabHandoutDialog extends StatefulWidget {
  const _LabHandoutDialog(this.documents);
  final LabHandout documents;
  @override
  State<_LabHandoutDialog> createState() => _LabHandoutDialogState();
}

class _LabHandoutDialogState extends State<_LabHandoutDialog> {
  bool _answers = false;
  @override
  Widget build(BuildContext context) {
    final text = _answers
        ? widget.documents.answerKey
        : widget.documents.student;
    final label = _answers ? 'answer key' : 'student handout';
    return AlertDialog(
      scrollable: true,
      title: const LocalizedLabel(
        'Lab handout and answer key',
        'ورقة المختبر ونموذج الإجابة',
      ),
      content: SizedBox(
        width: 640,
        child: Column(
          children: [
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const LocalizedLabel('Student handout', 'ورقة الطالب'),
                  selected: !_answers,
                  onSelected: (_) => setState(() => _answers = false),
                ),
                ChoiceChip(
                  label: const LocalizedLabel(
                    'Instructor answer key',
                    'نموذج إجابة المدرّس',
                  ),
                  selected: _answers,
                  onSelected: (_) => setState(() => _answers = true),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: SingleChildScrollView(
                key: ValueKey(_answers),
                child: SelectableText(text, textDirection: TextDirection.ltr),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const LocalizedLabel('Close', 'إغلاق'),
        ),
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: LocalizedLabel.message('Copied {0}', 'نُسخ {0}', [
                    '$label',
                  ]),
                ),
              );
            }
          },
          child: LocalizedLabel.message('Copy {0}', 'نسخ {0}', ['$label']),
        ),
        FilledButton(
          onPressed: () async {
            try {
              await FileDialogs.instance.saveFile(
                dialogTitle: 'Save $label',
                fileName: _answers
                    ? 'lab-answer-key.md'
                    : 'lab-student-handout.md',
                bytes: Uint8List.fromList(utf8.encode(text)),
              );
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: LocalizedLabel(
                      'Could not save the document.',
                      'تعذر حفظ المستند.',
                    ),
                  ),
                );
              }
            }
          },
          child: LocalizedLabel.message('Save {0}', 'حفظ {0}', ['$label']),
        ),
      ],
    );
  }
}
