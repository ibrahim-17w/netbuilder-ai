import '../l10n/localized_label.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/network_intent.dart';
import '../services/lab_progress_service.dart';
import '../services/labs/break_fix_scenarios.dart';
import '../services/memory_service.dart';
import '../services/topology_reasoner.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/topology_canvas.dart';

/// Interactive Break-Fix troubleshooting lab: trace packets hop-by-hop to the
/// failing node, run simulated `show`/OS CLI commands across devices, and apply
/// + verify a fix cleanly offline.
class BreakFixLabScreen extends StatefulWidget {
  final BreakFixScenario scenario;
  final bool arabic;

  /// Called when a fix is graded as passed, so the list that opened this lab
  /// can refresh its `breakfix:<id>` progress badge.
  final VoidCallback? onCompleted;

  const BreakFixLabScreen({
    super.key,
    required this.scenario,
    this.arabic = false,
    this.onCompleted,
  });

  @override
  State<BreakFixLabScreen> createState() => _BreakFixLabScreenState();
}

class _BreakFixLabScreenState extends State<BreakFixLabScreen> {
  late String _selectedDevice = widget.scenario.devices.first;
  final TextEditingController _cmdCtrl = TextEditingController();
  final TextEditingController _cliFixCtrl = TextEditingController();
  final List<({String device, String cmd, String out})> _consoleLog = [];

  NetworkIntent? _editedSubnet;
  bool _fixed = false;
  bool _showHint = false;
  String? _selectedOptionId;
  ({bool passed, String feedback, String feedbackAr, String cliApplied})?
  _gradeResult;

  int _traceIndex = 0;
  Timer? _traceTimer;

  bool get _ar => widget.arabic;
  String _t(String en, String ar) => _ar ? ar : en;

  @override
  void dispose() {
    _traceTimer?.cancel();
    _cmdCtrl.dispose();
    _cliFixCtrl.dispose();
    super.dispose();
  }

  ReachabilityVerdict get _trace {
    final s = widget.scenario;
    if (s.usesSubnetModel) {
      return TopologyReasoner.explain(
        plan: _editedSubnet ?? s.buildBrokenPlan(),
        from: s.sourceNode,
        to: s.targetNode,
        target: s.targetNode,
      );
    }
    return s.evaluateTrace(fixed: _fixed);
  }

  void _runCmd(String cmd) {
    final trimmed = cmd.trim();
    if (trimmed.isEmpty) return;
    final s = widget.scenario;
    final out = s.usesSubnetModel
        ? s.subnetDiagnostic(
            _editedSubnet ?? s.buildBrokenPlan(),
            _selectedDevice,
            trimmed,
          )
        : s.runSimulatedCommand(_selectedDevice, trimmed, fixed: _fixed);
    setState(() {
      _consoleLog.insert(0, (device: _selectedDevice, cmd: trimmed, out: out));
      _cmdCtrl.clear();
    });
  }

