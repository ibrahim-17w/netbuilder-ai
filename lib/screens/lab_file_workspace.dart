import 'lab_review_screen.dart';
import 'pkt_reopen_checklist.dart';
import 'local_pkt_search.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../services/file_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path/path.dart' as paths;

import '../services/labs/graded_lab_catalog.dart';
import '../services/labs/lab_compatibility.dart';
import '../services/labs/lab_file_tools.dart';
import '../services/labs/lab_evidence_freshness.dart';
import '../services/labs/lab_grading.dart';
import '../services/labs/reopened_topology_review.dart';
import '../services/labs/lab_show_output.dart';
import '../services/labs/lab_submission_service.dart';
import '../services/labs/lab_working_copy.dart';
import '../services/labs/saved_lab_case.dart';
import '../services/memory_service.dart';
import '../services/pkt/pkt_export_service.dart';
import '../services/pkt_analysis_chat.dart';
import '../services/pkt_handoff_receipt.dart';
import '../services/pkt_build_job_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_markdown.dart';
import '../widgets/pkt_compatibility_panel.dart';
import '../widgets/pkt_static_route_repair_dialog.dart';
import '../services/pkt/pkt_static_route_repair.dart';
import '../services/pkt/pkt_workspace_editor.dart';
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
  final bool retest;
  final LabTroubleshootingGuide? guide;
  final bool arabic;
  final ValueChanged<String>? onComparison;
  final Future<ShareResult> Function(ShareParams)? shareFile;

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
    this.retest = false,
    this.guide,
    this.arabic = false,
    this.onComparison,
    this.shareFile,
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
  String? _workingPath;
  String? _originalPath;
  String? _comparisonPath;
  PktHandoffReceipt? _handoff;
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
  final _originalView = LabInspectionViewSlot();
  final _repairedView = LabInspectionViewSlot();
  (String, int)? _savedRubricKey;
  GradedLab? _savedRubric;
  (LabFileInspection, LabFileInspection)? _diffKey;
  List<String> _currentDiff = const [];

  GradedLab? get _lab {
    final saved = _savedCase;
    if (saved == null) return widget.lab ?? _selectedRubric;
    final key = (saved.labId, saved.rubricVersion);
    if (_savedRubricKey != key) {
      final lab = GradedLabCatalog.byId(saved.labId);
      _savedRubric = lab?.rubricVersion == saved.rubricVersion ? lab : null;
      _savedRubricKey = key;
    }
    return _savedRubric;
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

  Future<void> _findLocalPkt() => _run(() async {
    final entries = <LocalPktHit>[];
    final jobs = PktBuildJobService.instance;
    await jobs.loadHistory();
    for (final row in jobs.history) {
      if (row.status != PktBuildJobStatus.ready &&
          row.status != PktBuildJobStatus.saved) {
        continue;
      }
      if (row.filePath.isEmpty || !await File(row.filePath).exists()) continue;
      entries.add(
        LocalPktHit(
          name: paths.basename(row.filePath),
          hash: row.artifactHash,
          revision: row.planRevision,
          path: row.filePath,
        ),
      );
    }
    ({String hash, String name})? verified;
    try {
      verified = await VerifiedPkt.latest();
    } on FormatException {
      // A malformed legacy shelf preference must not hide other local files.
    }
    if (verified != null) {
      entries.add(LocalPktHit(name: verified.name, hash: verified.hash));
    }
    for (final record in _cases) {
      for (final side in [record.original, record.repaired]) {
        entries.add(LocalPktHit(name: side.name, hash: side.hash));
      }
    }
    if (_active case final active?) {
      entries.add(
        LocalPktHit(name: active.name, hash: active.hash, path: _activePath),
      );
    }
    final distinct = <(String, String, String)>{};
    final rows = entries
        .where(
          (hit) =>
              hit.exactHash && distinct.add((hit.name, hit.revision, hit.hash)),
        )
        .toList();
    if (!mounted) return;
    final selected = await searchLocalPkt(context, rows, widget.arabic);
    if (!mounted || selected == null) return;
    final path =
        selected.path ?? (await LabFileArchive.find(selected.hash))?.path;
    if (!mounted) return;
    if (path == null) {
      throw LabSubmitError(
        _t(
          'The record was found, but the exact local file is not available.',
          'عُثر على السجل، لكن النسخة المحلية المطابقة غير متوفرة.',
        ),
      );
    }
    // Check even an unreadable replacement against the selected identity.
    // The destination also rechecks the bytes read by its own decoder.
    if (!await pktPathMatches(path, selected.hash)) {
      throw LabSubmitError(
        _t(
          'The local file no longer matches the selected revision. Choose the exact file.',
          'لم يعد الملف المحلي يطابق النسخة المحددة. اختر الملف المطابق.',
        ),
      );
    }
    if (!mounted) return;
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => LabFileWorkspace(
            initialPath: path,
            initialHash: selected.hash,
            initialName: selected.name,
            arabic: widget.arabic,
          ),
        ),
      ),
    );
  });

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
    if ((path == null || widget.retest) && expected != null) {
      try {
        path = (await LabFileArchive.find(expected))?.path ?? path;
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
    _originalPath = path;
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

  LabInspectionView _review(LabFileInspection file, GradedLab? lab) =>
      (identical(file, _comparison) ? _repairedView : _originalView).forFile(
        file,
        lab,
        widget.starterOnly,
      )!;

  void _setOriginal(LabFileInspection file) {
    _workingPath = null;
    _originalPath = null;
    _comparisonPath = null;
    _handoff = null;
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

  void _setRepaired(
    LabFileInspection file, {
    List<String>? changes,
    String? path,
  }) {
    if (widget.retest && _original?.hash != widget.submission?.fileHash) {
      throw LabSubmitError(
        _t(
          'Open the exact submitted revision first.',
          'افتح النسخة المسلّمة نفسها أولاً.',
        ),
      );
    }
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
    _comparisonPath = path;
    _view = LabCaseSide.repaired;
    _loadActiveEvidence();
    _changes = changes ?? const [];
    _savedPath = null;
    _answer = null;
    _question.clear();
    _publishComparison(file);
  }

  bool _canReviewStaticRoute(
    LabFileInspection source,
    PktCompatibilityReport? report,
  ) =>
      PktWorkspaceEditor.supportsTopologyEdits(source.evidence) &&
      (report?.savedModels.any(
            (row) =>
                row.type.toLowerCase().contains('router') &&
                row.features.contains(PktSavedFeature.ipv4StaticRoute),
          ) ??
          false);

  Future<void> _reviewStaticRoute(LabFileInspection source) => _run(() async {
    final path = _activePath;
    if (!await _requireHandoffRevision(source, path) || !mounted) return;
    final review = await showPktStaticRouteReview(
      context,
      source,
      arabic: widget.arabic,
    );
    if (!mounted || review == null) return;
    final folder = await FileDialogs.instance.pickDirectoryPath(
      dialogTitle: _t(
        'Choose a folder for the route repair copy',
        'اختر مجلداً لنسخة إصلاح المسار',
      ),
    );
    if (!mounted ||
        folder == null ||
        folder.trim().isEmpty ||
        !await _requireHandoffRevision(source, path)) {
      return;
    }
    final copy = await PktStaticRouteRepair.createCopy(
      source,
      review,
      Directory(folder),
    );
    if (!mounted) return;
    _setRepaired(
      copy.inspected,
      path: copy.file.path,
      changes: ['${review.router}: ${review.before} → ${review.after}'],
    );
    _notice = _t(
      'Reopened the separate copy and verified the saved route diff. Packet Tracer traffic is not checked.',
      'أُعيد فتح النسخة المستقلة والتحقق من تعديل المسار المحفوظ. لم تُختبر حركة الشبكة في Packet Tracer.',
    );
  });

  /// Create the separate, regraded copy the compatibility report advertised.
  Future<void> _repair(LabFileInspection source) => _run(() async {
    final lab = _lab;
    if (lab == null || !await _requireHandoffRevision(source, _activePath)) {
      return;
    }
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
    final picked = await FileDialogs.instance.pickFile(
      dialogTitle: comparison
          ? 'Open repaired .pkt'
          : 'Open Packet Tracer file',
      type: FileType.custom,
      allowedExtensions: const ['pkt'],
    );
    if (picked == null) return;
    final path = picked.path;
    if (path == null) {
      throw const LabSubmitError(
        'The document picker did not provide a readable file.',
      );
    }
    if (widget.retest && comparison) {
      for (final original in {_originalPath, widget.initialPath}.nonNulls) {
        if (await File(original).exists() &&
            await FileSystemEntity.identical(original, path)) {
          throw LabSubmitError(
            _t(
              'Retest the saved working copy, not the original file.',
              'أعد اختبار نسخة العمل المحفوظة، لا الملف الأصلي.',
            ),
          );
        }
      }
    }
    final inspected = await _inspect(path, picked.name);
    if (widget.retest &&
        !comparison &&
        inspected.hash != widget.submission?.fileHash) {
      throw LabSubmitError(
        _t(
          'This is not the submitted revision. Choose the exact original .pkt.',
          'هذه ليست النسخة المسلّمة. اختر ملف .pkt الأصلي نفسه.',
        ),
      );
    }
    if (comparison) {
      _setRepaired(inspected, path: path);
    } else {
      _setOriginal(inspected);
      _originalPath = path;
    }
  });

  String? get _activePath =>
      _view == LabCaseSide.repaired && _comparison != null
      ? _comparisonPath
      : _originalPath;

  Future<bool> _requireHandoffRevision(
    LabFileInspection active,
    String? path,
  ) async {
    if (await pktHandoffMatches(active, path) &&
        mounted &&
        identical(active, _active)) {
      return true;
    }
    if (!mounted || !identical(active, _active)) return false;
    _handoff = null;
    throw LabSubmitError(
      _t(
        'This exact file revision changed or is no longer readable. Open the file again before reopening or sharing. Nothing was handed off.',
        'تغيّرت هذه النسخة أو تعذّرت قراءتها. اختر الملف من جديد قبل فتحه أو مشاركته. لم يُرسل أي ملف.',
      ),
    );
  }

  Future<void> _reopenLocal(LabFileInspection active) => _run(() async {
    final path = _activePath;
    if (path == null || !await _requireHandoffRevision(active, path)) return;
    // Decode the exact bytes again via the normal local workspace reader.
    final reopened = await _inspect(path, active.name);
    if (!mounted || !identical(active, _active)) return;
    if (reopened.hash != active.hash) {
      throw LabSubmitError(
        _t(
          'The file changed during reopening. No reopen receipt was issued.',
          'تغيّر الملف أثناء فتحه. لم يُسجّل تأكيد فتح.',
        ),
      );
    }
    _handoff = (
      hash: active.hash,
      platform: Platform.operatingSystem,
      outcome: PktHandoffOutcome.locallyReopened,
    );
  });

  Future<void> _shareReviewPack(
    LabFileInspection active,
    GradedLab? lab,
  ) => _run(() async {
    final rows = lab == null || widget.starterOnly
        ? <LabObjectiveResult>[]
        : active.grade(lab).results;
    final selected = <int>{};
    var attach = false;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: Text(_t('Portable lab review', 'حزمة مراجعة المختبر')),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _t(
                  'The manifest excludes raw logs, configuration and filenames. Choose saved-file results to include; none imply a live simulator test.',
                  'الملخص لا يشمل السجلات أو الإعدادات أو أسماء الملفات. اختر نتائج فحص الملف. لا تعني هذه النتائج إجراء اختبار مباشر.',
                ),
              ),
              for (var i = 0; i < rows.length; i++)
                CheckboxListTile(
                  title: Text(
                    widget.arabic
                        ? rows[i].objective.titleAr
                        : rows[i].objective.title,
                  ),
                  subtitle: Text(rows[i].status.name),
                  value: selected.contains(i),
                  onChanged: (v) => update(() {
                    if (v == true) {
                      selected.add(i);
                    } else {
                      selected.remove(i);
                    }
                  }),
                ),
              CheckboxListTile(
                title: Text(
                  _t(
                    'Attach original .pkt as a separate file',
                    'إرفاق ملف .pkt الأصلي بشكل منفصل',
                  ),
                ),
                subtitle: Text(
                  _t(
                    'Not redacted. It may contain passwords. Only include if safe to share.',
                    'الملف غير منقح وقد يحتوي على كلمات مرور. أرفقه فقط إذا كان آمناً للمشاركة.',
                  ),
                ),
                value: attach,
                onChanged: (v) => update(() => attach = v == true),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(_t('Cancel', 'إلغاء')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(_t('Share selection', 'مشاركة المحدد')),
            ),
          ],
        ),
      ),
    );
    if (yes != true ||
        !mounted ||
        !await _requireHandoffRevision(active, _activePath)) {
      return;
    }
    final manifest = {
      'format': 'netbuilder-reviewed-lab-v1',
      'fileSha256': active.hash,
      'assumptions': [
        'Saved-file inspection only; no live simulator result is implied.',
      ],
      'originalAttached': attach,
      'checks': [
        for (final i in selected)
          {
            'objectiveNumber': i + 1,
            'type': rows[i].objective.type.name,
            'status': rows[i].status.name,
          },
      ],
    };
    final names = ['review.json', if (attach) 'lab.pkt'];
    final params = ShareParams(
      files: [
        XFile.fromData(
          Uint8List.fromList(
            utf8.encode(const JsonEncoder.withIndent('  ').convert(manifest)),
          ),
          name: names.first,
          mimeType: 'application/json',
        ),
        if (attach)
          XFile.fromData(
            active.bytes,
            name: names.last,
            mimeType: 'application/octet-stream',
          ),
      ],
      fileNameOverrides: names,
    );
    await (widget.shareFile?.call(params) ?? SharePlus.instance.share(params));
  });
  Future<void> _shareReviewed(LabFileInspection active) => _run(() async {
    if (!await _requireHandoffRevision(active, _activePath)) return;
    PktHandoffOutcome outcome;
    try {
      final params = ShareParams(
        files: [
          XFile.fromData(
            active.bytes,
            name: active.name,
            mimeType: 'application/octet-stream',
          ),
        ],
        fileNameOverrides: [active.name],
      );
      final response =
          await (widget.shareFile?.call(params) ??
              SharePlus.instance.share(params));
      outcome = pktShareOutcome(response.status);
    } on Object {
      outcome = PktHandoffOutcome.platformFailed;
    }
    if (!mounted || !identical(active, _active)) return;
    _handoff = (
      hash: active.hash,
      platform: Platform.operatingSystem,
      outcome: outcome,
    );
  });

  String _handoffLabel(PktHandoffOutcome state) => switch (state) {
    PktHandoffOutcome.locallyReopened => _t(
      'Reopened in NetBuilder. This does not verify Packet Tracer or live behavior.',
      'فُتح الملف في NetBuilder. لا يثبت ذلك فتحه في Packet Tracer أو عمل الشبكة.',
    ),
    PktHandoffOutcome.platformAccepted => _t(
      'The platform reported a share handoff. Opening in the target app is not verified.',
      'أبلغ النظام بتسليم المشاركة. لم يُتحقق من فتح الملف في التطبيق المستهدف.',
    ),
    PktHandoffOutcome.platformDismissed => _t(
      'Share canceled. Retry or save a local copy.',
      'أُلغيت المشاركة. حاول مجددًا أو احفظ نسخة محلية.',
    ),
    PktHandoffOutcome.platformUnconfirmed => _t(
      'The platform did not confirm the share result. Retry or use Files.',
      'لم يؤكد النظام نتيجة المشاركة. حاول مجددًا أو استخدم تطبيق الملفات.',
    ),
    PktHandoffOutcome.platformFailed => _t(
      'Could not share. Retry Share file or use Save to keep a local copy.',
      'تعذّرت المشاركة. حاول مجددًا أو احفظ نسخة محلية.',
    ),
  };

  Future<void> _writeWorkingCopy(
    LabFileInspection source, {
    bool retested = false,
  }) => _run(() async {
    if (_original?.hash != widget.submission?.fileHash) {
      throw LabSubmitError(
        _t(
          'Open the exact submitted revision first.',
          'افتح النسخة المسلّمة نفسها أولاً.',
        ),
      );
    }
    final folder = await FileDialogs.instance.pickDirectoryPath(
      dialogTitle: _t(
        'Choose a folder for a new lab copy',
        'اختر مجلداً لنسخة المختبر الجديدة',
      ),
    );
    if (folder == null || folder.trim().isEmpty || !mounted) return;
    final file = await LabWorkingCopy.write(
      Directory(folder),
      source.bytes,
      retested: retested,
    );
    if (!mounted) return;
    if (retested) {
      _savedPath = file.path;
    } else {
      _workingPath = file.path;
      _notice = _t(
        'Open this working copy in Packet Tracer. Save your changes to the copy, then retest it below.',
        'افتح نسخة العمل في Packet Tracer واحفظ تعديلاتك فيها، ثم أعد اختبارها أدناه.',
      );
    }
  });

  Future<void> _save(LabFileInspection source) {
    if (widget.retest) {
      return _writeWorkingCopy(
        source,
        retested: source.hash != _original?.hash,
      );
    }
    return _saveRegular(source);
  }

  Future<void> _saveRegular(LabFileInspection source) => _run(() async {
    final sourcePath = _activePath;
    if (!await _requireHandoffRevision(source, sourcePath)) return;
    final reviewedBytes = Uint8List.fromList(source.bytes);
    final dir = await Directory.systemTemp.createTemp('nb-lab-export-');
    final local = File('${dir.path}/export.pkt');
    try {
      await local.writeAsBytes(reviewedBytes);
      final result = await PktExportService.saveToChosenFolder(
        local,
        exactSnapshot: reviewedBytes,
        suggestedName:
            '${source.name.replaceFirst(RegExp(r'\.pkt$', caseSensitive: false), '')}-copy.pkt',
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
    final view = _review(source, lab);
    if (view.grade case final score?) {
      analysis['labReview'] = [
        score.summary(arabic: widget.arabic),
        for (final row in score.results.where((result) => !result.earned))
          '${widget.arabic ? row.objective.titleAr : row.objective.title}\n'
              '${widget.arabic ? row.observedAr : row.observed}\n'
              '${widget.arabic ? row.objective.lookHereAr : row.objective.lookHere}',
        ...view.report.repair.edits,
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
    final originalFile = restored.original == null
        ? null
        : await LabFileArchive.find(record.originalHash);
    final repairedFile = restored.repaired == null
        ? null
        : await LabFileArchive.find(record.repairedHash);
    if (!mounted) return;
    setState(() {
      _savedCase = record;
      _original = restored.original;
      _comparison = restored.repaired;
      _originalPath = originalFile?.path;
      _comparisonPath = repairedFile?.path;
      _handoff = null;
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
    final picked = await FileDialogs.instance.pickFile(
      dialogTitle: side == LabCaseSide.original
          ? 'Locate original revision'
          : 'Locate repaired revision',
      type: FileType.custom,
      allowedExtensions: const ['pkt'],
    );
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
    final view = _review(source, lab);
    final grade = view.grade;
    if (grade != null) {
      final advice = view.report.repair.edits;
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
    final before = _review(original, lab).grade;
    final after = _review(revised, lab).grade;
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
  ) {
    final key = (before, after);
    if (_diffKey != key) {
      _currentDiff = [
        for (final row in LabCaseComparison.between(before, after).changes)
          row.description,
      ];
      _diffKey = key;
    }
    return _currentDiff;
  }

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
    final originalView = _originalView.forFile(source, lab, widget.starterOnly);
    final repairedView = _repairedView.forFile(
      comparison,
      lab,
      widget.starterOnly,
    );
    if (_diffKey case final previous?) {
      if (!identical(previous.$1, source) ||
          !identical(previous.$2, comparison)) {
        _diffKey = null;
        _currentDiff = const [];
      }
    }
    final grade = originalView?.grade;
    final revisedGrade = repairedView?.grade;
    final activeView = identical(active, comparison)
        ? repairedView
        : originalView;
    final activeGrade = activeView?.grade;
    final activeReport = activeView?.report;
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
            if (!widget.starterOnly && !widget.retest)
              IconButton(
                tooltip: _t(
                  'Find local .pkt files',
                  'البحث في ملفات .pkt المحلية',
                ),
                icon: const Icon(Icons.search),
                onPressed: _busy ? null : _findLocalPkt,
              ),
            if (!widget.starterOnly && !widget.retest)
              IconButton(
                tooltip: _t('Last verified file', 'آخر ملف تم التحقق منه'),
                icon: const Icon(Icons.verified_outlined),
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                        final last = await VerifiedPkt.latest();
                        final file = last == null
                            ? null
                            : await LabFileArchive.find(last.hash);
                        if (last == null || file == null) {
                          _notice = _t(
                            'No verified copy available.',
                            'لا توجد نسخة متحقق منها.',
                          );
                          return;
                        }
                        if (!context.mounted) return;
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => LabFileWorkspace(
                              initialPath: file.path,
                              initialHash: last.hash,
                              initialName: last.name,
                              arabic: widget.arabic,
                            ),
                          ),
                        );
                      }),
              ),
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
                      'Open a .pkt to inspect its saved settings. Compare a separate repair or save a copy for Packet Tracer.',
                      'افتح ملف .pkt لفحص إعداداته المحفوظة، ثم قارنه بنسخة إصلاح مستقلة أو احفظ نسخة لفتحها في Packet Tracer.',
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
                    if (source == null)
                      FilledButton.icon(
                        key: const Key('lab-file-open-pkt'),
                        onPressed: _busy
                            ? null
                            : () => _pick(comparison: false),
                        icon: const Icon(Icons.folder_open_outlined),
                        label: Text(_t('Open .pkt', 'افتح ملف .pkt')),
                      )
                    else
                      OutlinedButton.icon(
                        key: const Key('lab-file-open-pkt'),
                        onPressed: _busy
                            ? null
                            : () => _pick(comparison: false),
                        icon: const Icon(Icons.folder_open_outlined),
                        label: Text(
                          _t('Open another .pkt', 'افتح ملف .pkt آخر'),
                        ),
                      ),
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
                child: Wrap(
                  key: const Key('lab-file-revision-switcher'),
                  spacing: AppTheme.s8,
                  runSpacing: AppTheme.s8,
                  children: [
                    for (final side in LabCaseSide.values)
                      ChoiceChip(
                        selected: _view == side,
                        label: Text(
                          side == LabCaseSide.original
                              ? _t('Original', 'الأصلي')
                              : _t('Repaired', 'المُصلح'),
                        ),
                        onSelected: _busy
                            ? null
                            : (selected) {
                                if (!selected || _view == side) return;
                                setState(() {
                                  _view = side;
                                  _answer = null;
                                  _savedPath = null;
                                  _question.clear();
                                  _loadActiveEvidence();
                                });
                              },
                      ),
                  ],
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
                    key: const Key('lab-file-active-source'),
                    _activePath != null
                        ? _t(
                            'Opened file • Saved snapshot, not a live test',
                            'ملف مفتوح • لقطة محفوظة وليست اختباراً حياً',
                          )
                        : _view == LabCaseSide.repaired
                        ? _t(
                            'Repair draft • Save a copy to open it in Packet Tracer',
                            'مسودة إصلاح • احفظ نسخة لفتحها في Packet Tracer',
                          )
                        : _t(
                            'Generated starter • Save a copy to open it in Packet Tracer',
                            'ملف بداية مُنشأ • احفظ نسخة لفتحها في Packet Tracer',
                          ),
                  ),
                  Wrap(
                    spacing: AppTheme.s8,
                    runSpacing: AppTheme.s8,
                    children: [
                      if (!widget.retest || _view == LabCaseSide.repaired)
                        FilledButton.icon(
                          key: const Key('lab-file-save-copy'),
                          onPressed: _busy ? null : () => _save(active),
                          icon: const Icon(Icons.save_alt_outlined),
                          label: Text(_t('Save a .pkt copy', 'احفظ نسخة .pkt')),
                        ),
                      if (widget.retest && source != null)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _writeWorkingCopy(source),
                          child: Text(
                            _t('Create working copy', 'أنشئ نسخة عمل'),
                          ),
                        ),
                      if (!widget.starterOnly && source != null)
                        OutlinedButton.icon(
                          key: const Key('lab-file-open-repaired'),
                          onPressed: _busy
                              ? null
                              : () => _pick(comparison: true),
                          icon: const Icon(Icons.compare_arrows_outlined),
                          label: Text(
                            widget.retest
                                ? _t(
                                    'Retest saved copy',
                                    'أعد اختبار النسخة المحفوظة',
                                  )
                                : _t(
                                    'Open repaired .pkt',
                                    'افتح ملف .pkt المُصلح',
                                  ),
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
                  if (!widget.retest)
                    Text(
                      _t(
                        'To keep the original, choose a new name or folder when saving.',
                        'للاحتفاظ بالأصل، اختر اسماً جديداً أو مجلداً آخر عند الحفظ.',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  if (widget.retest && _workingPath != null)
                    SelectableText(
                      _workingPath!,
                      textDirection: TextDirection.ltr,
                    ),
                  Text(
                    _t(
                      '${active.evidence.devices.length} devices · ${active.evidence.links.length} cables',
                      '${active.evidence.devices.length} أجهزة · ${active.evidence.links.length} كبلات',
                    ),
                  ),
                  if (!active.evidence.inventoryComplete ||
                      !active.evidence.decoded)
                    ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: Text(
                        _t(
                          'Partial inventory · read-only',
                          'جرد جزئي · للقراءة فقط',
                        ),
                      ),
                      subtitle: Text(
                        _t(
                          'Only recovered devices and cables are counted here. Missing devices, ports, VLAN membership and live connectivity are not verified. The original file is unchanged.',
                          'يعرض هذا القسم الأجهزة والكابلات المقروءة فقط. لم يتم التحقق من العناصر المفقودة أو شبكات VLAN أو الاتصال المباشر. الملف الأصلي لم يتغير.',
                        ),
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (!widget.starterOnly &&
                          !widget.retest &&
                          _canReviewStaticRoute(active, activeReport))
                        OutlinedButton.icon(
                          key: const ValueKey('pkt-review-static-route'),
                          onPressed: _busy
                              ? null
                              : () => _reviewStaticRoute(active),
                          icon: const Icon(Icons.alt_route),
                          label: Text(
                            _t(
                              'Review static route change',
                              'راجع تعديل مسار ثابت',
                            ),
                          ),
                        ),
                      if (_activePath != null &&
                          !widget.starterOnly &&
                          !widget.retest)
                        OutlinedButton(
                          onPressed: _busy ? null : () => _reopenLocal(active),
                          child: Text(
                            _t('Reopen locally', 'إعادة الفتح محليًا'),
                          ),
                        ),
                      OutlinedButton(
                        child: Text(
                          _t('Saved topology checks', 'فحص بنية الملف'),
                        ),
                        onPressed: () {
                          final findings = reopenedTopologyFindings(
                            active.evidence,
                          );
                          showDialog<void>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: Text(
                                _t('Saved topology checks', 'فحص بنية الملف'),
                              ),
                              content: SizedBox(
                                width: 450,
                                child: ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: findings.isEmpty
                                      ? 1
                                      : findings.length,
                                  itemBuilder: (_, i) => ListTile(
                                    title: Text(
                                      findings.isEmpty
                                          ? _t(
                                              'No device-reference or cable-port conflict found in the saved inventory. This is not a live connectivity test.',
                                              'لم يظهر تعارض في الأجهزة أو التوصيلات المحفوظة. هذا ليس اختبار اتصال مباشر.',
                                            )
                                          : findings[i],
                                    ),
                                  ),
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(c),
                                  child: Text(_t('Close', 'إغلاق')),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _shareReviewPack(active, lab),
                        child: Text(
                          _t('Share review pack', 'مشاركة حزمة المراجعة'),
                        ),
                      ),
                      OutlinedButton(
                        onPressed: _busy ? null : () => _shareReviewed(active),
                        child: Text(_t('Share file', 'مشاركة الملف')),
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
                      if (!widget.starterOnly && !widget.retest)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.fact_check_outlined),
                          label: Text(
                            _t('Reopen checklist', 'قائمة التحقق بعد الفتح'),
                          ),
                          onPressed: _busy
                              ? null
                              : () => _run(() async {
                                  if (await showPktChecklist(
                                    context,
                                    active,
                                    widget.arabic,
                                  )) {
                                    await VerifiedPkt.keep(active);
                                    _notice = _t(
                                      'User-verified copy retained locally.',
                                      'حفظت النسخة المتحقق منها محلياً.',
                                    );
                                  }
                                }),
                        ),
                    ],
                  ),
                  if (_handoff case final receipt?
                      when receipt.hash == active.hash)
                    Text(
                      '${_t('Handoff receipt', 'إيصال التسليم')} · ${receipt.platform} · ${receipt.hash.substring(0, 12)}\n'
                      '${_handoffLabel(receipt.outcome)}',
                      key: const Key('pkt-handoff-receipt'),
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
                OutlinedButton.icon(
                  icon: const Icon(Icons.fact_check_outlined),
                  onPressed: _busy
                      ? null
                      : () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => LabReviewScreen(
                              original: source,
                              revised: comparison,
                              arabic: widget.arabic,
                            ),
                          ),
                        ),
                  label: Text(
                    _t('Lab acceptance review', 'مراجعة اختبارات المختبر'),
                  ),
                ),
                if (comparison != null)
                  AppPanel(
                    title: _t('Compare revisions', 'قارن النسختين'),
                    children: [
                      Text(
                        '${_t('Original revision', 'النسخة الأصلية')}: '
                        '${source.name} (${source.hash.substring(0, 12)})',
                      ),
                      Text(
                        '${_t('Repaired revision', 'النسخة المُصلحة')}: '
                        '${comparison.name} (${comparison.hash.substring(0, 12)})',
                      ),
                      for (final change in {
                        ..._changes,
                        ..._topologyDiff(source, comparison),
                      })
                        Text('• $change'),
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
                      '${_t('Native saved-file evidence', 'دليل الملف الأصلي المحفوظ')} · '
                      '${activeGrade == null || activeGrade.results.isEmpty || activeGrade.assessed == 0 ? _t('Not assessed', 'لم يُقيّم') : activeGrade.summary(arabic: widget.arabic)}',
                    ),
                    if (widget.submission case final submission?)
                      Text(
                        LabEvidenceBinding.forFile(
                          submission.fileHash,
                          active.hash,
                        ).label(arabic: widget.arabic),
                        key: const ValueKey('submission-revision-binding'),
                      ),
                    if (_evidenceByHash.isNotEmpty && !_evidenceProvided)
                      Text(
                        _t(
                          'Pasted output is stale for this revision; it belongs to a different file.',
                          'المخرجات الملصقة قديمة لهذه النسخة؛ فهي تخص ملفاً مختلفاً.',
                        ),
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
                      '${_nextVerificationStep(activeGrade)}',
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
                        } else {
                          _evidenceByHash.remove(active.hash);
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
