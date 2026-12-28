import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'cancel after a complete compile reuses only the identical stage and writes no partial file',
    () async {
      final folder = await Directory.systemTemp.createTemp(
        'nb-resume-private-',
      );
      addTearDown(() => folder.delete(recursive: true));
      final plan = PacketTracerAdapter.autopilotPlan(
        NetworkIntent.parseSimple(
          'Desk lab',
          'Build 1 router, 1 switch and 2 PCs.',
        ),
      );
      var cancel = false;
      final stages = <String>[];
      Future<OnDeviceBuild?> run(
        String filename, {
        required bool stop,
        String project = 'Desk lab',
      }) => OnDevicePktBuilder.buildFromPlan(
        plan: plan,
        project: project,
        appDir: () async => folder,
        outDir: () async => folder,
        filename: filename,
        isCancelled: () => cancel,
        onProgress: (stage, _) {
          stages.add(stage);
          if (stop && stage.startsWith('Writing')) cancel = true;
        },
      );
      await expectLater(
        run('interrupted.pkt', stop: true),
        throwsA(isA<OnDeviceBuildCancelled>()),
      );
      expect(await folder.list().toList(), isEmpty);
      cancel = false;
      stages.clear();
      final restarted = await run('resumed.pkt', stop: false);
      expect(
        stages.any((s) => s.startsWith('Reusing completed compilation')),
        isTrue,
      );
      expect(restarted!.report!['verification']['ok'], isTrue);
      expect(await restarted.file.exists(), isTrue);
      expect(await restarted.manifest.exists(), isTrue);
      expect(
        await folder.list().map((e) => e.path).any((p) => p.endsWith('.tmp')),
        isFalse,
      );

      await expectLater(
        run('cancelled-again.pkt', stop: true),
        throwsA(isA<OnDeviceBuildCancelled>()),
      );
      cancel = false;
      stages.clear();
      final changed = await run(
        'changed.pkt',
        stop: false,
        project: 'Different identity',
      );
      expect(stages.any((s) => s.startsWith('Reusing')), isFalse);
      expect(changed!.report!['verification']['ok'], isTrue);
    },
  );
}
