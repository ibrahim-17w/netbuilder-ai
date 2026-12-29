import 'dart:async';

import 'package:flutter/material.dart';

import '../services/labs/study_pack.dart';
import '../services/labs/study_outcome_store.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/question_topology_view.dart';

/// Original practice questions with explanations, in Study or Exam form.
///
/// Exam mode withholds the explanation until the set is finished; Study mode
/// explains each answer immediately. These questions are not graded against a
/// .pkt and never mix with a lab attempt's history.
class LabStudyScreen extends StatefulWidget {
  final bool arabic;
  final List<StudyQuestion>? assignedQuestions;

  const LabStudyScreen({
    super.key,
    this.arabic = false,
    this.assignedQuestions,
  });

  @override
  State<LabStudyScreen> createState() => _LabStudyScreenState();
}

class _LabStudyScreenState extends State<LabStudyScreen> {
  String? _topic;
  String? _level;
  bool _exam = false;
  int _index = 0;
  bool _finished = false;
  final Map<String, int> _answers = {};
  final Set<String> _recordedFirstAnswers = {};

  bool get _ar => widget.arabic;

  String _t(String en, String ar) => _ar ? ar : en;

  List<StudyQuestion> get _questions =>
      widget.assignedQuestions ??
      StudyPack.filtered(topic: _topic, level: _level);

  StudyQuestion? get _current {
    final questions = _questions;
    if (questions.isEmpty || _index >= questions.length) return null;
    return questions[_index];
  }

  void _answer(int choice) {
    final question = _current;
    if (question == null) return;
    setState(() => _answers[question.id] = choice);
    if (!_exam && _recordedFirstAnswers.add(question.id)) {
      unawaited(
        StudyOutcomeStore.record(question, choice).catchError((Object _) {}),
      );
    }
  }

  void _next() {
    final questions = _questions;
    if (_index + 1 >= questions.length) {
      setState(() => _finished = true);
    } else {
      setState(() => _index++);
    }
  }

  void _restart() {
    setState(() {
      _index = 0;
      _finished = false;
      _answers.clear();
      _recordedFirstAnswers.clear();
    });
  }

