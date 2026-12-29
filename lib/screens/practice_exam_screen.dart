import 'dart:async';
import 'dart:convert';

import '../services/file_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:provider/provider.dart';

import '../services/labs/graded_lab_catalog.dart';
import '../services/labs/lab_compatibility.dart';
import '../services/labs/lab_grading.dart';
import '../services/labs/lab_starter_export.dart';
import '../services/labs/lab_submission_service.dart';
import '../services/labs/practice_exam.dart';
import '../services/labs/adaptive_exam_case.dart';
import 'adaptive_exam_drill_screen.dart';
import '../services/labs/study_pack.dart';
import '../services/memory_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../widgets/pkt_compatibility_panel.dart';
import '../widgets/question_topology_view.dart';
import 'lab_file_workspace.dart';
import 'lab_challenge_screen.dart';
import 'lab_study_screen.dart';
import '../services/labs/lab_troubleshooting.dart';

class PracticeExamScreen extends StatefulWidget {
  final bool arabic;
  final ValueChanged<String> onReviewLab;

  const PracticeExamScreen({
    super.key,
    this.arabic = false,
    required this.onReviewLab,
  });

  @override
  State<PracticeExamScreen> createState() => _PracticeExamScreenState();
}

class _PracticeExamScreenState extends State<PracticeExamScreen> {
  late final PracticeExamStore _store;
  late final MemoryService _memory;
  static const _navKey = 'netbuilder.exam-navigation.v1';
  Future<void> _navWrites = Future<void>.value();
  final _flagged = <String>{};
  PracticeExamAttempt? _attempt;
  PracticeExamAttempt? _historyReport;
  PracticeExamForm? _selectedForm;
  bool _loading = true;
  bool _busy = false;
  bool _loadFailed = false;
  bool _timeoutSaveFailed = false;
  String? _error;
  String? _notice;
  int _section = 0;
  int _question = 0;
  DateTime _now = DateTime.now();
  Timer? _ticker;

  bool get _ar => widget.arabic;
  String _t(String en, String ar) => _ar ? ar : en;

