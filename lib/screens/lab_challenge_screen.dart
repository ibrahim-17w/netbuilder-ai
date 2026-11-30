import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/labs/graded_lab_catalog.dart';
import '../services/labs/lab_attempt_store.dart';
import '../services/labs/lab_grading.dart';
import '../services/labs/lab_file_tools.dart';
import '../services/labs/lab_starter_export.dart';
import '../services/labs/lab_submission_service.dart';
import '../services/memory_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import 'lab_file_workspace.dart';

/// One graded assignment, end to end: read the brief, save the starter, submit
/// a local .pkt, watch deterministic grading, read every result, retry, and
/// reopen a previous attempt.
class LabChallengeScreen extends StatefulWidget {
  final GradedLab lab;
  final bool arabic;

  const LabChallengeScreen({super.key, required this.lab, this.arabic = false});

  @override
  State<LabChallengeScreen> createState() => _LabChallengeScreenState();
}

class _LabChallengeScreenState extends State<LabChallengeScreen> {
  late final LabAttemptStore _store;
  List<LabAttempt> _attempts = const [];
  LabGrade? _grade;
  LabAttempt? _opened;
  String? _error;
  String? _notice;
  bool _busy = false;
  bool _cancelRequested = false;
  final GlobalKey _resultKey = GlobalKey();
  int _run = 0;
  LabSubmitStage? _stage;
  LabMode _mode = LabMode.practice;
  Timer? _ticker;
  DateTime? _startedAt;
  int _limitMinutes = 25;
  String? _clock;

  bool get _ar => widget.arabic;

  String _t(String en, String ar) => _ar ? ar : en;