  void _togglePlayback(int count) {
    if (_traceTimer != null) {
      _traceTimer?.cancel();
      setState(() => _traceTimer = null);
      return;
    }
    if (count < 2) return;
    if (_traceIndex >= count - 1) setState(() => _traceIndex = 0);
    _traceTimer = Timer.periodic(const Duration(milliseconds: 900), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_traceIndex + 1 < count) {
        setState(() => _traceIndex++);
      } else {
        t.cancel();
        setState(() => _traceTimer = null);
      }
    });
  }

  Future<void> _applyFix() async {
    final input = _cliFixCtrl.text.trim().isNotEmpty
        ? _cliFixCtrl.text.trim()
        : (_selectedOptionId ?? '');
    final scenario = widget.scenario;
    final next = scenario.applySubnetFix(
      input,
      device: _selectedDevice,
      current: _editedSubnet,
    );
    final res = scenario.gradeFix(
      input,
      device: _selectedDevice,
      current: _editedSubnet,
    );
    _traceTimer?.cancel();
    setState(() {
      _traceTimer = null;
      _gradeResult = res;
      if (next != null) {
        _editedSubnet = next;
        _fixed = res.passed;
      }
      if (res.passed) {
        _fixed = true;
        _traceIndex = 0;
      }
    });
    if (!res.passed) return;
    try {
      await LabProgressService(context.read<MemoryService>()).record(
        labId: 'breakfix:${widget.scenario.id}',
        passed: 1,
        total: 1,
        hintUsed: _showHint,
      );
    } catch (_) {
      // A widget test or a stale session may have no MemoryService: the fix
      // still grades, only the persistence is skipped.
    }
    widget.onCompleted?.call();
  }

  void _resetLab() {
    _traceTimer?.cancel();
    setState(() {
      _traceTimer = null;
      _fixed = false;
      _editedSubnet = null;
      _selectedOptionId = null;
      _cliFixCtrl.clear();
      _gradeResult = null;
      _traceIndex = 0;
      _consoleLog.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scenario;
    final plan =
        _editedSubnet ?? (_fixed ? s.buildFixedPlan() : s.buildBrokenPlan());
    final trace = _trace;
    final hops = trace.hopNodes;
    final activeIdx = hops.isEmpty
        ? null
        : _traceIndex.clamp(0, hops.length - 1);
    final failedAtActive =
        trace.reachable == false &&
        activeIdx != null &&
        activeIdx == hops.length - 1;
    final scheme = Theme.of(context).colorScheme;

    return Directionality(
      textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t(s.title, s.titleAr)),
          actions: [
            TextButton.icon(
              onPressed: _resetLab,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(_t('Reset lab', 'إعادة ضبط المختبر')),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTheme.s16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppBanner(
                    tone: _fixed ? AppTone.success : AppTone.warning,
                    title: _fixed
                        ? _t(
                            'Topology repaired (${s.sourceNode} -> ${s.targetNode} reachable)',
                            'تم إصلاح العطل (${s.sourceNode} -> ${s.targetNode} متصل)',
                          )
                        : _t('Fault symptom', 'وصف العطل'),
                    message: _t(s.symptom, s.symptomAr),
                  ),
                  const SizedBox(height: AppTheme.s8),
                  Wrap(
                    spacing: AppTheme.s8,
                    runSpacing: AppTheme.s8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _showHint = !_showHint),
                        icon: const Icon(Icons.lightbulb_outline, size: 18),
                        label: Text(
                          _showHint
                              ? _t('Hide hint', 'إخفاء التلميح')
                              : _t('Show hint', 'عرض التلميح'),
                        ),
                      ),
                      if (_showHint)
                        Text(
                          _t(s.hint, s.hintAr),
                          style: TextStyle(color: AppPalette.mutedText(scheme)),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.s12),
                  // Visual Topology & Hop-by-Hop Packet Trace
                  AppPanel(
                    icon: Icons.route_outlined,
                    title: _t(
                      'Visual packet walk (${s.sourceNode} -> ${s.targetNode})',
                      'التتبع البصري للحزمة (${s.sourceNode} -> ${s.targetNode})',
                    ),
                    subtitle: trace.ladder.isNotEmpty
                        ? trace
                              .ladder[activeIdx != null &&
                                      activeIdx < trace.ladder.length
                                  ? activeIdx
                                  : trace.ladder.length - 1]
                              .detail
                        : '',
                    trailing: AppTag(
                      label: trace.reachable == true
                          ? _t('reachable', 'متصل')
                          : _t('blocked', 'متوقف'),
                      tone: trace.reachable == true
                          ? AppTone.success
                          : AppTone.danger,
                    ),
                    children: [
                      SizedBox(
                        height: 250,
                        child: TopologyCanvas(
                          intent: plan,
                          allowNodeDrag: false,
                          traceNodes: hops,
                          activeTraceIndex: activeIdx,
                          traceFailedAtActive: failedAtActive,
                        ),
                      ),
                      const SizedBox(height: AppTheme.s8),
                      Wrap(
                        spacing: AppTheme.s8,
                        runSpacing: AppTheme.s6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          IconButton.filledTonal(
                            tooltip: _traceTimer != null
                                ? 'Pause'
                                : 'Play trace',
                            onPressed: () => _togglePlayback(hops.length),
                            icon: Icon(
                              _traceTimer != null
                                  ? Icons.pause
                                  : Icons.play_arrow,
                            ),
                          ),
                          OutlinedButton(
                            onPressed: activeIdx != null && activeIdx > 0
                                ? () => setState(() => _traceIndex--)
                                : null,
                            child: Text(_t('Prev hop', 'القفزة السابقة')),
                          ),
                          OutlinedButton(
                            onPressed:
                                activeIdx != null && activeIdx + 1 < hops.length
                                ? () => setState(() => _traceIndex++)
                                : null,
                            child: Text(_t('Next hop', 'القفزة التالية')),
                          ),
                          if (hops.isNotEmpty)
                            LocalizedLabel.message(
                              'Hop {0}/{1}: {2}',
                              'القفزة {0} من {1} — {2}',
                              [
                                '${(activeIdx ?? 0) + 1}',
                                '${hops.length}',
                                '${hops[activeIdx ?? 0]}',
                              ],
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w600,
                                color: failedAtActive
                                    ? AppPalette.danger(scheme)
                                    : scheme.primary,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.s12),
                  // Simulated Device CLI Inspector
                  AppPanel(
                    icon: Icons.terminal,
                    title: _t('Simulated device CLI', 'محاكي أوامر الأجهزة'),
                    subtitle: _t(
                      'Select a device and run `show`, `ipconfig`, or `ping` checks.',
                      'اختر جهازاً ونفّذ أوامر الفحص `show` أو `ipconfig` أو `ping`.',
                    ),
                    children: [
                      Wrap(
                        spacing: AppTheme.s6,
                        runSpacing: AppTheme.s6,
                        children: [
                          for (final dev in s.devices)
                            ChoiceChip(
                              label: Text(dev),
                              selected: _selectedDevice == dev,
                              onSelected: (_) =>
                                  setState(() => _selectedDevice = dev),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.s8),
                      Wrap(
                        spacing: AppTheme.s6,
                        runSpacing: AppTheme.s6,
                        children: [
                          for (final cmd in s.quickCommands)
                            ActionChip(
                              label: Text(cmd),
                              onPressed: () => _runCmd(cmd),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.s8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _cmdCtrl,
                              style: const TextStyle(fontFamily: 'monospace'),
                              decoration: InputDecoration(
                                labelText: _t(
                                  'Run command on $_selectedDevice',
                                  'نفّذ أمراً على $_selectedDevice',
                                ),
                                isDense: true,
                              ),
                              onSubmitted: _runCmd,
                            ),
                          ),
                          const SizedBox(width: AppTheme.s8),
                          FilledButton.tonal(
                            onPressed: () => _runCmd(_cmdCtrl.text),
                            child: Text(_t('Run', 'تشغيل')),
                          ),
                        ],
                      ),
                      if (_consoleLog.isNotEmpty) ...[
                        const SizedBox(height: AppTheme.s10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppTheme.s10),
                          decoration: BoxDecoration(
                            color: AppPalette.panelAlt(scheme),
                            borderRadius: BorderRadius.circular(AppTheme.rMd),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final entry in _consoleLog.take(4)) ...[
                                Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: SelectableText(
                                    '${entry.device}# ${entry.cmd}\n${entry.out}\n',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppTheme.s12),
                  // Apply & Grade Fix Panel
                  AppPanel(
                    icon: Icons.build_outlined,
                    title: _t('Apply & verify fix', 'تطبيق الإصلاح والتحقق'),
                    subtitle: _t(
                      'Pick a fix or type the remediation CLI command below.',
                      'اختر الحل الصحيح أو اكتب أمر الإصلاح يدوياً.',
                    ),
                    children: [
                      RadioGroup<String>(
                        groupValue: _selectedOptionId ?? '',
                        onChanged: (val) =>
                            setState(() => _selectedOptionId = val),
                        child: Column(
                          children: [
                            for (final opt in s.fixOptions)
                              RadioListTile<String>(
                                value: opt.id,
                                contentPadding: EdgeInsets.zero,
                                title: Text(_t(opt.label, opt.labelAr)),
                                subtitle: Text(
                                  opt.cliCommand,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppTheme.s8),
                      TextField(
                        controller: _cliFixCtrl,
                        style: const TextStyle(fontFamily: 'monospace'),
                        decoration: InputDecoration(
                          labelText: _t(
                            'Or type CLI fix directly (optional)',
                            'أو اكتب أمر الإصلاح مباشرة (اختياري)',
                          ),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: AppTheme.s10),
                      Wrap(
                        spacing: AppTheme.s8,
                        children: [
                          FilledButton.icon(
                            onPressed: _applyFix,
                            icon: const Icon(
                              Icons.check_circle_outline,
                              size: 18,
                            ),
                            label: Text(
                              _t('Apply & verify fix', 'تطبيق والتحقق'),
                            ),
                          ),
                          OutlinedButton(
                            onPressed: _resetLab,
                            child: Text(_t('Reset lab', 'إعادة ضبط')),
                          ),
                        ],
                      ),
                      if (_gradeResult != null) ...[
                        const SizedBox(height: AppTheme.s10),
                        AppBanner(
                          tone: _gradeResult!.passed
                              ? AppTone.success
                              : AppTone.danger,
                          title: _gradeResult!.passed
                              ? _t('Passed!', 'نجاح!')
                              : _t('Try again', 'أعد المحاولة'),
                          message: _t(
                            _gradeResult!.feedback,
                            _gradeResult!.feedbackAr,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
