import '../l10n/localized_label.dart';
import 'build_recipes_screen.dart';
import 'predict_network_screen.dart';
import 'simulator_output_practice_screen.dart';
import 'offline_practice_lessons_screen.dart';
import 'local_qa_gap_board_screen.dart';
import 'packet_journey_screen.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/build_record.dart';
import '../models/network_intent.dart';
import '../services/lab_grading_service.dart';
import '../services/labs/lab_grade_receipt.dart';
import '../widgets/lab_grade_receipt_button.dart';
import '../services/lab_catalog.dart';
import '../services/lab_progress_service.dart';
import '../services/labs/break_fix_scenarios.dart';
import '../services/labs/custom_assignment.dart';
import '../services/labs/dynamic_break_fix_generator.dart';
import '../services/labs/graded_lab_catalog.dart';
import '../services/labs/first_routed_lab.dart';
import '../services/labs/lab_attempt_store.dart';
import '../services/labs/practice_exam.dart';
import '../services/memory_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import 'break_fix_lab_screen.dart';
import 'first_routed_lab_screen.dart';
import 'wired_repair_screen.dart';
import 'lab_challenge_screen.dart';
import 'lab_custom_screen.dart';
import 'lab_file_workspace.dart';
import '../services/labs/lab_troubleshooting.dart';
import 'lab_study_screen.dart';
import 'offline_learning_library_screen.dart';
import 'practice_exam_screen.dart';
import 'practice_skill_map_screen.dart';
import 'lab_recovery_center_screen.dart';
import 'spaced_review_screen.dart';
import 'vlan_tagging_lesson_screen.dart';
import 'interface_state_lesson_screen.dart';
import 'dns_route_practice_screen.dart';
import 'redundant_link_lesson_screen.dart';
import 'vlsm_practice_screen.dart';

final _practiceLabs = LabCatalog.all;

/// Labs: file-graded challenges first, then the guided plan labs the app has
/// always had. The two histories are separate - a saved-plan grade is never
/// presented as a submitted .pkt.
class LabsScreen extends StatefulWidget {
  final void Function(String brief, String project) onUseBrief;

  /// The plan the app currently has open, when there is one. It lets the
  /// Break-Fix panel generate a practice fault on that exact topology.
  final NetworkIntent? activePlan;

  const LabsScreen({super.key, required this.onUseBrief, this.activePlan});

  @override
  State<LabsScreen> createState() => _LabsScreenState();
}

/// Which part of Practice the user is in. The landing lists the four kinds
/// of lab as cards; each kind then gets the screen the work deserves instead
/// of one scroll holding five products. Nothing is removed - every section
/// that used to be stacked here is one tap from the landing.
enum _LabsView { home, breakFix, guidedTrouble, challenges, guidedPlans }