  Future<bool> _confirmReset() async {
    if (_answers.isEmpty || _finished) return true;
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => Directionality(
            textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
            child: AlertDialog(
              title: Text(
                _t('Start a different question set?', 'بدء مجموعة أسئلة أخرى؟'),
              ),
              content: Text(
                _t(
                  'Changing the format or filters clears answers in this set. Your saved study history is kept.',
                  'تغيير الوضع أو التصفية يمسح إجابات المجموعة الحالية. يبقى سجل دراستك محفوظاً.',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(_t('Keep this set', 'احتفظ بهذه المجموعة')),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text(_t('Change set', 'غيّر المجموعة')),
                ),
              ],
            ),
          ),
        ) ??
        false;
  }

  Future<void> _setMode(bool exam) async {
    if (exam == _exam || !await _confirmReset() || !mounted) return;
    setState(() => _exam = exam);
    _restart();
  }

  Future<void> _setFilters({
    required String? topic,
    required String? level,
  }) async {
    if ((topic == _topic && level == _level) ||
        !await _confirmReset() ||
        !mounted) {
      return;
    }
    setState(() {
      _topic = topic;
      _level = level;
    });
    _restart();
  }

  String _topicLabel(String topic) => _ar ? _topicAr(topic) : topic;
  String _levelLabel(String level) => level == StudyPack.ccnpPilot
      ? _t('CCNP pilot', 'أسئلة CCNP تجريبية')
      : level;

  Widget _filters(int count, ThemeData theme) {
    final summary = [
      if (_topic != null) _topicLabel(_topic!),
      if (_level != null) _levelLabel(_level!),
      _t('$count matching questions', 'عدد الأسئلة المطابقة: $count'),
    ].join(' · ');

    Widget group(String title, List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.labelLarge),
        const SizedBox(height: AppTheme.s6),
        Wrap(spacing: AppTheme.s6, runSpacing: AppTheme.s6, children: children),
      ],
    );
    return AppPanel(
      dense: true,
      child: ExpansionTile(
        key: const PageStorageKey('study-question-filters'),
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: AppTheme.s8),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(_t('Topic and difficulty', 'الموضوع والمستوى')),
        subtitle: Text(summary),
        children: [
          group(_t('Topic', 'الموضوع'), [
            ChoiceChip(
              label: Text(_t('All topics', 'كل المواضيع')),
              selected: _topic == null,
              onSelected: (_) => _setFilters(topic: null, level: _level),
            ),
            for (final topic in StudyPack.topics)
              ChoiceChip(
                label: Text(_topicLabel(topic)),
                selected: _topic == topic,
                onSelected: (_) => _setFilters(topic: topic, level: _level),
              ),
          ]),
          const SizedBox(height: AppTheme.s12),
          group(_t('Difficulty', 'المستوى'), [
            ChoiceChip(
              label: Text(_t('All levels', 'كل المستويات')),
              selected: _level == null,
              onSelected: (_) => _setFilters(topic: _topic, level: null),
            ),
            for (final level in StudyPack.levels)
              ChoiceChip(
                label: Text(_levelLabel(level)),
                selected: _level == level,
                onSelected: (_) => _setFilters(topic: _topic, level: level),
              ),
          ]),
        ],
      ),
    );
  }

  int get _correct => _questions
      .where((question) => _answers[question.id] == question.answer)
      .length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('CCNA practice questions', 'أسئلة تدريب CCNA')),
          leading: const BackButton(),
        ),
        body: AppPage(
          maxWidth: 860,
          header: AppPageHeader(
            eyebrow: _t('Study mode', 'وضع الدراسة'),
            title: widget.assignedQuestions == null
                ? _t('Original practice questions', 'أسئلة تدريب أصلية')
                : _t('Retry missed questions', 'أعد الأسئلة الفائتة'),
            description: _t(
              'Original questions written for NetBuilder, mapped to published '
                  'CCNA 200-301 domains with a small CCNP Enterprise pilot. '
                  'Study explains each answer; Exam reveals feedback at the end.',
              'أسئلة أصلية كُتبت لـ NetBuilder، مرتبطة بنطاقات CCNA 200-301 '
                  'المنشورة مع مجموعة تجريبية صغيرة من CCNP Enterprise. '
                  'دراسة تشرح كل إجابة، والاختبار يكشف التغذية الراجعة في النهاية.',
            ),
          ),
          children: [
            AppPanel(
              title: _t('Format', 'الصيغة'),
              children: [
                Wrap(
                  spacing: AppTheme.s8,
                  runSpacing: AppTheme.s8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ChoiceChip(
                      selected: !_exam,
                      avatar: const Icon(Icons.school_outlined, size: 16),
                      label: Text(_t('Study', 'دراسة')),
                      onSelected: (_) => _setMode(false),
                    ),
                    ChoiceChip(
                      selected: _exam,
                      avatar: const Icon(Icons.quiz_outlined, size: 16),
                      label: Text(_t('Exam', 'اختبار')),
                      onSelected: (_) => _setMode(true),
                    ),
                    if (_exam)
                      Text(
                        _t(
                          'Feedback is hidden until you finish the set.',
                          'التغذية الراجعة مخفية حتى تُكمل المجموعة.',
                        ),
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppTheme.s10),
            if (widget.assignedQuestions == null)
              _filters(_questions.length, theme),
            const SizedBox(height: AppTheme.s12),
            if (_questions.isEmpty)
              AppPanel(
                title: _t(
                  'No question matches these filters.',
                  'لا توجد أسئلة مطابقة لهذه التصفية.',
                ),
                children: [
                  if (_topic != null || _level != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton(
                        onPressed: () => _setFilters(topic: null, level: null),
                        child: Text(_t('Clear filters', 'امسح التصفية')),
                      ),
                    ),
                ],
              )
            else if (_finished)
              _results(theme)
            else
              _question(theme),
          ],
        ),
      ),
    );
  }

  String _topicAr(String topic) => switch (topic) {
    'Subnetting' => 'التقسيم الفرعي',
    'Switching' => 'التبديل',
    'Routing' => 'التوجيه',
    _ => topic,
  };

  Widget _question(ThemeData theme) {
    final question = _current!;
    final questions = _questions;
    final chosen = _answers[question.id];
    final reveal = !_exam && chosen != null;
    return AppPanel(
      title: _t(
        'Question ${_index + 1} of ${questions.length}',
        'السؤال ${_index + 1} من ${questions.length}',
      ),
      subtitle: '${question.level} · ${question.objective}',
      children: [
        Text(
          _ar ? question.promptAr : question.prompt,
          style: theme.textTheme.titleMedium,
        ),
        QuestionTopologyView(labels: question.topology),
        const SizedBox(height: AppTheme.s10),
        for (final choice in question.displayedChoiceIndices)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTheme.s6),
            child: _choice(
              theme,
              text: _ar ? question.choicesAr[choice] : question.choices[choice],
              selected: chosen == choice,
              correct: reveal ? choice == question.answer : null,
              onTap: () => _answer(choice),
            ),
          ),
        if (reveal) ...[
          const SizedBox(height: AppTheme.s8),
          AppBanner(
            tone: chosen == question.answer ? AppTone.success : AppTone.danger,
            title: chosen == question.answer
                ? _t('Correct', 'إجابة صحيحة')
                : _t('Not quite', 'ليست الإجابة الصحيحة'),
            message: _ar ? question.explanationAr : question.explanation,
          ),
        ],
        const SizedBox(height: AppTheme.s10),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            if (_index > 0)
              OutlinedButton(
                onPressed: () => setState(() => _index--),
                child: Text(_t('Previous', 'السابق')),
              ),
            FilledButton(
              onPressed: chosen == null ? null : _next,
              child: Text(
                _index + 1 == questions.length
                    ? _t('Finish', 'إنهاء')
                    : _t('Next', 'التالي'),
              ),
            ),
            if (!_exam && chosen != null)
              TextButton(
                onPressed: () => setState(() => _answers.remove(question.id)),
                child: Text(_t('Try again', 'أعد المحاولة')),
              ),
          ],
        ),
      ],
    );
  }

  Widget _choice(
    ThemeData theme, {
    required String text,
    required bool selected,
    required bool? correct,
    required VoidCallback onTap,
  }) {
    final scheme = theme.colorScheme;
    final border = correct == null
        ? scheme.outlineVariant
        : correct
        ? AppPalette.success(scheme)
        : selected
        ? AppPalette.danger(scheme)
        : scheme.outlineVariant;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.rMd),
      child: Container(
        padding: const EdgeInsets.all(AppTheme.s10),
        decoration: BoxDecoration(
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(AppTheme.rMd),
          color: selected ? border.withValues(alpha: 0.08) : scheme.surface,
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 18,
            ),
            const SizedBox(width: AppTheme.s8),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(text, textAlign: TextAlign.left),
              ),
            ),
            if (correct == true)
              Icon(Icons.check, size: 18, color: AppPalette.success(scheme)),
          ],
        ),
      ),
    );
  }

  Widget _results(ThemeData theme) {
    final questions = _questions;
    final wrong = questions.length - _correct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppBanner(
          tone: wrong == 0 ? AppTone.success : AppTone.info,
          title: _t(
            'Score: $_correct of ${questions.length}',
            'النتيجة: $_correct من ${questions.length}',
          ),
          message: _t(
            'Explanations are shown for every question below.',
            'تظهر الشروح لكل سؤال أدناه.',
          ),
        ),
        const SizedBox(height: AppTheme.s10),
        for (final question in questions)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTheme.s8),
            child: AppPanel(
              title: _ar ? question.promptAr : question.prompt,
              subtitle: '${question.topic} · ${question.level}',
              children: [
                Text(
                  _answers[question.id] == question.answer
                      ? _t('Your answer was correct.', 'إجابتك كانت صحيحة.')
                      : _t(
                          'Your answer: '
                              '${_answers[question.id] == null
                                  ? 'none'
                                  : _ar
                                  ? question.choicesAr[_answers[question.id]!]
                                  : question.choices[_answers[question.id]!]}. '
                              'Correct: ${_ar ? question.choicesAr[question.answer] : question.choices[question.answer]}.',
                          'إجابتك: '
                              '${_answers[question.id] == null
                                  ? 'لا شيء'
                                  : _ar
                                  ? question.choicesAr[_answers[question.id]!]
                                  : question.choices[_answers[question.id]!]}. '
                              'الصحيحة: ${_ar ? question.choicesAr[question.answer] : question.choices[question.answer]}.',
                        ),
                ),
                const SizedBox(height: AppTheme.s6),
                Text(
                  _ar ? question.explanationAr : question.explanation,
                  textAlign: _ar ? TextAlign.right : TextAlign.left,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        const SizedBox(height: AppTheme.s6),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            onPressed: _restart,
            icon: const Icon(Icons.refresh, size: 18),
            label: Text(_t('Start again', 'ابدأ من جديد')),
          ),
        ),
      ],
    );
  }
}
