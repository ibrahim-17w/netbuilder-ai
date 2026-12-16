// Every file under test/fixtures/pt_reference is checked against the rules
// the capture contract sets: the manifest lists what is on disk and nothing
// else, and each kind of capture has the shape the parity gate and the other
// readers rely on. A missing fixture folder fails too: nothing may pass
// silently with nothing to check.
//
// The rules themselves are exercised one by one, against a sample tree, in
// test/pt_reference_fixtures_test.dart.
import 'package:flutter_test/flutter_test.dart';

import 'support/pt_reference/pt_reference_fixtures.dart';

void main() {
  test('Packet Tracer reference fixtures are complete and well formed', () {
    final tree = readPtReferenceTree(ptDefaultRoot());
    if (tree.problems.isNotEmpty) fail(ptProblemsMessage(tree.problems));
  });
}
