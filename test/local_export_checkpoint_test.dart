import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:net_builder/services/pkt_build_job_service.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'cancel leaves no generated file; durable original plan can restart export',
    () async {
      SharedPreferences.setMockInitialValues({});
      final jobs = PktBuildJobService.createForTesting();
      final dir = await Directory.systemTemp.createTemp(
        'netbuilder-private-test',
      );
      addTearDown(() => dir.delete(recursive: true));
      final f = File('${dir.path}/private.pkt'),
          m = File('${dir.path}/private.manifest');
      final started = Completer<void>(), proceed = Completer<void>();
      var attempts = 0;
      const plan = '{"project":"original"}';
      final done = jobs.start(
        project: 'Local fixture',
        planJson: plan,
        planRevision: 'unit-revision',
        build: (stage) async {
          attempts++;
          if (!started.isCompleted) {
            started.complete();
            await proceed.future;
          }
          await f.writeAsBytes([1, 2, 3]);
          await m.writeAsString('{}');
          return OnDeviceBuild(
            file: f,
            manifest: m,
            xml: '',
            refIds: {},
            warnings: [],
          );
        },
      );
      await started.future;
      jobs.cancel();
      proceed.complete();
      expect(await done, isNull);
      await jobs.flushForTesting();
      expect(await f.exists(), isFalse);
      expect(await m.exists(), isFalse);
      final restored = PktBuildJobService.createForTesting();
      await restored.loadHistory();
      final saved = restored.history.single;
      expect(saved.status, PktBuildJobStatus.cancelled);
      expect(saved.filePath, isEmpty);
      expect(saved.planJson, plan);
      expect(saved.planRevision, 'unit-revision');
      expect(await jobs.retry(), isNotNull);
      expect(attempts, 2);
      expect(await f.readAsBytes(), [1, 2, 3]);
      await jobs.flushForTesting();
    },
  );
}
