import 'package:flutter/material.dart';

import '../services/labs/lab_grading.dart';
import '../services/labs/lab_study_feedback.dart';

class LabProgressiveHintTile extends StatefulWidget {
  const LabProgressiveHintTile({
    super.key,
    required this.objective,
    required this.arabic,
  });
  final LabObjective objective;
  final bool arabic;

  @override
  State<LabProgressiveHintTile> createState() => _LabProgressiveHintTileState();
}

class _LabProgressiveHintTileState extends State<LabProgressiveHintTile> {
  int _shown = 0;
  String _t(String en, String ar) => widget.arabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final hint = LabStudyHint.forObjective(widget.objective);
    final count = hint.command == null ? 2 : 3;
    final objective = widget.objective;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(_t(objective.title, objective.titleAr)),
      children: [
        if (_shown > 0)
          ListTile(
            title: Text(_t('Concept', 'المفهوم')),
            subtitle: Text(_t(hint.concept, hint.conceptAr)),
          ),
        if (_shown > 1)
          ListTile(
            title: Text(_t('What to inspect', 'ما الذي تفحصه؟')),
            subtitle: Text(_t(hint.inspect, hint.inspectAr)),
          ),
        if (_shown > 2 && hint.command != null)
          ListTile(
            title: Text(
              _t(
                'Read-only simulator example',
                'مثال للاستعلام فقط داخل المحاكي',
              ),
            ),
            subtitle: SelectableText(
              hint.command!,
              textDirection: TextDirection.ltr,
            ),
          ),
        if (_shown < count)
          OutlinedButton(
            onPressed: () => setState(() => _shown++),
            child: Text(
              _t(
                'Reveal hint ${_shown + 1} of $count',
                'اعرض التلميح ${_shown + 1} من $count',
              ),
            ),
          ),
      ],
    );
  }
}

class LabTeachback extends StatefulWidget {
  const LabTeachback({super.key, required this.grade, required this.arabic});
  final LabGrade grade;
  final bool arabic;

  @override
  State<LabTeachback> createState() => _LabTeachbackState();
}

class _LabTeachbackState extends State<LabTeachback> {
  int _index = 0;
  LabObjectiveStatus? _choice;
  bool _checked = false;
  final _reason = TextEditingController();
  String _t(String en, String ar) => widget.arabic ? ar : en;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.grade.results;
    if (rows.isEmpty) return const SizedBox.shrink();
    final row = rows[_index];
    final observed = _t(row.observed, row.observedAr);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(_t('Explain your result', 'اشرح نتيجتك')),
      children: [
        Text(
          _t(
            'Pick one objective and explain what the saved evidence can prove. This practice does not change your grade.',
            'اختر معياراً واشرح ما يمكن للدليل المحفوظ إثباته. هذا التدريب لا يغيّر درجتك.',
          ),
        ),
        DropdownButton<int>(
          isExpanded: true,
          value: _index,
          items: [
            for (final (i, r) in rows.indexed)
              DropdownMenuItem(
                value: i,
                child: Text(
                  _t(r.objective.title, r.objective.titleAr),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (i) {
            if (i != null) {
              _reason.clear();
              setState(() {
                _index = i;
                _choice = null;
                _checked = false;
              });
            }
          },
        ),
        Text(
          observed.isEmpty
              ? _t('No saved observation.', 'لا توجد ملاحظة محفوظة.')
              : observed,
        ),
        DropdownButton<LabObjectiveStatus>(
          isExpanded: true,
          value: _choice,
          hint: Text(
            _t('What does this evidence show?', 'ماذا يثبت هذا الدليل؟'),
          ),
          items: [
            DropdownMenuItem(
              value: LabObjectiveStatus.passed,
              child: Text(_t('Requirement observed', 'تحقق الشرط في الدليل')),
            ),
            DropdownMenuItem(
              value: LabObjectiveStatus.failed,
              child: Text(_t('Mismatch observed', 'رُصد عدم تطابق')),
            ),
            DropdownMenuItem(
              value: LabObjectiveStatus.notChecked,
              child: Text(_t('Insufficient evidence', 'الدليل غير كافٍ')),
            ),
          ],
          onChanged: (choice) => setState(() {
            _choice = choice;
            _checked = false;
          }),
        ),
        TextField(
          controller: _reason,
          maxLines: 2,
          maxLength: 400,
          decoration: InputDecoration(
            labelText: _t(
              'Reason in your own words (optional)',
              'اشرح السبب بكلماتك (اختياري)',
            ),
          ),
        ),
        OutlinedButton(
          onPressed: _choice == null
              ? null
              : () => setState(() => _checked = true),
          child: Text(_t('Check evidence choice', 'تحقّق من اختيار الدليل')),
        ),
        if (_checked)
          Text(
            observed.trim().isEmpty
                ? _t(
                    'The evidence choice is unassessed because no observation is available.',
                    'لم يُقيّم اختيار الدليل لعدم توفر ملاحظة.',
                  )
                : _choice == row.status
                ? _t(
                    'Your choice matches the saved evidence.',
                    'اختيارك يطابق الدليل المحفوظ.',
                  )
                : _t(
                    'Your choice does not match the saved evidence. Recheck the observation above.',
                    'اختيارك لا يطابق الدليل المحفوظ. راجع الملاحظة أعلاه.',
                  ),
          ),
        Text(
          _t(
            'Written reasoning is not assessed or saved. This does not establish live network behavior.',
            'لا يُقيّم الشرح المكتوب ولا يُحفظ. ولا يثبت هذا السلوك الفعلي للشبكة.',
          ),
        ),
      ],
    );
  }
}
