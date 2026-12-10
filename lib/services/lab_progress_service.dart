import 'dart:convert';
import '../models/network_intent.dart';
import 'lab_catalog.dart';
import 'memory_service.dart';

class LabProgressService {
  final MemoryService memory;
  LabProgressService(this.memory);

  /// Reads a stored progress row. Guided plan labs resolve through
  /// [LabCatalog]; interactive Break-Fix labs write `breakfix:<scenario>`
  /// rows of their own and are read back by the same call.
  Future<Map<String, dynamic>?> load(String id) async {
    if (LabCatalog.byId(id) == null && !id.startsWith('breakfix:')) {
      return null;
    }
    return _loadRow(id);
  }

  Future<Map<String, dynamic>?> _loadRow(String id) async {
    final raw = await memory.readPref('lab-progress:$id');
    return raw == null ? null : Map<String, dynamic>.from(jsonDecode(raw));
  }

  /// Records one result.
  ///
  /// A guided-lab attempt passes [lab] and [plan] and is graded here; an
  /// interactive lab that already graded its own fix passes [labId], [passed]
  /// and [total] instead (Break-Fix labs use `breakfix:<scenario id>`).
  Future<void> record({
    GuidedLab? lab,
    NetworkIntent? plan,
    int? buildId,
    bool hintUsed = false,
    String? labId,
    int? passed,
    int? total,
  }) async {
    if (!memory.ready) throw StateError('Local history is unavailable.');
    if (labId != null) {
      final previous = await _loadRow(labId) ?? const <String, dynamic>{};
      final attempts = [
        ...(previous['attempts'] as List? ?? const []),
        {
          'passed': passed ?? 0,
          'total': total ?? 0,
          'at': DateTime.now().toUtc().toIso8601String(),
        },
      ];
      await memory.setPref(
        'lab-progress:$labId',
        jsonEncode({
          'lab': labId,
          'passed': passed ?? 0,
          'total': total ?? 0,
          'hintsUsed':
              (previous['hintsUsed'] as num? ?? 0) + (hintUsed ? 1 : 0),
          'attempts': attempts
              .skip(attempts.length > 20 ? attempts.length - 20 : 0)
              .toList(),
        }),
      );
      return;
    }
    if (lab == null || plan == null) {
      throw ArgumentError(
        'Pass a guided lab and plan, or a labId with passed/total.',
      );
    }
    final previous = await load(lab.id) ?? {};
    final grade = LabGrader.grade(lab, plan);
    final attempts = [
      ...(previous['attempts'] as List? ?? []),
      {
        'revision': plan.revision,
        'passed': grade.passed,
        'total': grade.results.length,
        'at': DateTime.now().toUtc().toIso8601String(),
      },
    ];
    await memory.setPref(
      'lab-progress:${lab.id}',
      jsonEncode({
        'lab': lab.id,
        'project': plan.projectName,
        'plan': plan.toPlannerJson(),
        'buildId': ?buildId,
        'passed': grade.passed,
        'total': grade.results.length,
        'completedObjectives': [
          for (final r in grade.results)
            if (r.ok) r.step.title,
        ],
        'hintsUsed': (previous['hintsUsed'] as num? ?? 0) + (hintUsed ? 1 : 0),
        'attempts': attempts
            .skip(attempts.length > 20 ? attempts.length - 20 : 0)
            .toList(),
      }),
    );
  }
}
