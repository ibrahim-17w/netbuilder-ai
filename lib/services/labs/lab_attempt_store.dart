import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../memory_service.dart';
import 'graded_lab_catalog.dart';
import 'lab_grading.dart';

/// One saved grading run: the file it graded, the rubric version, and every
/// objective result that was shown at the time.
///
/// The objective snapshot is stored with the grade so reopening an old attempt
/// shows what the learner actually saw, even after a catalog's rubric text is
/// revised. [fileHash] and [rubricVersion] are the identity of the run.
class LabAttempt {
  final String id;
  final String labId;
  final String at;
  final LabMode mode;
  final int durationSeconds;
  final bool timed;
  final LabGrade grade;

  const LabAttempt({
    required this.id,
    required this.labId,
    required this.at,
    required this.mode,
    required this.durationSeconds,
    required this.timed,
    required this.grade,
  });

  bool get isExam => mode == LabMode.exam;

  String get shortHash => grade.fileHash.length <= 10
      ? grade.fileHash
      : grade.fileHash.substring(0, 10);

  Map<String, dynamic> toJson() => {
    'id': id,
    'labId': labId,
    'at': at,
    'mode': mode.name,
    'durationSeconds': durationSeconds,
    'timed': timed,
    'grade': grade.toJson(),
  };

  factory LabAttempt.fromJson(Map<String, dynamic> json) => LabAttempt(
    id: '${json['id'] ?? ''}',
    labId: '${json['labId'] ?? ''}',
    at: '${json['at'] ?? ''}',
    mode: LabMode.values.firstWhere(
      (value) => value.name == json['mode'],
      orElse: () => LabMode.practice,
    ),
    durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
    timed: json['timed'] == true,
    grade: LabGrade.fromJson(
      Map<String, dynamic>.from(
        (json['grade'] as Map?) ?? const <String, dynamic>{},
      ),
    ),
  );
}

/// Attempts are local history: one pref key per assignment, newest first.
///
/// The key is namespaced away from `lab-progress:<id>`, which still holds the
/// older saved-plan attempts. Opening those continues to work; they are never
/// rewritten into file submissions.
class LabAttemptStore {
  static const maxAttempts = 30;

  final MemoryService memory;

  const LabAttemptStore(this.memory);

  String _key(String labId) => 'graded-lab-attempts:$labId';

  static final _mutations = Expando<Map<String, Future<void>>>();

  Future<T> _mutate<T>(String labId, Future<T> Function() action) {
    final pending = _mutations[memory] ??= {};
    final job = (pending[labId] ?? Future.value()).then((_) => action());
    final guard = job.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    pending[labId] = guard;
    unawaited(
      guard.then((_) {
        if (identical(pending[labId], guard)) pending.remove(labId);
      }),
    );
    return job;
  }

  /// Removes only the exact history record; archived .pkt, original .pkt,
  /// shared case references and other assignments are not touched.
  Future<bool> remove(String labId, String attemptId) =>
      _mutate(labId, () async {
        if (!memory.ready) throw StateError('Local history is unavailable.');
        if (labId.isEmpty || attemptId.isEmpty) return false;
        final raw = await memory.readPref(_key(labId));
        if (raw == null || raw.trim().isEmpty) return false;
        final rows = jsonDecode(raw);
        if (rows is! List || rows.any((row) => row is! Map)) {
          throw const FormatException('Saved attempts could not be read.');
        }
        bool matches(dynamic row) =>
            row['id'] == attemptId && row['labId'] == labId;
        if (rows.where(matches).length != 1) return false;
        await memory.setPref(
          _key(labId),
          jsonEncode(rows.where((row) => !matches(row)).toList()),
        );
        return true;
      });

  Future<List<LabAttempt>> load(String labId) async {
    final raw = await memory.readPref(_key(labId));
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final row in decoded)
          if (row is Map) LabAttempt.fromJson(Map<String, dynamic>.from(row)),
      ]..sort((a, b) => b.at.compareTo(a.at));
    } catch (_) {
      return const [];
    }
  }

  Future<LabAttempt?> latest(String labId) async {
    final attempts = await load(labId);
    return attempts.firstOrNull;
  }

  Future<LabAttempt?> byId(String labId, String attemptId) async {
    for (final attempt in await load(labId)) {
      if (attempt.id == attemptId) return attempt;
    }
    return null;
  }

  Future<LabAttempt> record({
    required GradedLab lab,
    required LabGrade grade,
    LabMode mode = LabMode.practice,
    int durationSeconds = 0,
    bool timed = false,
  }) => _mutate(lab.id, () async {
    if (!memory.ready) throw StateError('Local history is unavailable.');
    final previous = await load(lab.id);
    final attempt = LabAttempt(
      id: const Uuid().v4(),
      labId: lab.id,
      at: grade.gradedAt,
      mode: mode,
      durationSeconds: durationSeconds,
      timed: timed,
      grade: grade,
    );
    final rows = [attempt, ...previous].take(maxAttempts).toList();
    await memory.setPref(
      _key(lab.id),
      jsonEncode([for (final row in rows) row.toJson()]),
    );
    return attempt;
  });

  /// The best assessed result, ignoring runs where nothing was assessed.
  LabAttempt? best(List<LabAttempt> attempts, {LabMode? mode}) {
    LabAttempt? best;
    for (final attempt in attempts) {
      if (mode != null && attempt.mode != mode) continue;
      if (attempt.grade.assessed == 0) continue;
      if (best == null || attempt.grade.earned > best.grade.earned) {
        best = attempt;
      }
    }
    return best;
  }
}
