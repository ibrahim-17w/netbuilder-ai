import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/file_dialogs.dart';
import '../services/labs/break_fix_scenarios.dart';
import '../services/labs/graded_lab_catalog.dart';
import '../services/labs/lab_compatibility.dart';
import '../services/labs/lab_grading.dart';
import '../services/labs/lab_submission_service.dart';
import '../services/labs/portable_lab_assignment.dart';
import '../services/pkt/pkt_capture_analysis.dart';
import '../theme/app_kit.dart';
import '../widgets/pkt_compatibility_panel.dart';
import '../widgets/author_accessibility.dart';
import 'break_fix_lab_screen.dart';
import 'offline_practice_lessons_screen.dart';

/// Optional, local Study preflight. This route has no exam result, repair,
/// submission, or grade-persistence entry points.
class LabPreparationScreen extends StatefulWidget {
  const LabPreparationScreen({
    super.key,
    required this.lab,
    required this.arabic,
  });
  final GradedLab lab;
  final bool arabic;

  @override
  State<LabPreparationScreen> createState() => _LabPreparationScreenState();
}

class _LabPreparationScreenState extends State<LabPreparationScreen> {
  PktCompatibilityReport? _report;
  final _checks = <bool>[];
  bool _busy = false;

  String _t(String en, String ar) => widget.arabic ? ar : en;

