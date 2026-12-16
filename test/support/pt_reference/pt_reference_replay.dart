// Replays the Packet Tracer CLI captures against the app's device CLI
// simulator. This is the half of the parity harness that needs the app
// itself, so it only loads under `flutter test`.
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/device_cli_simulator.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/pkt_plan_import_service.dart';
import 'package:path/path.dart' as p;

import 'pt_reference_fixtures.dart';

/// Loads one topology's plan the way the Packet Tracer file viewer does
/// (lib/screens/pkt_viewer_screen.dart): `LabSubmissionService.inspectFile`
/// reads the save, and `PktPlanImportService.fromBytesInBackground` turns its
/// bytes into the plan the CLI simulator answers from.
Future<NetworkIntent> loadPtPlan(
  PtReferenceFixtures fixtures,
  PtTopology topology,
) async {
  final path = p.normalize(
    p.joinAll([fixtures.root.path, ...topology.file.split('/')]),
  );
  final file = await LabSubmissionService.inspectFile(
    path: path,
    name: p.basename(path),
  );
  final imported = await PktPlanImportService.fromBytesInBackground(
    file.bytes,
    projectName: file.name,
  );
  return imported.intent;
}

/// Replays one entry the way the workspace's device terminal drives a session
/// (lib/screens/topology_preview_screen.dart): the `at` commands bring the
/// device to the entry's mode, then the command is typed and whatever the
/// session answers is compared with what Packet Tracer printed.
///
/// The session starts fresh for each entry because `at` is written from the
/// user prompt. If the simulator throws, the entry counts as a miss.
PtEntryResult replayPtCliEntry(
  NetworkIntent intent,
  PtCliCapture capture,
  PtCliEntry entry,
) {
  final session = DeviceCliSession(intent: intent, deviceName: capture.device);
  var actual = const <String>[];
  String? error;
  try {
    for (final command in entry.at) {
      session.handle(command);
    }
    actual = session.handle(entry.command).lines;
  } on Object catch (failure) {
    error = 'the simulator threw: $failure';
    actual = const [];
  }
  final comparison = comparePtOutput(entry.lines, actual);
  return PtEntryResult.replayed(
    capture,
    entry,
    actual: actual,
    match: comparison.match,
    strictMatch: comparison.strictMatch,
    error: error,
  );
}

/// Replays every CLI capture of a fixture tree.
class PtReferenceReplay {
  PtReferenceReplay({required this.fixtures});

  final PtReferenceFixtures fixtures;

  /// Every help, show and exec entry of every device capture, replayed
  /// against the plan of its topology. A topology that does not load makes
  /// each of its entries a miss that says why.
  Future<PtParityReport> run() async {
    final captures = fixtures.cliCaptures;
    final plans = <String, ({NetworkIntent? plan, String? error})>{};
    for (final topology in {for (final capture in captures) capture.topology}) {
      plans[topology] = await _load(topology);
    }
    final results = <PtEntryResult>[];
    var skipped = 0;
    for (final capture in captures) {
      final loaded = plans[capture.topology];
      for (final entry in capture.entries) {
        if (!entry.kind.replayed) {
          skipped++;
          continue;
        }
        final plan = loaded?.plan;
        results.add(
          plan == null
              ? PtEntryResult.notReplayable(
                  capture,
                  entry,
                  error:
                      'topology "${capture.topology}" could not be loaded: '
                      '${loaded?.error ?? 'it is not in the manifest'}',
                )
              : replayPtCliEntry(plan, capture, entry),
        );
      }
    }
    return PtParityReport.of(
      results,
      skipped: skipped,
      loadErrors: {
        for (final loaded in plans.entries) loaded.key: ?loaded.value.error,
      },
    );
  }

  Future<({NetworkIntent? plan, String? error})> _load(
    String topologyId,
  ) async {
    final topology = fixtures.manifest.topology(topologyId);
    if (topology == null) {
      return (
        plan: null,
        error: 'topology "$topologyId" is not declared in manifest.json.',
      );
    }
    try {
      return (plan: await loadPtPlan(fixtures, topology), error: null);
    } on Object catch (failure) {
      return (plan: null, error: '${topology.file}: $failure');
    }
  }
}
