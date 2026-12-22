import 'dart:convert';

import 'package:flutter/material.dart';
import '../services/file_dialogs.dart';
import '../services/local_bug_recap.dart';

Future<void> showLocalBugRecap(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _BugRecapDialog());

class _BugRecapDialog extends StatefulWidget {
  const _BugRecapDialog();
  @override
  State<_BugRecapDialog> createState() => _BugRecapDialogState();
}

class _BugRecapDialogState extends State<_BugRecapDialog> {
  BugRecapFeature? _feature;
  BugRecapOutcome? _outcome;
  bool _includeSample = false;
  bool _saving = false;
  String? _notice;

  String _t(String en, String ar) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'ar' ? ar : en;

  String _featureLabel(BugRecapFeature f) => switch (f) {
    BugRecapFeature.practice => _t('Practice lab', 'مختبر التدريب'),
    BugRecapFeature.fileComparison => _t('File comparison', 'مقارنة الملفات'),
    BugRecapFeature.savedPlan => _t('Saved plan', 'الخطة المحفوظة'),
    BugRecapFeature.offlineCli => _t(
      'Offline console',
      'وحدة الأوامر دون اتصال',
    ),
    BugRecapFeature.navigation => _t('Screen navigation', 'التنقل بين الشاشات'),
  };
  String _outcomeLabel(BugRecapOutcome o) => switch (o) {
    BugRecapOutcome.failed => _t('Action failed', 'فشل الإجراء'),
    BugRecapOutcome.unexpectedResult => _t(
      'Unexpected result',
      'نتيجة غير متوقعة',
    ),
    BugRecapOutcome.missingFeedback => _t('No feedback', 'لم يظهر توضيح'),
    BugRecapOutcome.layoutIssue => _t('Layout issue', 'مشكلة في العرض'),
    BugRecapOutcome.notReproduced => _t(
      'Could not reproduce',
      'تعذّرت إعادة المشكلة',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final feature = _feature, outcome = _outcome;
    final recap = feature == null || outcome == null
        ? null
        : LocalBugRecap(
            feature,
            outcome,
            includeSyntheticSample: _includeSample,
          ).toShareableJson();
    return AlertDialog(
      scrollable: true,
      title: Text(_t('Save a local bug recap', 'احفظ ملخّص مشكلة محلياً')),
      content: SizedBox(
        width: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _t(
                'Only these selections leave this form. No chats, logs, addresses, file names or credentials. Nothing is sent.',
                'يتضمّن الملف الخيارات المحددة فقط، دون محادثات أو سجلات أو عناوين أو أسماء ملفات أو بيانات اعتماد. لا يُرسل شيء.',
              ),
            ),
            DropdownButton<BugRecapFeature>(
              isExpanded: true,
              value: feature,
              hint: Text(_t('Choose a feature', 'اختر الميزة')),
              items: [
                for (final f in BugRecapFeature.values)
                  DropdownMenuItem(value: f, child: Text(_featureLabel(f))),
              ],
              onChanged: _saving
                  ? null
                  : (f) => setState(() {
                      _feature = f;
                      _notice = null;
                    }),
            ),
            DropdownButton<BugRecapOutcome>(
              isExpanded: true,
              value: outcome,
              hint: Text(_t('Choose what happened', 'اختر ما حدث')),
              items: [
                for (final o in BugRecapOutcome.values)
                  DropdownMenuItem(value: o, child: Text(_outcomeLabel(o))),
              ],
              onChanged: _saving
                  ? null
                  : (o) => setState(() {
                      _outcome = o;
                      _notice = null;
                    }),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _includeSample,
              title: Text(
                _t('Include a fictional example', 'أرفق مثالاً افتراضياً'),
              ),
              onChanged: _saving
                  ? null
                  : (v) => setState(() {
                      _includeSample = v == true;
                      _notice = null;
                    }),
            ),
            if (recap != null)
              SelectableText(recap, textDirection: TextDirection.ltr),
            if (_notice != null)
              Semantics(liveRegion: true, child: Text(_notice!)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(_t('Close', 'إغلاق')),
        ),
        FilledButton(
          onPressed: recap == null || _saving ? null : () => _save(recap),
          child: Text(_t('Save recap JSON', 'احفظ ملف JSON')),
        ),
      ],
    );
  }

  Future<void> _save(String recap) async {
    setState(() {
      _saving = true;
      _notice = null;
    });
    try {
      final saved = await FileDialogs.instance.saveFile(
        fileName: 'netbuilder-bug-recap.json',
        mimeType: 'application/json',
        bytes: utf8.encode(recap),
        dialogTitle: _t('Save local bug recap', 'احفظ ملخّص المشكلة محلياً'),
      );
      if (mounted && saved != null) {
        setState(
          () => _notice = _t(
            'Recap saved. Nothing was sent.',
            'تم حفظ الملخّص دون إرسال أي شيء.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice = _t('Could not save the recap.', 'تعذّر حفظ الملخّص.'),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
