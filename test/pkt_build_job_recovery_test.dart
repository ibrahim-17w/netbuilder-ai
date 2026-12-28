import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt_build_job_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const key = 'netbuilder.pkt_build_jobs.v1';
  final plan = NetworkIntent.fromJson({
    'projectName': 'Office',
    'nodes': [
      {'name': 'PC1', 'type': 'pc'},
    ],
  });

  test(
    'restart retains the last checkpoint; recovery does not execute or overwrite anything',
    () async {
      SharedPreferences.setMockInitialValues({});
      final dir = await Directory.systemTemp.createTemp('netbuilder-recovery-');
      addTearDown(() => dir.delete(recursive: true));
      final good = File('${dir.path}/good.pkt');
      await good.writeAsBytes([11, 22, 33]);
      final original = PktBuildJobService.createForTesting();
      original.recordGeneratedFile(project: 'Previous', filePath: good.path);
      final pending = Completer<OnDeviceBuild?>();
      final run = original.start(
        project: 'Office',
        planJson: jsonEncode(plan.toPlannerJson()),
        planRevision: plan.revision,
        build: (report) {
          report('Checking the saved output', 0.8);
          return pending.future;
        },
      );
      await original.flushForTesting();

      final restored = PktBuildJobService.createForTesting();
      await restored.loadHistory();
      expect(restored.status, PktBuildJobStatus.failed);
      expect(restored.currentEntry!.interrupted, isTrue);
      expect(restored.stage, 'Checking the saved output');
      expect(restored.currentEntry!.recoverPlan()!.nodes.single.name, 'PC1');
      expect(restored.hasActiveBuild, isFalse);
      expect(restored.result, isNull);
      expect(await restored.retry(), isNull);
      expect(await good.readAsBytes(), [11, 22, 33]);
      expect(restored.history, hasLength(2));
      await restored.flushForTesting();
      final another = PktBuildJobService.createForTesting();
      await another.loadHistory();
      expect(another.currentEntry!.interrupted, isTrue);
      another.dismiss();
      await another.flushForTesting();
      final dismissed = PktBuildJobService.createForTesting();
      await dismissed.loadHistory();
      expect(dismissed.status, PktBuildJobStatus.idle);
      pending.complete(null);
      await run;
      await original.flushForTesting();
    },
  );

  test(
    'changed, unsupported, and damaged snapshots do not become executable jobs',
    () async {
      for (final row in [
        {'planJson': 'invalid'},
        {'planJson': '{"nodes":[]}'},
        {
          'planJson': jsonEncode(plan.toPlannerJson()),
          'planRevision': 'different',
        },
        {'planJson': jsonEncode(plan.toPlannerJson()), 'target': 'cisco-ssh'},
      ]) {
        SharedPreferences.setMockInitialValues({
          key: jsonEncode([
            {
              'id': 'job1',
              'project': 'Office',
              'status': 'running',
              'stage': 'Preparing',
              ...row,
            },
          ]),
        });
        final jobs = PktBuildJobService.createForTesting();
        await jobs.loadHistory();
        expect(jobs.currentEntry!.interrupted, isTrue);
        expect(jobs.currentEntry!.recoverPlan(), isNull);
        expect(jobs.result, isNull);
        expect(jobs.hasActiveBuild, isFalse);
        await jobs.flushForTesting();
      }
    },
  );
}