  Future<void> _pick() async {
    if (_busy) return;
    setState(() => _busy = true);
    var name = 'Packet Tracer file';
    try {
      final picked = await FileDialogs.instance.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pkt'],
      );
      if (picked == null || !mounted) return;
      name = picked.name;
      final length = await picked.length();
      if (length == null) {
        throw const LabSubmitError(
          'The picker did not report a file size. Save a local copy and try again.',
          kind: 'unreadable',
        );
      }
      if (length > PktCaptureAnalysis.maxBytes) {
        throw const LabSubmitError(
          'This file exceeds the 80 MB inspection limit.',
          kind: 'too-large',
        );
      }
      final file = await LabSubmissionService.inspectBytes(
        await picked.readBytes(),
        name,
      );
      if (!mounted) return;
      final report = PktCompatibilityReport.fromInspection(file);
      final checks = file
          .grade(widget.lab)
          .results
          .map((row) => row.status != LabObjectiveStatus.notChecked)
          .toList();
      // Do not retain or show the grade, pass/miss, expected settings,
      // observed configurations or repair edits in readiness.
      setState(() {
        _report = report;
        _checks
          ..clear()
          ..addAll(checks);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checks.clear();
        _report = PktCompatibilityReport.rejected(
          fileName: name,
          kind: e is LabSubmitError ? e.kind : 'unreadable',
          message: e is LabSubmitError
              ? e.message
              : 'Choose a readable saved .pkt file.',
        );
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _practice() {
    final types = widget.lab.objectives.map((row) => row.type).toSet();
    final dhcp = types.any(
      (type) => const {
        LabRequirementType.dhcpPool,
        LabRequirementType.dhcpRelay,
        LabRequirementType.hostsDhcp,
      }.contains(type),
    );
    final preferred =
        types.any(
          (type) => const {
            LabRequirementType.trunkCarries,
            LabRequirementType.vlanDefined,
            LabRequirementType.accessVlan,
          }.contains(type),
        )
        ? 'bf-trunk-vlan'
        : 'bf-gateway-mask';
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => dhcp
            ? OfflinePracticeLessonScreen(
                lesson: OfflinePracticeLesson.dhcp,
                arabic: widget.arabic,
              )
            : BreakFixLabScreen(
                scenario: BreakFixScenarios.all.firstWhere(
                  (item) => item.id == preferred,
                  orElse: () => BreakFixScenarios.all.first,
                ),
                arabic: widget.arabic,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _report != null && _report!.decoded;
    final simulatorNotes = widget.arabic
        ? widget.lab.notGradedAr
        : widget.lab.notGradedEn;
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('Check before starting', 'تحقّق قبل البدء')),
        ),
        body: AppPage(
          maxWidth: 850,
          children: [
            AppPageHeader(
              title: widget.arabic ? widget.lab.titleAr : widget.lab.title,
              description: _t(
                'Check what your saved .pkt can assess without starting an exam or submitting an attempt.',
                'تحقّق مما يمكن تقييمه من ملف .pkt دون بدء امتحان أو إرسال محاولة.',
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _pick,
                  icon: const Icon(Icons.find_in_page_outlined),
                  label: Text(
                    _t('Choose .pkt to check', 'اختر ملف .pkt للتحقّق'),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _practice,
                  icon: const Icon(Icons.school_outlined),
                  label: Text(
                    _t('Open offline practice', 'افتح التدريب دون اتصال'),
                  ),
                ),
              ],
            ),
            Text(
              _t(
                'Offline practice is a separate exercise. It does not assess this file or replace live Packet Tracer verification.',
                'التدريب دون اتصال تمرين منفصل، ولا يقيّم هذا الملف أو يستبدل التحقّق المباشر في Packet Tracer.',
              ),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_report case final report?)
              PktCompatibilityPanel(
                report: report,
                arabic: widget.arabic,
                showMatrix: false,
                showJudgement: false,
              ),
            AppPanel(
              title: _t('Objective evidence', 'أدلة المعايير'),
              children: [
                Text(
                  ready
                      ? _t(
                          'Checkable means the necessary evidence was readable, not that you passed.',
                          'إمكانية التحقّق تعني أن الدليل اللازم قابل للقراءة، لا أنك اجتزت المعيار.',
                        )
                      : _t(
                          'Pick a readable file to see which objectives it can assess.',
                          'اختر ملفًا قابلًا للقراءة لمعرفة المعايير التي يمكن تقييمها.',
                        ),
                ),
                for (var i = 0; i < widget.lab.objectives.length; i++)
                  ListTile(
                    dense: true,
                    title: Text(
                      widget.arabic
                          ? widget.lab.objectives[i].titleAr
                          : widget.lab.objectives[i].title,
                    ),
                    subtitle: Text(
                      i >= _checks.length
                          ? _t('Pending file check', 'بانتظار فحص الملف')
                          : _checks[i]
                          ? _t(
                              'Checkable from saved evidence',
                              'يمكن التحقّق من الأدلة المحفوظة',
                            )
                          : _t(
                              'Pending: missing or ambiguous evidence',
                              'معلّق: الأدلة ناقصة أو غير واضحة',
                            ),
                    ),
                  ),
              ],
            ),
            AppPanel(
              title: _t(
                'Requires live Packet Tracer',
                'يتطلّب Packet Tracer مباشرة',
              ),
              children: [
                Text(
                  _t(
                    'A saved file cannot prove packet delivery, live DHCP leases or routing adjacencies.',
                    'لا يثبت الملف المحفوظ وصول الحزم أو إيجارات DHCP الفعلية أو علاقات الجوار في التوجيه.',
                  ),
                ),
                for (final note in simulatorNotes) Text('• $note'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// No custom brief/save data is prefilled. The author explicitly types the
/// student-facing text whose presence they are approving in their local ZIP.
class PortableLabExportButton extends StatefulWidget {
  const PortableLabExportButton({
    super.key,
    required this.lab,
    required this.arabic,
  });
  final GradedLab lab;
  final bool arabic;

  @override
  State<PortableLabExportButton> createState() =>
      _PortableLabExportButtonState();
}

class _PortableLabExportButtonState extends State<PortableLabExportButton> {
  bool _busy = false;
  String _t(String en, String ar) => widget.arabic ? ar : en;

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final instructions = widget.lab.custom
          ? await showDialog<String>(
              context: context,
              builder: (_) => _PublicInstructionsDialog(arabic: widget.arabic),
            )
          : '';
      if (instructions == null || !mounted) return;
      final zip = await PortableLabAssignment.create(
        widget.lab,
        publicInstructions: instructions,
      );
      if (!mounted) return;
      final saved = await FileDialogs.instance.saveFile(
        fileName: 'netbuilder-assignment.zip',
        bytes: zip.bytes,
        mimeType: 'application/zip',
      );
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              zip.includedStarter
                  ? _t(
                      'Assignment saved with starter.pkt.',
                      'حُفظ التمرين مع starter.pkt.',
                    )
                  : _t(
                      'Assignment saved without a starter file.',
                      'حُفظ التمرين دون ملف ابتدائي.',
                    ),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _t(
                'Could not save the assignment. Remove sensitive text and choose a writable location.',
                'تعذّر حفظ التمرين. احذف النص الحسّاس واختر مجلدًا قابلًا للكتابة.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: _busy ? null : _export,
    icon: const Icon(Icons.archive_outlined, size: 18),
    label: Text(_t('Save portable assignment', 'احفظ حزمة التمرين')),
  );
}

class _PublicInstructionsDialog extends StatefulWidget {
  const _PublicInstructionsDialog({required this.arabic});
  final bool arabic;
  @override
  State<_PublicInstructionsDialog> createState() =>
      _PublicInstructionsDialogState();
}

class _PublicInstructionsDialogState extends State<_PublicInstructionsDialog> {
  final text = TextEditingController();
  String _t(String en, String ar) => widget.arabic ? ar : en;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_t('Student-facing instructions', 'تعليمات للطلاب')),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _t(
              'Write only what students should see. Private drafts, exact rubric rules, configurations and answers are not copied.',
              'اكتب فقط ما ينبغي أن يراه الطلاب. لا تُنسخ المسودات الخاصة أو قواعد التقييم الداخلية أو الإعدادات أو الإجابات.',
            ),
          ),
          TextField(
            controller: text,
            minLines: 2,
            maxLines: 4,
            maxLength: 4000,
            onChanged: (_) => setState(() {}),
          ),
          AuthorAccessibility(text: text.text, arabic: widget.arabic),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(_t('Cancel', 'إلغاء')),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(text.text),
        child: Text(_t('Save public ZIP', 'احفظ الأرشيف العام')),
      ),
    ],
  );
}
