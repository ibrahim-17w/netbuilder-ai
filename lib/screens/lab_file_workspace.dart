import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/labs/graded_lab_catalog.dart';
import '../services/labs/lab_compatibility.dart';
import '../services/labs/lab_file_tools.dart';
import '../services/labs/lab_grading.dart';
import '../services/labs/lab_show_output.dart';
import '../services/labs/lab_submission_service.dart';
import '../services/labs/saved_lab_case.dart';
import '../services/memory_service.dart';
import '../services/pkt/pkt_export_service.dart';
import '../services/pkt_analysis_chat.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_markdown.dart';
import '../widgets/pkt_compatibility_panel.dart';
import '../services/stored_privacy.dart';
import '../services/labs/lab_troubleshooting.dart';
import 'chat_screen.dart';

class LabFileWorkspace extends StatefulWidget {
  final GradedLab? lab;
  final LabGrade? submission;
  final String? initialPath;
  final String? initialHash;
  final String? initialName;
  final String? initialCaseId;
  final String? initialCaseOriginalHash;
  final String? initialCaseRepairedHash;
  final bool starterOnly;
  final LabTroubleshootingGuide? guide;
  final bool arabic;
  final ValueChanged<String>? onComparison;

  const LabFileWorkspace({
    super.key,
    this.lab,
    this.submission,
    this.initialPath,
    this.initialHash,
    this.initialName,
    this.initialCaseId,
    this.initialCaseOriginalHash,
    this.initialCaseRepairedHash,
    this.starterOnly = false,
    this.guide,
    this.arabic = false,
    this.onComparison,
  });

  @override
  State<LabFileWorkspace> createState() => _LabFileWorkspaceState();
}

class _LabFileWorkspaceState extends State<LabFileWorkspace> {
  final _question = TextEditingController();
  final _output = TextEditingController();
  LabFileInspection? _original;
  LabFileInspection? _comparison;
  LabCaseSide _view = LabCaseSide.original;
  SavedLabCase? _savedCase;
  List<SavedLabCase> _cases = const [];
  bool _busy = false;
  String? _error;
  String? _notice;
  PktCompatibilityReport? _rejectedReport;
  String? _answer;
  String? _savedPath;
  List<String> _changes = const [];
  List<String>? _outputReview;
  final Map<String, String> _evidenceByHash = {};

  bool get _evidenceProvided => _evidenceByHash.containsKey(_active?.hash);

  void _loadActiveEvidence() {
    _outputReview = null;
    _output.text = _evidenceByHash[_active?.hash] ?? '';
  }

  LabCaseVerification _verificationFor(String repairedHash) =>
      LabCaseVerification(
        live: _evidenceByHash.containsKey(repairedHash)
            ? 'evidenceProvided'
            : 'pending',
        evidenceByHash: Map.of(_evidenceByHash),
        evidence: _savedCase?.verification.evidence ?? '',
      );
  GradedLab? _selectedRubric;

  GradedLab? get _lab {
    final saved = _savedCase;
    if (saved == null) return widget.lab ?? _selectedRubric;
    final lab = GradedLabCatalog.byId(saved.labId);
    return lab?.rubricVersion == saved.rubricVersion ? lab : null;
  }

  String _t(String text, String arabic) => widget.arabic ? arabic : text;

  LabFileInspection? get _active {
    if (_view == LabCaseSide.repaired && _comparison != null) {
      return _comparison;
    }
    return _original;
  }

