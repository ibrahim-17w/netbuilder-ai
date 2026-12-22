import 'package:flutter/material.dart';

import '../services/local_qa_gap_board.dart';

class LocalQaGapBoardScreen extends StatefulWidget {
  const LocalQaGapBoardScreen({super.key, required this.arabic});
  final bool arabic;

  @override
  State<LocalQaGapBoardScreen> createState() => _LocalQaGapBoardScreenState();
}

class _LocalQaGapBoardScreenState extends State<LocalQaGapBoardScreen> {
  final _input = TextEditingController();
  var _result = reviewLocalQaMachineLog('');
  bool _bad = false;
  bool _gapsOnly = false;

  String t(String en, String ar) => widget.arabic ? ar : en;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _review() {
    try {
      final next = reviewLocalQaMachineLog(_input.text);
      setState(() {
        _result = next;
        _bad = false;
      });
    } on FormatException {
      setState(() {
        _bad = true;
        _result = reviewLocalQaMachineLog('');
      });
    } finally {
      _input.clear();
    }
  }

  String _name(LocalQaSignal state) => switch (state) {
    LocalQaSignal.failed => t('Failed fixture', 'فشل الاختبار'),
    LocalQaSignal.notRun => t(
      'Not verified in this run',
      'لم يتحقق منه في هذه الجولة',
    ),
    LocalQaSignal.noFixture => t('No local fixture', 'لا يوجد اختبار محلي'),
    LocalQaSignal.passed => t('Passed local fixture', 'نجح الاختبار المحلي'),
  };

  @override
  Widget build(BuildContext context) {
    final ordered = localQaScenarios.toList()
      ..sort((a, b) {
        final order = _result.signals[a.title]!.index.compareTo(
          _result.signals[b.title]!.index,
        );
        return order != 0 ? order : a.title.compareTo(b.title);
      });
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Local test gaps', 'فجوات الاختبار المحلية')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Text(
            t(
              'Paste a local Flutter machine test log, not a chat or lab file. Only known fixture outcomes are matched, and the paste is cleared after review. Nothing is uploaded or saved.',
              'ألصق سجل اختبارات Flutter المحلي، لا محادثة أو ملف مختبر. تُطابق نتائج الاختبارات المعروفة فقط ويُمسح النص بعد المراجعة. لا يُرفع أو يُحفظ شيء.',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('qa-machine-log'),
            controller: _input,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: t(
                'Flutter machine JSON lines',
                'أسطر JSON من اختبارات Flutter',
              ),
            ),
          ),
          FilledButton(
            key: const Key('qa-review-log'),
            onPressed: _review,
            child: Text(t('Review local outcomes', 'راجع النتائج المحلية')),
          ),
          if (_bad)
            Text(
              t(
                'Invalid or oversized test log; no outcomes imported.',
                'سجل اختبارات غير صالح أو كبير؛ لم تستورد أي نتائج.',
              ),
            ),
          if (!_bad && _result.recognized > 0 && !_result.complete)
            Text(
              t(
                'Incomplete run: successful events do not count as verified.',
                'جولة غير مكتملة: لا تُحتسب النتائج الناجحة كتحقق.',
              ),
            ),
          SwitchListTile(
            value: _gapsOnly,
            onChanged: (v) => setState(() => _gapsOnly = v),
            title: Text(
              t('Gaps and failures only', 'الفجوات وحالات الفشل فقط'),
            ),
          ),
          for (final row in ordered)
            if (!_gapsOnly ||
                _result.signals[row.title] != LocalQaSignal.passed)
              ListTile(
                title: Text(row.title),
                subtitle: Text(
                  '${row.axis} • ${_name(_result.signals[row.title]!)}',
                ),
              ),
        ],
      ),
    );
  }
}
