import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:net_builder/models/pkt_verification.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/template_library.dart';
import 'package:net_builder/services/pkt_build_job_service.dart';
import 'package:net_builder/services/request_understanding/build_action_identity.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('completed build history survives a service restart', () async {
    SharedPreferences.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp('pkt-job-history-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}${Platform.pathSeparator}lab.pkt');
    final manifest = File('${file.path}.netbuilder.json');
    await file.writeAsBytes([1, 2, 3]);
    await manifest.writeAsString('{}');

    final jobs = PktBuildJobService.createForTesting();
    await jobs.start(
      project: 'Office network',
      build: (_) async => OnDeviceBuild(
        file: file,
        xml: '<PACKETTRACER5/>',
        refIds: const {},
        warnings: const [],
        manifest: manifest,
        report: const {
          'deviceCount': 4,
          'linkCount': 3,
          'plannedDevices': 5,
          'plannedLinks': 4,
          'status': 'EXPORT_INCOMPLETE',
          'missingDevices': [
            {'name': 'HOLO1', 'reason': 'no template'},
          ],
          'missingLinks': [
            {'a': 'R1', 'b': 'HOLO1'},
          ],
          'verification': {'ok': true},
        },
      ),
    );
    await jobs.flushForTesting();

    final restored = PktBuildJobService.createForTesting();
    await restored.loadHistory();
    expect(restored.history, hasLength(1));
    final entry = restored.history.single;
    expect(entry.project, 'Office network');
    expect(entry.deviceCount, 4);
    expect(entry.linkCount, 3);
    expect(entry.plannedDevices, 5);
    expect(entry.plannedLinks, 4);
    expect(entry.exportStatus, 'EXPORT_INCOMPLETE');
    expect(entry.missingDevices, ['HOLO1']);
    expect(entry.missingLinks, ['R1-HOLO1']);
    expect(entry.diskVerified, isTrue);
    expect(entry.filePath, file.path);
    expect(restored.status, PktBuildJobStatus.ready);
    expect(restored.currentEntry?.exportStatus, 'EXPORT_INCOMPLETE');
    expect(restored.result?.file.path, file.path);

    restored.markSaved('D:/Labs/lab.pkt');
    await restored.flushForTesting();
    restored.dismiss();
    await restored.flushForTesting();

    final afterDismiss = PktBuildJobService.createForTesting();
    await afterDismiss.loadHistory();
    expect(afterDismiss.status, PktBuildJobStatus.idle);
    expect(afterDismiss.history.single.status, PktBuildJobStatus.saved);
    expect(afterDismiss.history.single.savedLocation, 'D:/Labs/lab.pkt');
  });

  test('verification summary and desktop export integrity persist', () async {
    SharedPreferences.setMockInitialValues({});
    final identity = BuildActionIdentity(
      projectId: 'proj-1',
      planRevision: 'sem-1',
      buildRevision: 'build-1',
      requirementsDigest: 'req-1',
      target: 'packet-tracer',
      scope: 'all',
      layoutIdentity: 'tree',
      outputIdentity: 'pkt',
    );
    final hash = List.filled(64, 'a').join();
    final jobs = PktBuildJobService.createForTesting();
    final jobId = await jobs.runExclusive(
      identity: identity,
      build: () async => 'run',
    );
    expect(jobId, 'run');

    jobs.recordGeneratedFile(
      project: 'Desktop lab',
      filePath: 'C:/labs/desktop.pkt',
      deviceCount: 3,
      linkCount: 2,
      actionIdentity: identity,
      artifactHash: hash,
      audit: {
        'artifactHash': hash,
        'hashBinding': 'saved-bytes-v1',
        'mode': 'offline',
        'unreadable': false,
        'inventoryComplete': true,
        'devices': const [],
        'links': const [],
      },
      report: const {
        'status': 'VALID',
        'plannedDevices': 3,
        'plannedLinks': 2,
        'missingDevices': [],
        'missingLinks': [],
        'verification': {'ok': true},
      },
      expectedJobId: jobs.currentJobId,
    );
    await jobs.flushForTesting();

    final reloaded = PktBuildJobService.createForTesting();
    await reloaded.loadHistory();
    expect(reloaded.history, hasLength(1));
    final entry = reloaded.history.single;
    expect(entry.exportStatus, 'VALID');
    expect(entry.diskVerified, isTrue);
    expect(entry.verification?.readBackState, PktVerificationCheckState.passed);
  });

  test(
    'on-device builder records disk verification and honors allowIncomplete',
    () async {
      final directory = await Directory.systemTemp.createTemp('pkt-ondevice-');
      addTearDown(() => directory.delete(recursive: true));
      final incompletePlan = {
        'project': 'console',
        'steps': [
          {
            'action': 'create_nodes',
            'nodes': [
              {'name': 'R1', 'type': 'router'},
              {'name': 'PC1', 'type': 'pc'},
            ],
          },
          {
            'action': 'create_links',
            'links': [
              {
                'a': 'PC1',
                'aIf': 'Console',
                'b': 'R1',
                'bIf': 'Console',
                'cable': 'console',
              },
            ],
          },
        ],
      };

      final built = await OnDevicePktBuilder.buildFromPlan(
        plan: incompletePlan,
        appDir: () async => directory,
        outDir: () async => directory,
        project: 'console-check',
        filename: 'console-check.pkt',
      );
      expect(built, isNotNull);
      final report = built!.report!;
      expect(report['status'], 'EXPORT_INCOMPLETE');
      expect(report['complete'], isFalse);
      expect(report['missingLinks'], hasLength(1));
      expect((report['verification'] as Map)['ok'], isTrue);
      expect((report['verification'] as Map)['deviceCountOnDisk'], 2);

      await expectLater(
        () => OnDevicePktBuilder.buildFromPlan(
          plan: incompletePlan,
          appDir: () async => directory,
          outDir: () async => directory,
          project: 'strict-check',
          filename: 'strict-check.pkt',
          allowIncomplete: false,
        ),
        throwsA(isA<PktBuildFailure>()),
      );
    },
  );
}
