import '../l10n/localized_label.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/build_record.dart';
import '../models/network_intent.dart';
import '../models/pkt_verification.dart';
import '../services/autopilot_service.dart';
import '../services/memory_service.dart';
import '../services/project_checks.dart';
import 'department_service_matrix_screen.dart';
import 'local_study_views_screen.dart';
import 'local_campus_extension_screen.dart';
import '../services/offline_project_checks.dart';
import '../services/offline_check_repair.dart';
import '../services/plan_version_service.dart';
import '../services/settings_service.dart';
import '../services/pkt_build_job_service.dart';
import '../services/request_understanding/artifact_evidence_service.dart';
import '../services/request_understanding/build_action_identity.dart';
import '../widgets/pkt_verification_status.dart';
import '../widgets/pkt_plan_save_preflight.dart';
import '../widgets/named_project_check_dialog.dart';

class ProjectChecksScreen extends StatefulWidget {
  final BuildRecord record;
  const ProjectChecksScreen({super.key, required this.record});
  @override
  State<ProjectChecksScreen> createState() => _ProjectChecksScreenState();
}

class _ProjectChecksScreenState extends State<ProjectChecksScreen> {
  late NetworkIntent plan = NetworkIntent.fromJson(
    Map<String, dynamic>.from(jsonDecode(widget.record.intentJson)),
  );
  late ProjectChecks store;
  List<ProjectCheck> checks = [];
  bool busy = true;
  bool _offlineBusy = false;
  OfflineCheckRun? _offline;
  bool _running = false;
  bool _stopRequested = false;
  int _runSequence = 0;
  String _runId = '';
  AutopilotService? _runEngine;
  String error = '';

  BuildRecord? _repairVersion;
  BuildRecord get _activeRecord => _repairVersion ?? widget.record;

  bool get arabic => Localizations.localeOf(context).languageCode == 'ar';
  String display(String text) => arabic
      ? (const {
              'Could not save the repair revision.': 'تعذّر حفظ نسخة الإصلاح.',
              'Saved checks could not be loaded.':
                  'تعذّر تحميل الفحوص المحفوظة.',
              'The check could not be saved.': 'تعذّر حفظ الفحص.',
              'The named check could not be saved.': 'تعذّر حفظ الفحص المسمّى.',
              'Could not save the offline check results.':
                  'تعذّر حفظ نتائج الفحوص المحلية.',
              'Offline check history could not be opened.':
                  'تعذّر فتح سجل الفحوص المحلية.',
              'The check could not be removed.': 'تعذّرت إزالة الفحص.',
              'unverified': 'غير متحقق منه',
              'stale': 'قديم',
              'passed': 'ناجح',
              'failed': 'فاشل',
              'pass': 'نجاح',
              'fail': 'إخفاق',
              'unknown': 'غير معروف',
              'blocked': 'محظور',
              'Matches expectation': 'مطابق للتوقع',
              'Differs from expectation': 'مختلف عن التوقع',
              'Not evaluated': 'لم يُقيّم',
            }[text] ??
            text)
      : text;
  String labelOf(ProjectCheck c) => arabic && !c.isNamed
      ? '${c.source} → ${c.destination} · ${c.allow ? "يجب أن يستجيب" : "يجب حظر الاتصال"}'
      : c.label;
  String proof(String line) {
    if (!arabic) return line;
    for (final c in checks) {
      if (line.startsWith(c.label)) {
        line = line.replaceFirst(c.label, labelOf(c));
      }
    }
    return line
        .replaceAll('notEvaluated', 'لم يُقيّم')
        .replaceAll('matches', 'مطابق')
        .replaceAll('differs', 'مختلف');
  }