  SavedLabCaseStore? _caseStore() {
    try {
      return SavedLabCaseStore(context.read<MemoryService>());
    } on Object {
      // The workspace itself still works when local history is unavailable.
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!widget.starterOnly) unawaited(_loadCases());
      if (!widget.starterOnly && widget.initialCaseId != null) {
        unawaited(_run(() => _openCaseById(widget.initialCaseId!)));
      } else if (widget.initialPath != null ||
          widget.initialHash != null ||
          widget.submission != null) {
        unawaited(_run(_restore));
      }
    });
  }

  @override
  void dispose() {
    _question.dispose();
    _output.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _notice = null;
      _error = null;
    });
    try {
      await action();
    } on Object catch (error) {
      _error = error is LabSubmitError
          ? error.message
          : _t(
              'Could not complete the file operation. Try choosing the file again.',
              'تعذّر إكمال العملية. جرّب اختيار الملف مجدداً.',
            );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadCases() async {
    final store = _caseStore();
    if (store == null) return;
    try {
      final cases = await store.load();
      if (mounted) {
        final labId = widget.lab?.id;
        setState(() {
          _cases = labId == null
              ? cases
              : cases.where((record) => record.labId == labId).toList();
        });
      }
    } catch (_) {
      // Local cases are best-effort; the workspace still works without them.
    }
  }

  Future<void> _restore() async {
    var path = widget.initialPath;
    if (path?.trim().isEmpty ?? false) path = null;
    final expected = widget.submission?.fileHash ?? widget.initialHash;
    if (path == null && expected != null) {
      try {
        path = (await LabFileArchive.find(expected))?.path;
      } on Exception {
        // Older grades or environments without a file archive can repick.
      }
    }
    if (path == null) {
      _notice = _t(
        'Choose the original .pkt to open it beside its saved grade.',
        'اختر ملف .pkt الأصلي لفتحه بجانب درجته المحفوظة.',
      );
      return;
    }
    final inspected = await _inspect(
      path,
      widget.submission?.fileName ?? widget.initialName ?? '',
    );
    if (expected != null && expected.isNotEmpty && inspected.hash != expected) {
      throw const LabSubmitError(
        'That file has changed since it was reviewed. Pick the saved revision or open it as a new file.',
      );
    }
    _setOriginal(inspected);
  }

  /// Inspect one file and keep the reason when it cannot be read, so the
  /// compatibility report can explain a missing, corrupt or oversized pick
  /// instead of only showing a banner.
  Future<LabFileInspection> _inspect(String path, String name) async {
    try {
      final inspected = await LabSubmissionService.inspectFile(
        path: path,
        name: name,
        project: _lab?.id ?? widget.lab?.id ?? '',
      );
      _rejectedReport = null;
      return inspected;
    } on LabSubmitError catch (error) {
      var size = 0;
      try {
        size = await File(path).length();
      } on FileSystemException {
        size = 0;
      }
      _rejectedReport = PktCompatibilityReport.rejected(
        fileName: name.trim().isEmpty ? path : name,
        kind: error.kind,
        message: error.message,
        byteSize: size,
      );
      rethrow;
    }
  }

  void _setOriginal(LabFileInspection file) {
    _rejectedReport = null;
    _original = file;
    _comparison = null;
    _view = LabCaseSide.original;
    _savedCase = null;
    _savedPath = null;
    _answer = null;
    _outputReview = null;
    _evidenceByHash.clear();
    _output.clear();
    _question.clear();
    _changes = const [];
  }

  void _setRepaired(LabFileInspection file, {List<String>? changes}) {
    _rejectedReport = null;
    if (file.hash == _original?.hash) {
      throw const LabSubmitError(
        'Both selections contain identical bytes. Choose the separately saved repaired copy.',
      );
    }
    if ((_comparison?.hash ?? _savedCase?.repairedHash) != file.hash) {
      _savedCase = null;
      _evidenceByHash.removeWhere((hash, _) => hash != _original?.hash);
    }
    _comparison = file;
    _view = LabCaseSide.repaired;
    _loadActiveEvidence();
    _changes = changes ?? const [];
    _savedPath = null;
    _answer = null;
    _question.clear();
    _publishComparison(file);
  }

  /// Create the separate, regraded copy the compatibility report advertised.
  Future<void> _repair(LabFileInspection source) => _run(() async {
    final lab = _lab;
    if (lab == null) return;
    final repair = await LabFileTools.repair(lab, source);
    _setRepaired(repair.file, changes: repair.changes);
    _notice = _t(
      'Repair written as ${repair.file.name}. The original was not changed.',
      'كُتب الإصلاح باسم ${repair.file.name}. لم يتغيّر الأصل.',
    );
  });

  Future<void> _chooseRubric() async {
    final labId = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(_t('Choose a lab rubric', 'اختر معايير مختبر')),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, ''),
            child: Text(_t('General file inspection', 'فحص عام للملف')),
          ),
          for (final lab in GradedLabCatalog.all)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, lab.id),
              child: Text(widget.arabic ? lab.titleAr : lab.title),
            ),
        ],
      ),
    );
    if (!mounted || labId == null) return;
    if (labId == (_lab?.id ?? '') && _savedCase == null) return;
    setState(() {
      _savedCase = null;
      _selectedRubric = GradedLabCatalog.byId(labId);
      _answer = null;
      _outputReview = null;
      _evidenceByHash.clear();
      _output.clear();
      _changes = const [];
    });
  }

  Future<void> _pick({required bool comparison}) => _run(() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: comparison
          ? 'Open repaired .pkt'
          : 'Open Packet Tracer file',
      type: FileType.custom,
      allowedExtensions: const ['pkt'],
    );
    final picked = result?.files.single;
    if (picked == null) return;
    final path = picked.path;
    if (path == null) {
      throw const LabSubmitError(
        'The document picker did not provide a readable file.',
      );
    }
    final inspected = await _inspect(path, picked.name);
    if (comparison) {
      _setRepaired(inspected);
    } else {
      _setOriginal(inspected);
    }
  });

  Future<void> _save(LabFileInspection source) => _run(() async {
    final dir = await Directory.systemTemp.createTemp('nb-lab-export-');
    final local = File('${dir.path}/export.pkt');
    try {
      await local.writeAsBytes(source.bytes);
      final result = await PktExportService.saveToChosenFolder(
        local,
        suggestedName: source.name,
      );
      if (result.failed) throw LabSubmitError(result.message);
      if (result.cancelled) return;
      _savedPath = Platform.isWindows ? result.path : null;
      _notice = Platform.isAndroid
          ? _t(
              'Saved in the location selected in Files.',
              'حُفظ الملف في الموقع المحدد في تطبيق الملفات.',
            )
          : result.message;
    } finally {
      if (await local.exists()) await local.delete();
      await dir.delete();
    }
  });

  Future<void> _askInChat(
    LabFileInspection source,
    GradedLab? lab,
  ) => _run(() async {
    final archived = await LabFileArchive.keep(source);
    if (!mounted) return;
    final analysis = LabFileTools.context(source, path: archived.path);
    if (lab != null) {
      final score = source.grade(lab);
      analysis['labReview'] = [
        score.summary(arabic: widget.arabic),
        for (final row in score.results.where((result) => !result.earned))
          '${widget.arabic ? row.objective.titleAr : row.objective.title}\n'
              '${widget.arabic ? row.observedAr : row.observed}\n'
              '${widget.arabic ? row.objective.lookHereAr : row.objective.lookHere}',
        ...LabFileTools.repairAdvice(lab, source),
      ].join('\n\n');
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(source.name)),
          body: ChatScreen(
            initialProject: 'pkt-${source.hash}',
            initialFileAnalysis: analysis,
            initialDraft: _t(
              'What should I fix in this file?',
              'ما الذي يجب إصلاحه في هذا الملف؟',
            ),
          ),
        ),
      ),
    );
  });

  String _defaultCaseName() {
    final title = _lab == null
        ? 'Packet Tracer case'
        : (widget.arabic ? _lab!.titleAr : _lab!.title);
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '$title · ${now.year}-${two(now.month)}-${two(now.day)}';
  }

  Future<String?> _askCaseName() async {
    var name = _savedCase?.name ?? _defaultCaseName();
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(_t('Save troubleshooting case', 'احفظ حالة استكشاف')),
        content: TextFormField(
          initialValue: name,
          onChanged: (value) => name = value,
          autofocus: true,
          maxLength: 120,
          decoration: InputDecoration(labelText: _t('Case name', 'اسم الحالة')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(_t('Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () {
              final value = name.trim();
              Navigator.pop(dialog, value.isEmpty ? _defaultCaseName() : value);
            },
            child: Text(_t('Save case', 'احفظ الحالة')),
          ),
        ],
      ),
    );
  }

  Future<void> _saveCase() => _run(() async {
    if (widget.starterOnly) return;
    final original = _original;
    final repaired = _comparison;
    if (original == null || repaired == null) {
      throw const LabSubmitError(
        'Open both the original and the repaired copy before saving a case.',
      );
    }
    final name = await _askCaseName();
    if (name == null || !mounted) return;
    final store = _caseStore();
    if (store == null) {
      throw const LabSubmitError(
        'Local case storage is unavailable, so nothing was saved.',
      );
    }
    final saved = _savedCase;
    final updating =
        saved != null &&
        saved.originalHash == original.hash &&
        saved.repairedHash == repaired.hash;
    final record = await store.save(
      name: name,
      lab: _lab,
      original: original,
      repaired: repaired,
      caseId: updating ? saved.id : null,
      createdAt: updating ? saved.createdAt : null,
      verification: _verificationFor(repaired.hash),
      isCancelled: () => !mounted,
    );
    if (!mounted) return;
    setState(() {
      _savedCase = record;
      _notice = _t(
        'Saved “${record.name}”. It can be reopened from Saved cases.',
        'حُفظت «${record.name}». يمكن إعادة فتحها من الحالات المحفوظة.',
      );
    });
    await _loadCases();
  });

  Future<void> _showSavedCases() async {
    if (_busy || widget.starterOnly) return;
    await _loadCases();
    if (!mounted) return;
    final selected = await showDialog<SavedLabCase>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(_t('Saved cases', 'الحالات المحفوظة')),
        content: SizedBox(
          width: 620,
          height: 380,
          child: _cases.isEmpty
              ? Center(
                  child: Text(
                    _t(
                      'No saved cases yet. Open an original and a repaired copy, then choose Save case.',
                      'لا توجد حالات محفوظة بعد. افتح النسختين الأصلية والمُصلحة ثم اختر حفظ الحالة.',
                    ),
                    textAlign: TextAlign.center,
                  ),
                )
              : ListView.separated(
                  itemCount: _cases.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, index) {
                    final record = _cases[index];
                    return ListTile(
                      leading: const Icon(Icons.bookmarks_outlined),
                      title: Text(record.name),
                      subtitle: Text(
                        '${_updated(record.updatedAt)}\n'
                        '${record.original.name} (${record.original.shortHash}) → '
                        '${record.repaired.name} (${record.repaired.shortHash})',
                      ),
                      isThreeLine: true,
                      trailing: Text(
                        savedConfigLabel(
                          record.verification.savedConfig,
                          arabic: widget.arabic,
                        ),
                      ),
                      onTap: () => Navigator.pop(dialog, record),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(_t('Close', 'إغلاق')),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    await _run(() => _restoreCase(selected));
  }

  Future<void> _openCaseById(String id) async {
    final store = _caseStore();
    if (store == null) {
      throw const LabSubmitError(
        'Local case storage is unavailable, so the case cannot be opened.',
      );
    }
    final record = await store.byId(id);
    if (record == null) {
      throw const LabSubmitError(
        'That saved case is no longer in local storage.',
      );
    }
    final originalHash = widget.initialCaseOriginalHash;
    if (originalHash != null && record.originalHash != originalHash) {
      throw const LabSubmitError(
        'The saved original revision changed. Open the case again in Chat.',
      );
    }
    final repairedHash = widget.initialCaseRepairedHash;
    if (repairedHash != null && record.repairedHash != repairedHash) {
      throw const LabSubmitError(
        'The saved repaired revision changed. Open the case again in Chat.',
      );
    }
    await _restoreCase(record);
  }

  Future<void> _restoreCase(SavedLabCase record) async {
    final store = _caseStore();
    if (store == null) {
      throw const LabSubmitError(
        'Local case storage is unavailable, so the case cannot be opened.',
      );
    }
    final restored = await store.restore(record);
    if (!mounted) return;
    setState(() {
      _savedCase = record;
      _original = restored.original;
      _comparison = restored.repaired;
      _view = restored.repaired != null
          ? LabCaseSide.repaired
          : LabCaseSide.original;
      _changes = [for (final row in record.changes) row.description];
      _answer = null;
      _savedPath = null;
      _outputReview = null;
      _evidenceByHash
        ..clear()
        ..addAll(record.verification.evidenceByHash);
      _question.clear();
      _loadActiveEvidence();
      if (widget.lab == null) {
        _selectedRubric = GradedLabCatalog.byId(record.labId);
      }
      _notice = restored.complete
          ? _t(
              'Restored “${record.name}” with both revisions. '
                  'Live verification is still separate from the saved check.',
              'تمت استعادة «${record.name}» بالنسختين. يبقى التحقق الحي منفصلاً عن فحص الملف المحفوظ.',
            )
          : _t(
              'Restored “${record.name}”. ${restored.notes.join(' ')}',
              'تمت استعادة «${record.name}». ${restored.notes.join(' ')}',
            );
      _error = null;
    });
  }

  Future<void> _locateRevision(LabCaseSide side) => _run(() async {
    final record = _savedCase;
    if (record == null) return;
    final revision = side == LabCaseSide.original
        ? record.original
        : record.repaired;
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: side == LabCaseSide.original
          ? 'Locate original revision'
          : 'Locate repaired revision',
      type: FileType.custom,
      allowedExtensions: const ['pkt'],
    );
    final picked = result?.files.single;
    if (picked == null) return;
    final path = picked.path;
    if (path == null) {
      throw const LabSubmitError(
        'The document picker did not provide a readable file.',
      );
    }
    final store = _caseStore();
    if (store == null) {
      throw const LabSubmitError('Local case storage is unavailable.');
    }
    await store.locate(
      record: record,
      side: side,
      path: path,
      name: picked.name,
    );
    final refreshed = await store.byId(record.id);
    if (refreshed == null) return;
    await _restoreCase(refreshed);
    if (mounted && _original != null && _comparison != null) {
      setState(() {
        _notice = _t(
          'Reattached ${revision.name} (${revision.shortHash}). Both '
              'revisions match the saved case.',
          'أُعيد ربط ${revision.name} (${revision.shortHash}). النسختان تطابقان الحالة المحفوظة.',
        );
      });
    }
  });

  void _ask() {
    final question = _question.text.trim();
    final source = _active;
    if (question.isEmpty || source == null) return;
    final lab = _lab;
    final grade = lab == null ? null : source.grade(lab);
    if (lab != null) {
      final advice = LabFileTools.repairAdvice(lab, source);
      if (advice.isNotEmpty &&
          RegExp(
            r'\b(?:fix|repair|change)\b|(?:أصلح|إصلاح|الحل)',
            caseSensitive: false,
          ).hasMatch(question)) {
        setState(() => _answer = advice.join('\n\n'));
        return;
      }
    }
    if (RegExp(
      r'\b(?:did (?:it|that|the fix) work|is (?:it|that) fixed|compare)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      final record = _savedCase;
      if (record != null) {
        setState(() {
          _answer = record.chatAnswer(
            arabic: widget.arabic,
            recordedOnly: _original == null || _comparison == null,
          );
        });
        return;
      }
      final original = _original;
      final repaired = _comparison;
      if (original != null && repaired != null) {
        final preview = SavedLabCase.build(
          id: 'current',
          name: widget.arabic ? 'المقارنة الحالية' : 'Current comparison',
          createdAt: '',
          updatedAt: '',
          lab: lab,
          original: original,
          repaired: repaired,
          verification: _verificationFor(repaired.hash),
        );
        setState(() => _answer = preview.chatAnswer(arabic: widget.arabic));
        return;
      }
      setState(() {
        _answer = _t(
          'Choose a repaired .pkt to see what changed and which saved objectives now pass.',
          'اختر ملف .pkt المُصلح لمعرفة التغييرات والأهداف التي تحققت.',
        );
      });
      return;
    }
    final advice = PktAnalysisChat.answer(
      question,
      LabFileTools.context(source),
    );
    final unmet =
        grade?.results.where((row) => !row.earned) ??
        const <LabObjectiveResult>[];
    setState(() {
      _answer =
          advice?.text ??
          (unmet.isEmpty
              ? _t(
                  'Ask about a device or a finding in this file. Use Packet Tracer to confirm forwarding and service behavior.',
                  'اسأل عن جهاز أو نتيجة في هذا الملف، واستخدم Packet Tracer لتأكيد التمرير والخدمات.',
                )
              : unmet
                    .map(
                      (row) => widget.arabic
                          ? '${row.objective.titleAr}\n${row.observedAr}\n${row.objective.lookHereAr}'
                          : '${row.objective.title}\n${row.observed}\n${row.objective.lookHere}',
                    )
                    .join('\n\n'));
    });
  }

  void _publishComparison(LabFileInspection revised) {
    final original = _original;
    final publish = widget.onComparison;
    if (!mounted || original == null || publish == null) return;
    final expected = widget.submission?.fileHash ?? widget.initialHash;
    if (expected != null && expected.isNotEmpty && original.hash != expected) {
      return;
    }
    final changes = {..._changes, ..._topologyDiff(original, revised)};
    final lab = _lab;
    final before = lab == null ? null : original.grade(lab);
    final after = lab == null ? null : revised.grade(lab);
    publish(
      [
        '${original.name} (${original.hash.substring(0, 12)}) → ${revised.name} (${revised.hash.substring(0, 12)})',
        if (before != null && after != null)
          '${before.summary()} → ${after.summary()}',
        if (before != null && after != null)
          for (final (index, row) in after.results.indexed)
            if (row.status != before.results[index].status)
              '- ${row.objective.title} · ${_status(before.results[index].status)} → ${_status(row.status)}',
        for (final change in changes.take(12)) '- $change',
        'This comparison covers saved configuration. Verify traffic in Packet Tracer.',
      ].join('\n\n'),
    );
  }

  List<String> _topologyDiff(
    LabFileInspection before,
    LabFileInspection after,
  ) => [
    for (final row in LabCaseComparison.between(
      before,
      after,
      lab: _lab,
    ).changes)
      row.description,
  ];

  String _nextVerificationStep(LabGrade? grade) {
    if (grade != null) {
      final unfinished = grade.results
          .where((row) => row.status != LabObjectiveStatus.passed)
          .toList();
      if (unfinished.isNotEmpty) return unfinished.first.objective.lookHere;
    }
    if (_lab?.id == 'labs-trunk-repair') {
      return 'Run `show interfaces trunk` on both switches, then send traffic '
          'from a staff PC and a guest PC across the trunk.';
    }
    return 'Verify forwarding and service behavior in Packet Tracer; the saved '
        'file alone does not prove live traffic.';
  }

  String _updated(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    final local = parsed.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final source = _original;
    final comparison = _comparison;
    final lab = _lab;
    final active = _active;
    final grade = widget.starterOnly || lab == null || source == null
        ? null
        : source.grade(lab);
    final revisedGrade = widget.starterOnly || lab == null || comparison == null
        ? null
        : comparison.grade(lab);
    final activeGrade = _view == LabCaseSide.repaired ? revisedGrade : grade;
    final verificationGrade = revisedGrade ?? grade;
    final activeReport = active == null
        ? null
        : PktCompatibilityReport.fromInspection(
            active,
            lab: lab,
            examActive: widget.starterOnly,
          );
    final saved = _savedCase;
    final guide = widget.starterOnly ? null : widget.guide;
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _t('Packet Tracer file workspace', 'مساحة ملفات Packet Tracer'),
          ),
          actions: [
            if (!widget.starterOnly)
              IconButton(
                tooltip: _t('Saved cases', 'الحالات المحفوظة'),
                onPressed: _busy ? null : _showSavedCases,
                icon: Badge(
                  isLabelVisible: _cases.isNotEmpty,
                  label: Text('${_cases.length}'),
                  child: const Icon(Icons.bookmarks_outlined),
                ),
              ),
          ],
        ),
        body: AppPage(
          maxWidth: 1050,
          children: [
            AppPageHeader(
              title: lab == null
                  ? _t('Inspect a saved .pkt', 'افحص ملف .pkt محفوظاً')
                  : (widget.arabic ? lab.titleAr : lab.title),
              description: widget.starterOnly
                  ? _t(
                      'Generate and save your starting file. Scoring and repair advice are available after the exam.',
                      'أنشئ ملف البداية واحفظه. تظهر الدرجة ونصائح الإصلاح بعد الاختبار.',
                    )
                  : _t(
                      'Compare saved configurations and decide what to verify in Packet Tracer.',
                      'قارن الإعدادات المحفوظة وحدّد ما ستتحقق منه في Packet Tracer.',
                    ),
            ),
            if (guide != null)
              AppPanel(
                title: _t(guide.title, guide.titleAr),
                subtitle: _t(guide.symptom, guide.symptomAr),
                children: [
                  Text(
                    _t(
                      'Open the starter in Packet Tracer, save your repair as a new .pkt, then open the repaired copy here.',
                      'افتح ملف البداية في Packet Tracer واحفظ الإصلاح كملف .pkt جديد، ثم افتح النسخة المصلحة هنا.',
                    ),
                  ),
                  ExpansionTile(
                    title: Text(
                      _t(
                        'Packet Tracer verification steps',
                        'خطوات التحقق في Packet Tracer',
                      ),
                    ),
                    tilePadding: EdgeInsets.zero,
                    children: [
                      for (final check
                          in widget.arabic ? guide.checksAr : guide.checks)
                        ListTile(dense: true, title: Text(check)),
                    ],
                  ),
                ],
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppTheme.s14),
              child: Wrap(
                spacing: AppTheme.s8,
                runSpacing: AppTheme.s8,
                children: [
                  if (!widget.starterOnly)
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _showSavedCases,
                      icon: const Icon(Icons.bookmarks_outlined, size: 18),
                      label: Text(
                        _cases.isEmpty
                            ? _t('Saved cases', 'الحالات المحفوظة')
                            : _t(
                                'Saved cases (${_cases.length})',
                                'الحالات المحفوظة (${_cases.length})',
                              ),
                      ),
                    ),
                  if (widget.lab == null)
                    OutlinedButton(
                      onPressed: _busy ? null : _chooseRubric,
                      child: Text(
                        _t('Choose a lab rubric', 'اختر معايير مختبر'),
                      ),
                    ),
                  if (lab != null && LabFileTools.canGenerate(lab))
                    FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _run(
                              () async => _setOriginal(
                                await LabFileTools.generate(
                                  lab,
                                  troubleshooting: guide?.labId == lab.id,
                                ),
                              ),
                            ),
                      icon: const Icon(Icons.account_tree_outlined),
                      label: Text(
                        _t('Generate starting .pkt', 'أنشئ ملف .pkt للبداية'),
                      ),
                    ),
                  if (!widget.starterOnly)
                    OutlinedButton(
                      onPressed: _busy ? null : () => _pick(comparison: false),
                      child: Text(_t('Open .pkt', 'افتح ملف .pkt')),
                    ),
                  if (!widget.starterOnly &&
                      source != null &&
                      comparison != null &&
                      (saved == null || saved.labId.isEmpty || lab != null))
                    FilledButton.icon(
                      onPressed: _busy ? null : _saveCase,
                      icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                      label: Text(
                        saved == null
                            ? _t('Save case', 'احفظ الحالة')
                            : _t('Update case', 'حدّث الحالة'),
                      ),
                    ),
                  if (!widget.starterOnly &&
                      lab != null &&
                      LabFileTools.canGenerateExample(lab))
                    OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                              final example = await LabFileTools.generate(
                                lab,
                                workedExample: true,
                              );
                              if (_original == null) {
                                _setOriginal(example);
                              } else {
                                _setRepaired(example);
                              }
                              _notice = _t(
                                'Worked example generated from the lab rubric.',
                                'تم إنشاء مثال محلول حسب معايير المختبر.',
                              );
                            }),
                      child: Text(
                        _t('Generate worked example', 'أنشئ مثالاً محلولاً'),
                      ),
                    ),
                ],
              ),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error case final error?)
              AppBanner(tone: AppTone.warning, message: error),
            if (_notice case final notice?)
              AppBanner(tone: AppTone.info, message: notice),
            if (source == null && _rejectedReport != null)
              PktCompatibilityPanel(
                report: _rejectedReport!,
                arabic: widget.arabic,
              ),
            if (saved != null)
              AppPanel(
                title: _t('Saved case', 'حالة محفوظة'),
                subtitle: '${saved.name} · ${_updated(saved.updatedAt)}',
                children: [
                  Text(
                    '${_t('Original revision', 'النسخة الأصلية')} · '
                    '${saved.original.name} (${saved.original.shortHash})',
                  ),
                  Text(
                    '${_t('Repaired revision', 'نسخة الإصلاح')} · '
                    '${saved.repaired.name} (${saved.repaired.shortHash})',
                  ),
                  if (source == null ||
                      comparison == null ||
                      (saved.labId.isNotEmpty && lab == null)) ...[
                    if (saved.labId.isNotEmpty && lab == null)
                      Text(
                        _t(
                          'This case was graded with rubric version ${saved.rubricVersion}. The recorded scores are shown below.',
                          'قُيّمت هذه الحالة باستخدام الإصدار ${saved.rubricVersion} من المعايير. تظهر الدرجات المسجلة أدناه.',
                        ),
                      ),
                    ChatMarkdownView(
                      source: saved.chatAnswer(
                        arabic: widget.arabic,
                        recordedOnly: true,
                      ),
                    ),
                  ],
                  if (saved.originalHash == saved.repairedHash)
                    Text(
                      _t(
                        'The two saved revisions have the same hash.',
                        'للنسختين المحفوظتين البصمة نفسها.',
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (source == null)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _locateRevision(LabCaseSide.original),
                          child: Text(
                            _t(
                              'Locate original revision',
                              'حدّد النسخة الأصلية',
                            ),
                          ),
                        ),
                      if (comparison == null)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _locateRevision(LabCaseSide.repaired),
                          child: Text(
                            _t('Locate repaired revision', 'حدّد نسخة الإصلاح'),
                          ),
                        ),
                      if (source != null && comparison != null)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _run(() => _restoreCase(saved)),
                          child: Text(
                            _t(
                              'Revalidate both hashes',
                              'أعد التحقق من البصمتين',
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            if (source != null && comparison != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppTheme.s10),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SegmentedButton<LabCaseSide>(
                    segments: [
                      ButtonSegment(
                        value: LabCaseSide.original,
                        icon: const Icon(Icons.description_outlined, size: 18),
                        label: Text(_t('Original', 'الأصلية')),
                      ),
                      ButtonSegment(
                        value: LabCaseSide.repaired,
                        icon: const Icon(Icons.build_outlined, size: 18),
                        label: Text(_t('Repaired', 'المُصلحة')),
                      ),
                    ],
                    selected: {_view},
                    onSelectionChanged: _busy
                        ? null
                        : (selection) {
                            if (selection.isEmpty) return;
                            setState(() {
                              _view = selection.first;
                              _answer = null;
                              _savedPath = null;
                              _question.clear();
                              _loadActiveEvidence();
                            });
                          },
                  ),
                ),
              ),
            if (active != null) ...[
              AppPanel(
                title:
                    '${_view == LabCaseSide.repaired ? _t('Repaired', 'المُصلحة') : _t('Original', 'الأصلية')} · '
                    '${active.name}',
                subtitle:
                    '${_t('SHA-256 revision', 'بصمة SHA-256')} · ${active.hash.substring(0, 12)}',
                children: [
                  Text(
                    _t(
                      '${active.evidence.devices.length} devices · ${active.evidence.links.length} cables',
                      '${active.evidence.devices.length} أجهزة · ${active.evidence.links.length} كبلات',
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilledButton(
                        onPressed: _busy ? null : () => _save(active),
                        child: Text(
                          _t(
                            'Save ${_view == LabCaseSide.repaired ? 'repaired' : 'original'} .pkt',
                            'احفظ ملف .pkt ${_view == LabCaseSide.repaired ? 'المُصلح' : 'الأصلي'}',
                          ),
                        ),
                      ),
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _run(() async {
                                await SharePlus.instance.share(
                                  ShareParams(
                                    files: [
                                      XFile.fromData(
                                        active.bytes,
                                        name: active.name,
                                        mimeType: 'application/octet-stream',
                                      ),
                                    ],
                                    fileNameOverrides: [active.name],
                                  ),
                                );
                              }),
                        child: Text(_t('Share file', 'شارك الملف')),
                      ),
                      if (!widget.starterOnly)
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _askInChat(active, lab),
                          icon: const Icon(Icons.chat_bubble_outline),
                          label: Text(
                            _t('Ask about this file', 'اسأل عن هذا الملف'),
                          ),
                        ),
                      if (_savedPath case final path?)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _run(() async {
                                  await Process.start('explorer.exe', [
                                    File(path).parent.path,
                                  ]);
                                }),
                          child: Text(_t('Open location', 'افتح موقع الملف')),
                        ),
                    ],
                  ),
                  if (activeGrade != null) ...[
                    Text(activeGrade.summary(arabic: widget.arabic)),
                    if (activeGrade.allPassed)
                      Text(
                        _t(
                          'Every saved objective passed. Confirm live behavior in Packet Tracer.',
                          'تحققت جميع الأهداف في الملف المحفوظ. تحقّق من السلوك الحي في Packet Tracer.',
                        ),
                      )
                    else
                      for (final row
                          in activeGrade.results
                              .where((row) => !row.earned)
                              .take(3))
                        Text(
                          '${_status(row.status)} · ${widget.arabic ? row.objective.titleAr : row.objective.title}',
                        ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(
                        _t('General topology scan', 'الفحص العام للطوبولوجيا'),
                      ),
                      children: [
                        ChatMarkdownView(
                          source: PktAnalysisChat.reportText(
                            LabFileTools.context(active),
                          ),
                        ),
                      ],
                    ),
                  ] else if (!widget.starterOnly)
                    ChatMarkdownView(
                      source: PktAnalysisChat.reportText(
                        LabFileTools.context(active),
                      ),
                    ),
                ],
              ),
              if (activeReport != null)
                PktCompatibilityPanel(
                  report: activeReport,
                  arabic: widget.arabic,
                  onRepair: activeReport.repair.available
                      ? () => _repair(active)
                      : null,
                ),
              if (!widget.starterOnly && source != null) ...[
                AppPanel(
                  title: _t('Compare a repaired copy', 'قارن نسخة مُصلحة'),
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _pick(comparison: true),
                          child: Text(
                            _t('Open repaired .pkt', 'افتح ملف .pkt المُصلح'),
                          ),
                        ),
                      ],
                    ),
                    if (comparison != null) ...[
                      Text(
                        '${source.name} (${source.hash.substring(0, 12)}) → ${comparison.name} (${comparison.hash.substring(0, 12)})',
                      ),
                      for (final change in {
                        ..._changes,
                        ..._topologyDiff(source, comparison),
                      })
                        Text('• $change'),
                    ],
                  ],
                ),
                if (grade != null)
                  AppPanel(
                    title: _t(
                      'Saved configuration checks',
                      'فحوص الإعداد المحفوظ',
                    ),
                    subtitle: revisedGrade == null
                        ? grade.summary(arabic: widget.arabic)
                        : '${grade.summary(arabic: widget.arabic)} → ${revisedGrade.summary(arabic: widget.arabic)}',
                    children: [
                      Text(
                        _t(
                          'Original · ${grade.summary(arabic: widget.arabic)}',
                          'الأصلي · ${grade.summary(arabic: widget.arabic)}',
                        ),
                      ),
                      if (revisedGrade != null)
                        Text(
                          _t(
                            'Repaired · ${revisedGrade.summary(arabic: widget.arabic)}',
                            'المُصلح · ${revisedGrade.summary(arabic: widget.arabic)}',
                          ),
                        ),
                      for (final (i, row) in grade.results.indexed)
                        ExpansionTile(
                          title: Text(
                            widget.arabic
                                ? row.objective.titleAr
                                : row.objective.title,
                          ),
                          subtitle: Text(
                            revisedGrade == null
                                ? _status(row.status)
                                : '${_status(row.status)} → ${_status(revisedGrade.results[i].status)}',
                          ),
                          children: [
                            ListTile(
                              title: Text(
                                widget.arabic ? row.observedAr : row.observed,
                              ),
                            ),
                            if (revisedGrade != null)
                              ListTile(
                                title: Text(
                                  widget.arabic
                                      ? revisedGrade.results[i].observedAr
                                      : revisedGrade.results[i].observed,
                                ),
                              ),
                            if (!(revisedGrade?.results[i] ?? row).earned)
                              ListTile(
                                title: Text(
                                  widget.arabic
                                      ? row.objective.lookHereAr
                                      : row.objective.lookHere,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                AppPanel(
                  title: _t('Verification status', 'حالة التحقق'),
                  children: [
                    Text(
                      '${_t('Saved configuration', 'الإعداد المحفوظ')} · '
                      '${savedConfigLabel(verificationGrade == null ? 'notChecked' : (verificationGrade.allPassed ? 'passed' : 'failed'), arabic: widget.arabic)}',
                    ),
                    Text(
                      '${_t('Live verification', 'التحقق الحي')} · '
                      '${liveLabel(_evidenceProvided ? 'evidenceProvided' : 'pending', arabic: widget.arabic)}',
                    ),
                    Text(
                      _evidenceProvided
                          ? _t(
                              'The pasted output is user-provided evidence. It has not been obtained or verified by NetBuilder, and live forwarding remains separate from the saved-file check.',
                              'المخرجات الملصقة دليل قدّمه المستخدم، ولم يتحقق منه NetBuilder. يبقى التمرير الحي منفصلاً عن فحص الملف المحفوظ.',
                            )
                          : _t(
                              'Live checks stay pending until you supply relevant evidence, such as `show interfaces trunk` output or a Packet Tracer observation.',
                              'تبقى الفحوص الحية معلّقة حتى تقدّم دليلاً مناسباً، مثل مخرجات `show interfaces trunk` أو ملاحظة من Packet Tracer.',
                            ),
                    ),
                    Text(
                      '${_t('Next verification step', 'خطوة التحقق التالية')} · '
                      '${_nextVerificationStep(revisedGrade ?? grade)}',
                    ),
                  ],
                ),
                AppPanel(
                  title: _t('Ask about this file', 'اسأل عن هذا الملف'),
                  children: [
                    TextField(
                      controller: _question,
                      onSubmitted: (_) => _ask(),
                      decoration: InputDecoration(
                        labelText: _t('How do I fix it?', 'كيف أصلح العطل؟'),
                        suffixIcon: IconButton(
                          onPressed: _ask,
                          icon: const Icon(Icons.send),
                          tooltip: _t('Ask', 'اسأل'),
                        ),
                      ),
                    ),
                    if (_answer case final answer?)
                      ChatMarkdownView(source: answer),
                  ],
                ),
              ],
            ],
            if (!widget.starterOnly && active != null)
              AppPanel(
                title: _t(
                  'Live verification evidence (user-provided)',
                  'دليل التحقق الحي (من المستخدم)',
                ),
                subtitle: _t(
                  'Attach output to ${active.name} · ${active.hash.substring(0, 12)}',
                  'أرفق مخرجات ${active.name} · ${active.hash.substring(0, 12)}',
                ),
                children: [
                  TextField(
                    controller: _output,
                    minLines: 3,
                    maxLines: 9,
                    maxLength: 24000,
                    decoration: const InputDecoration(
                      hintText:
                          'show interfaces trunk · show ip ospf neighbor · show ip dhcp binding',
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      final vlans =
                          lab?.objectives
                              .where(
                                (o) =>
                                    o.type == LabRequirementType.trunkCarries,
                              )
                              .expand(
                                (o) => (o.params['vlans'] as List? ?? const [])
                                    .whereType<int>(),
                              ) ??
                          const <int>[];
                      final rows = LabShowOutput.review(
                        _output.text,
                        requiredVlans: vlans.toSet(),
                      );
                      setState(() {
                        _outputReview = rows;
                        if (rows.isNotEmpty) {
                          _evidenceByHash[active.hash] = StoredPrivacy.redact(
                            _output.text.trim(),
                          ).toString();
                        }
                      });
                    },
                    child: Text(_t('Review output', 'راجع المخرجات')),
                  ),
                  if (_outputReview case final rows?)
                    if (rows.isEmpty)
                      Text(
                        _t(
                          'No supported rows found. Paste the command output with its column headings.',
                          'لم تُعثر على سطور مدعومة. ألصق مخرجات الأمر مع رؤوس الأعمدة.',
                        ),
                      )
                    else ...[
                      Text(
                        _t(
                          'User-provided evidence · ${rows.length} row(s)',
                          'دليل من المستخدم · ${rows.length} سطراً',
                        ),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                      for (final row in rows) SelectableText(row),
                    ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  String _status(LabObjectiveStatus status) => switch (status) {
    LabObjectiveStatus.passed => _t('Passed', 'محقق'),
    LabObjectiveStatus.failed => _t('Missed', 'غير محقق'),
    LabObjectiveStatus.notChecked => _t('Not checked', 'لم يُفحص'),
  };
}
