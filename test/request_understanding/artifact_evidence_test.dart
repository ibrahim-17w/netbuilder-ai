import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/request_coverage.dart';
import 'package:net_builder/models/request_requirement.dart';
import 'package:net_builder/services/request_understanding/artifact_evidence_service.dart';
import 'package:net_builder/services/request_understanding/build_action_identity.dart';
import 'package:net_builder/services/request_understanding/coverage_checker.dart';

final String _hash = List.filled(64, 'a').join();

NetworkIntent _plan() => const NetworkIntent(
  projectName: 'P1',
  nodes: [NetNode(name: 'PC1', type: 'pc')],
);

Requirement _pcCount(
  int total, {
  RequirementPhase phase = RequirementPhase.artifact,
}) => Requirement(
  id: 'pc-count',
  subject: 'pc',
  property: 'deviceCount',
  value: total,
  scope: RequirementScope.project('P1'),
  phase: phase,
);

BuildActionIdentity _action(Requirement requirement) =>
    BuildActionIdentity.forPlan(
      plan: _plan(),
      requirements: [requirement],
      target: 'packet-tracer',
    );

Map<String, dynamic> _audit({
  String hash = '',
  String binding = ArtifactEvidenceService.hashBinding,
  int pcs = 1,
  bool inventoryComplete = true,
}) => {
  'artifactHash': hash.isEmpty ? _hash : hash,
  'hashBinding': binding,
  'mode': 'offline',
  'inventoryComplete': inventoryComplete,
  'deviceCount': pcs,
  'devices': [
    for (var index = 0; index < pcs; index++)
      {
        'name': 'PC${index + 1}',
        'type': 'pc',
        'interfaces': const [],
        'services': const [],
      },
  ],
};

void main() {
  test('a bound saved-byte audit verifies a matching requirement', () {
    final requirement = _pcCount(1);
    final action = _action(requirement);
    final result = ArtifactEvidenceService.completeAudit(
      action: action,
      requirements: [requirement],
      audit: _audit(),
      planning: CoverageChecker.check(
        plan: _plan(),
        target: 'packet-tracer',
        requirements: [requirement],
      ),
      checkedAt: DateTime.utc(2026),
    );
    expect(result.isBound, isTrue);
    final row = result.coverage.forRequirement('pc-count')!;
    expect(row.planning, PlanningStatus.satisfied);
    expect(row.delivery, DeliveryStatus.verified);
    expect(row.evidence, isNotEmpty);
    expect(row.evidence.last.artifactHash, _hash);
    expect(result.verified, isTrue);
  });

  test('a differing saved count is a mismatch, not a pass', () {
    final requirement = _pcCount(1);
    final result = ArtifactEvidenceService.completeAudit(
      action: _action(requirement),
      requirements: [requirement],
      audit: _audit(pcs: 2),
      checkedAt: DateTime.utc(2026),
    );
    expect(
      result.coverage.forRequirement('pc-count')!.delivery,
      DeliveryStatus.mismatch,
    );
    expect(result.verified, isFalse);
  });

  test('a generator-style claim without the decoder binding is unverified', () {
    final requirement = _pcCount(1);
    final result = ArtifactEvidenceService.completeAudit(
      action: _action(requirement),
      requirements: [requirement],
      audit: _audit(binding: 'generator-report-v1'),
      checkedAt: DateTime.utc(2026),
    );
    expect(result.isBound, isFalse);
    expect(
      result.coverage.forRequirement('pc-count')!.delivery,
      DeliveryStatus.unverified,
    );
  });

  test('an incomplete inventory does not verify anything', () {
    final requirement = _pcCount(1);
    final result = ArtifactEvidenceService.completeAudit(
      action: _action(requirement),
      requirements: [requirement],
      audit: _audit(inventoryComplete: false),
      checkedAt: DateTime.utc(2026),
    );
    expect(
      result.coverage.forRequirement('pc-count')!.delivery,
      DeliveryStatus.unverified,
    );
  });

  test('a live requirement stays unverified after an offline read', () {
    final requirement = _pcCount(1, phase: RequirementPhase.liveVerification);
    final result = ArtifactEvidenceService.completeAudit(
      action: _action(requirement),
      requirements: [requirement],
      audit: _audit(),
      checkedAt: DateTime.utc(2026),
    );
    final row = result.coverage.forRequirement('pc-count')!;
    expect(row.delivery, DeliveryStatus.unverified);
    expect(row.evidence.last.phase, RequirementPhase.artifact);
    expect(row.evidence.last.explanation, contains('live check'));
  });

  test('refresh downgrades evidence when the saved bytes change', () {
    final requirement = _pcCount(1);
    final action = _action(requirement);
    final result = ArtifactEvidenceService.completeAudit(
      action: action,
      requirements: [requirement],
      audit: _audit(),
      checkedAt: DateTime.utc(2026),
    );
    final fresh = ArtifactEvidenceService.refresh(
      coverage: result.coverage,
      currentAction: action,
      currentArtifactHash: _hash,
    );
    expect(fresh.forRequirement('pc-count')!.delivery, DeliveryStatus.verified);
    final stale = ArtifactEvidenceService.refresh(
      coverage: result.coverage,
      currentAction: action,
      currentArtifactHash: List.filled(64, 'b').join(),
    );
    expect(
      stale.forRequirement('pc-count')!.delivery,
      DeliveryStatus.unverified,
    );
    expect(stale.forRequirement('pc-count')!.explanation, contains('Stale'));
  });
}
