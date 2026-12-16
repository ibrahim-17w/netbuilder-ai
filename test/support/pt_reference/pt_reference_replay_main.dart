// The half of the baseline tool that needs Flutter.
//
// `dart run tool/pt_reference_baseline.dart` starts `flutter test` on this
// file. The one test here replays the CLI captures through the app's device
// CLI simulator and writes the report as JSON to the file named by
// `PT_REFERENCE_REPLAY_OUT`; the tool reads it back, prints the table and
// writes baseline.json. The plain Dart VM cannot load the plan model or the
// simulator (both import dart:ui), which is why the detour exists.
//
// Started any other way, the test skips: it has nothing to write to.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'pt_reference_fixtures.dart';
import 'pt_reference_replay.dart';

void main() {
  final root = Platform.environment[ptReferenceRootVariable]?.trim() ?? '';
  final out = Platform.environment[ptReferenceReplayOutVariable]?.trim() ?? '';

  test(
    'replay the Packet Tracer CLI captures for the baseline tool',
    () async {
      if (root.isEmpty || out.isEmpty) {
        markTestSkipped(
          'Only tool/pt_reference_baseline.dart starts this, under '
          '`flutter test` with PT_REFERENCE_ROOT and '
          '$ptReferenceReplayOutVariable set.',
        );
        return;
      }
      final fixtures = PtReferenceFixtures.root(Directory(root));
      final report = await PtReferenceReplay(fixtures: fixtures).run();
      File(
        out,
      ).writeAsStringSync(jsonEncode({'schema': 1, 'report': report.toJson()}));
    },
    timeout: const Timeout(Duration(minutes: 15)),
  );
}
