import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path_provider/path_provider.dart';

import '../pkt/on_device_pkt_builder.dart';
import '../pkt/pkt_capture_analysis.dart';
import 'graded_lab_catalog.dart';
import 'lab_evidence.dart';
import 'lab_grading.dart';

/// A submission is not a .pkt this app can grade.
class LabSubmitError implements Exception {
  final String message;
  final String kind;

  const LabSubmitError(this.message, {this.kind = 'invalid'});

  @override
  String toString() => message;
}

/// The learner cancelled while the save was being read.
class LabSubmitCancelled implements Exception {
  const LabSubmitCancelled();

  @override
  String toString() => 'Grading cancelled.';
}

enum LabSubmitStage { reading, decoding, grading, done }

class LabFileInspection {
  final String name;
  final Uint8List bytes;
  final LabEvidence evidence;
  final Map<String, dynamic> audit;

  const LabFileInspection(this.name, this.bytes, this.evidence, this.audit);

  String get hash => evidence.artifactHash;

  LabGrade grade(GradedLab lab, {DateTime? at}) => LabGrader.grade(
    labId: lab.id,
    labTitle: lab.title,
    labTitleAr: lab.titleAr,
    rubricVersion: lab.rubricVersion,
    objectives: lab.objectives,
    evidence: evidence,
    fileHash: hash,
    fileName: name,
    at: at,
  );
}

class LabFileArchive {
  const LabFileArchive._();

  /// The folder that owns archived revisions.
  ///
  /// [root] lets tests and other local stores point at a scratch directory;
  /// the app always uses the platform support directory.
  static Future<Directory> _support({Directory? root}) async =>
      root ?? await getApplicationSupportDirectory();

  static Future<File?> find(String hash, {Directory? root}) async {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) return null;
    final support = await _support(root: root);
    final file = File('${support.path}/lab-files/$hash.pkt');
    return await file.exists() ? file : null;
  }

  static Future<File> keep(
    LabFileInspection inspection, {
    Directory? root,
    bool replaceCorrupt = false,
  }) async {
    if (crypto.sha256.convert(inspection.bytes).toString() != inspection.hash) {
      throw const LabSubmitError(
        'The submission bytes do not match their fingerprint.',
      );
    }
    final support = await _support(root: root);
    final dir = await Directory(
      '${support.path}/lab-files',
    ).create(recursive: true);
    final output = File('${dir.path}/${inspection.hash}.pkt');
    if (await output.exists()) {
      final matches =
          await output.length() == inspection.bytes.length &&
          (await crypto.sha256.bind(output.openRead()).single).toString() ==
              inspection.hash;
      if (matches) return output;
      if (!replaceCorrupt) {
        throw const LabSubmitError(
          'The archived submission does not match its fingerprint.',
        );
      }
    }
    final scratch = await dir.createTemp('write-');
    final file = File('${scratch.path}/upload.pkt');
    try {
      await file.writeAsBytes(inspection.bytes, flush: true);
      await file.rename(output.path);
      return output;
    } finally {
      if (await file.exists()) await file.delete();
      await scratch.delete();
    }
  }
}

/// Grade the exact bytes the learner picked.
///
/// The file is read once. That buffer is hashed and decoded, and the grade
/// carries its SHA-256, so a NetBuilder plan, an imported default, a rebuilt
/// file or a chat answer can never stand in for the submitted evidence.
///
/// Decoding runs on a background isolate; the UI thread only paints progress.
class LabSubmissionService {
  const LabSubmissionService._();

  static Future<LabGrade> gradeFile({
    required GradedLab lab,
    required String path,
    String name = '',
    bool Function()? isCancelled,
    void Function(LabSubmitStage stage)? onStage,
    DateTime? at,
    bool keepFile = false,
  }) async {
    final submission = await inspectAndGrade(
      lab: lab,
      path: path,
      name: name,
      isCancelled: isCancelled,
      onStage: onStage,
      at: at,
      keepFile: keepFile,
    );
    return submission.grade;
  }

  /// Inspect the picked bytes once, then grade that same inspection.
  ///
  /// The compatibility report and the grade are both built from
  /// [LabFileInspection], so the version, inventory and score cannot describe
  /// a different read of the file.
  static Future<({LabFileInspection inspection, LabGrade grade})>
  inspectAndGrade({
    required GradedLab lab,
    required String path,
    String name = '',
    bool Function()? isCancelled,
    void Function(LabSubmitStage stage)? onStage,
    DateTime? at,
    bool keepFile = false,
  }) async {
    final inspection = await inspectFile(
      path: path,
      name: name,
      project: lab.id,
      isCancelled: isCancelled,
      onStage: onStage,
    );
    if (keepFile) {
      try {
        await LabFileArchive.keep(inspection);
      } on Exception {
        // The grade can still be saved; the workspace asks for the original
        // file again if a local archived copy is unavailable.
      }
    }
    onStage?.call(LabSubmitStage.grading);
    final grade = inspection.grade(lab, at: at);
    onStage?.call(LabSubmitStage.done);
    return (inspection: inspection, grade: grade);
  }

