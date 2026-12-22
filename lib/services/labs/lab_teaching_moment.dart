import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'lab_attempt_store.dart';

/// Separate local app storage: never part of MemoryService's app memory,
/// submissions, grade serialization, receipts, or recap/export data.
class LabTeachingMoment {
  const LabTeachingMoment({
    required this.attemptId,
    required this.index,
    required this.criterionId,
    required this.title,
    required this.titleAr,
    required this.at,
    required this.note,
  });

  final String attemptId;
  final int index;
  final String criterionId;
  final String title;
  final String titleAr;
  final String at;
  final String note;

  String get key => jsonEncode([attemptId, index, criterionId]);

  bool matches(LabAttempt attempt) =>
      attempt.id == attemptId &&
      !attempt.isExam &&
      index >= 0 &&
      index < attempt.grade.results.length &&
      attempt.grade.results[index].objective.id == criterionId;

  Map<String, Object> _toJson() => {
    'attempt': attemptId,
    'index': index,
    'criterion': criterionId,
    'title': title,
    'titleAr': titleAr,
    'at': at,
    'note': note,
  };

  static LabTeachingMoment? _parse(Object? raw) {
    if (raw is! Map || raw['index'] is! int) return null;
    for (final key in [
      'attempt',
      'criterion',
      'title',
      'titleAr',
      'at',
      'note',
    ]) {
      if (raw[key] is! String) return null;
    }
    final index = raw['index'] as int;
    if (index < 0 ||
        index >= 256 ||
        (raw['attempt'] as String).isEmpty ||
        (raw['criterion'] as String).isEmpty ||
        (raw['note'] as String).length > 500) {
      return null;
    }
    return LabTeachingMoment(
      attemptId: raw['attempt'] as String,
      index: index,
      criterionId: raw['criterion'] as String,
      title: raw['title'] as String,
      titleAr: raw['titleAr'] as String,
      at: raw['at'] as String,
      note: raw['note'] as String,
    );
  }
}

class LabTeachingMomentStore {
  const LabTeachingMomentStore();

  static Future<void> _writes = Future<void>.value();
  static const limit = 48;
  String _storageKey(String labId) =>
      'private-local-teaching-moments.v1:$labId';

  Future<List<LabTeachingMoment>> load(String labId) async {
    final prefs = await SharedPreferences.getInstance();
    return _load(prefs, labId);
  }

  List<LabTeachingMoment> _load(SharedPreferences prefs, String labId) {
    final raw = prefs.getString(_storageKey(labId));
    if (raw == null) return [];
    final data = jsonDecode(raw);
    if (data is! List) {
      throw const FormatException('Invalid teaching bookmarks.');
    }
    final rows = data.map(LabTeachingMoment._parse).toList();
    if (rows.any((row) => row == null)) {
      throw const FormatException('Invalid teaching bookmark.');
    }
    return rows.whereType<LabTeachingMoment>().toList();
  }

  Future<LabTeachingMoment> save(
    LabAttempt attempt,
    int index,
    String note,
  ) async {
    if (attempt.isExam ||
        attempt.id.isEmpty ||
        attempt.labId.isEmpty ||
        index < 0 ||
        index >= 256 ||
        index >= attempt.grade.results.length ||
        note.length > 500) {
      throw ArgumentError('Choose one criterion from a saved Study attempt.');
    }
    final target = attempt.grade.results[index].objective;
    if (target.id.isEmpty) {
      throw ArgumentError('This criterion has no saved identity.');
    }
    final moment = LabTeachingMoment(
      attemptId: attempt.id,
      index: index,
      criterionId: target.id,
      title: target.title,
      titleAr: target.titleAr,
      at: attempt.at,
      note: note.trim(),
    );
    await _edit(attempt.labId, (rows) {
      if (rows.length >= limit && !rows.any((row) => row.key == moment.key)) {
        throw StateError('Remove a bookmark before adding another.');
      }
      return [moment, ...rows.where((row) => row.key != moment.key)];
    });
    return moment;
  }

  Future<void> remove(String labId, String key) =>
      _edit(labId, (rows) => rows.where((row) => row.key != key).toList());

  Future<void> _edit(
    String labId,
    List<LabTeachingMoment> Function(List<LabTeachingMoment>) edit,
  ) {
    final update = _writes.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final rows = edit(_load(prefs, labId));
      if (!await prefs.setString(
        _storageKey(labId),
        jsonEncode(rows.map((row) => row._toJson()).toList()),
      )) {
        throw StateError('Local bookmarks could not be saved.');
      }
    });
    _writes = update.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return update;
  }
}
