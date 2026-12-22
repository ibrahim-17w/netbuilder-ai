import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/labs/graded_lab_catalog.dart';
import '../services/memory_service.dart';

/// Isolated editable copy of an assignment brief and outcome checklist.
/// This screen has no path to grading, submission history or simulator files.
class LabPracticeForkScreen extends StatefulWidget {
  final GradedLab lab;
  final MemoryService memory;
  final bool arabic;
  const LabPracticeForkScreen({
    super.key,
    required this.lab,
    required this.memory,
    required this.arabic,
  });

  @override
  State<LabPracticeForkScreen> createState() => _LabPracticeForkScreenState();
}

class _LabPracticeForkScreenState extends State<LabPracticeForkScreen> {
  final _brief = TextEditingController();
  final _notes = TextEditingController();
  List<String> _tasks = [];
  Set<int> _done = {};
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  bool _saved = false;
  String? _status;

  String _t(String en, String ar) => widget.arabic ? ar : en;
  GradedLab get _lab => widget.lab;
  // Keep localized copies distinct so switching language cannot silently
  // replace a learner's edits with the other language's template.
  String get _key =>
      'ungraded-lab-copy:${jsonEncode([_lab.id, _lab.rubricVersion, widget.arabic])}';

  @override
  void initState() {
    super.initState();
    _brief.text = _t(_lab.briefEn, _lab.briefAr);
    _tasks = List<String>.of(widget.arabic ? _lab.outcomesAr : _lab.outcomesEn);
    _load();
  }

  @override
  void dispose() {
    _brief.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final raw = await widget.memory.readPref(_key);
      if (!mounted) return;
      if (raw != null) {
        final value = jsonDecode(raw);
        if (value is! Map ||
            value['v'] != 1 ||
            value['source'] != _lab.id ||
            value['rubricVersion'] != _lab.rubricVersion ||
            value['brief'] is! String ||
            value['notes'] is! String ||
            value['tasks'] is! List ||
            value['done'] is! List) {
          throw const FormatException('Invalid practice copy');
        }
        final tasks = List<String>.from(value['tasks'] as List);
        final done = Set<int>.from(value['done'] as List);
        if (done.any((i) => i < 0 || i >= tasks.length)) {
          throw const FormatException('Invalid checklist');
        }
        _tasks = tasks;
        _done = done;
        _brief.text = value['brief'] as String;
        _notes.text = value['notes'] as String;
        _saved = true;
      }
      setState(() => _loading = false);
    } catch (_) {
      if (mounted) {
        setState(
          () => _status = _t(
            'Could not read the saved practice copy. Nothing was overwritten.',
            'تعذّرت قراءة النسخة التدريبية المحفوظة. لم يُستبدل أي شيء.',
          ),
        );
      }
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _status = null;
    });
    try {
      await widget.memory.setPref(
        _key,
        jsonEncode({
          'v': 1,
          'source': _lab.id,
          'rubricVersion': _lab.rubricVersion,
          'brief': _brief.text,
          'tasks': _tasks,
          'notes': _notes.text,
          'done': _done.toList(),
        }),
      );
      if (mounted) {
        setState(() {
          _dirty = false;
          _saved = true;
          _status = _t(
            'Practice copy saved on this device.',
            'حُفظت النسخة التدريبية على هذا الجهاز.',
          );
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _status = _t(
            'Could not save. Your edits are still open.',
            'تعذّر الحفظ. تعديلاتك لا تزال مفتوحة.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _edited() {
    if (!_dirty) {
      setState(() {
        _dirty = true;
        _status = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
    child: Scaffold(
      appBar: AppBar(
        title: Text(_t('Ungraded practice copy', 'نسخة تدريبية بلا تقييم')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            _t(
              'Source: ${_lab.title} • Rubric v${_lab.rubricVersion}',
              'المصدر: ${_lab.titleAr} • إصدار معايير التقييم ${_lab.rubricVersion}',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _t(
              'Edit this brief and mark your own progress. This copy never changes the original lab or its grades.',
              'عدّل الموجز وحدّد تقدّمك بنفسك. لا تغيّر هذه النسخة المختبر الأصلي أو درجاته.',
            ),
          ),
          if (_loading && _status == null) const LinearProgressIndicator(),
          if (!_loading) ...[
            const SizedBox(height: 12),
            TextField(
              key: const Key('practice-fork-brief'),
              controller: _brief,
              enabled: !_saving,
              onChanged: (_) => _edited(),
              maxLines: 5,
              maxLength: 8000,
              decoration: InputDecoration(
                labelText: _t('Practice brief', 'موجز التدريب'),
              ),
            ),
            for (var i = 0; i < _tasks.length; i++)
              CheckboxListTile(
                title: Text(_tasks[i]),
                value: _done.contains(i),
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                        if (value == true) {
                          _done.add(i);
                        } else {
                          _done.remove(i);
                        }
                        _dirty = true;
                        _status = null;
                      }),
              ),
            TextField(
              key: const Key('practice-fork-notes'),
              controller: _notes,
              enabled: !_saving,
              onChanged: (_) => _edited(),
              maxLines: 3,
              maxLength: 4000,
              decoration: InputDecoration(
                labelText: _t('Practice notes', 'ملاحظات التدريب'),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton(
                onPressed: _saving || (!_dirty && _saved) ? null : _save,
                child: Text(_t('Save practice copy', 'احفظ النسخة التدريبية')),
              ),
            ),
          ],
          if (_status != null)
            Semantics(liveRegion: true, child: Text(_status!)),
        ],
      ),
    ),
  );
}