  @override
  void initState() {
    super.initState();
    _store = LabAttemptStore(context.read<MemoryService>());
    _loadAttempts();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _loadAttempts() async {
    try {
      final attempts = await _store.load(widget.lab.id);
      if (mounted) setState(() => _attempts = attempts);
    } catch (_) {
      // Local history being unavailable must not block a fresh grade; the
      // submission still runs and the screen says what could not be saved.
    }
  }

  // --- starter ------------------------------------------------------------

  Future<void> _saveStarter() async {
    if (!widget.lab.hasStarter) return;
    try {
      final export = await saveLabStarter(widget.lab);
      if (!mounted) return;
      setState(() {
        _error = export.failed
            ? _t(
                export.message,
                'تعذّر حفظ الملف الابتدائي. اختر موقعاً آخر وحاول مرة أخرى.',
              )
            : null;
        _notice = export.failed
            ? null
            : export.cancelled
            ? _t(
                'The starter was not saved. Choose a folder and try again.',
                'لم يُحفظ الملف الابتدائي. اختر مجلداً وأعد المحاولة.',
              )
            : export.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = _t(
          'The starter could not be saved: $error',
          'تعذّر حفظ الملف الابتدائي: $error',
        ),
      );
    }
  }

  // --- submission ---------------------------------------------------------

  Future<void> _pickAndGrade() async {
    if (_busy) return;
    FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
        dialogTitle: _t(
          'Choose the saved Packet Tracer file',
          'اختر ملف Packet Tracer المحفوظ',
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = _t(
          'This device refused to open its file picker ($error). Try again.',
          'رفض هذا الجهاز فتح منتقي الملفات ($error). أعد المحاولة.',
        ),
      );
      return;
    }
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.single;
    final path = file.path;
    if (path == null || path.trim().isEmpty) {
      setState(
        () => _error = _t(
          'The file picker returned no readable path for `${file.name}`. '
              'Copy the .pkt to a local folder and pick it again.',
          'لم يُرجِع منتقي الملفات مساراً قابلاً للقراءة لـ `${file.name}`. '
              'انسخ ملف .pkt إلى مجلد محلي واختره مرة أخرى.',
        ),
      );
      return;
    }
    final run = ++_run;
    final startedAt = _startedAt;
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _stage = LabSubmitStage.reading;
      _error = null;
      _notice = null;
      _grade = null;
      _opened = null;
    });
    try {
      final grade = await LabSubmissionService.gradeFile(
        lab: widget.lab,
        path: path,
        name: file.name,
        keepFile: true,
        isCancelled: () => _cancelRequested || run != _run,
        onStage: (stage) {
          if (!mounted || run != _run) return;
          setState(() => _stage = stage);
        },
      );
      if (!mounted || run != _run) return;
      try {
        await _store.record(
          lab: widget.lab,
          grade: grade,
          mode: _mode,
          timed: _mode == LabMode.exam && startedAt != null,
          durationSeconds: startedAt == null
              ? 0
              : DateTime.now().difference(startedAt).inSeconds,
        );
        await _loadAttempts();
      } catch (_) {
        // Grading succeeded; only history failed. Say so rather than
        // pretending the attempt was saved.
        if (mounted) {
          setState(
            () => _notice = _t(
              'Graded, but this attempt could not be saved to local history.',
              'تم التقييم، لكن تعذّر حفظ هذه المحاولة في السجل المحلي.',
            ),
          );
        }
      }
      if (!mounted || run != _run) return;
      setState(() {
        _grade = grade;
        if (_mode == LabMode.practice) _startedAt = null;
      });
      _showResult();
    } on LabSubmitCancelled {
      if (!mounted || run != _run) return;
      setState(
        () => _notice = _t(
          'Grading cancelled. Nothing was saved.',
          'أُلغي التقييم. لم يُحفظ أي شيء.',
        ),
      );
    } on LabSubmitError catch (error) {
      if (!mounted || run != _run) return;
      setState(() => _error = error.message);
    } catch (error) {
      if (!mounted || run != _run) return;
      setState(
        () => _error = _t(
          'The file could not be graded: $error',
          'تعذّر تقييم الملف: $error',
        ),
      );
    } finally {
      if (mounted && run == _run) {
        setState(() {
          _busy = false;
          _stage = null;
        });
      }
    }
  }

  void _openFileWorkspace({LabGrade? grade, bool starterOnly = false}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LabFileWorkspace(
          lab: widget.lab,
          submission: grade,
          starterOnly: starterOnly,
          arabic: _ar,
        ),
      ),
    );
  }

  void _cancel() {
    _cancelRequested = true;
    setState(() {
      _run++;
      _busy = false;
      _stage = null;
      _notice = _t(
        'Grading cancelled. Nothing was saved.',
        'أُلغي التقييم. لم يُحفظ أي شيء.',
      );
    });
  }

  void _open(LabAttempt attempt) {
    setState(() {
      _grade = attempt.grade;
      _opened = attempt;
      _error = null;
      _notice = null;
    });
    _showResult();
  }

  /// Bring the result into view: the brief is long, and reopening an attempt
  /// from the history at the bottom would otherwise look like nothing happened.
  void _showResult() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _resultKey.currentContext;
      if (context == null || !mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 250),
        alignment: 0.02,
      );
    });
  }

  void _retry() {
    setState(() {
      _grade = null;
      _opened = null;
      _error = null;
      _notice = null;
      if (_mode == LabMode.practice) _startedAt = null;
    });
    _pickAndGrade();
  }

  // --- exam clock ---------------------------------------------------------

  void _setMode(LabMode mode) {
    if (_mode == mode) return;
    _ticker?.cancel();
    setState(() {
      _mode = mode;
      _grade = null;
      _opened = null;
      _startedAt = null;
      _clock = null;
      _notice = null;
    });
  }

  void _startClock() {
    _ticker?.cancel();
    setState(() {
      _startedAt = DateTime.now();
      _clock = '$_limitMinutes:00';
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _startedAt == null) return;
      final elapsed = DateTime.now().difference(_startedAt!).inSeconds;
      final left = _limitMinutes * 60 - elapsed;
      setState(() {
        if (left <= 0) {
          _clock = _t('Time is up', 'انتهى الوقت');
        } else {
          final minutes = left ~/ 60;
          final seconds = left % 60;
          _clock = '$minutes:${seconds.toString().padLeft(2, '0')}';
        }
      });
    });
  }

  // --- build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_ar ? widget.lab.titleAr : widget.lab.title),
          leading: const BackButton(),
        ),
        body: AppPage(
          maxWidth: 900,
          header: AppPageHeader(
            eyebrow: _t('Graded challenge', 'تمرين مُقيَّم'),
            title: _ar ? widget.lab.titleAr : widget.lab.title,
            description: _ar ? widget.lab.summaryAr : widget.lab.summary,
          ),
          children: [
            _modeBar(theme),
            const SizedBox(height: AppTheme.s12),
            if (_error != null) ...[
              AppBanner(
                tone: AppTone.danger,
                title: _t('Submission problem', 'مشكلة في التسليم'),
                message: _error!,
              ),
              const SizedBox(height: AppTheme.s10),
            ],
            if (_notice != null) ...[
              AppBanner(tone: AppTone.info, message: _notice!),
              const SizedBox(height: AppTheme.s10),
            ],
            if (_busy) ...[
              _progress(theme),
              const SizedBox(height: AppTheme.s12),
            ],
            _brief(theme),
            const SizedBox(height: AppTheme.s12),
            if (_grade == null)
              _hints(theme)
            else
              KeyedSubtree(key: _resultKey, child: _result(theme)),
            const SizedBox(height: AppTheme.s16),
            _history(theme),
          ],
        ),
      ),
    );
  }

  Widget _modeBar(ThemeData theme) {
    return AppPanel(
      title: _t('How you want to work', 'طريقة العمل'),
      subtitle: _t(
        'Study keeps hints and full feedback. Exam hides hints, can be '
            'timed, and keeps its own attempt history.',
        'دراسة تُبقي التلميحات والشرح الكامل. الاختبار يخفي التلميحات، ويمكن '
            'توقيته، وله سجل محاولات منفصل.',
      ),
      children: [
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<LabMode>(
              segments: [
                ButtonSegment(
                  value: LabMode.practice,
                  icon: const Icon(Icons.school_outlined, size: 16),
                  label: Text(_t('Study', 'دراسة')),
                ),
                ButtonSegment(
                  value: LabMode.exam,
                  icon: const Icon(Icons.timer_outlined, size: 16),
                  label: Text(_t('Exam', 'اختبار')),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (values) => _setMode(values.single),
            ),
            if (_mode == LabMode.exam && _startedAt == null)
              OutlinedButton.icon(
                onPressed: _startClock,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: Text(
                  _t(
                    'Start $_limitMinutes-min timer',
                    'ابدأ مؤقت $_limitMinutes دقيقة',
                  ),
                ),
              ),
            if (_mode == LabMode.exam && _startedAt != null && _clock != null)
              Chip(
                avatar: const Icon(Icons.timer_outlined, size: 16),
                label: Text(_clock!),
              ),
            if (_mode == LabMode.exam && _startedAt == null)
              DropdownButton<int>(
                value: _limitMinutes,
                items: const [15, 25, 45]
                    .map(
                      (minutes) => DropdownMenuItem(
                        value: minutes,
                        child: Text('$minutes min'),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _limitMinutes = value);
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _progress(ThemeData theme) {
    final label = switch (_stage) {
      LabSubmitStage.reading => _t(
        'Reading the selected file…',
        'قراءة الملف المحدد…',
      ),
      LabSubmitStage.decoding => _t(
        'Decoding the save on this device…',
        'فكّ الحفظ على هذا الجهاز…',
      ),
      LabSubmitStage.grading => _t(
        'Checking the rubric against the saved configuration…',
        'مطابقة معايير التقييم مع الإعداد المحفوظ…',
      ),
      _ => _t('Finishing…', 'جارٍ الإنهاء…'),
    };
    return AppPanel(
      title: _t('Grading', 'التقييم'),
      subtitle: label,
      children: [
        const LinearProgressIndicator(),
        const SizedBox(height: AppTheme.s8),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: _cancel,
            icon: const Icon(Icons.close, size: 16),
            label: Text(_t('Cancel', 'إلغاء')),
          ),
        ),
      ],
    );
  }

  Widget _brief(ThemeData theme) {
    final muted = theme.colorScheme.onSurfaceVariant;
    Widget bullet(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•  ', style: TextStyle(color: muted)),
          Expanded(child: Text(text)),
        ],
      ),
    );
    return AppPanel(
      icon: Icons.assignment_outlined,
      title: _t('The brief', 'الموجز'),
      subtitle:
          '${_ar ? widget.lab.levelAr : widget.lab.level} · '
          '${widget.lab.points} ${_t('points', 'نقطة')} · '
          '${widget.lab.estimate}',
      children: [
        Text(_ar ? widget.lab.briefAr : widget.lab.briefEn),
        const SizedBox(height: AppTheme.s10),
        Text(
          _t('Required outcomes', 'النتائج المطلوبة'),
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        for (final item in _ar ? widget.lab.outcomesAr : widget.lab.outcomesEn)
          bullet(item),
        const SizedBox(height: AppTheme.s10),
        Text(
          _t('What is flexible', 'ما هو مرن'),
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        for (final item in _ar ? widget.lab.flexibleAr : widget.lab.flexibleEn)
          bullet(item),
        if ((_ar ? widget.lab.notGradedAr : widget.lab.notGradedEn)
            .isNotEmpty) ...[
          const SizedBox(height: AppTheme.s10),
          Text(
            _t('Not graded here', 'لا يُقيَّم هنا'),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          for (final item
              in _ar ? widget.lab.notGradedAr : widget.lab.notGradedEn)
            bullet(item),
        ],
        if (widget.lab.examTopics.isNotEmpty) ...[
          const SizedBox(height: AppTheme.s10),
          Text(
            widget.lab.examTopics,
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
        const SizedBox(height: AppTheme.s12),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            if (widget.lab.hasStarter)
              OutlinedButton.icon(
                onPressed: _busy ? null : _saveStarter,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: Text(
                  _t('Save the starter .pkt', 'احفظ الملف الابتدائي .pkt'),
                ),
              ),
            if (!widget.lab.hasStarter && LabFileTools.canGenerate(widget.lab))
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _openFileWorkspace(
                        starterOnly: _mode == LabMode.exam,
                      ),
                icon: const Icon(Icons.account_tree_outlined),
                label: Text(
                  _t('Generate starting .pkt', 'أنشئ ملف .pkt للبداية'),
                ),
              ),
            FilledButton.icon(
              onPressed: _busy ? null : _pickAndGrade,
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              label: Text(_t('Submit a saved .pkt', 'سلّم ملف .pkt محفوظاً')),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.s8),
        Text(
          widget.lab.hasStarter
              ? _t(
                  'Open the starter (or build from scratch for a build '
                      'challenge), make your changes in Packet Tracer, save '
                      'the .pkt, then submit that saved copy.',
                  'افتح الملف الابتدائي (أو ابنِ من الصفر في تمارين البناء)، '
                      'أجرِ تغييراتك في Packet Tracer، احفظ ملف .pkt، ثم سلّم '
                      'تلك النسخة المحفوظة.',
                )
              : _t(
                  'Build the network in Packet Tracer, save the .pkt, then '
                      'submit that saved copy. Nothing is graded from a chat '
                      'plan or a rebuilt file.',
                  'ابنِ الشبكة في Packet Tracer، احفظ ملف .pkt، ثم سلّم تلك '
                      'النسخة المحفوظة. لا يُقيَّم أي شيء من خطة المحادثة أو '
                      'ملف أعيد بناؤه.',
                ),
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _hints(ThemeData theme) {
    if (_mode == LabMode.exam) {
      return AppBanner(
        tone: AppTone.info,
        title: _t(
          'Hints are hidden in Exam mode',
          'التلميحات مخفية في وضع الاختبار',
        ),
        message: _t(
          'Submit your file to see the result for every objective. Switch to '
              'Study to read a hint before you submit.',
          'سلّم ملفك لترى النتيجة لكل هدف. انتقل إلى دراسة لقراءة تلميح قبل '
              'التسليم.',
        ),
      );
    }
    return AppPanel(
      icon: Icons.lightbulb_outline,
      title: _t('Hints and where to look', 'تلميحات وأين تبحث'),
      subtitle: _t(
        'A hint explains the outcome; it never tells you the exact port to '
            'configure. Your submission is still graded from the file alone.',
        'يشرح التلميح المطلوب، ولا يخبرك بالمنفذ الدقيق. يبقى التقييم من '
            'الملف وحده.',
      ),
      children: [
        for (final objective in widget.lab.objectives)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: AppTheme.s8),
            title: Text(_ar ? objective.titleAr : objective.title),
            subtitle: Text('${objective.points} ${_t('points', 'نقطة')}'),
            children: [
              _fact(
                theme,
                _t('What is expected', 'المطلوب'),
                _ar ? objective.expectedAr : objective.expected,
              ),
              ExpansionTile(
                title: Text(_t('Show verification hint', 'اعرض تلميح التحقق')),
                children: [
                  _fact(
                    theme,
                    _t('Where to look', 'أين تبحث'),
                    _ar ? objective.lookHereAr : objective.lookHere,
                  ),
                ],
              ),
            ],
          ),
      ],
    );
  }

  Widget _result(ThemeData theme) {
    final grade = _grade!;
    final tone = grade.allPassed
        ? AppTone.success
        : grade.pending > 0 && grade.failedPoints == 0
        ? AppTone.warning
        : AppTone.danger;
    final opened = _opened;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppBanner(
          tone: tone,
          title: grade.headline(arabic: _ar),
          message: grade.summary(arabic: _ar),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _openFileWorkspace(grade: grade),
            icon: const Icon(Icons.find_in_page_outlined),
            label: Text(
              _t(
                'Analyze, fix or compare this file',
                'حلّل هذا الملف أو أصلحه أو قارنه',
              ),
            ),
          ),
        ),
        const SizedBox(height: AppTheme.s10),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            _stat(
              theme,
              _t('Earned', 'مُكتسبة'),
              '${grade.earned}',
              AppPalette.success(theme.colorScheme),
            ),
            _stat(
              theme,
              _t('Assessed', 'مُقيَّمة'),
              '${grade.assessed}',
              theme.colorScheme.primary,
            ),
            _stat(
              theme,
              _t('Not checked', 'لم تُفحص'),
              '${grade.pending}',
              AppPalette.warning(theme.colorScheme),
            ),
            _stat(
              theme,
              _t('Rubric', 'المعايير'),
              'v${grade.rubricVersion}',
              theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
        const SizedBox(height: AppTheme.s8),
        SelectableText(
          _t(
            'Graded from ${grade.fileName} · SHA-256 '
                '${_hashSnippet(grade.fileHash)}'
                '${opened == null ? '' : ' · saved ${opened.at}'}',
            'تم التقييم من ${grade.fileName} · SHA-256 '
                '${_hashSnippet(grade.fileHash)}'
                '${opened == null ? '' : ' · محفوظة ${opened.at}'}',
          ),
          style: TextStyle(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: AppTheme.s12),
        for (final row in grade.results) ...[
          _objective(theme, row),
          const SizedBox(height: AppTheme.s8),
        ],
        const SizedBox(height: AppTheme.s4),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : _retry,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(
                _t('Retry with another file', 'أعد المحاولة بملف آخر'),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => setState(() {
                _grade = null;
                _opened = null;
              }),
              icon: const Icon(Icons.description_outlined, size: 18),
              label: Text(_t('Back to the brief', 'عودة إلى الموجز')),
            ),
          ],
        ),
      ],
    );
  }

  Widget _objective(ThemeData theme, LabObjectiveResult row) {
    final status = row.status;
    final color = switch (status) {
      LabObjectiveStatus.passed => AppPalette.success(theme.colorScheme),
      LabObjectiveStatus.failed => AppPalette.danger(theme.colorScheme),
      LabObjectiveStatus.notChecked => AppPalette.warning(theme.colorScheme),
    };
    final icon = switch (status) {
      LabObjectiveStatus.passed => Icons.check_circle_outline,
      LabObjectiveStatus.failed => Icons.error_outline,
      LabObjectiveStatus.notChecked => Icons.help_outline,
    };
    final label = switch (status) {
      LabObjectiveStatus.passed => _t('Passed', 'ناجح'),
      LabObjectiveStatus.failed => _t('Failed', 'فاشل'),
      LabObjectiveStatus.notChecked => _t('Not checked', 'لم يُفحص'),
    };
    final objective = row.objective;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: color.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(AppTheme.rMd),
      ),
      padding: const EdgeInsets.all(AppTheme.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: AppTheme.s8),
              Expanded(
                child: Text(
                  _ar ? objective.titleAr : objective.title,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              const SizedBox(width: AppTheme.s8),
              Text(
                '${objective.points} ${_t('pts', 'نقطة')}',
                style: TextStyle(color: color, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: color, fontSize: 12)),
          const SizedBox(height: AppTheme.s8),
          _fact(
            theme,
            _t('Expected', 'المتوقع'),
            _ar ? objective.expectedAr : objective.expected,
          ),
          _fact(
            theme,
            _t('What the file shows', 'ما يظهره الملف'),
            _ar ? row.observedAr : row.observed,
          ),
          _fact(
            theme,
            _t('Where to look', 'أين تبحث'),
            _ar ? objective.lookHereAr : objective.lookHere,
          ),
        ],
      ),
    );
  }

  Widget _fact(ThemeData theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 0.4,
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          // Interface names, addresses and CLI must stay LTR even in an
          // Arabic layout; the label above carries the direction.
          Directionality(
            textDirection: TextDirection.ltr,
            child: SelectableText(
              value,
              textAlign: TextAlign.left,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(ThemeData theme, String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.s12,
        vertical: AppTheme.s8,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(AppTheme.rMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      ),
    );
  }

  Widget _history(ThemeData theme) {
    final study = _attempts.where((row) => !row.isExam).toList();
    final exam = _attempts.where((row) => row.isExam).toList();
    if (_attempts.isEmpty) {
      return AppPanel(
        icon: Icons.history,
        title: _t('Previous attempts', 'المحاولات السابقة'),
        subtitle: _t(
          'Your graded submissions appear here, with the file hash they were '
              'graded from.',
          'تظهر تسليماتك المُقيَّمة هنا مع بصمة الملف التي قُيّمت منها.',
        ),
        children: [
          Text(
            _t(
              'No attempt yet. Submit a .pkt to start the history.',
              'لا توجد محاولة بعد. سلّم ملف .pkt لبدء السجل.',
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _attemptGroup(
          theme,
          title: _t('Study attempts', 'محاولات الدراسة'),
          rows: study,
        ),
        const SizedBox(height: AppTheme.s10),
        _attemptGroup(
          theme,
          title: _t(
            'Exam attempts (kept separate)',
            'محاولات الاختبار (منفصلة)',
          ),
          rows: exam,
        ),
      ],
    );
  }

  Widget _attemptGroup(
    ThemeData theme, {
    required String title,
    required List<LabAttempt> rows,
  }) {
    return AppPanel(
      icon: Icons.history,
      title: title,
      subtitle: rows.isEmpty
          ? _t('None yet.', 'لا يوجد بعد.')
          : _t(
              '${rows.length} saved attempt(s), newest first.',
              '${rows.length} محاولة محفوظة، الأحدث أولاً.',
            ),
      children: [
        for (final attempt in rows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              attempt.isExam ? Icons.timer_outlined : Icons.school_outlined,
            ),
            title: Text(
              '${attempt.grade.earned}/${attempt.grade.totalPoints} · '
              '${attempt.grade.complete ? _t('complete', 'مكتمل') : _t('${attempt.grade.pending} pending', '${attempt.grade.pending} معلّقة')}',
            ),
            subtitle: Text(
              '${_shortDate(attempt.at)} · v${attempt.grade.rubricVersion} · '
              '${attempt.shortHash}…'
              '${attempt.timed ? ' · ${attempt.durationSeconds}s' : ''}',
            ),
            trailing: Text(_t('Open', 'فتح')),
            onTap: () => _open(attempt),
          ),
      ],
    );
  }

  String _hashSnippet(String hash) =>
      hash.length <= 12 ? hash : '${hash.substring(0, 12)}…';

  String _shortDate(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    final local = parsed.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}