  @override
  void initState() {
    super.initState();
    _memory = context.read<MemoryService>();
    _store = PracticeExamStore(_memory);
    unawaited(_load());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
      _timeoutSaveFailed = false;
      _error = null;
    });
    try {
      final attempt = await _store.load();
      if (!mounted) return;
      _attempt = attempt;
      if (attempt != null && !attempt.finished) {
        final next = attempt.form.questions.indexWhere(
          (question) => !attempt.answers.containsKey(question.id),
        );
        if (next < 0) {
          final missing = attempt.form.labs.indexWhere(
            (lab) => !attempt.grades.containsKey(lab.id),
          );
          _section = missing < 0 ? 0 : missing + 1;
        } else {
          _question = next;
        }
        await _restoreNavigation(attempt);
      }
    } catch (_) {
      if (!mounted) return;
      _loadFailed = true;
      _error = _t(
        'Could not reopen the local exam attempt.',
        'تعذّر فتح محاولة الاختبار المحفوظة.',
      );
    }
    if (!mounted) return;
    setState(() => _loading = false);
    _refreshTimer();
  }

  Future<void> _restoreNavigation(PracticeExamAttempt attempt) async {
    try {
      final raw = await _memory.readPref(_navKey);
      if (raw == null || raw.length > 10000 || !mounted) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map ||
          decoded['attempt'] != attempt.id ||
          decoded['form'] != attempt.form.id) {
        return;
      }
      final question = decoded['question'];
      final section = decoded['section'];
      if (question is int &&
          question >= 0 &&
          question < attempt.form.questions.length) {
        _question = question;
      }
      if (section is int &&
          section >= 0 &&
          section <= attempt.form.labs.length) {
        _section = section;
      }
      final ids = decoded['flagged'];
      if (ids is List) {
        _flagged.addAll(
          attempt.form.questions.map((q) => q.id).where(ids.contains),
        );
      }
    } catch (_) {
      // Navigation metadata is optional; answer and grade history is separate.
    }
  }

  void _navigate(VoidCallback change) {
    final attempt = _attempt;
    if (_busy || attempt == null || !attempt.accepts(DateTime.now())) return;
    setState(change);
    final snapshot = jsonEncode({
      'attempt': attempt.id,
      'form': attempt.form.id,
      'question': _question,
      'section': _section,
      'flagged': _flagged.toList(),
    });
    _navWrites = _navWrites.then((_) async {
      try {
        await _memory.setPref(_navKey, snapshot);
      } catch (_) {
        // Current position still applies to the open exam.
      }
    });
  }

  Widget _questionNavigator(PracticeExamAttempt attempt, bool enabled) {
    return ExpansionTile(
      key: const PageStorageKey('exam-question-navigator'),
      tilePadding: EdgeInsets.zero,
      title: Text(_t('Question navigator', 'التنقّل بين الأسئلة')),
      subtitle: Text(
        _t(
          '${_flagged.length} flagged · ${attempt.form.questions.length - attempt.answers.length} unanswered',
          'للمراجعة: ${_flagged.length} • بلا إجابة: ${attempt.form.questions.length - attempt.answers.length}',
        ),
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (i, item) in attempt.form.questions.indexed)
              Tooltip(
                message: _t(
                  'Question ${i + 1}: ${attempt.answers.containsKey(item.id) ? 'answered' : 'unanswered'}${_flagged.contains(item.id) ? ', flagged' : ''}',
                  'سؤال ${i + 1}: ${attempt.answers.containsKey(item.id) ? 'تمت الإجابة' : 'بلا إجابة'}${_flagged.contains(item.id) ? '، للمراجعة' : ''}',
                ),
                child: ChoiceChip(
                  key: ValueKey('exam-jump-$i'),
                  avatar: Icon(
                    _flagged.contains(item.id)
                        ? Icons.flag_outlined
                        : attempt.answers.containsKey(item.id)
                        ? Icons.check
                        : Icons.circle_outlined,
                    size: 16,
                  ),
                  label: Text('${i + 1}'),
                  selected: _section == 0 && _question == i,
                  onSelected: enabled
                      ? (_) => _navigate(() {
                          _section = 0;
                          _question = i;
                        })
                      : null,
                ),
              ),
          ],
        ),
      ],
    );
  }

  void _refreshTimer() {
    _ticker?.cancel();
    final attempt = _attempt;
    if (attempt == null || attempt.finished) return;
    _tick();
    if (_attempt?.finished == false) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  void _tick() {
    if (!mounted) return;
    setState(() => _now = DateTime.now());
    final attempt = _attempt;
    if (attempt != null &&
        !attempt.accepts(_now) &&
        !attempt.finished &&
        !_busy &&
        !_timeoutSaveFailed) {
      unawaited(_perform(() async => attempt.finish(_now)));
    }
  }

  /// Serialize picker, grading and durable writes. A timer tick leaves an
  /// accepted submission alone until grading has finished.
  Future<void> _perform(
    Future<PracticeExamAttempt?> Function() operation,
  ) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    var savingTimedOutAttempt = false;
    try {
      var next = await operation();
      final now = DateTime.now();
      final current = next ?? _attempt;
      if (current != null && !current.finished && !current.accepts(now)) {
        next = current.finish(now);
      }
      if (next != null && !identical(next, _attempt)) {
        savingTimedOutAttempt = next.timedOut;
        await _store.save(next);
        _attempt = next;
      }
    } catch (error) {
      _timeoutSaveFailed = savingTimedOutAttempt;
      _notice = null;
      _error = error is LabSubmitError
          ? error.message
          : _t(
              'Could not complete that action. Try again.',
              'تعذّر إكمال الإجراء. حاول مرة أخرى.',
            );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _now = DateTime.now();
        });
        if (_attempt == null || _attempt!.finished) _ticker?.cancel();
      }
    }
  }

  Future<void> _start() async {
    if (_attempt?.finished == false) return;
    final form = _attempt == null
        ? _selectedForm ?? PracticeExam.forms.first
        : await _chooseForm(previous: _attempt!.form);
    if (form == null) return;
    if (!mounted) return;
    await _perform(() async {
      _question = 0;
      _section = 0;
      _historyReport = null;
      _flagged.clear();
      return PracticeExamAttempt.start(DateTime.now(), form: form);
    });
    if (mounted) _refreshTimer();
  }

  Future<PracticeExamForm?> _chooseForm({PracticeExamForm? previous}) {
    final alternate = previous == null
        ? null
        : PracticeExam.alternateFieldForm(previous.id);
    return showDialog<PracticeExamForm>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(_t('Choose exam form', 'اختر نموذج الاختبار')),
        children: [
          if (alternate != null)
            SimpleDialogOption(
              key: const ValueKey('recommended-field-retake'),
              onPressed: () => Navigator.pop(dialog, alternate),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_formTitle(alternate)),
                  Text(
                    _t(
                      'Suggested retake: 10 different cases, same time and labs.',
                      'إعادة مقترحة: 10 حالات مختلفة، مع الوقت والمختبرات نفسها.',
                    ),
                  ),
                ],
              ),
            ),
          for (final form in PracticeExam.forms)
            if (form != alternate)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, form),
                child: Text('${_formTitle(form)} · ${form.blueprint}'),
              ),
        ],
      ),
    );
  }

  String _formTitle(PracticeExamForm form) => _ar ? form.titleAr : form.title;

  Future<void> _openHistory() async {
    try {
      final attempts = (await _store.history()).where(
        (attempt) => attempt.finished,
      );
      if (!mounted) return;
      final picked = await showDialog<PracticeExamAttempt>(
        context: context,
        builder: (dialog) => SimpleDialog(
          title: Text(_t('Attempt history', 'سجل المحاولات')),
          children: [
            if (attempts.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  _t(
                    'No completed attempts yet.',
                    'لا توجد محاولات مكتملة بعد.',
                  ),
                ),
              ),
            for (final attempt in attempts)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, attempt),
                child: ListTile(
                  title: Text(_formTitle(attempt.form)),
                  subtitle: Text(
                    MaterialLocalizations.of(
                      dialog,
                    ).formatShortDate(attempt.startedAt.toLocal()),
                  ),
                  trailing: Text(
                    '${attempt.correct}/${attempt.form.questions.length}',
                  ),
                ),
              ),
          ],
        ),
      );
      if (mounted && picked != null) setState(() => _historyReport = picked);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = _t(
            'Could not open attempt history.',
            'تعذّر فتح سجل المحاولات.',
          ),
        );
      }
    }
  }

  Future<bool> _confirm(String title, String detail, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Text(detail),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(_t('Cancel', 'إلغاء')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _finish(PracticeExamAttempt attempt) async {
    if (attempt.accepts(DateTime.now()) &&
        !await _confirm(
          _t('Finish this exam?', 'إنهاء الاختبار؟'),
          _t(
            'Your answers and submitted files will be locked and the report will open.',
            'ستُقفل إجاباتك وملفاتك المسلّمة ويُفتح تقرير النتائج.',
          ),
          _t('Finish exam', 'إنهاء الاختبار'),
        )) {
      return;
    }
    if (!mounted || !identical(_attempt, attempt)) return;
    await _perform(() async => attempt.finish(DateTime.now()));
  }

  Future<void> _submit(
    PracticeExamAttempt attempt,
    GradedLab lab,
  ) => _perform(() async {
    final file = await FileDialogs.instance.pickFile(
      dialogTitle: _t(
        'Choose the saved Packet Tracer file',
        'اختر ملف Packet Tracer المحفوظ',
      ),
    );
    if (file == null) return null;
    final selectedAt = DateTime.now();
    if (!attempt.accepts(selectedAt)) return attempt.finish(selectedAt);
    final path = file.path;
    if (path == null || path.isEmpty) {
      throw LabSubmitError(
        _t(
          'The file picker returned no local path.',
          'لم يُرجع منتقي الملفات مساراً محلياً.',
        ),
      );
    }
    // One decode produces both the grade and the compatibility facts.
    final submission = await LabSubmissionService.inspectAndGrade(
      lab: lab,
      path: path,
      name: file.name,
      at: selectedAt,
      keepFile: true,
    );
    final compatibility = LabFileCompatibility.fromInspection(
      submission.inspection,
    );
    final grade = submission.grade;
    _notice = _t(
      'Submission saved · ${grade.fileName} · Packet Tracer '
          '${compatibility.displayVersion} · '
          '${compatibility.readability()}.'
          '${compatibility.isPartial ? ' Some records could not be read.' : ''} '
          'Scoring appears in the exam report.',
      'حُفظ الملف المسلّم · ${grade.fileName} · Packet Tracer '
          '${compatibility.displayVersion} · '
          '${compatibility.readability(arabic: true)}. '
          'تظهر النتيجة في تقرير الاختبار.',
    );
    return attempt.submit(grade, selectedAt, compatibility: compatibility);
  });

  Future<void> _starter(GradedLab lab) => _perform(() async {
    final export = await saveLabStarter(lab);
    if (export.failed) {
      _error = _t(
        export.message,
        'تعذّر حفظ ملف البداية. اختر موقعاً آخر وحاول مرة أخرى.',
      );
    } else if (!export.cancelled) {
      _notice = export.message;
    }
    return null;
  });

  String _clock(PracticeExamAttempt attempt) {
    final seconds = (attempt.remaining(_now).inMilliseconds + 999) ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  void _openFileWorkspace(
    GradedLab lab, {
    LabGrade? grade,
    bool starterOnly = false,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LabFileWorkspace(
          lab: lab,
          submission: grade,
          starterOnly: starterOnly,
          arabic: _ar,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _attempt;
    final historyReport = _historyReport;
    return Directionality(
      textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
        canPop: !_busy,
        child: Scaffold(
          appBar: AppBar(
            title: Text(_t('CCNA practice exam', 'اختبار CCNA التدريبي')),
            actions: [
              IconButton(
                onPressed: _busy || _loading ? null : _openHistory,
                icon: const Icon(Icons.history),
                tooltip: _t('Attempt history', 'سجل المحاولات'),
              ),
              if (attempt != null && !attempt.finished)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 20),
                  child: Center(
                    child: Text(
                      '${_t('Time left', 'الوقت المتبقي')}  ${_clock(attempt)}',
                      key: const Key('practice-exam-clock'),
                    ),
                  ),
                ),
            ],
          ),
          body: AppPage(
            maxWidth: 860,
            children: [
              if (_loading || _busy) const LinearProgressIndicator(),
              if (_error case final message?)
                AppBanner(tone: AppTone.warning, message: message),
              if (_notice case final message?)
                AppBanner(tone: AppTone.info, message: message),
              if (!_loading)
                if (_loadFailed)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton(
                      onPressed: _load,
                      child: Text(_t('Try again', 'حاول مرة أخرى')),
                    ),
                  )
                else if (historyReport != null)
                  ..._result(historyReport, archived: true)
                else if (attempt == null)
                  _intro()
                else if (attempt.finished)
                  ..._result(attempt)
                else
                  ..._exam(attempt),
            ],
          ),
        ),
      ),
    );
  }

  Widget _intro() {
    final form = _selectedForm ?? PracticeExam.forms.first;
    final versionNote = form.isField
        ? _t(
            'Original timed assessment. Pass with at least ${form.minimumCorrect} correct answers and every required objective in both saved lab files. The timer keeps running if you leave. Independent practice only; not a Cisco exam or certification.',
            'تقييم أصلي محدد بوقت. للنجاح أجب عن ${form.minimumCorrect} سؤالاً على الأقل إجابة صحيحة وحقق جميع أهداف المختبرين المطلوبين في الملفات المحفوظة. يستمر الوقت عند المغادرة. هذا تدريب مستقل وليس اختبار Cisco أو شهادة منها.',
          )
        : form.blueprint.startsWith('CCNA')
        ? _t(
            'Choose the exam version for your test date. CCNA v2.0 begins ${PracticeExam.ccnaV2Starts}.',
            'اختر إصدار الاختبار حسب موعدك. يبدأ CCNA v2.0 في 3 فبراير 2027.',
          )
        : _t(
            'Focused ENCOR infrastructure practice.',
            'تدريب مركّز على البنية التحتية لاختبار ENCOR.',
          );
    return AppPageHeader(
      title: _formTitle(form),
      description:
          '${form.blueprint}\n${_t('${form.duration.inMinutes} minutes · ${form.questions.length} questions · ${form.labs.length} Packet Tracer labs. Progress saves on this device.', '${form.duration.inMinutes} دقيقة · ${form.questions.length} سؤالاً · ${form.labs.length} مختبر Packet Tracer. يُحفظ التقدم على هذا الجهاز.')}\n$versionNote',
      actions: [
        if (!form.isField)
          OutlinedButton.icon(
            key: const ValueKey('open-field-assessment'),
            icon: const Icon(Icons.assignment_turned_in_outlined),
            label: Text(_t('Field assessment', 'التقييم العملي')),
            onPressed: _busy
                ? null
                : () => setState(() {
                    _selectedForm = PracticeExam.byId(PracticeExam.fieldId);
                  }),
          ),
        OutlinedButton(
          onPressed: _busy
              ? null
              : () async {
                  final picked = await _chooseForm();
                  if (picked != null && mounted) {
                    setState(() => _selectedForm = picked);
                  }
                },
          child: Text(_t('Choose exam form', 'اختر نموذج الاختبار')),
        ),
        FilledButton(
          onPressed: _busy ? null : _start,
          child: Text(_t('Start exam', 'ابدأ الاختبار')),
        ),
      ],
    );
  }

  List<Widget> _exam(PracticeExamAttempt attempt) {
    final enabled = !_busy && attempt.accepts(_now);
    return [
      AppPageHeader(
        title: _formTitle(attempt.form),
        description: _t(
          '${attempt.answers.length} of ${attempt.form.questions.length} questions answered · '
              '${attempt.grades.length} of ${attempt.form.labs.length} files submitted',
          '${attempt.answers.length} من ${attempt.form.questions.length} سؤالاً · '
              '${attempt.grades.length} من ${attempt.form.labs.length} ملفاً مسلّماً',
        ),
        actions: [
          FilledButton.tonal(
            onPressed: _busy ? null : () => _finish(attempt),
            child: Text(_t('Finish exam', 'إنهاء الاختبار')),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (index, label) in [
            _t('Questions', 'الأسئلة'),
            for (final lab in attempt.form.labs)
              attempt.form.isField
                  ? (_ar ? lab.titleAr : lab.title)
                  : lab.hasStarter || lab.id == 'labs-ospf-multi-area'
                  ? _t('Repair lab', 'مختبر الإصلاح')
                  : _t('Build lab', 'مختبر البناء'),
          ].indexed)
            ChoiceChip(
              label: Text(label),
              selected: _section == index,
              onSelected: _busy
                  ? null
                  : (_) => _navigate(() => _section = index),
            ),
        ],
      ),
      const SizedBox(height: 12),
      _questionNavigator(attempt, enabled),
      if (_section == 0)
        _questionPanel(attempt, enabled)
      else
        _labPanel(attempt, attempt.form.labs[_section - 1], enabled),
    ];
  }

  Widget _questionPanel(PracticeExamAttempt attempt, bool enabled) {
    final question = attempt.form.questions[_question];
    final choices = _ar ? question.choicesAr : question.choices;
    return AppPanel(
      title: _t(
        'Question ${_question + 1} of ${attempt.form.questions.length}',
        'السؤال ${_question + 1} من ${attempt.form.questions.length}',
      ),
      children: [
        if (question.evidence.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SelectableText(
              _ar ? question.evidenceAr : question.evidence,
            ),
          ),
        Text(_ar ? question.promptAr : question.prompt),
        QuestionTopologyView(labels: question.topology, arabic: _ar),
        RadioGroup<int>(
          groupValue: attempt.answers[question.id],
          onChanged: (index) {
            if (enabled && index != null) {
              unawaited(
                _perform(
                  () async => attempt.answer(question, index, DateTime.now()),
                ),
              );
            }
          },
          child: Column(
            children: [
              for (final index in attempt.displayedChoices(question))
                RadioListTile<int>(
                  title: Text(choices[index]),
                  enabled: enabled,
                  value: index,
                ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              key: const ValueKey('exam-flag-question'),
              onPressed: enabled
                  ? () => _navigate(() {
                      if (!_flagged.remove(question.id)) {
                        _flagged.add(question.id);
                      }
                    })
                  : null,
              icon: Icon(
                _flagged.contains(question.id)
                    ? Icons.flag
                    : Icons.outlined_flag,
              ),
              label: Text(
                _flagged.contains(question.id)
                    ? _t('Remove flag', 'أزل علامة المراجعة')
                    : _t('Flag for review', 'علّم للمراجعة'),
              ),
            ),
            if (attempt.answers.containsKey(question.id))
              TextButton(
                key: const ValueKey('exam-clear-choice'),
                onPressed: enabled
                    ? () => _perform(
                        () async =>
                            attempt.clearAnswer(question, DateTime.now()),
                      )
                    : null,
                child: Text(_t('Clear answer', 'امسح الإجابة')),
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: _busy || _question == 0
                  ? null
                  : () => _navigate(() => _question--),
              child: Text(_t('Previous', 'السابق')),
            ),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _navigate(() {
                      if (_question + 1 < attempt.form.questions.length) {
                        _question++;
                      } else {
                        if (attempt.form.labs.isNotEmpty) _section = 1;
                      }
                    }),
              child: Text(_t('Next', 'التالي')),
            ),
          ],
        ),
      ],
    );
  }

  Widget _labPanel(PracticeExamAttempt attempt, GradedLab lab, bool enabled) {
    final submission = attempt.grades[lab.id];
    final compatibility = attempt.compatibilityFor(lab.id);
    return AppPanel(
      title: _ar ? lab.titleAr : lab.title,
      children: [
        Text(_ar ? lab.briefAr : lab.briefEn),
        const SizedBox(height: 10),
        Text(_t('Required outcomes', 'المخرجات المطلوبة')),
        for (final outcome in (_ar ? lab.outcomesAr : lab.outcomesEn))
          Text('• $outcome'),
        const SizedBox(height: 10),
        if (submission != null)
          Text(
            '${_t('Submitted file', 'الملف المسلّم')} · ${submission.fileName}',
          ),
        if (compatibility != null)
          PktCompatibilityPanel(
            report: PktCompatibilityReport.fromCompatibility(
              compatibility,
              grade: submission,
              examActive: !attempt.finished,
            ),
            arabic: _ar,
            showMatrix: false,
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (lab.hasStarter)
              OutlinedButton.icon(
                onPressed: enabled ? () => _starter(lab) : null,
                icon: const Icon(Icons.download_outlined),
                label: Text(_t('Save the starter .pkt', 'احفظ ملف البداية')),
              ),
            if (!lab.hasStarter)
              OutlinedButton.icon(
                onPressed: enabled
                    ? () => _openFileWorkspace(lab, starterOnly: true)
                    : null,
                icon: const Icon(Icons.account_tree_outlined),
                label: Text(
                  _t('Generate starting .pkt', 'أنشئ ملف .pkt للبداية'),
                ),
              ),
            FilledButton.icon(
              onPressed: enabled ? () => _submit(attempt, lab) : null,
              icon: const Icon(Icons.upload_file_outlined),
              label: Text(
                submission == null
                    ? _t('Submit a saved .pkt', 'سلّم ملف .pkt محفوظاً')
                    : _t('Replace submission', 'استبدل الملف المسلّم'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _result(
    PracticeExamAttempt attempt, {
    bool archived = false,
  }) => [
    AppPageHeader(
      title: _t('Exam report', 'تقرير الاختبار'),
      description: attempt.timedOut
          ? _t(
              'Time expired. Your saved work was submitted.',
              'انتهى الوقت. تم تسليم عملك المحفوظ.',
            )
          : _t('Attempt completed.', 'اكتملت المحاولة.'),
      actions: [
        if (archived)
          OutlinedButton(
            onPressed: () => setState(() => _historyReport = null),
            child: Text(_t('Back to current exam', 'ارجع إلى الاختبار الحالي')),
          )
        else
          OutlinedButton(
            onPressed: _busy ? null : _start,
            child: Text(_t('Start another attempt', 'ابدأ محاولة جديدة')),
          ),
      ],
    ),
    if (attempt.practicePass case final passed?)
      AppPanel(
        title: passed
            ? _t('Field assessment passed', 'نجحت في التقييم العملي')
            : _t(
                'Field assessment not yet passed',
                'لم يتحقق النجاح في التقييم العملي',
              ),
        children: [
          Text(
            _t(
              'Written score: ${attempt.correct}/${attempt.form.questions.length} · Need ${attempt.form.minimumCorrect}.',
              'النتيجة النظرية: ${attempt.correct}/${attempt.form.questions.length} · المطلوب ${attempt.form.minimumCorrect}.',
            ),
          ),
          Text(
            _t(
              'Fully passed saved labs: ${attempt.fullyPassedLabs}/${attempt.form.labs.length} · All required.',
              'عدد المختبرات المحفوظة المكتملة: ${attempt.fullyPassedLabs}/${attempt.form.labs.length} · جميعها مطلوبة.',
            ),
          ),
          Text(
            _t(
              'Recorded locally. This practice result is not a Cisco certification.',
              'حُفظت النتيجة محلياً. لا تُعد نتيجة التدريب شهادة من Cisco.',
            ),
          ),
          if (passed)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const ValueKey('copy-field-assessment-result'),
                icon: const Icon(Icons.copy_outlined),
                label: Text(_t('Copy practice result', 'نسخ نتيجة التدريب')),
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(
                      text: _t(
                        'NetBuilder Field Assessment: Practice pass. '
                            'Written: ${attempt.correct}/${attempt.form.questions.length}. '
                            'Saved labs: ${attempt.fullyPassedLabs}/${attempt.form.labs.length}. '
                            'Unproctored practice result, not a Cisco certification.',
                        'تقييم NetBuilder العملي: اجتزت التدريب. '
                            'الأسئلة: ${attempt.correct}/${attempt.form.questions.length}. '
                            'المختبرات المحفوظة: ${attempt.fullyPassedLabs}/${attempt.form.labs.length}. '
                            'نتيجة تدريب غير مراقب وليست شهادة من Cisco.',
                      ),
                    ),
                  );
                  if (!mounted) return;
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    SnackBar(
                      content: Text(
                        _t('Practice result copied.', 'نُسخت نتيجة التدريب.'),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    AppPanel(
      title: _t(
        'Questions · ${attempt.correct}/${attempt.form.questions.length}',
        'الأسئلة · ${attempt.correct}/${attempt.form.questions.length}',
      ),
      children: [
        for (final entry in _byTopic(attempt).entries)
          Text(
            '${_topicLabel(entry.key)} · '
            '${entry.value.where((q) => attempt.answers[q.id] == q.answer).length}/${entry.value.length}',
          ),
        for (final question in attempt.form.questions)
          if (attempt.form.isField ||
              attempt.answers[question.id] != question.answer)
            _missedQuestion(question, attempt.answers[question.id]),
      ],
    ),
    if (attempt.retryQuestions.isNotEmpty ||
        PracticeExam.recommendedLabs(attempt).isNotEmpty)
      _retryPlan(attempt),
    for (final lab in attempt.form.labs)
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: _labResult(
          lab,
          attempt.grades[lab.id],
          attempt.id,
          attempt.compatibilityFor(lab.id),
        ),
      ),
  ];

  Map<String, List<StudyQuestion>> _byTopic(PracticeExamAttempt attempt) {
    final topics = <String, List<StudyQuestion>>{};
    for (final question in attempt.form.questions) {
      (topics[question.topic] ??= []).add(question);
    }
    return topics;
  }

  Widget _retryPlan(PracticeExamAttempt attempt) {
    final missedByTopic = <String, int>{};
    for (final question in attempt.retryQuestions) {
      missedByTopic.update(
        question.topic,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    final ranked = missedByTopic.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final labs = PracticeExam.recommendedLabs(attempt);
    final fresh = PracticeExam.freshPractice(attempt);
    final retry = attempt.retryQuestions.take(8).toList();
    final weakest = attempt.weakestSkill;
    final decision = PracticeExam.fieldPracticeDecision(attempt);
    final nextSkill = decision == null
        ? weakest?.skill
        : PracticeExam.studySkill(decision);
    final skills = attempt.skillResults.where((r) => !r.mastered).toList();
    final drill = nextSkill == null
        ? const <StudyQuestion>[]
        : PracticeExam.drillSkill(
            attempt,
            nextSkill,
            limit: attempt.form.isField ? 3 : 6,
          );
    return AppPanel(
      title: _t('Study plan', 'خطة الدراسة'),
      subtitle: ranked.isEmpty
          ? _t(
              'Repeat the lab objectives you missed.',
              'أعد أهداف المختبر التي لم تتحقق.',
            )
          : '${_t('Focus on', 'ركّز على')} ${ranked.take(3).map((row) => _topicLabel(row.key)).join(' · ')}',
      children: [
        if (decision != null) ...[
          Text(
            _t('Next decision to practice', 'القرار التالي للتدرّب عليه'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Text(_ar ? decision.promptAr : decision.prompt),
          if (!attempt.answers.containsKey(decision.id))
            Text(_t('You left this unanswered.', 'لم تُجب عن هذا السؤال.')),
          Text(_ar ? decision.explanationAr : decision.explanation),
        ],
        for (final skill in skills)
          Text(
            '${PracticeExam.skillLabel(skill.skill, arabic: _ar)} · '
            '${skill.correct}/${skill.total}',
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (retry.isNotEmpty)
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        LabStudyScreen(arabic: _ar, assignedQuestions: retry),
                  ),
                ),
                child: Text(
                  _t(
                    'Retry ${retry.length} missed questions',
                    'أعد ${retry.length} أسئلة فائتة',
                  ),
                ),
              ),
            if (attempt.finished &&
                nextSkill != null &&
                AdaptiveExamCase.supported.contains(nextSkill))
              FilledButton.icon(
                key: const ValueKey('new-adaptive-exam-scenario'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AdaptiveExamDrillScreen(
                      skill: nextSkill,
                      label: PracticeExam.skillLabel(nextSkill, arabic: _ar),
                      seed: attempt.startedAt.millisecondsSinceEpoch,
                      arabic: _ar,
                    ),
                  ),
                ),
                icon: const Icon(Icons.psychology_alt_outlined),
                label: Text(
                  _t('Work a new scenario', 'تدرّب على سيناريو جديد'),
                ),
              ),
            if (nextSkill != null && drill.isNotEmpty)
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        LabStudyScreen(arabic: _ar, assignedQuestions: drill),
                  ),
                ),
                child: Text(
                  _t(
                    attempt.form.isField
                        ? 'Try a short practice drill'
                        : 'Drill ${PracticeExam.skillLabel(nextSkill)}',
                    'تدرّب على ${PracticeExam.skillLabel(nextSkill, arabic: true)}',
                  ),
                ),
              ),
            if (fresh.isNotEmpty)
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        LabStudyScreen(arabic: _ar, assignedQuestions: fresh),
                  ),
                ),
                child: Text(
                  _t(
                    'Try new questions on missed topics',
                    'جرّب أسئلة جديدة حول المواضيع الفائتة',
                  ),
                ),
              ),
            for (final lab in labs)
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) {
                      final guide = LabTroubleshootingGuide.forLab(lab.id);
                      return guide == null
                          ? LabChallengeScreen(lab: lab, arabic: _ar)
                          : LabFileWorkspace(
                              lab: lab,
                              guide: guide,
                              arabic: _ar,
                            );
                    },
                  ),
                ),
                child: Text(_ar ? lab.titleAr : lab.title),
              ),
          ],
        ),
      ],
    );
  }

  String _topicLabel(String topic) => !_ar
      ? topic
      : switch (topic) {
          'Subnetting' => 'تقسيم الشبكات',
          'Switching' => 'السويتشات',
          'Routing' => 'التوجيه',
          'IP Services' => 'خدمات IP',
          'Operations' => 'التشغيل',
          _ => topic,
        };

  Widget _missedQuestion(StudyQuestion question, int? choice) {
    final choices = _ar ? question.choicesAr : question.choices;
    return ExpansionTile(
      title: Text(_ar ? question.promptAr : question.prompt),
      subtitle: Text(_topicLabel(question.topic)),
      children: [
        ListTile(
          title: Text(
            '${_t('Your answer', 'إجابتك')} · '
            '${choice == null ? _t('Unanswered', 'بلا إجابة') : choices[choice]}',
          ),
          subtitle: Text(
            '${_t('Correct answer', 'الإجابة الصحيحة')} · ${choices[question.answer]}',
          ),
        ),
        if (question.evidence.isNotEmpty)
          ListTile(
            title: SelectableText(
              _ar ? question.evidenceAr : question.evidence,
            ),
          ),
        ListTile(
          title: Text(_ar ? question.explanationAr : question.explanation),
        ),
        if (question.referenceUrl.isNotEmpty)
          ListTile(
            title: Text(_t('Primary reference', 'المرجع الأساسي')),
            subtitle: SelectableText(question.referenceUrl),
          ),
      ],
    );
  }

  Widget _labResult(
    GradedLab lab,
    LabGrade? grade,
    String attemptId,
    LabFileCompatibility? compatibility,
  ) => AppPanel(
    title: _ar ? lab.titleAr : lab.title,
    subtitle: lab.examTopics,
    children: [
      if (grade == null)
        Text(_t('No file submitted.', 'لم يُسلّم ملف.'))
      else ...[
        if (compatibility != null) ...[
          Text(
            '${_t('Packet Tracer version', 'إصدار Packet Tracer')} · '
            '${compatibility.displayVersion}',
          ),
          Text(
            '${_t('File read', 'قراءة الملف')} · '
            '${compatibility.readability(arabic: _ar)} · '
            '${compatibility.inventoryLine} · '
            '${compatibility.configLine}',
          ),
        ],
        Text(grade.summary(arabic: _ar)),
        Text('${_t('Submitted file', 'الملف المسلّم')} · ${grade.fileName}'),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _openFileWorkspace(lab, grade: grade),
          icon: const Icon(Icons.find_in_page_outlined),
          label: Text(
            _t(
              'Analyze, fix or compare this file',
              'حلّل هذا الملف أو أصلحه أو قارنه',
            ),
          ),
        ),
        for (final row in grade.results)
          if (row.status != LabObjectiveStatus.passed)
            ExpansionTile(
              title: Text(_ar ? row.objective.titleAr : row.objective.title),
              subtitle: Text(
                row.status == LabObjectiveStatus.failed
                    ? _t('Missed', 'غير محقق')
                    : _t('Not checked', 'لم يُفحص'),
              ),
              children: [
                ListTile(title: Text(_ar ? row.observedAr : row.observed)),
                ListTile(
                  title: Text(
                    _ar ? row.objective.lookHereAr : row.objective.lookHere,
                  ),
                ),
              ],
            ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () {
                    Navigator.of(context).pop();
                    widget.onReviewLab('${lab.id}@$attemptId');
                  },
            icon: const Icon(Icons.chat_outlined),
            label: Text(_t('Review with the assistant', 'راجع مع المساعد')),
          ),
        ),
      ],
    ],
  );
}
