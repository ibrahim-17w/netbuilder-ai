import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/pkt_verification.dart';
import 'package:net_builder/services/pkt_build_job_service.dart';
import 'package:net_builder/services/pkt_semantic_verifier.dart'
    show PktSemanticVerifier;
import 'package:net_builder/services/request_understanding/saved_artifact_audit.dart';
import 'package:net_builder/services/request_understanding/build_action_identity.dart';
import 'package:net_builder/widgets/pkt_verification_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _hash = List.filled(64, 'a').join();
final _otherHash = List.filled(64, 'b').join();
final _plan = NetworkIntent.parseSimple('Evidence lab', '1 router and 1 PC');
final _identity = BuildActionIdentity.forPlan(
  plan: _plan,
  requirements: const [],
  target: 'packet-tracer',
);

Future<PktBuildJobEntry> _record(
  PktBuildJobService jobs, {
  NetworkIntent? snapshot,
  String? observedHash,
}) async {
  await jobs.runExclusive(identity: _identity, build: () async => 'wrote');
  jobs.recordGeneratedFile(
    project: 'Evidence lab',
    filePath: 'C:/example/evidence.pkt',
    planJson: jsonEncode((snapshot ?? _plan).toPlannerJson()),
    actionIdentity: _identity,
    artifactHash: _hash,
    audit: {
      'artifactHash': observedHash ?? _hash,
      'hashBinding': 'saved-bytes-v1',
      'mode': 'offline',
      'inventoryComplete': true,
      'devices': const [],
      'links': const [],
    },
    expectedJobId: jobs.currentJobId,
  );
  await jobs.flushForTesting();
  return jobs.history.first;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'separate file match survives history reload and goes stale with bytes',
    () async {
      final first = PktBuildJobService.createForTesting();
      addTearDown(first.dispose);
      final entry = await _record(first);
      final saved = entry.verification!;
      expect(saved.readBackState, PktVerificationCheckState.passed);
      expect(saved.planMatchState, PktVerificationCheckState.failed);
      expect(saved.planMatch!.checks, isNotEmpty);
      expect(saved.nativeOpenState, PktVerificationCheckState.notChecked);

      final second = PktBuildJobService.createForTesting();
      addTearDown(second.dispose);
      await second.loadHistory();
      final restored = second.history.first.verification!;
      expect(restored, saved);
      final stale = restored.refresh(
        currentAction: _identity,
        currentHash: _otherHash,
      );
      expect(stale.planMatchState, PktVerificationCheckState.stale);
      expect(stale.planMatch, isNull);
    },
  );

  test(
    'different bytes or a different plan cannot be reported as compared',
    () async {
      final jobs = PktBuildJobService.createForTesting();
      addTearDown(jobs.dispose);
      expect(
        (await _record(jobs, observedHash: _otherHash)).verification!.planMatch,
        isNull,
      );
      final wrong = NetworkIntent.parseSimple(
        'Different lab',
        '4 routers and 3 PCs',
      );
      expect(
        (await _record(jobs, snapshot: wrong)).verification!.planMatch,
        isNull,
      );
    },
  );

  testWidgets('a readable file can visibly fail to match at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final audit = <String, dynamic>{
      'artifactHash': _hash,
      'hashBinding': 'saved-bytes-v1',
      'mode': 'offline',
      'inventoryComplete': true,
      'devices': const [],
      'links': const [],
    };
    final report = PktSemanticVerifier.compare(
      requested: _plan,
      evidence: SavedArtifactAudit(audit),
    );
    final verification = PktVerificationSummary.generated(
      actionIdentity: _identity,
      artifactHash: _hash,
      audit: audit,
      planMatch: report,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PktVerificationStatus(verification: verification),
          ),
        ),
      ),
    );
    expect(find.text('Saved file matches the approved plan'), findsOneWidget);
    await tester.tap(find.text('Show saved-file findings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Expected:'), findsWidgets);
    expect(find.text('Opened in Packet Tracer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
