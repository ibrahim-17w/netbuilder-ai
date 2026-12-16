// The parity gate. Every help, show and exec command captured from Packet
// Tracer is replayed against the app's device CLI simulator, and what the app
// prints is compared with what Packet Tracer printed. The result is scored
// per `deviceClass/mode` group and held against baseline.json: a group may
// hold or gain passes, never lose one.
//
// After captures are added or changed, or the app's output improves, move the
// bar with:
//
//   dart run tool/pt_reference_baseline.dart
//
// The gate's own logic is exercised against a sample tree in
// test/pt_reference_replay_test.dart and test/pt_reference_fixtures_test.dart.
import 'package:flutter_test/flutter_test.dart';

import 'support/pt_reference/pt_reference_fixtures.dart';
import 'support/pt_reference/pt_reference_replay.dart';

void main() {
  test('device CLI output matches Packet Tracer at least as often as '
      'baseline.json records', () async {
    final fixtures = PtReferenceFixtures.atDefaultRoot();
    final tree = fixtures.tree;
    if (tree.problems.isNotEmpty) {
      // With no readable manifest this is the integrity test's own message.
      fail(
        tree.manifest == null
            ? ptProblemsMessage(tree.problems)
            : 'The Packet Tracer reference fixtures cannot be replayed '
                  'until these are fixed:\n${ptProblemsMessage(tree.problems)}',
      );
    }
    if (fixtures.cliCaptures.isEmpty) {
      fail(ptNothingToReplayMessage(fixtures.root, captures: 0));
    }
    final baselineFile = fixtures.file(PtBaseline.fileName);
    if (!baselineFile.existsSync()) {
      fail(
        '${baselineFile.path} does not exist. It records how many commands '
        'each `deviceClass/mode` group matched when it was last written, '
        'which this gate then refuses to let fall. Record it once:\n'
        '  $ptBaselineToolCommand',
      );
    }
    final PtBaseline baseline;
    try {
      baseline = PtBaseline.read(baselineFile);
    } on PtFixtureException catch (error) {
      fail(
        '${error.message}\nIt cannot serve as the baseline. Write it '
        'again:\n  $ptBaselineToolCommand',
      );
    }
    final report = await PtReferenceReplay(fixtures: fixtures).run();
    if (report.total == 0) {
      fail(
        ptNothingToReplayMessage(
          fixtures.root,
          captures: fixtures.cliCaptures.length,
        ),
      );
    }
    final verdict = judgePtParity(report, baseline);
    if (!verdict.ok) {
      fail(
        describePtRatchet(verdict, baseline, baselinePath: baselineFile.path),
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
