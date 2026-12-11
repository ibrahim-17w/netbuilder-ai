import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/build_record.dart';
import '../models/network_intent.dart';
import '../services/lab_grading_service.dart';
import '../services/lab_catalog.dart';
import '../services/lab_progress_service.dart';
import '../services/labs/break_fix_scenarios.dart';
import '../services/labs/custom_assignment.dart';
import '../services/labs/dynamic_break_fix_generator.dart';
import '../services/labs/graded_lab_catalog.dart';
import '../services/labs/lab_attempt_store.dart';
import '../services/memory_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import 'break_fix_lab_screen.dart';
import 'lab_challenge_screen.dart';
import 'lab_custom_screen.dart';
import 'lab_file_workspace.dart';
import '../services/labs/lab_troubleshooting.dart';
import 'lab_study_screen.dart';
import 'practice_exam_screen.dart';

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
  _LabsView _view = _LabsView.home;
  final Map<String, Map<String, dynamic>> _progress = {};
  List<GradedLab> _customLabs = const [];
  final Map<String, List<LabAttempt>> _attempts = {};

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _reloadProgress();
    _reloadChallenges();
  }

  Future<void> _loadPreferences() async {
    final memory = context.read<MemoryService>();
    final language = await memory.readPref('labs-language');
    if (mounted && language == 'ar') setState(() => _arabic = true);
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
          content: Text(
            'This plan needs at least two devices to practise a fault.',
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

  void _openPracticeExam() {
    Navigator.of(context).push<void>(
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
            content: Text(
              'Build or save a plan first, then come back to grade it.',
            ),
          ),
        );
        return;
      }
      final chosen = await showDialog<BuildRecord>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Choose a saved plan'),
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
            title: Text('${lab.title}: $passed/${results.length} goals'),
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
                child: const Text('Close'),
              ),
              if (passed < results.length)
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                    widget.onUseBrief(lab.brief, _projectFor(lab));
                  },
                  child: const Text('Try this lab'),
                ),
            ],
          );
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not grade this plan: $e')),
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
  Widget build(BuildContext context) {
    final challenges = [...GradedLabCatalog.all, ..._customLabs];
    return AppPage(
      maxWidth: 1050,
      header: AppPageHeader(
        hideHeadingInAppBar: true,
        eyebrow: _t('Practice', 'التدريب'),
        title: _t(
          'Labs and graded challenges',
          'المختبرات والتمارين المُقيَّمة',
        ),
        description: _t(
          'Build or repair a network in Cisco Packet Tracer, submit the saved '
              '.pkt, and see exactly which outcomes your file proves.',
          'ابنِ شبكة أو أصلحها في Cisco Packet Tracer، سلّم ملف .pkt المحفوظ، '
              'واعرف بالضبط أي النتائج يثبتها ملفك.',
        ),
        actions: [
          TextButton.icon(
            onPressed: () => _setLanguage(!_arabic),
            icon: const Icon(Icons.translate, size: 18),
            label: Text(_arabic ? 'English' : 'العربية'),
          ),
        ],
      ),
      children: [
        AppBanner(
          tone: AppTone.info,
          dense: true,
          title: _t(
            'Graded from the file you submit',
            'التقييم من الملف الذي تسلّمه',
          ),
          message: _t(
            'Challenges grade the exact bytes of your saved .pkt on this '
                'device, against an objective-by-objective rubric. Points that '
                'cannot be established are shown as not checked, never counted '
                'as passed.',
            'تقيّم التمارين البايتات الدقيقة لملف .pkt المحفوظ على هذا الجهاز، '
                'وفق معايير لكل هدف. النقاط التي لا يمكن إثباتها تُعرض كـ "لم '
                'تُفحص" ولا تُحسب ناجحة.',
          ),
        ),
        const SizedBox(height: AppTheme.s10),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            FilledButton.icon(
              onPressed: _openPracticeExam,
              icon: const Icon(Icons.timer_outlined, size: 18),
              label: Text(_t('CCNA practice exam', 'اختبار CCNA التدريبي')),
            ),
            OutlinedButton.icon(
              onPressed: _openStudy,
              icon: const Icon(Icons.quiz_outlined, size: 18),
              label: Text(_t('Study questions', 'أسئلة الدراسة')),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LabFileWorkspace(arabic: _arabic),
                ),
              ),
              icon: const Icon(Icons.find_in_page_outlined),
              label: Text(
                _t('Packet Tracer file workspace', 'مساحة ملفات Packet Tracer'),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _openCustom,
              icon: const Icon(Icons.tune, size: 18),
              label: Text(_t('Custom assignment', 'تمرين مخصص')),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.s16),
        if (_view == _LabsView.home) _labsLanding(challenges),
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
          onTap: () => setState(() => _view = view),
        );
    return AppPanel(
      icon: Icons.school_outlined,
      title: _t('Choose a lab', 'اختر مختبراً'),
      subtitle: _t(
        'Four kinds of practice, each with its own screen.',
        'أربعة أنواع من التدريب، لكل منها شاشته الخاصة.',
      ),
      children: [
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
      onPressed: () => setState(() => _view = _LabsView.home),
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
        Text('Challenge: ${lab.brief}'),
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
                child: const Text('Continue lab'),
              ),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => widget.onUseBrief(lab.brief, _projectFor(lab)),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start this lab'),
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
              label: const Text('Grade a saved plan'),
            ),
          ],
        ),
      ],
    );
  }
}