class _LabsScreenState extends State<LabsScreen> {
  bool _busy = false;
  bool _arabic = false;
  int? _routedDraftStage;
  _LabsView _view = _LabsView.home;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showView(_LabsView next) {
    if (_view == next) return;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _view = next);
  }

  final Map<String, Map<String, dynamic>> _progress = {};
  List<GradedLab> _customLabs = const [];
  final Map<String, List<LabAttempt>> _attempts = {};
  List<PracticeExamAttempt> _examHistory = const [];

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _loadRoutedDraft();
    _reloadProgress();
    _reloadChallenges();
    _reloadExams();
  }

  Future<void> _reloadExams() async {
    try {
      final history = await PracticeExamStore(
        context.read<MemoryService>(),
      ).history();
      if (mounted) setState(() => _examHistory = history);
    } catch (_) {
      // Exam history is a dashboard extra; the labs themselves still load.
    }
  }

  Future<void> _loadPreferences() async {
    final memory = context.read<MemoryService>();
    final language = await memory.readPref('labs-language');
    if (mounted && language == 'ar') setState(() => _arabic = true);
  }

  Future<void> _loadRoutedDraft() async {
    final memory = context.read<MemoryService>();
    try {
      final draft = FirstRoutedLab.loadDraft(
        await memory.readPref(FirstRoutedLab.draftKey),
      );
      if (mounted) setState(() => _routedDraftStage = draft?.stage);
    } catch (_) {
      if (mounted) setState(() => _routedDraftStage = null);
    }
  }

  Future<void> _openRoutedLab() async {
    final memory = context.read<MemoryService>();
    var pending = Future<void>.value();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => FirstRoutedLabScreen(
          arabic: _arabic,
          memory: memory,
          onSaveQueued: (write) => pending = write,
        ),
      ),
    );
    await pending;
    if (mounted) await _loadRoutedDraft();
  }

  Future<void> _setLanguage(bool arabic) async {
    setState(() => _arabic = arabic);
    try {
      await context.read<MemoryService>().setPref(
        'labs-language',
        arabic ? 'ar' : 'en',
      );
    } catch (_) {
      // The choice still applies this session; persisting it is best-effort.
    }
  }

  Future<void> _reloadProgress() async {
    final service = LabProgressService(context.read<MemoryService>());
    for (final lab in _practiceLabs) {
      final row = await service.load(lab.id);
      if (row != null && mounted) setState(() => _progress[lab.id] = row);
    }
    for (final scenario in BreakFixScenarios.all) {
      final id = 'breakfix:${scenario.id}';
      final row = await service.load(id);
      if (row != null && mounted) setState(() => _progress[id] = row);
    }
  }

  int get _breakFixPassed => BreakFixScenarios.all
      .where(
        (scenario) =>
            ((_progress['breakfix:${scenario.id}']?['passed'] as num?) ?? 0) >
            0,
      )
      .length;

  Future<void> _openBreakFix(BreakFixScenario scenario) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BreakFixLabScreen(
          scenario: scenario,
          arabic: _arabic,
          onCompleted: _reloadProgress,
        ),
      ),
    );
    await _reloadProgress();
  }

  Future<void> _practiceFault() async {
    final plan = widget.activePlan;
    if (plan == null) return;
    final scenario = DynamicBreakFixGenerator.fromPlan(plan);
    if (scenario == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: LocalizedLabel(
            'This plan needs at least two devices to practise a fault.',
            'يتطلب التدرّب على عطل جهازين على الأقل.',
          ),
        ),
      );
      return;
    }
    await _openBreakFix(scenario);
  }

  Future<void> _reloadChallenges() async {
    final memory = context.read<MemoryService>();
    List<GradedLab> custom;
    try {
      custom = await CustomLabStore(memory).load();
    } catch (_) {
      custom = const [];
    }
    final store = LabAttemptStore(memory);
    final attempts = <String, List<LabAttempt>>{};
    for (final lab in [...GradedLabCatalog.all, ...custom]) {
      try {
        attempts[lab.id] = await store.load(lab.id);
      } catch (_) {
        attempts[lab.id] = const [];
      }
    }
    if (!mounted) return;
    setState(() {
      _customLabs = custom;
      _attempts
        ..clear()
        ..addAll(attempts);
    });
  }

  Future<void> _continue(GuidedLab lab) async {
    final saved = _progress[lab.id];
    if (saved == null) return;
    widget.onUseBrief('start the ${lab.id} lab', '${saved['project']}');
  }

  Future<void> _openChallenge(GradedLab lab) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => LabChallengeScreen(lab: lab, arabic: _arabic),
      ),
    );
    await _reloadChallenges();
  }

  Future<void> _openStudy() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => LabStudyScreen(arabic: _arabic)),
    );
  }

  Future<void> _openPracticeExam() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PracticeExamScreen(
          arabic: _arabic,
          onReviewLab: (labId) => widget.onUseBrief(
            _arabic ? 'راجع الاختبار $labId' : '/review exam $labId',
            'CCNA practice exam',
          ),
        ),
      ),
    );
    await _reloadExams();
  }

  Future<void> _openCustom() async {
    final created = await Navigator.of(context).push<GradedLab>(
      MaterialPageRoute(builder: (_) => LabCustomScreen(arabic: _arabic)),
    );
    if (created == null || !mounted) return;
    await _reloadChallenges();
    if (mounted) await _openChallenge(created);
  }

  /// The older path: grade a SAVED PLAN against a guided lab.
  ///
  /// It is kept exactly as it was, and the result says "saved plan" so it can
  /// never be mistaken for file-based evidence.
  Future<void> _grade(GuidedLab lab) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final builds = await context.read<MemoryService>().recentBuilds(
        limit: 100,
      );
      if (!mounted) return;
      if (builds.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: LocalizedLabel(
              'Build or save a plan first, then come back to grade it.',
              'أنشئ مخططًا أو احفظه أولًا ثم عُد لتقييمه.',
            ),
          ),
        );
        return;
      }
      final chosen = await showDialog<BuildRecord>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const LocalizedLabel(
            'Choose a saved plan',
            'اختيار مخطط محفوظ',
          ),
          children: [
            for (final build in builds)
              ListTile(
                title: Text(build.projectName),
                subtitle: Text(
                  '${build.instruction}\n${build.createdAt.toLocal()}',
                ),
                isThreeLine: true,
                onTap: () => Navigator.pop(dialogContext, build),
              ),
          ],
        ),
      );
      if (chosen == null || !mounted) return;
      final plan = NetworkIntent.fromJson(
        Map<String, dynamic>.from(jsonDecode(chosen.intentJson) as Map),
      );
      final results = LabGradingService.grade(lab.id, plan);
      await LabProgressService(context.read<MemoryService>()).record(
        lab: lab,
        plan: plan,
        buildId: chosen.id,
        hintUsed: results.any((r) => !r.passed),
      );
      await _reloadProgress();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          final passed = results.where((r) => r.passed).length;
          return AlertDialog(
            title: LocalizedLabel.message(
              '{0}: {1}/{2} goals',
              '{0} — الأهداف المحققة {1} من {2}',
              ['${lab.title}', '$passed', '${results.length}'],
            ),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Saved plan: ${chosen.projectName}. This scores the '
                      'design in that plan, not a submitted .pkt.',
                    ),
                    const SizedBox(height: AppTheme.s12),
                    for (final row in results)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          row.passed
                              ? Icons.check_circle_outline
                              : Icons.radio_button_unchecked,
                          color: row.passed
                              ? AppPalette.success(
                                  Theme.of(dialogContext).colorScheme,
                                )
                              : null,
                        ),
                        title: Text(row.label),
                        subtitle: row.passed ? null : Text(row.hint),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const LocalizedLabel('Close', 'إغلاق'),
              ),
              LabGradeReceiptButton(
                receipt: LabGradeReceipt.forPlan(plan.revision, results),
                arabic: _arabic,
              ),
              if (passed < results.length)
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                    widget.onUseBrief(lab.brief, _projectFor(lab));
                  },
                  child: const LocalizedLabel(
                    'Try this lab',
                    'تجربة هذا المختبر',
                  ),
                ),
            ],
          );
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: LocalizedLabel.message(
              'Could not grade this plan: {0}',
              'تعذّر تقييم المخطط — {0}',
              ['$e'],
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _projectFor(GuidedLab lab) => lab.title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'-$'), '');

  String _t(String en, String ar) => _arabic ? ar : en;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: _arabic ? TextDirection.rtl : TextDirection.ltr,
    child: _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final challenges = [...GradedLabCatalog.all, ..._customLabs];
    final home = _view == _LabsView.home ? _homeSummary(challenges) : null;
    return AppPage(
      controller: _scroll,
      maxWidth: 1050,
      header: AppPageHeader(
        hideHeadingInAppBar: true,
        eyebrow: _t('Practice', 'التدرّب'),
        title: _t('Labs and graded challenges', 'المختبرات والتحديات المقيّمة'),
        description: _t(
          'Build a network, diagnose a fault, or check what you know.',
          'أنشئ شبكة، أو شخّص عطلاً، أو اختبر معلوماتك.',
        ),
        actions: [
          TextButton.icon(
            key: const Key('open-local-qa-board'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LocalQaGapBoardScreen(arabic: _arabic),
              ),
            ),
            icon: const Icon(Icons.fact_check_outlined, size: 18),
            label: Text(_t('Local test gaps', 'فجوات الاختبار المحلية')),
          ),
          TextButton.icon(
            key: const Key('open-lab-recovery-center'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LabRecoveryCenterScreen(arabic: _arabic),
              ),
            ),
            icon: const Icon(Icons.restore_outlined, size: 18),
            label: Text(_t('Recovery center', 'مركز الاستعادة')),
          ),
          TextButton.icon(
            onPressed: () => _setLanguage(!_arabic),
            icon: const Icon(Icons.translate, size: 18),
            label: Text(_arabic ? 'English' : 'العربية'),
          ),
        ],
      ),
      children: [
        if (_view == _LabsView.home) ...[
          home!.next,
          const SizedBox(height: AppTheme.s12),
          AppPanel(
            dense: true,
            icon: Icons.quiz_outlined,
            title: _t('Questions and tools', 'الأسئلة والأدوات'),
            subtitle: _t(
              'Study with explanations, try a timed exam, or work with an existing file.',
              'ادرس مع شرح الإجابات، أو جرّب اختباراً محدّد الوقت، أو افتح ملفاً موجوداً.',
            ),
            children: [
              Wrap(
                spacing: AppTheme.s8,
                runSpacing: AppTheme.s8,
                children: [
                  FilledButton.icon(
                    onPressed: _openPracticeExam,
                    icon: const Icon(Icons.timer_outlined, size: 18),
                    label: Text(
                      _t('CCNA practice exam', 'اختبار CCNA التدريبي'),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openStudy,
                    icon: const Icon(Icons.quiz_outlined, size: 18),
                    label: Text(_t('Study questions', 'أسئلة دراسية')),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('open-offline-learning-library'),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            OfflineLearningLibraryScreen(arabic: _arabic),
                      ),
                    ),
                    icon: const Icon(Icons.menu_book_outlined),
                    label: Text(
                      _t(
                        'Offline reference library',
                        'المكتبة المرجعية دون اتصال',
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => LabFileWorkspace(arabic: _arabic),
                      ),
                    ),
                    icon: const Icon(Icons.find_in_page_outlined),
                    label: Text(
                      _t(
                        'Packet Tracer file workspace',
                        'مساحة ملفات Packet Tracer',
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PredictNetworkScreen(arabic: _arabic),
                      ),
                    ),
                    icon: const Icon(Icons.psychology_outlined),
                    label: Text(_t('Predict before reveal', 'توقّع قبل الكشف')),
                  ),
                  OutlinedButton.icon(
                    key: const Key('open-output-practice'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            SimulatorOutputPracticeScreen(arabic: _arabic),
                      ),
                    ),
                    icon: const Icon(Icons.fact_check_outlined),
                    label: Text(
                      _t('Read simulator output', 'اقرأ مخرجات المحاكاة'),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openCustom,
                    icon: const Icon(Icons.tune, size: 18),
                    label: Text(_t('Custom assignment', 'تمرين مخصص')),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppTheme.s12),
          _labsLanding(challenges),
          const SizedBox(height: AppTheme.s12),
          home.progress,
        ],
        if (_view != _LabsView.home) _labsBack(),
        if (_view == _LabsView.breakFix) ...[
          AppPanel(
            icon: Icons.healing_outlined,
            title: _t(
              'Interactive break-fix labs',
              'مختبرات الأعطال التفاعلية',
            ),
            subtitle: _t(
              'Trace the broken packet hop-by-hop, inspect simulated CLI outputs, and repair live faults offline. $_breakFixPassed / ${BreakFixScenarios.all.length} passed',
              'تتبع مسار الحزمة خطوة بخطوة، افحص مخرجات CLI، وأصلح الأعطال التفاعلية دون إنترنت. $_breakFixPassed / ${BreakFixScenarios.all.length} ناجح',
            ),
            children: [
              ListTile(
                leading: const Icon(Icons.hub_outlined),
                title: Text(_t('Repair workbench', 'مختبر الإصلاح')),
                subtitle: Text(
                  _t(
                    'Edit a local practice network and test real model paths.',
                    'عدّل شبكة تدريب محلية واختبر المسارات في النموذج.',
                  ),
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => WiredRepairScreen(arabic: _arabic),
                  ),
                ),
              ),
              PacketJourneyTile(arabic: _arabic),
              VlanTaggingTile(arabic: _arabic),
              InterfaceStateLessonTile(arabic: _arabic),
              ListTile(
                leading: const Icon(Icons.history_toggle_off),
                title: Text(_arabic ? 'تمرين ذاكرة DNS' : 'DNS cache practice'),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => DnsCachePracticeScreen(arabic: _arabic),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.alt_route),
                title: Text(
                  _arabic ? 'تمرين اختيار المسار' : 'Route selection practice',
                ),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        RouteSelectionPracticeScreen(arabic: _arabic),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.account_tree_outlined),
                title: Text(
                  _arabic
                      ? 'الروابط الاحتياطية وبروتوكول STP'
                      : 'Redundant links and STP',
                ),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => RedundantLinkLessonScreen(arabic: _arabic),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.calculate_outlined),
                title: Text(
                  _arabic
                      ? 'تمرين تقسيم الشبكات VLSM'
                      : 'Guided VLSM worksheet',
                ),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => VlsmPracticeScreen(arabic: _arabic),
                  ),
                ),
              ),
              for (final lesson in OfflinePracticeLesson.values)
                OfflinePracticeLessonTile(lesson: lesson, arabic: _arabic),
              if (widget.activePlan != null &&
                  widget.activePlan!.nodes.length >= 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s8),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.icon(
                      onPressed: _practiceFault,
                      icon: const Icon(Icons.bolt_outlined, size: 18),
                      label: Text(
                        _t(
                          'Practice fault on active plan',
                          'تدرب على عطل في خطتك النشطة',
                        ),
                      ),
                    ),
                  ),
                ),
              for (final scenario in BreakFixScenarios.all)
                ListTile(
                  title: Text(_t(scenario.title, scenario.titleAr)),
                  subtitle: Text(_t(scenario.symptom, scenario.symptomAr)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (((_progress['breakfix:${scenario.id}']?['passed']
                                  as num?) ??
                              0) >
                          0)
                        const AppTag(label: 'Passed', tone: AppTone.success),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () => _openBreakFix(scenario),
                ),
            ],
          ),
        ],
        if (_view == _LabsView.guidedTrouble) ...[
          AppPanel(
            title: _t('Guided troubleshooting', 'استكشاف الأعطال الموجّه'),
            subtitle: _t(
              'Diagnose a fault, submit your repair, and verify the result in Packet Tracer.',
              'شخّص عطلاً، وسلّم الإصلاح، ثم تحقّق من النتيجة داخل Packet Tracer.',
            ),
            children: [
              for (final guide in LabTroubleshootingGuide.all)
                ListTile(
                  title: Text(_t(guide.title, guide.titleAr)),
                  subtitle: Text(_t(guide.symptom, guide.symptomAr)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => LabFileWorkspace(
                        lab: guide.lab,
                        guide: guide,
                        arabic: _arabic,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (_view == _LabsView.challenges) ...[
          AppBanner(
            tone: AppTone.info,
            dense: true,
            message: _t(
              'Grades use the exact bytes of your submitted .pkt. A goal not provable from the file does not count as passed.',
              'يُقيَّم ملف ‎.pkt الذي تسلّمه. لا يُعد الهدف ناجحاً إذا تعذّر إثباته من الملف.',
            ),
          ),
          const SizedBox(height: AppTheme.s10),
          Text(
            _t('Graded challenges', 'تمارين مُقيَّمة'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppTheme.s6),
          for (final lab in challenges)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.s10),
              child: _challengeCard(lab),
            ),
        ],
        if (_view == _LabsView.guidedPlans) ...[
          Text(
            _t('Guided plan labs', 'مختبرات الخطة الموجّهة'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppTheme.s6),
          AppBanner(
            tone: AppTone.neutral,
            dense: true,
            message: _t(
              'These older labs grade a saved PLAN and the configuration '
                  'NetBuilder would generate. Use a challenge above when the '
                  'evidence must be a submitted .pkt.',
              'هذه المختبرات الأقدم تقيّم خطة محفوظة والإعداد الذي يولّده '
                  'NetBuilder. استخدم تمريناً أعلاه عندما يجب أن يكون الدليل ملف '
                  '.pkt مُسلَّماً.',
            ),
          ),
          const SizedBox(height: AppTheme.s10),
          for (final lab in _practiceLabs)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.s10),
              child: _guidedCard(lab),
            ),
        ],
      ],
    );
  }

  // Summarize existing local progress without doing new storage reads.
  ({Widget next, Widget progress}) _homeSummary(List<GradedLab> challenges) {
    bool guidedDone(GuidedLab lab) {
      final p = _progress[lab.id];
      if (p == null) return false;
      // Best attempt wins, not the latest: top-level passed/total is the
      // most recent attempt, so it can go backwards after a worse retry.
      final attempts = p['attempts'] as List? ?? const [];
      for (final row in attempts) {
        if (row is! Map) continue;
        final passed = (row['passed'] as num?)?.toInt() ?? 0;
        final total = (row['total'] as num?)?.toInt() ?? 0;
        if (total > 0 && passed >= total) return true;
      }
      final passed = (p['passed'] as num?)?.toInt() ?? 0;
      final total = (p['total'] as num?)?.toInt() ?? 0;
      return total > 0 && passed >= total;
    }

    final guidedStarted = _practiceLabs
        .where((lab) => _progress.containsKey(lab.id))
        .length;
    final guidedPassed = _practiceLabs.where(guidedDone).length;
    final guidedContinue = _practiceLabs
        .where((lab) => _progress.containsKey(lab.id) && !guidedDone(lab))
        .firstOrNull;

    var challengeAttempted = 0;
    var challengePassed = 0;
    var totalAttempts = 0;
    GradedLab? weakest;
    var weakestRatio = 2.0;
    for (final lab in challenges) {
      final attempts = _attempts[lab.id] ?? const <LabAttempt>[];
      totalAttempts += attempts.length;
      if (attempts.isEmpty) continue;
      challengeAttempted++;
      final best = LabAttemptStore(
        context.read<MemoryService>(),
      ).best(attempts);
      if (best == null) continue;
      if (best.grade.allPassed) {
        challengePassed++;
      } else if (best.grade.totalPoints > 0) {
        final ratio = best.grade.earned / best.grade.totalPoints;
        if (ratio < weakestRatio) {
          weakestRatio = ratio;
          weakest = lab;
        }
      }
    }

    final finishedExams = _examHistory.where((a) => a.finished).toList();
    final latestExam = finishedExams.firstOrNull;
    final examRecommended = latestExam == null
        ? const <GradedLab>[]
        : PracticeExam.recommendedLabs(latestExam);
    final examBest = finishedExams.fold<double>(0, (best, a) {
      final total = a.form.questions.length;
      if (total == 0) return best;
      final score = a.correct / total;
      return score > best ? score : best;
    });

    final String recommendation;
    final String reason;
    final VoidCallback recommendationAction;
    final draftStage = _routedDraftStage;
    final nextRepair = BreakFixScenarios.all.where((scenario) {
      final passed = _progress['breakfix:${scenario.id}']?['passed'];
      return passed is! num || passed <= 0;
    }).firstOrNull;
    if (draftStage != null && draftStage < FirstRoutedLab.stageCount) {
      recommendation = _t('Resume your routing lab', 'استأنف مختبر التوجيه');
      reason = _t(
        'Your work is saved. Pick up at step ${draftStage + 1} of ${FirstRoutedLab.stageCount}.',
        'عملك محفوظ. تابع من الخطوة ${draftStage + 1} من ${FirstRoutedLab.stageCount}.',
      );
      recommendationAction = _openRoutedLab;
    } else if (examRecommended.isNotEmpty) {
      final lab = examRecommended.first;
      recommendation = _arabic ? lab.titleAr : lab.title;
      reason = _t(
        'Recommended from your last completed exam.',
        'اقتراح بناءً على آخر اختبار أكملته.',
      );
      recommendationAction = () => _openChallenge(lab);
    } else if (guidedContinue != null) {
      recommendation = guidedContinue.title;
      reason = _t(
        'Finish the guided plan you already started.',
        'أكمل المخطط الموجّه الذي بدأت العمل عليه.',
      );
      recommendationAction = () => _continue(guidedContinue);
    } else if (weakest != null) {
      final retry = weakest;
      recommendation = _arabic ? retry.titleAr : retry.title;
      reason = _t(
        'Retry a file challenge with a goal you have not passed yet.',
        'أعِد محاولة تحدي ملف فيه هدف لم تحقّقه بعد.',
      );
      recommendationAction = () => _openChallenge(retry);
    } else if (draftStage == null &&
        guidedStarted == 0 &&
        totalAttempts == 0 &&
        finishedExams.isEmpty &&
        _breakFixPassed == 0) {
      recommendation = _t('Build a small network', 'أنشئ شبكة صغيرة');
      reason = _t(
        'Connect two LANs through a router, with guidance at every step. Works offline.',
        'اربط شبكتين محليتين عبر موجّه باتباع خطوات واضحة. يعمل دون اتصال.',
      );
      recommendationAction = _openRoutedLab;
    } else if (nextRepair != null) {
      recommendation = _t('Trace and repair a fault', 'تتبّع عطلاً وأصلحه');
      reason = _t(
        'Open the first repair scenario you have not passed yet.',
        'افتح أول تمرين إصلاح لم تجتزه بعد.',
      );
      recommendationAction = () => _openBreakFix(nextRepair);
    } else {
      recommendation = _t(
        'Prove it in a .pkt file',
        'أثبت النتيجة في ملف ‎.pkt',
      );
      reason = _t(
        'Try a hands-on challenge graded from the file you submit.',
        'جرّب تحدياً عملياً يُقيَّم من الملف الذي تسلّمه.',
      );
      recommendationAction = () => _showView(_LabsView.challenges);
    }

    final next = AppPanel(
      key: const ValueKey('labs-recommended-next'),
      tone: AppTone.accent,
      filled: true,
      icon: Icons.route_outlined,
      title: _t('Recommended next', 'الخطوة المقترحة'),
      subtitle: reason,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            key: const ValueKey('labs-open-recommendation'),
            onPressed: recommendationAction,
            icon: const Icon(Icons.arrow_forward, size: 18),
            label: Text(recommendation),
          ),
        ),
      ],
    );
    final progress = AppPanel(
      icon: Icons.insights_outlined,
      title: _t('Your progress', 'تقدّمك'),
      children: [
        AppMetricGrid(
          metrics: [
            AppMetric(
              label: _t('Guided labs', 'مختبرات موجّهة'),
              value: '$guidedPassed/${_practiceLabs.length}',
              hint: _t('$guidedStarted started', 'بدأت $guidedStarted'),
              icon: Icons.school_outlined,
            ),
            AppMetric(
              label: _t('Break-fix', 'الأعطال'),
              value: '$_breakFixPassed/${BreakFixScenarios.all.length}',
              hint: _t('scenarios passed', 'سيناريوهات ناجحة'),
              icon: Icons.healing_outlined,
            ),
            AppMetric(
              label: _t('Challenges', 'التمارين المُقيَّمة'),
              value: '$challengePassed/${challenges.length}',
              hint: _t(
                '$challengeAttempted attempted',
                'حاولت $challengeAttempted',
              ),
              icon: Icons.fact_check_outlined,
            ),
            AppMetric(
              label: _t('Practice exams', 'اختبارات تدريبية'),
              value: '${finishedExams.length}',
              hint: finishedExams.isEmpty
                  ? _t('none taken yet', 'لم تُجرَ بعد')
                  : _t(
                      'best ${(examBest * 100).round()}%',
                      'الأفضل ${(examBest * 100).round()}٪',
                    ),
              icon: Icons.timer_outlined,
            ),
            AppMetric(
              label: _t('Attempts', 'المحاولات'),
              value: '$totalAttempts',
              hint: _t('saved submissions', 'عمليات تسليم محفوظة'),
              icon: Icons.history,
            ),
          ],
        ),
      ],
    );
    return (next: next, progress: progress);
  }

  /// The Practice landing: the four kinds of lab as four rows a person can
  /// choose between, instead of one scroll holding all of them. The exam /
  /// study / workspace / custom actions stay above in their own Wrap, and
  /// every section below is still reached - one tap deeper, with room to
  /// breathe.
  Widget _labsLanding(List<GradedLab> challenges) {
    Widget row(IconData icon, String title, String subtitle, _LabsView view) =>
        AppRowTile(
          icon: icon,
          title: title,
          subtitle: subtitle,
          dense: true,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _showView(view),
        );
    return AppPanel(
      icon: Icons.school_outlined,
      title: _t('Choose a lab', 'اختر مختبراً'),
      subtitle: _t(
        'Choose your starting point. Each lab opens separately.',
        'اختر نقطة البداية. يُفتح كل مختبر في شاشته الخاصة.',
      ),
      children: [
        AppRowTile(
          icon: Icons.event_repeat_outlined,
          title: _t('Spaced review', 'المراجعة المتباعدة'),
          subtitle: _t(
            'Revisit confirmed misses on a local schedule.',
            'راجع الأخطاء المؤكدة وفق جدول محلي.',
          ),
          dense: true,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => SpacedReviewScreen(arabic: _arabic),
            ),
          ),
        ),
        AppRowTile(
          icon: Icons.insights_outlined,
          title: _t('Practice skill map', 'خريطة المهارات'),
          subtitle: _t(
            'See what has actually been assessed and choose the next lesson.',
            'راجع المهارات التي تم تقييمها واختر الدرس التالي.',
          ),
          dense: true,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => PracticeSkillMapScreen(arabic: _arabic),
            ),
          ),
        ),
        AppRowTile(
          icon: Icons.lan_outlined,
          title: _t('Your first routed network', 'شبكتك الموجّهة الأولى'),
          subtitle: _routedDraftStage == null
              ? _t(
                  'Start with two PCs and make them communicate across two LANs.',
                  'ابدأ بجهازين واختبر اتصالهما عبر شبكتين محليتين.',
                )
              : _routedDraftStage == FirstRoutedLab.stageCount
              ? _t(
                  'Completed · Review or start again',
                  'مكتمل · راجع المختبر أو ابدأ من جديد',
                )
              : _t(
                  'Resume stage ${_routedDraftStage! + 1} of 3',
                  'تابع المرحلة ${_routedDraftStage! + 1} من 3',
                ),
          dense: true,
          trailing: const Icon(Icons.chevron_right),
          onTap: _openRoutedLab,
        ),
        row(
          Icons.healing_outlined,
          _t('Interactive break-fix labs', 'مختبرات الأعطال التفاعلية'),
          _t(
            'Trace the broken packet hop-by-hop and repair it offline. '
                '$_breakFixPassed / ${BreakFixScenarios.all.length} passed',
            'تتبع مسار الحزمة خطوة بخطوة وأصلح العطل دون إنترنت. '
                '$_breakFixPassed / ${BreakFixScenarios.all.length} ناجح',
          ),
          _LabsView.breakFix,
        ),
        row(
          Icons.troubleshoot_outlined,
          _t('Guided troubleshooting', 'استكشاف الأعطال الموجّه'),
          _t(
            'Diagnose a fault, submit your repair, and verify it in Packet Tracer.',
            'شخّص عطلاً، وسلّم الإصلاح، ثم تحقّق من النتيجة داخل Packet Tracer.',
          ),
          _LabsView.guidedTrouble,
        ),
        row(
          Icons.fact_check_outlined,
          _t('Graded challenges', 'تمارين مُقيَّمة'),
          _t(
            '${challenges.length} challenges, graded from the .pkt file you submit.',
            '${challenges.length} تمريناً، يُقيَّم من ملف .pkt الذي تسلّمه.',
          ),
          _LabsView.challenges,
        ),

        AppRowTile(
          icon: Icons.account_tree_outlined,
          title: _t('Offline build recipes', 'وصفات بناء دون إنترنت'),
          subtitle: _t(
            'Open a ready topology for VLAN, DHCP, OSPF, serial or dual-stack practice.',
            'افتح مخططاً جاهزاً للتدرّب على VLAN أو DHCP أو OSPF أو الوصلات التسلسلية أو IPv4 وIPv6.',
          ),
          dense: true,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => BuildRecipesScreen(arabic: _arabic),
            ),
          ),
        ),
        row(
          Icons.school_outlined,
          _t('Guided plan labs', 'مختبرات الخطة الموجّهة'),
          _t(
            '${_practiceLabs.length} labs, graded from a saved plan in chat.',
            '${_practiceLabs.length} مختبراً، يُقيَّم من خطة محفوظة في المحادثة.',
          ),
          _LabsView.guidedPlans,
        ),
      ],
    );
  }

  Widget _labsBack() => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      onPressed: () => _showView(_LabsView.home),
      icon: const Icon(Icons.arrow_back),
      label: Text(_t('All labs', 'كل المختبرات')),
    ),
  );

  Widget _challengeCard(GradedLab lab) {
    final attempts = _attempts[lab.id] ?? const <LabAttempt>[];
    final best = LabAttemptStore(context.read<MemoryService>()).best(attempts);
    final title = _arabic ? lab.titleAr : lab.title;
    final summary = _arabic ? lab.summaryAr : lab.summary;
    return AppPanel(
      icon: lab.hasStarter ? Icons.build_circle_outlined : Icons.lan_outlined,
      title: title,
      subtitle:
          '${_arabic ? lab.levelAr : lab.level} · ${lab.estimate} · '
          '${lab.points} ${_t('points', 'نقطة')}'
          '${lab.custom ? ' · ${_t('Custom', 'مخصص')}' : ''}',
      children: [
        Text(summary),
        if (attempts.isNotEmpty) ...[
          const SizedBox(height: AppTheme.s6),
          Text(
            best == null
                ? _t(
                    '${attempts.length} attempt(s) saved',
                    '${attempts.length} محاولة محفوظة',
                  )
                : _t(
                    'Best ${best.grade.earned}/${best.grade.totalPoints} · '
                        '${attempts.length} attempt(s)',
                    'الأفضل ${best.grade.earned}/${best.grade.totalPoints} · '
                        '${attempts.length} محاولة',
                  ),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
        const SizedBox(height: AppTheme.s10),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: () => _openChallenge(lab),
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: Text(_t('Open challenge', 'افتح التمرين')),
            ),
            if (lab.hasStarter)
              Chip(
                avatar: const Icon(Icons.attach_file, size: 14),
                label: Text(_t('Starter included', 'ملف ابتدائي مرفق')),
              ),
          ],
        ),
      ],
    );
  }

  Widget _guidedCard(GuidedLab lab) {
    return AppPanel(
      icon: Icons.school_outlined,
      title: lab.title,
      subtitle: '${lab.level} · ${lab.goal}',
      children: [
        LocalizedLabel.message('Challenge: {0}', 'التحدي — {0}', [
          '${lab.brief}',
        ]),
        if (_progress[lab.id] case final saved?)
          Text(
            '${saved['passed']}/${saved['total']} goals · '
            '${(saved['attempts'] as List).length} saved plan attempts',
          ),
        const SizedBox(height: AppTheme.s10),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            if (_progress.containsKey(lab.id))
              OutlinedButton(
                onPressed: _busy ? null : () => _continue(lab),
                child: const LocalizedLabel('Continue lab', 'متابعة المختبر'),
              ),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => widget.onUseBrief(lab.brief, _projectFor(lab)),
              icon: const Icon(Icons.play_arrow),
              label: const LocalizedLabel('Start this lab', 'بدء هذا المختبر'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _grade(lab),
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.fact_check_outlined),
              label: const LocalizedLabel(
                'Grade a saved plan',
                'تقييم مخطط محفوظ',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
