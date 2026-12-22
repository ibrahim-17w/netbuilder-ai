import 'dart:convert';

import '../models/build_record.dart';
import '../models/network_intent.dart';
import 'offline_project_checks.dart';
import 'plan_version_service.dart';
import 'project_checks.dart';

/// Summarizes metadata only. No saved plan, file, or evidence is modified.
class RevisionRestoreImpact {
  final int restoredNotes;
  final int latestOnlyNotes;
  final int? savedChecks;
  final int staleChecks;
  final List<String> staleCheckLabels;
  final bool hasModeledRun;
  final bool modeledRunStale;
  final bool restoresRequest;

  const RevisionRestoreImpact._({
    required this.restoredNotes,
    required this.latestOnlyNotes,
    required this.savedChecks,
    required this.staleChecks,
    required this.staleCheckLabels,
    required this.hasModeledRun,
    required this.modeledRunStale,
    required this.restoresRequest,
  });

  static RevisionRestoreImpact describe({
    required BuildRecord original,
    required BuildRecord? latest,
    List<ProjectCheck>? checks,
    OfflineCheckRun? lastModeledRun,
  }) {
    NetworkIntent plan(BuildRecord row) => NetworkIntent.fromJson(
      Map<String, dynamic>.from(jsonDecode(row.intentJson) as Map),
    );
    final target = plan(original);
    final current = latest == null ? target : plan(latest);
    final stale =
        checks?.where((row) => row.statusFor(target) == 'stale').toList() ??
        const <ProjectCheck>[];
    return RevisionRestoreImpact._(
      restoredNotes: target.notes.length,
      latestOnlyNotes: current.notes
          .toSet()
          .difference(target.notes.toSet())
          .length,
      savedChecks: checks?.length,
      staleChecks: stale.length,
      staleCheckLabels: List.unmodifiable(
        stale.take(5).map((row) => row.label),
      ),
      hasModeledRun: lastModeledRun != null,
      modeledRunStale:
          lastModeledRun != null && lastModeledRun.revision != target.revision,
      restoresRequest: PlanVersionService.requestOutcomeOf(original) != null,
    );
  }
}
