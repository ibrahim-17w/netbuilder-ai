// The replay through the app, against the sample tree: a .pkt goes in by the
// same path the Packet Tracer file viewer uses, and the device CLI simulator
// answers the captured commands. The gate's decisions are then exercised on
// scores the app really produced.
//
// With --dart-define=PT_REFERENCE_KEEP_SAMPLE=true the sample tree is left at
// PtSampleTree.keepRoot() instead of a temporary folder, so the real gate
// files and the baseline tool can be run against it by hand.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:path/path.dart' as p;

import 'support/pt_reference/pt_reference_fixtures.dart';
import 'support/pt_reference/pt_reference_replay.dart';
import 'support/pt_reference/pt_reference_sample_tree.dart';

/// Only with the keep define set does the tree outlive the run.
const _keep = bool.fromEnvironment(PtSampleTree.keepDefine);

void main() {
  late PtReferenceFixtures fixtures;
  late NetworkIntent plan;
  late PtParityReport report;

  setUpAll(() async {
    final Directory root;
    if (_keep) {
      root = PtSampleTree.write(PtSampleTree.keepRoot());
    } else {
      root = PtSampleTree.write(
        Directory.systemTemp.createTempSync('pt_reference_replay_'),
      );
    }
    fixtures = PtReferenceFixtures.root(root);
    final tree = fixtures.tree;
    if (tree.problems.isNotEmpty) fail(ptProblemsMessage(tree.problems));
    plan = await loadPtPlan(
      fixtures,
      fixtures.manifest.topology(PtSampleTree.topologyId)!,
    );
    report = await PtReferenceReplay(fixtures: fixtures).run();
  });

  tearDownAll(() {
    if (!_keep && fixtures.root.existsSync()) {
      fixtures.root.deleteSync(recursive: true);
    }
  });

  test("a .pkt becomes the plan the viewer's terminal answers from", () {
    // The save's devices and saved config, as tool/build_lab_starters.dart
    // writes them: R1 and R2 run OSPF, R1's LAN is 192.168.10.0/24.
    expect([
      for (final node in plan.nodes) node.name,
    ], unorderedEquals(['R1', 'R2', 'SW1', 'SW2', 'PC1', 'PC2']));
    final types = {for (final node in plan.nodes) node.name: node.type};
    expect(types['R1'], 'router');
    expect(types['SW1'], 'switch');
    expect(types['PC1'], 'pc');
    expect(
      plan.addressing.any(
        (address) =>
            address.node == 'R1' &&
            address.iface == 'FastEthernet0/0' &&
            address.ipCidr == '192.168.10.1/24',
      ),
      isTrue,
    );
    expect(plan.routing, 'ospf');
  });

  test('every help, show and exec entry is replayed and scored', () {
    expect(report.loadErrors, isEmpty);
    expect(report.total, 15);
    expect(report.skipped, 2);
    expect(
      [for (final score in report.groups) score.group],
      [
        'Pc/command-prompt',
        'Router/config',
        'Router/privileged',
        'Router/user',
        'Switch/privileged',
        'Switch/user',
      ],
    );
    expect(
      {for (final score in report.groups) score.group: score.total},
      {
        'Pc/command-prompt': 4,
        'Router/config': 1,
        'Router/privileged': 4,
        'Router/user': 2,
        'Switch/privileged': 3,
        'Switch/user': 1,
      },
    );
    for (final score in report.groups) {
      expect(score.pass, lessThanOrEqualTo(score.total), reason: score.group);
      expect(score.strictPass, lessThanOrEqualTo(score.pass));
      expect(score.failures, hasLength(score.total - score.pass));
    }
  });

  test('a command that prints nothing on both sides matches', () {
    final router = fixtures.cliCaptures[1];
    final enable = replayPtCliEntry(plan, router, router.entries[1]);
    expect(enable.actual, isEmpty);
    expect((enable.match, enable.strictMatch), (true, true));

    // `at` reaches config mode, where `end` also prints nothing.
    final end = replayPtCliEntry(plan, router, router.entries[6]);
    expect(end.actual, isEmpty);
    expect((end.match, end.strictMatch), (true, true));

    // `exit` was captured with the terminal's blank line: it matches once
    // trailing whitespace is ignored, and not strictly.
    final exit = replayPtCliEntry(plan, router, router.entries[7]);
    expect(exit.actual, isEmpty);
    expect((exit.match, exit.strictMatch), (true, false));
  });

  test(
    'a line the app does not print is a miss that says what both printed',
    () {
      final router = fixtures.cliCaptures[1];
      final marker = replayPtCliEntry(plan, router, router.entries[8]);
      expect(marker.id, 'cli/ospf-correct/R1.json #9');
      expect(marker.match, isFalse);
      expect(marker.expected.last, startsWith('PT-REFERENCE-SAMPLE'));
      expect(marker.actual, isNotEmpty);
      expect(marker.actual.join('\n'), isNot(contains('PT-REFERENCE-SAMPLE')));
    },
  );

  test('an entry the simulator throws on counts as a miss', () {
    final router = fixtures.cliCaptures[1];
    final thrown = PtEntryResult.replayed(
      router,
      router.entries[1],
      actual: const [],
      match: true,
      strictMatch: true,
      error: 'the simulator threw: StateError',
    );
    expect(
      (thrown.match, thrown.strictMatch, thrown.error),
      (false, false, 'the simulator threw: StateError'),
    );
  });

  test(
    'a topology that does not load makes its entries misses that say why',
    () async {
      final root = PtSampleTree.write(
        Directory.systemTemp.createTempSync('pt_reference_replay_'),
      );
      addTearDown(() => root.deleteSync(recursive: true));
      fileAt(
        root,
        'topologies/${PtSampleTree.topologyId}.pkt',
      ).writeAsStringSync('not a Packet Tracer save');
      final broken = await PtReferenceReplay(
        fixtures: PtReferenceFixtures.root(root),
      ).run();
      expect(broken.loadErrors.keys, [PtSampleTree.topologyId]);
      expect(broken.loadErrors.values.single, contains('ospf-correct.pkt'));
      expect(broken.total, report.total);
      expect(broken.pass, 0);
      expect(
        broken.group('Router/user')?.failures.first.error,
        contains('topology "ospf-correct" could not be loaded'),
      );
    },
  );

  test('the ratchet holds at the scores the app gives today', () {
    final baseline = PtBaseline.of(
      report,
      generatedAt: '2026-12-13',
      appVersion: 'test',
    );
    expect(judgePtParity(report, baseline).ok, isTrue);
  });

  test('the ratchet rejects a baseline with a pass the app does not reach', () {
    final inflated = PtBaseline(
      generatedAt: '2026-12-13',
      appVersion: 'test',
      groups: {
        for (final score in report.groups)
          score.group: PtBaselineCount(
            total: score.total,
            pass: score.failures.isEmpty ? score.pass : score.pass + 1,
            strictPass: score.strictPass,
          ),
      },
      overall: PtBaselineCount(
        total: report.total,
        pass: report.pass + 1,
        strictPass: report.strictPass,
      ),
    );
    final verdict = judgePtParity(report, inflated);
    expect(verdict.ok, isFalse);
    expect([
      for (final group in verdict.regressed) group.group,
    ], contains('Router/privileged'));
    final scored = report.group('Router/privileged')!;
    final text = describePtRatchet(
      verdict,
      inflated,
      baselinePath: 'baseline.json',
    );
    expect(
      text,
      contains(
        'Router/privileged: pass ${scored.pass} of ${scored.total}, baseline '
        '${scored.pass + 1} of ${scored.total}',
      ),
    );
    expect(
      text,
      contains(
        '  cli/ospf-correct/R1.json #9 [show] at [enable] show ip route ospf',
      ),
    );
    expect(
      text,
      contains('      |PT-REFERENCE-SAMPLE: a line the app does not print'),
    );
  });

  test(
    'a group the baseline does not know is reported with the tool to run',
    () {
      final stale = PtBaseline(
        generatedAt: '2026-12-13',
        appVersion: 'test',
        groups: {
          for (final score in report.groups)
            if (score.group != 'Pc/command-prompt')
              score.group: PtBaselineCount.of(score),
        },
        overall: PtBaselineCount.of(report.group('Router/user')!),
      );
      final verdict = judgePtParity(report, stale);
      expect(verdict.ok, isFalse);
      expect(
        [for (final group in verdict.unbaselined) group.group],
        ['Pc/command-prompt'],
      );
      final text = describePtRatchet(verdict, stale, baselinePath: 'b.json');
      expect(text, contains('Pc/command-prompt: 4 CLI entries on disk but no'));
      expect(text, contains(ptBaselineToolCommand));
    },
  );

  test('the report survives the JSON the baseline tool hands over', () {
    final restored = PtParityReport.fromJson(
      (jsonDecode(jsonEncode({'schema': 1, 'report': report.toJson()}))
          as Map<String, dynamic>)['report'],
    );
    expect(restored.toJson(), report.toJson());
  });
}

File fileAt(Directory root, String relative) =>
    File(p.joinAll([root.path, ...relative.split('/')]));