  static Future<LabFileInspection> inspectFile({
    required String path,
    String name = '',
    String project = '',
    bool Function()? isCancelled,
    void Function(LabSubmitStage stage)? onStage,
  }) async {
    void cancelled() {
      if (isCancelled?.call() == true) throw const LabSubmitCancelled();
    }

    onStage?.call(LabSubmitStage.reading);
    final file = File(path);
    final label = name.trim().isEmpty ? _baseName(path) : name.trim();
    late final Uint8List bytes;
    try {
      if (!await file.exists()) {
        throw LabSubmitError(
          '`$label` is no longer on this device. Pick it again from the '
          'folder it was saved in.',
          kind: 'missing',
        );
      }
      final length = await file.length();
      if (length == 0) {
        throw LabSubmitError(
          '`$label` is empty (0 bytes), so there is no configuration to '
          'grade.',
          kind: 'empty',
        );
      }
      if (length > PktCaptureAnalysis.maxBytes) {
        throw LabSubmitError(
          '`$label` is ${_size(length)}; the grader stops at '
          '${_size(PktCaptureAnalysis.maxBytes)}.',
          kind: 'too-large',
        );
      }
      // The exact same buffer is used for hashing and decoding.
      bytes = await file.readAsBytes();
    } on FileSystemException catch (error) {
      throw LabSubmitError(
        '`$label` could not be opened'
        '${error.osError == null ? '' : ' (${error.osError!.message})'}. '
        'Move it somewhere this app can read and try again.',
        kind: 'unreadable',
      );
    }

    cancelled();
    if (bytes.isEmpty || bytes.length > PktCaptureAnalysis.maxBytes) {
      throw LabSubmitError(
        '`$label` changed size while it was being read. '
        'Save it and pick it again.',
        kind: 'size-changed',
      );
    }
    onStage?.call(LabSubmitStage.decoding);
    final inspection = await inspectBytes(
      bytes,
      label,
      path: path,
      project: project,
    );
    cancelled();
    return inspection;
  }

  static Future<LabFileInspection> inspectBytes(
    Uint8List bytes,
    String label, {
    String path = '',
    String project = '',
  }) async {
    if (bytes.isEmpty || bytes.length > PktCaptureAnalysis.maxBytes) {
      throw const LabSubmitError('Choose a nonempty file under 80 MB.');
    }
    return Isolate.run(() => _inspectSnapshot(bytes, label, path, project));
  }

  // One worker owns the immutable-for-this-operation byte snapshot. Fingerprint,
  // inspection and evidence projection all run there; the verified result and
  // its original input travel back together on isolate exit. No receipt/cache
  // is consulted when explicitly opening or verifying a new file.
  static LabFileInspection _inspectSnapshot(
    Uint8List bytes,
    String label,
    String path,
    String project,
  ) {
    final hash = crypto.sha256.convert(bytes).toString();
    Map<String, dynamic> analysis;
    try {
      analysis = _auditSubmission(bytes, label, path, project);
    } on Object catch (error) {
      throw LabSubmitError(
        '`$label` could not be decoded on this device: $error',
        kind: 'decode',
      );
    }
    final probe = analysis['probe'];
    if (probe is! Map || probe['isPkt'] != true) {
      final message = probe is Map ? '${probe['message'] ?? ''}' : '';
      throw LabSubmitError(
        message.trim().isEmpty
            ? '`$label` is not a Packet Tracer .pkt save this app can read.'
            : message,
        kind: 'format',
      );
    }
    final audit = analysis['audit'];
    if (audit is! Map) {
      throw LabSubmitError(
        '`$label` was recognised as a save but produced no readable '
        'inventory.',
        kind: 'unreadable',
      );
    }
    final auditMap = Map<String, dynamic>.from(audit);
    final decoderHash = '${auditMap['artifactHash'] ?? ''}';
    if (decoderHash != hash) {
      throw const LabSubmitError(
        'The decoder read different bytes than the ones that were hashed, so '
        'this grade cannot be tied to your file. Nothing was saved; try '
        'submitting it again.',
        kind: 'hash',
      );
    }

    return LabFileInspection(
      label,
      bytes,
      LabEvidence.fromAudit(auditMap),
      auditMap,
    );
  }

  // Keep this closure outside gradeFile's lexical scope. Its progress and
  // cancellation callbacks can capture Flutter state that cannot be sent.
  static Map<String, dynamic> _auditSubmission(
    Uint8List bytes,
    String label,
    String path,
    String labId,
  ) {
    final probe = PktCaptureAnalysis.identifyBytes(bytes, name: label);
    return {
      'probe': probe,
      'audit': probe['isPkt'] == true
          ? OnDevicePktBuilder.auditReport(
              bytes,
              path: path,
              project: labId,
              includeConfigs: true,
            )
          : null,
    };
  }

  static String _size(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '$bytes bytes';
  }

  static String _baseName(String path) {
    final parts = path.split(RegExp(r'[/\\]'));
    return parts.isEmpty ? path : parts.last;
  }
}
