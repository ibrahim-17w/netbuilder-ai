import 'package:flutter/material.dart';

import '../services/labs/lab_teaching_moment.dart';
import '../theme/app_kit.dart';

class LabTeachingMomentsPanel extends StatelessWidget {
  const LabTeachingMomentsPanel({
    super.key,
    required this.bookmarks,
    required this.arabic,
    required this.isAvailable,
    required this.open,
    required this.remove,
  });
  final List<LabTeachingMoment> bookmarks;
  final bool arabic;
  final bool Function(LabTeachingMoment) isAvailable;
  final ValueChanged<LabTeachingMoment> open;
  final ValueChanged<LabTeachingMoment> remove;
  String _t(String en, String ar) => arabic ? ar : en;

  String _date(String value) {
    final date = DateTime.tryParse(value)?.toLocal();
    if (date == null) return '';
    String pad(int part) => part.toString().padLeft(2, '0');
    return '${date.year}-${pad(date.month)}-${pad(date.day)} '
        '${pad(date.hour)}:${pad(date.minute)}:${pad(date.second)}';
  }

  @override
  Widget build(BuildContext context) => AppPanel(
    icon: Icons.bookmark_outline,
    title: _t('Teaching bookmarks', 'العلامات التعليمية'),
    subtitle: _t(
      'Saved only on this device. Notes are not included in receipts or exports.',
      'محفوظة على هذا الجهاز فقط. لا تظهر الملاحظات في الإيصالات أو التصدير.',
    ),
    children: [
      for (final row in bookmarks)
        ListTile(
          key: ValueKey('moment-${row.index}-${row.attemptId}'),
          contentPadding: EdgeInsets.zero,
          title: Text(arabic ? row.titleAr : row.title),
          subtitle: Text(
            [
              _date(row.at),
              if (!isAvailable(row))
                _t(
                  'Original attempt unavailable. This note is still saved.',
                  'المحاولة الأصلية غير متاحة. الملاحظة ما زالت محفوظة.',
                ),
              if (row.note.isNotEmpty) row.note,
            ].join('\n'),
          ),
          onTap: isAvailable(row) ? () => open(row) : null,
          trailing: IconButton(
            tooltip: _t('Remove teaching bookmark', 'احذف العلامة التعليمية'),
            onPressed: () => remove(row),
            icon: const Icon(Icons.bookmark_remove_outlined),
          ),
        ),
    ],
  );
}

Future<String?> askForTeachingNote(
  BuildContext context, {
  required String title,
  required bool arabic,
  required String previous,
}) => showDialog<String>(
  context: context,
  builder: (_) =>
      _TeachingNoteDialog(title: title, arabic: arabic, previous: previous),
);

class _TeachingNoteDialog extends StatefulWidget {
  const _TeachingNoteDialog({
    required this.title,
    required this.arabic,
    required this.previous,
  });
  final String title;
  final bool arabic;
  final String previous;

  @override
  State<_TeachingNoteDialog> createState() => _TeachingNoteDialogState();
}

class _TeachingNoteDialogState extends State<_TeachingNoteDialog> {
  late final _note = TextEditingController(text: widget.previous);
  String _t(String en, String ar) => widget.arabic ? ar : en;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
    child: AlertDialog(
      title: Text(_t('Bookmark teaching moment', 'احفظ هذه اللحظة التعليمية')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title),
            TextField(
              key: const ValueKey('private-teaching-note'),
              controller: _note,
              minLines: 1,
              maxLines: 4,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: _t(
                  'Private note (optional)',
                  'ملاحظة خاصة (اختيارية)',
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_t('Cancel', 'إلغاء')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _note.text),
          child: Text(_t('Save bookmark', 'احفظ العلامة')),
        ),
      ],
    ),
  );
}
