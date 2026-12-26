import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/labs/practice_skill_map.dart';
import '../services/labs/study_pack.dart';
import '../services/memory_service.dart';
import 'break_fix_lab_screen.dart';
import 'lab_challenge_screen.dart';
import 'lab_study_screen.dart';

class PracticeSkillMapScreen extends StatefulWidget {
  const PracticeSkillMapScreen({super.key, this.arabic = false});

  final bool arabic;

  @override
  State<PracticeSkillMapScreen> createState() => _PracticeSkillMapScreenState();
}

class _PracticeSkillMapScreenState extends State<PracticeSkillMapScreen> {
  late Future<PracticeSkillReport> _report;
  bool get _ar => widget.arabic;
  String _t(String en, String ar) => _ar ? ar : en;

  @override
  void initState() {
    super.initState();
    _report = PracticeSkillMap.load(context.read<MemoryService>());
  }

  void _reload() {
    if (mounted) {
      final report = PracticeSkillMap.load(context.read<MemoryService>());
      setState(() {
        _report = report;
      });
    }
  }

  Future<void> _openLesson(PracticeSkill skill) async {
    final repair = PracticeSkillMap.repairFor(skill);
    final questions = PracticeSkillMap.questionsFor(skill);
    final challenge = PracticeSkillMap.challengeFor(skill);
    final Widget? lesson = repair != null
        ? BreakFixLabScreen(scenario: repair, arabic: _ar)
        : questions.isNotEmpty
        ? LabStudyScreen(arabic: _ar, assignedQuestions: questions)
        : challenge != null
        ? LabChallengeScreen(lab: challenge, arabic: _ar)
        : null;
    if (lesson == null) return;
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: (_) => lesson));
    _reload();
  }

  String _lessonName(PracticeSkill skill) {
    final repair = PracticeSkillMap.repairFor(skill);
    if (repair != null) return _ar ? repair.titleAr : repair.title;
    if (PracticeSkillMap.questionsFor(skill).isNotEmpty) {
      return _t('Study questions', 'أسئلة للمراجعة');
    }
    final challenge = PracticeSkillMap.challengeFor(skill);
    return challenge == null
        ? _t('No lesson available', 'لا يوجد درس متاح')
        : _ar
        ? challenge.titleAr
        : challenge.title;
  }

  Widget _next(PracticeSkillScore score) {
    final theme = Theme.of(context);
    final reason = score.assessed == 0
        ? _t(
            'This skill has not been assessed yet.',
            'لم تُقيّم هذه المهارة بعد.',
          )
        : score.passed < score.assessed
        ? _t(
            'This skill has the most room to improve in your assessed work.',
            'تحتاج هذه المهارة إلى مزيد من التدريب وفق نتائجك المُقيّمة.',
          )
        : _t(
            'Keep practising this skill with a different lesson.',
            'تابع التدريب على هذه المهارة بدرس آخر.',
          );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _t('Recommended next', 'الخطوة التالية المقترحة'),
              style: theme.textTheme.titleMedium,
            ),
            Text(
              PracticeSkillMap.label(score.skill, _ar),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(reason),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const ValueKey('skills-next-lesson'),
              onPressed: () => _openLesson(score.skill),
              icon: const Icon(Icons.play_arrow),
              label: Text(_lessonName(score.skill)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _retryMissed(List<StudyQuestion> questions) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            LabStudyScreen(arabic: _ar, assignedQuestions: questions),
      ),
    );
    _reload();
  }

  Widget _missed(PracticeSkillReport report) {
    final misses = report.missedConcepts;
    return Card(
      key: const ValueKey('missed-concepts'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _t('Missed concepts', 'المفاهيم التي تحتاج إلى مراجعة'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              _t(
                'Only known local results. Study uses the first answer each round; unanswered or unchecked work does not count.',
                'تعتمد على النتائج المحلية المعروفة فقط. تُحتسب أول إجابة في كل جولة دراسة دون الأسئلة المتروكة أو الأعمال غير المفحوصة.',
              ),
            ),
            if (misses.isEmpty)
              Text(_t('No recorded misses yet.', 'لا توجد أخطاء مسجّلة بعد.')),
            for (final score in misses)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  key: ValueKey('missed-${score.skill.name}'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(PracticeSkillMap.label(score.skill, _ar)),
                    Text(
                      _t(
                        '${score.assessed - score.passed} missed of ${score.assessed} assessed checks',
                        '${score.assessed - score.passed} أخطاء من ${score.assessed} نتائج مقيّمة',
                      ),
                    ),
                    if (report.missedQuestions[score.skill]
                        case final questions?)
                      TextButton(
                        key: ValueKey('retry-missed-${score.skill.name}'),
                        onPressed: () => _retryMissed(questions),
                        child: Text(
                          _t(
                            'Retry missed questions',
                            'أعد الأسئلة التي أخطأت فيها',
                          ),
                        ),
                      )
                    else if (PracticeSkillMap.canPractise(score.skill))
                      TextButton(
                        onPressed: () => _openLesson(score.skill),
                        child: Text(
                          _t('Review this concept', 'راجع هذا المفهوم'),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _score(PracticeSkillScore score) {
    final accuracy = score.accuracy;
    final percent = accuracy == null ? null : (accuracy * 100).round();
    final assessed = score.assessed;
    final passed = score.passed;
    final pending = score.notChecked;
    return Card(
      key: ValueKey('skill-${score.skill.name}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              PracticeSkillMap.label(score.skill, _ar),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            if (percent == null)
              Text(_t('Not assessed', 'لم تُقيّم'))
            else ...[
              Text(
                _t(
                  '$percent% · $passed of $assessed assessed checks passed',
                  '$percent٪ · اجتزت $passed من $assessed فحصاً مُقيّماً',
                ),
              ),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: accuracy),
            ],
            if (pending > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _t(
                    '$pending unanswered or unchecked · not scored',
                    '$pending دون إجابة أو تحقق · خارج التقييم',
                  ),
                ),
              ),
            const SizedBox(height: 6),
            if (assessed > 0)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (score.from(SkillSource.studyAnswer) > 0)
                    Text(
                      '${_t('Study first answers', 'إجابات الدراسة الأولى')}: ${score.from(SkillSource.studyAnswer)}',
                    ),
                  if (score.from(SkillSource.examAnswer) > 0)
                    Text(
                      '${_t('Exam answers', 'إجابات الاختبار')}: ${score.from(SkillSource.examAnswer)}',
                    ),
                  if (score.from(SkillSource.gradedFile) > 0)
                    Text(
                      '${_t('.pkt objectives', 'أهداف ملفات .pkt')}: ${score.from(SkillSource.gradedFile)}',
                    ),
                  if (score.from(SkillSource.interactiveRepair) > 0)
                    Text(
                      '${_t('Interactive repairs', 'الإصلاحات التفاعلية')}: ${score.from(SkillSource.interactiveRepair)}',
                    ),
                ],
              ),
            if (PracticeSkillMap.canPractise(score.skill))
              TextButton(
                onPressed: () => _openLesson(score.skill),
                child: Text(_t('Practice this skill', 'تدرّب على هذه المهارة')),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
    child: Scaffold(
      appBar: AppBar(
        title: Text(_t('Practice skill map', 'خريطة المهارات')),
        actions: [
          IconButton(
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
            tooltip: _t('Refresh evidence', 'تحديث الأدلة'),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<PracticeSkillReport>(
          future: _report,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _t(
                          'Could not read local learning history.',
                          'تعذرت قراءة سجل التعلم المحلي.',
                        ),
                      ),
                      TextButton(
                        onPressed: _reload,
                        child: Text(_t('Retry', 'إعادة المحاولة')),
                      ),
                    ],
                  ),
                ),
              );
            }
            final report = snapshot.data!;
            final suggested = report.recommended;
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  _t(
                    'Based on the latest assessed result per distinct check in this device-local saved exams, Study first answers, graded .pkt files, and interactive repairs. Missing evidence does not lower a score.',
                    'تعتمد الخريطة على أحدث نتيجة مُقيّمة لكل فحص مميّز في الاختبارات وملفات .pkt والإصلاحات التفاعلية المحفوظة على هذا الجهاز. الأدلة الناقصة لا تخفّض النتيجة.',
                  ),
                ),
                if (suggested != null) _next(suggested),
                if (report.missedConcepts.isNotEmpty) _missed(report),
                for (final score in report.scores) _score(score),
                if (report.missedConcepts.isEmpty) _missed(report),
              ],
            );
          },
        ),
      ),
    ),
  );
}