  Future<void> _batchRepair() async {
    final original = plan;
    final rows = List<ProjectCheck>.of(checks);
    final oldVersion = _activeRecord;
    LocalCheckRepair? result;
    setState(() => _offlineBusy = true);
    try {
      result = await OfflineCheckRepair.batch(original, rows);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = arabic
              ? 'تعذر حساب الإصلاحات.'
              : 'Could not calculate repairs.',
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _offlineBusy = false);
    }
    if (!mounted || !identical(plan, original)) return;
    final fix = result;
    final approved = await showDialog<LocalCheckRepair>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const LocalizedLabel(
          'Review automatic repairs',
          'مراجعة الإصلاحات التلقائية',
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (fix == null)
                const LocalizedLabel(
                  'No supported repair preserves the saved expectations.',
                  'لا يوجد إصلاح مدعوم يحافظ على التوقعات المحفوظة.',
                )
              else ...[
                const LocalizedLabel('Before', 'قبل'),
                SelectableText(fix.before, textDirection: TextDirection.ltr),
                const LocalizedLabel('After', 'بعد'),
                SelectableText(fix.after, textDirection: TextDirection.ltr),
                const Divider(),
                for (final line in fix.evidence) Text(proof(line)),
                PktPlanSaveMismatchNotice(
                  reasons: pktPlanSaveMismatches(fix.plan, oldVersion.target),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          if (fix != null)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, fix),
              child: const LocalizedLabel(
                'Save new local revision',
                'حفظ نسخة محلية جديدة',
              ),
            ),
        ],
      ),
    );
    await _saveRepair(approved, original, oldVersion);
  }

  Future<void> _reviewRepair(ProjectCheck row) async {
    final original = plan;
    final rows = List<ProjectCheck>.of(checks);
    final oldVersion = _activeRecord;
    String cidr = '';
    int? intendedVlan;
    List<LocalCheckRepair>? options;
    LocalCheckRepair? proposal;
    final accepted = <LocalCheckRepair>[];
    var currentCheck = row;
    final approved = await showDialog<LocalCheckRepair>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const LocalizedLabel(
            'Fix with AI: review local plan',
            'الإصلاح بالذكاء الاصطناعي ومراجعة المخطط المحلي',
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(labelOf(currentCheck)),
                  for (var i = 0; i < accepted.length; i++)
                    LocalizedLabel.message(
                      'Step {0}: {1} {2}: {3} → {4}',
                      'الخطوة {0} — {1} {2} · {3} → {4}',
                      [
                        '${i + 1}',
                        '${accepted[i].device}',
                        '${accepted[i].port}',
                        '${accepted[i].before}',
                        '${accepted[i].after}',
                      ],
                    ),
                  if (original.interfaces.isNotEmpty ||
                      original.routingInstances.isNotEmpty) ...[
                    if (original.vlans.isNotEmpty)
                      DropdownButtonFormField<int>(
                        key: ValueKey(currentCheck.id),
                        decoration: const InputDecoration(
                          label: LocalizedLabel(
                            'Intended VLAN (optional)',
                            'شبكة VLAN المطلوبة (اختياري)',
                          ),
                        ),
                        items: [
                          for (final v in original.vlans.toSet())
                            DropdownMenuItem(value: v, child: Text('VLAN $v')),
                        ],
                        onChanged: (v) => refresh(() {
                          intendedVlan = v;
                          options = null;
                          proposal = null;
                        }),
                      ),
                    TextButton(
                      onPressed: () => refresh(() {
                        proposal = null;
                        options = OfflineCheckRepair.alternatives(
                          accepted.isEmpty ? original : accepted.last.plan,
                          rows,
                          currentCheck,
                          vlan: intendedVlan,
                        );
                      }),
                      child: Text(
                        Localizations.localeOf(context).languageCode == 'ar'
                            ? 'اقتراح إصلاحات المنافذ والمسارات وVLAN'
                            : 'Find interface, route and VLAN repairs',
                      ),
                    ),
                    if (options?.isEmpty == true)
                      const LocalizedLabel(
                        'No supported repair restored this modeled path. Inspect both ends and the return route.',
                        'لم يُعثر على إصلاح مدعوم لهذا المسار. افحص الطرفين ومسار العودة.',
                      ),
                    for (final o in options ?? <LocalCheckRepair>[])
                      ListTile(
                        title: Text('${o.device} ${o.port}'),
                        subtitle: Text('${o.before} → ${o.after}'),
                        onTap: () => refresh(() {
                          proposal = o;
                        }),
                      ),
                  ],
                  const LocalizedLabel(
                    'Offline rule-based review. For a source-mask correction, enter the intended IPv4 subnet from your design.',
                    'مراجعة محلية بالقواعد. لتصحيح قناع المصدر أدخل شبكة IPv4 الفرعية المطلوبة.',
                  ),
                  TextField(
                    key: ValueKey(currentCheck),
                    decoration: const InputDecoration(
                      label: LocalizedLabel(
                        'Intended IPv4 subnet (CIDR)',
                        'نطاق IPv4 المطلوب بصيغة CIDR',
                      ),
                    ),
                    maxLength: 19,
                    onChanged: (value) => refresh(() {
                      cidr = value;
                      proposal = null;
                    }),
                  ),
                  TextButton(
                    onPressed: () => refresh(() {
                      proposal = OfflineCheckRepair.propose(
                        accepted.isEmpty ? original : accepted.last.plan,
                        rows,
                        currentCheck,
                        cidr,
                      );
                    }),
                    child: const LocalizedLabel(
                      'Preview proposal',
                      'معاينة المقترح',
                    ),
                  ),
                  if (proposal case final change?) ...[
                    Text(
                      arabic
                          ? '${change.device} ${change.port} · ${change.before} → ${change.after} · تمت المقارنة بالتوقعات المحفوظة.'
                          : '${change.device} ${change.port}: ${change.before} → ${change.after}. Reviewed against saved expectations.',
                    ),
                    const LocalizedLabel(
                      'Saved checks: modeled before → after (no packets sent)',
                      'نتائج الفحوص المحفوظة قبل التعديل وبعده في النموذج دون إرسال حزم',
                    ),
                    for (final item in change.evidence) Text(proof(item)),
                    if (rows.any(
                      (candidate) =>
                          candidate.isPing &&
                          candidate.allow &&
                          OfflineProjectChecks.evaluate(
                                candidate,
                                change.plan,
                              ) ==
                              ModeledCheckOutcome.differs,
                    ))
                      PopupMenuButton<ProjectCheck>(
                        tooltip: localizedCopy(
                          context,
                          'Queue this step and review another failed allowed path',
                          'أضف هذه الخطوة وراجع مسارًا آخر مسموحًا تعذر الاتصال عبره',
                        ),
                        itemBuilder: (_) => [
                          for (final candidate in rows)
                            if (candidate.isPing &&
                                candidate.allow &&
                                OfflineProjectChecks.evaluate(
                                      candidate,
                                      change.plan,
                                    ) ==
                                    ModeledCheckOutcome.differs)
                              PopupMenuItem(
                                value: candidate,
                                child: Text(labelOf(candidate)),
                              ),
                        ],
                        onSelected: (candidate) => refresh(() {
                          accepted.add(change);
                          currentCheck = candidate;
                          options = null;
                          intendedVlan = null;
                          proposal = null;
                          cidr = '';
                        }),
                        child: const LocalizedLabel(
                          'Queue step and choose next check',
                          'إضافة الخطوة واختيار الفحص التالي',
                        ),
                      ),
                    PktPlanSaveMismatchNotice(
                      reasons: pktPlanSaveMismatches(
                        change.plan,
                        oldVersion.target,
                      ),
                    ),
                  ],
                  if (proposal == null)
                    const LocalizedLabel(
                      'Without a supported proposal, review cabling, addressing or policy manually. A failed modeled ping does not prove a policy or a live failure.',
                      'إذا لم يتوفر مقترح مدعوم فراجع الكابلات والعناوين والسياسات يدويًا. فشل اختبار الاتصال المحاكى لا يثبت وجود سياسة منع أو عطل فعلي.',
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const LocalizedLabel('Cancel', 'إلغاء'),
            ),
            FilledButton(
              onPressed: proposal == null && accepted.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, proposal ?? accepted.last),
              child: const LocalizedLabel(
                'Save new local revision',
                'حفظ نسخة محلية جديدة',
              ),
            ),
          ],
        ),
      ),
    );
    await _saveRepair(approved, original, oldVersion);
  }

  Future<void> _saveRepair(
    LocalCheckRepair? approved,
    NetworkIntent original,
    BuildRecord oldVersion,
  ) async {
    if (approved == null ||
        !mounted ||
        busy ||
        _offlineBusy ||
        !identical(plan, original) ||
        !identical(_activeRecord, oldVersion)) {
      return;
    }
    final currentStore = store;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final saved = await PlanVersionService.saveEditedPlan(
        memory: currentStore.memory,
        intent: approved.plan,
        previous: oldVersion,
      );
      if (!mounted || !identical(store, currentStore)) return;
      setState(() {
        _repairVersion = saved;
        plan = approved.plan;
        busy = false;
      });
      await _runOffline();
    } catch (_) {
      if (mounted && identical(store, currentStore)) {
        setState(() {
          busy = false;
          error = 'Could not save the repair revision.';
        });
      }
    }
  }

  BuildActionIdentity get _action {
    final outcome = PlanVersionService.requestOutcomeOf(_activeRecord);
    final stored = PlanVersionService.actionIdentityOf(_activeRecord);
    final outcomeProject = outcome?.interpretation.projectId;
    final projectId = stored?.projectId.isNotEmpty == true
        ? stored!.projectId
        : outcomeProject?.isNotEmpty == true
        ? outcomeProject!
        : PlanVersionService.projectKeyOf(widget.record);
    return BuildActionIdentity.forPlan(
      plan: plan,
      requirements: outcome?.interpretation.requirements ?? const [],
      target: widget.record.target,
      projectId: projectId,
    );
  }

  @override
  void dispose() {
    _runSequence++;
    final engine = _runEngine;
    if (engine != null && _runId.isNotEmpty) {
      unawaited(_stopMatchingRun(engine, _runId));
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    store = ProjectChecks(
      context.read<MemoryService>(),
      PlanVersionService.projectKeyOf(widget.record),
    );
    _load();
    unawaited(PktBuildJobService.instance.loadHistory());
  }

  @override
  void didUpdateWidget(covariant ProjectChecksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.record.intentJson != widget.record.intentJson ||
        oldWidget.record.projectKey != widget.record.projectKey ||
        oldWidget.record.projectName != widget.record.projectName ||
        oldWidget.record.target != widget.record.target) {
      final engine = _runEngine;
      if (engine != null && _runId.isNotEmpty) {
        unawaited(_stopMatchingRun(engine, _runId));
      }
      _runSequence++;
      _running = false;
      _runId = '';
      _runEngine = null;
      _repairVersion = null;
      plan = NetworkIntent.fromJson(
        Map<String, dynamic>.from(jsonDecode(widget.record.intentJson)),
      );
      store = ProjectChecks(
        context.read<MemoryService>(),
        PlanVersionService.projectKeyOf(widget.record),
      );
      checks = [];
      _offline = null;
      _offlineBusy = false;
      busy = true;
      error = '';
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final loadingStore = store;
    try {
      final rows = await loadingStore.load();
      final offline = await OfflineProjectChecks(loadingStore).load();
      if (mounted && identical(store, loadingStore)) {
        setState(() {
          checks = rows;
          _offline = offline;
        });
      }
    } catch (_) {
      if (mounted && identical(store, loadingStore)) {
        setState(() => error = 'Saved checks could not be loaded.');
      }
    } finally {
      if (mounted && identical(store, loadingStore)) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> _save(List<ProjectCheck> rows) async {
    final savingStore = store;
    await savingStore.save(rows);
    if (mounted && identical(store, savingStore)) {
      setState(() => checks = rows);
    }
  }

  Future<void> _add() async {
    String? source, destination;
    var allow = true;
    final result = await showDialog<ProjectCheck>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const LocalizedLabel(
            'Add a network check',
            'إضافة فحص للشبكة',
          ),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(
                    label: LocalizedLabel('Source', 'المصدر'),
                  ),
                  items: [
                    for (final n in plan.nodes)
                      DropdownMenuItem(value: n.name, child: Text(n.name)),
                  ],
                  onChanged: (v) => update(() => source = v),
                ),
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(
                    label: LocalizedLabel('Destination', 'الوجهة'),
                  ),
                  items: [
                    for (final n in plan.nodes)
                      DropdownMenuItem(value: n.name, child: Text(n.name)),
                  ],
                  onChanged: (v) => update(() => destination = v),
                ),
                SwitchListTile(
                  title: const LocalizedLabel(
                    'Must respond to ping',
                    'يجب أن يستجيب لاختبار الاتصال',
                  ),
                  subtitle: Text(
                    allow
                        ? (arabic
                              ? 'فحص مباشر عند توفر الدعم'
                              : 'Live check where supported')
                        : (arabic
                              ? 'تحتاج سياسة الحظر إلى دليل يدوي'
                              : 'Blocking policy requires manual evidence'),
                  ),
                  value: allow,
                  onChanged: (v) => update(() => allow = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const LocalizedLabel('Cancel', 'إلغاء'),
            ),
            FilledButton(
              onPressed:
                  source == null || destination == null || source == destination
                  ? null
                  : () => Navigator.pop(
                      ctx,
                      ProjectChecks.create(
                        plan,
                        source!,
                        destination!,
                        allow: allow,
                      ),
                    ),
              child: const LocalizedLabel('Save check', 'حفظ الفحص'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      try {
        await _save([...checks, result]);
      } catch (_) {
        if (mounted) setState(() => error = 'The check could not be saved.');
      }
    }
  }

  Future<void> _addNamed() async {
    final addingStore = store;
    final row = await showDialog<ProjectCheck>(
      context: context,
      builder: (_) => NamedProjectCheckDialog(plan: plan),
    );
    if (row == null || !mounted || !identical(addingStore, store)) return;
    try {
      await _save([...checks, row]);
    } catch (_) {
      if (mounted && identical(addingStore, store)) {
        setState(() => error = 'The named check could not be saved.');
      }
    }
  }

  Future<void> _runOffline() async {
    if (busy || _offlineBusy || checks.isEmpty) return;
    final currentStore = store;
    final currentPlan = plan;
    final rows = List<ProjectCheck>.of(checks);
    setState(() {
      _offlineBusy = true;
      error = '';
    });
    try {
      final result = await OfflineProjectChecks(
        currentStore,
      ).run(currentPlan, rows);
      if (mounted && identical(store, currentStore)) {
        setState(() => _offline = result);
      }
    } catch (_) {
      if (mounted && identical(store, currentStore)) {
        setState(() => error = 'Could not save the offline check results.');
      }
    } finally {
      if (mounted && identical(store, currentStore)) {
        setState(() => _offlineBusy = false);
      }
    }
  }

  Future<void> _openOfflineHistory() async {
    final selected = store;
    List<OfflineCheckRun> runs;
    try {
      runs = await OfflineProjectChecks(selected).history();
    } catch (_) {
      if (mounted && identical(store, selected)) {
        setState(() => error = 'Offline check history could not be opened.');
      }
      return;
    }
    if (!mounted || !identical(store, selected)) return;
    final names = {for (final row in checks) row.id: labelOf(row)};
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) {
          final locale = MaterialLocalizations.of(context);
          String timeLabel(OfflineCheckRun run) {
            final time = run.recordedAt?.toLocal();
            if (time == null)
              return arabic
                  ? 'نتيجة سابقة (الوقت غير متاح)'
                  : 'Earlier result (time unavailable)';
            return '${locale.formatCompactDate(time)} • ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(time))}';
          }

          String outcomeLabel(ModeledCheckOutcome outcome) =>
              display(switch (outcome) {
                ModeledCheckOutcome.matches => 'Matches expectation',
                ModeledCheckOutcome.differs => 'Differs from expectation',
                ModeledCheckOutcome.notEvaluated => 'Not evaluated',
              });
          final series = <String, List<OfflineCheckRun>>{};
          for (final run in runs) {
            for (final id in run.outcomes.keys) {
              series.putIfAbsent(id, () => []).add(run);
            }
          }
          final ids = [...series.keys];
          return Scaffold(
            appBar: AppBar(
              title: const LocalizedLabel(
                'Offline check history',
                'سجل الفحوص المحلية',
              ),
            ),
            body: ListView.builder(
              itemCount: ids.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      arabic
                          ? (runs.isEmpty
                                ? 'لم تُشغّل فحوص محلية بعد.'
                                : 'نتائج النموذج فقط. عدد الجولات المحفوظة ${runs.length}، الأحدث أولًا.')
                          : runs.isEmpty
                          ? 'No offline checks have been run.'
                          : 'Modeled results only. ${runs.length} saved runs, newest first.',
                    ),
                  );
                }
                final id = ids[index - 1];
                final observations = series[id]!;
                return ExpansionTile(
                  title: Text(
                    names[id] ??
                        (arabic ? 'فحص محذوف • $id' : 'Removed check • $id'),
                  ),
                  subtitle: Text(
                    outcomeLabel(observations.first.outcomes[id]!),
                  ),
                  children: [
                    for (final run in observations)
                      ListTile(
                        title: Text(outcomeLabel(run.outcomes[id]!)),
                        subtitle: Text(timeLabel(run)),
                      ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }

  String? _modelStatus(ProjectCheck row) {
    final run = _offline;
    final result = run?.outcomes[row.id];
    if (run == null || result == null) return null;
    if (run.revision != plan.revision) {
      if (arabic)
        return 'تغيّر المخطط منذ آخر تقييم. أعد تشغيل الفحوص المحلية.';
      final reasons = run.staleReasons(plan);
      if (reasons.isEmpty) {
        return 'Modeled evidence is stale. The saved fields do not identify a specific edit. Run offline checks again.';
      }
      final summary = reasons.take(3).join('; ');
      final remaining = reasons.length > 3
          ? ' (+${reasons.length - 3} more)'
          : '';
      return 'Modeled evidence is stale: $summary$remaining. Run offline checks again.';
    }
    if (arabic) {
      final text = switch (result) {
        ModeledCheckOutcome.matches => 'تطابق النتيجة التوقع في النموذج',
        ModeledCheckOutcome.differs => 'تختلف النتيجة عن التوقع في النموذج',
        ModeledCheckOutcome.notEvaluated =>
          'لم يتمكن النموذج المحلي من تقييم الفحص',
      };
      return run.changed.contains(row.id) ? '$text (تغيّرت النتيجة)' : text;
    }
    final status = switch (result) {
      ModeledCheckOutcome.matches => 'Modeled: matches expectation',
      ModeledCheckOutcome.differs => 'Modeled: differs from expectation',
      ModeledCheckOutcome.notEvaluated => 'Not evaluated by the offline model',
    };
    return run.changed.contains(row.id) ? '$status (changed)' : status;
  }

  Future<void> _run() async {
    if (busy || !checks.any((row) => row.isPing)) return;
    final action = _action;
    final sequence = ++_runSequence;
    final engine = AutopilotService.of(context);
    final jobs = PktBuildJobService.instance;
    _runEngine = engine;
    setState(() {
      busy = true;
      _running = true;
      _stopRequested = false;
      _runId = '';
      error = '';
    });
    bool current() => mounted && sequence == _runSequence && _action == action;
    try {
      await jobs.loadHistory();
      final entry = jobs.history
          .where(
            (entry) =>
                entry.actionIdentity == action &&
                entry.filePath.isNotEmpty &&
                ArtifactEvidenceService.validHash(entry.artifactHash),
          )
          .firstOrNull;
      if (entry == null) {
        throw StateError(
          'No current saved file is bound to this plan and action. Generate '
          'the .pkt first; live checks remain unverified.',
        );
      }
      final hash = await ArtifactEvidenceService.contentHash(
        File(entry.filePath),
      );
      if (!entry.matchesArtifact(action, hash)) {
        throw StateError(
          'The saved file changed. Rebuild or re-audit the current file '
          'before native testing; live checks remain unverified.',
        );
      }
      if (!current() || _stopRequested) return;
      if (!await engine.healthy) throw StateError(engine.hint);
      if (!current() || _stopRequested) return;
      final runId = await engine.verifyRun(
        ProjectChecks.request(plan, checks),
        artifactPath: entry.filePath,
        artifactHash: hash,
        actionIdentity: action,
      );
      if (!current()) {
        await _stopMatchingRun(engine, runId);
        return;
      }
      _runId = runId;
      if (runId.isEmpty) throw StateError('Native engine returned no run ID.');
      if (_stopRequested) await _stopMatchingRun(engine, runId);
      final deadline = DateTime.now().add(const Duration(minutes: 10));
      while (DateTime.now().isBefore(deadline)) {
        if (!current()) {
          await _stopMatchingRun(engine, runId);
          return;
        }
        final report = await engine.verifyReport(runId: runId);
        if (!current()) {
          await _stopMatchingRun(engine, runId);
          return;
        }
        if (report != null &&
            report['runId'] == runId &&
            report['running'] == false &&
            const [
              'completed',
              'failed',
              'cancelled',
            ].contains(report['state'])) {
          if (_stopRequested || report['state'] != 'completed') {
            throw StateError(
              'Live checks were stopped or failed; no successful '
              'completion was recorded.',
            );
          }
          final recorded = await jobs.recordNativeVerification(
            report,
            jobId: entry.id,
            expectedRunId: runId,
          );
          if (!current()) return;
          if (!recorded) {
            throw StateError(
              'The completed report does not match the current '
              'saved file and action. Live checks remain unverified.',
            );
          }
          final summary = jobs.history
              .where((row) => row.id == entry.id)
              .firstOrNull
              ?.verification;
          // The job service validates native identity and file-open proof.
          // Raw per-test counters alone must not promote saved project checks.
          if (summary?.nativeOpenState != PktVerificationCheckState.passed) {
            throw StateError(
              'Native file-open/topology evidence was not proven. '
              'Saved project checks remain unverified.',
            );
          }
          final normalized = <String, dynamic>{
            ...report,
            'tests': [
              for (final raw
                  in (report['tests'] as List? ?? const []).whereType<Map>())
                {
                  ...raw,
                  'status': switch (raw['status']) {
                    'pass' => 'passed',
                    'fail' => 'failed',
                    _ => raw['status'],
                  },
                },
            ],
          };
          await _save([
            for (final check in checks)
              ProjectChecks.applyReport(check, plan, normalized),
          ]);
          return;
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      final stopSent = await _stopMatchingRun(engine, runId);
      throw TimeoutException(
        'Live checks timed out. '
        '${stopSent ? 'Stop was requested.' : 'The active run could not be confirmed; use Stop in the engine.'} '
        'No completed evidence was recorded. Check the engine before retrying.',
      );
    } catch (failure) {
      if (_runId.isNotEmpty) await _stopMatchingRun(engine, _runId);
      if (current()) {
        setState(
          () => error = failure
              .toString()
              .replaceFirst('Bad state: ', '')
              .replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted && sequence == _runSequence) {
        setState(() {
          busy = false;
          _running = false;
          _runId = '';
          _runEngine = null;
        });
      }
    }
  }

  Future<bool> _stopMatchingRun(AutopilotService engine, String runId) async {
    try {
      final report = await engine.verifyReport(runId: runId);
      if (report?['runId'] == runId && report?['running'] == true) {
        await engine.stop();
        return true;
      }
    } catch (_) {
      // No successful stop claim without a correlated engine response.
    }
    return false;
  }

  Future<void> _stop() async {
    if (!_running || _stopRequested) return;
    setState(() {
      _stopRequested = true;
      error =
          'Stop requested. Waiting for the native worker to release; '
          'live checks remain unverified.';
    });
    final engine = _runEngine;
    if (engine != null && _runId.isNotEmpty) {
      await _stopMatchingRun(engine, _runId);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const LocalizedLabel('Project checks', 'فحوص المشروع'),
      actions: [
        IconButton(
          onPressed: busy || _offlineBusy
              ? null
              : () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LocalStudyViewsScreen(plan: plan),
                  ),
                ),
          icon: const Icon(Icons.school_outlined),
          tooltip: Localizations.maybeLocaleOf(context)?.languageCode == 'ar'
              ? 'عروض الدراسة'
              : 'Study views',
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          widget.record.projectName,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const LocalizedLabel(
          'Saved design assessments and live evidence are shown separately. Live tests require the current .pkt file and build-action binding; an arbitrary open canvas is not verification of this plan.',
          'تُعرض تقييمات التصميم والأدلة الفعلية بشكل مستقل. تتطلب الفحوص المباشرة ملف ‎.pkt الحالي وربطه بعملية البناء. فتح أي لوحة لا يثبت صحة المخطط.',
        ),
        ListenableBuilder(
          listenable: PktBuildJobService.instance,
          builder: (context, _) => PktVerificationStatus(
            verification: PktBuildJobService.instance.history
                .where((entry) => entry.actionIdentity == _action)
                .firstOrNull
                ?.verification,
          ),
        ),
        if (!SettingsService.canHostEngine)
          const LocalizedLabel(
            'Live checks require Packet Tracer on a desktop. Saved checks and offline assessments work on this device.',
            'تتطلب الفحوص المباشرة Packet Tracer على حاسوب. تعمل الفحوص المحفوظة والتقييمات المحلية على هذا الجهاز.',
          ),
        if (error.isNotEmpty) Text(display(error)),
        Wrap(
          spacing: 12,
          children: [
            OutlinedButton.icon(
              onPressed: busy || _offlineBusy || checks.isEmpty
                  ? null
                  : _runOffline,
              icon: const Icon(Icons.fact_check_outlined),
              label: const LocalizedLabel(
                'Run offline checks',
                'تشغيل الفحوص المحلية',
              ),
            ),
            OutlinedButton.icon(
              onPressed: busy || _offlineBusy ? null : _openOfflineHistory,
              icon: const Icon(Icons.history),
              label: const LocalizedLabel('Check history', 'سجل الفحوص'),
            ),
            FilledButton.icon(
              onPressed: busy || _offlineBusy ? null : _add,
              icon: const Icon(Icons.add),
              label: const LocalizedLabel('Add check', 'إضافة فحص'),
            ),
            OutlinedButton.icon(
              onPressed: busy || _offlineBusy ? null : _addNamed,
              icon: const Icon(Icons.add_task),
              label: const LocalizedLabel(
                'Add named offline check',
                'إضافة فحص محلي باسم',
              ),
            ),
            OutlinedButton(
              onPressed: busy || _offlineBusy
                  ? null
                  : () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            DepartmentServiceMatrixScreen(plan: plan),
                      ),
                    ),
              child: const LocalizedLabel(
                'Department service matrix',
                'مصفوفة خدمات الأقسام',
              ),
            ),
            OutlinedButton(
              onPressed: busy || _offlineBusy
                  ? null
                  : () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LocalTeacherRubricScreen(
                          plan: plan,
                          checks: List<ProjectCheck>.of(checks),
                        ),
                      ),
                    ),
              child: const LocalizedLabel(
                'Teacher rubric',
                'معايير تقييم المدرّس',
              ),
            ),
            for (final expansion in [true, false])
              OutlinedButton(
                onPressed: busy || _offlineBusy
                    ? null
                    : () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => LocalCampusExtensionScreen(
                            plan: plan,
                            memory: store.memory,
                            expansion: expansion,
                          ),
                        ),
                      ),
                child: Text(
                  arabic
                      ? (expansion ? 'فرع التوسعة' : 'قائمة نقل الأجهزة')
                      : expansion
                      ? 'Expansion branch'
                      : 'Room-move checklist',
                ),
              ),

            OutlinedButton(
              onPressed:
                  busy ||
                      _offlineBusy ||
                      !checks.any((row) => row.isPing) ||
                      !SettingsService.canHostEngine
                  ? null
                  : _run,
              child: const LocalizedLabel(
                'Run in Packet Tracer',
                'تشغيل في Packet Tracer',
              ),
            ),
            if (_running)
              OutlinedButton.icon(
                onPressed: _stopRequested ? null : _stop,
                icon: const Icon(Icons.stop_circle_outlined),
                label: Text(
                  arabic
                      ? (_stopRequested
                            ? 'جارٍ الإيقاف…'
                            : 'إيقاف الفحوص المباشرة')
                      : _stopRequested
                      ? 'Stopping...'
                      : 'Stop live checks',
                ),
              ),
          ],
        ),
        if (_offline?.revision == plan.revision &&
            _offline!.outcomes.values.contains(ModeledCheckOutcome.differs))
          OutlinedButton.icon(
            icon: const Icon(Icons.auto_fix_high),
            onPressed: busy || _offlineBusy ? null : _batchRepair,
            label: const LocalizedLabel(
              'Review automatic repairs',
              'مراجعة الإصلاحات التلقائية',
            ),
          ),
        if (busy || _offlineBusy) const LinearProgressIndicator(),
        if (!busy && checks.isEmpty)
          const LocalizedLabel(
            'No checks saved yet.',
            'لا توجد فحوص محفوظة بعد.',
          ),
        for (final c in checks)
          Card(
            child: ListTile(
              title: Text(labelOf(c)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (c.isNamed)
                    Text(
                      arabic
                          ? '${c.source} → ${c.destination} · المتوقع ${c.expectedPort.isNotEmpty
                                ? c.expectedPort
                                : c.allow
                                ? "مفعّل"
                                : "متوقف"} · محلي فقط'
                          : c.expectedPort.isNotEmpty
                          ? '${c.source} → ${c.destination}; expect ${c.expectedPort}. Offline only.'
                          : '${c.source} ${c.destination}; expect ${c.allow ? 'enabled' : 'shut down'}. Offline only.',
                    )
                  else
                    Text(
                      '${display(c.statusFor(plan))}${c.evidence.isEmpty ? '' : '\n${c.evidence}'}',
                    ),
                  if (_modelStatus(c) case final status?) Text(status),
                  if (!busy &&
                      !_offlineBusy &&
                      c.isPing &&
                      c.allow &&
                      _offline?.revision == plan.revision &&
                      _offline?.outcomes[c.id] == ModeledCheckOutcome.differs)
                    TextButton(
                      onPressed: () => _reviewRepair(c),
                      child: const LocalizedLabel(
                        'Fix with AI',
                        'إصلاح بالذكاء الاصطناعي',
                      ),
                    ),
                ],
              ),
              onTap: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const LocalizedLabel(
                    'Offline design assessment',
                    'تقييم التصميم محليًا',
                  ),
                  content: SingleChildScrollView(
                    child: Text(ProjectChecks.preview(c, plan)),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const LocalizedLabel('Close', 'إغلاق'),
                    ),
                  ],
                ),
              ),
              trailing: IconButton(
                tooltip: localizedCopy(context, 'Delete check', 'حذف الفحص'),
                icon: const Icon(Icons.delete_outline),
                onPressed: busy || _offlineBusy
                    ? null
                    : () async {
                        try {
                          await _save(
                            checks.where((x) => x.id != c.id).toList(),
                          );
                        } catch (_) {
                          if (mounted) {
                            setState(
                              () => error = 'The check could not be removed.',
                            );
                          }
                        }
                      },
              ),
            ),
          ),
      ],
    ),
  );
}
