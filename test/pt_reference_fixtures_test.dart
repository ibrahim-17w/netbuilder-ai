// The pure half of the Packet Tracer parity harness, against a sample tree:
// the fixture rules, the output comparison, the scoring, the baseline and the
// ratchet. Replaying through the app is test/pt_reference_replay_test.dart.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/pt_reference/pt_reference_fixtures.dart';
import 'support/pt_reference/pt_reference_sample_tree.dart';

typedef _Rule = ({
  String name,
  String problem,
  void Function(Directory) mutate,
});

void main() {
  group('the fixture tree', () {
    test('the sample tree breaks no rule and loads into its models', () {
      final fixtures = PtReferenceFixtures.root(sampleWith((_) {}));
      final tree = fixtures.tree;
      expect(tree.problems, isEmpty, reason: ptProblemsMessage(tree.problems));

      final topology = fixtures.manifest.topology(PtSampleTree.topologyId);
      expect(topology?.file, 'topologies/ospf-correct.pkt');
      expect(topology?.devices, ['R1', 'R2', 'SW1', 'SW2', 'PC1', 'PC2']);
      expect(
        fixtures.topologyFile(topology!).path,
        endsWith(p.join('topologies', 'ospf-correct.pkt')),
      );
      expect(fixtures.manifest.capturesOf('cli'), [
        'cli/capture-plan.json',
        'cli/ospf-correct/PC1.json',
        'cli/ospf-correct/R1.json',
        'cli/ospf-correct/SW1.json',
      ]);

      // The capture plan is listed like a capture but is not one.
      expect(
        [for (final capture in fixtures.cliCaptures) capture.device],
        ['PC1', 'R1', 'SW1'],
      );
      final router = fixtures.cliCaptures[1];
      expect(router.deviceClass, 'Router');
      expect(router.model, '2811');
      expect(router.image, '15.1(4)M4');
      expect(
        [for (final entry in router.entries) entry.kind.name],
        [
          'help',
          'exec',
          'show',
          'exec',
          'config',
          'config',
          'exec',
          'exec',
          'show',
        ],
      );
      expect(router.replayed, hasLength(7));
      expect(router.entries[2].at, ['enable']);
      expect(router.entries[2].mode, 'privileged');
      expect(fixtures.cliCaptures[0].image, isNull);

      final window = fixtures.uiCaptures.single;
      expect(window.id, 'main-window');
      expect(window.shot, 'shots/main-window.png');
      expect(
        [for (final element in window.elements) element.title],
        ['File', null, 'Logical Workspace'],
      );
    });

    test('raw folders, shots and OS litter are never reported as unlisted', () {
      final tree = readPtReferenceTree(
        sampleWith((root) {
          fileAt(root, 'ui/shots/another.png').writeAsBytesSync([1]);
          fileAt(root, 'ui/raw/dump-2.txt').writeAsStringSync('raw');
          fileAt(root, 'cli/raw/deep/batch.txt').writeAsStringSync('raw');
          fileAt(root, 'ui/.DS_Store').writeAsStringSync('');
          fileAt(root, 'ui/Thumbs.db').writeAsStringSync('');
          fileAt(root, 'cli/ospf-correct/desktop.ini').writeAsStringSync('');
        }),
      );
      expect(tree.problems, isEmpty, reason: ptProblemsMessage(tree.problems));
    });

    test('a missing fixture folder says the fixtures are missing', () {
      final absent = Directory(
        p.join(Directory.systemTemp.path, 'pt_reference_absent_$pid'),
      );
      expect(absent.existsSync(), isFalse);
      final tree = readPtReferenceTree(absent);
      expect(tree.problems, [ptFixturesMissingMessage(absent)]);
      expect(
        ptFixturesMissingMessage(absent),
        allOf(contains('missing'), contains(absent.path)),
      );
      expect(tree.manifest, isNull);
    });

    test('a missing manifest is the one problem reported', () {
      final tree = readPtReferenceTree(
        sampleWith((root) => fileAt(root, 'manifest.json').deleteSync()),
      );
      expect(tree.problems, [
        'manifest.json: the file is missing, so nothing lists the fixtures.',
      ]);
      expect(tree.manifest, isNull);
    });

    for (final rule in _rules) {
      test(rule.name, () {
        final tree = readPtReferenceTree(sampleWith(rule.mutate));
        expect(
          tree.problems,
          anyElement(contains(rule.problem)),
          reason: ptProblemsMessage(tree.problems),
        );
      });
    }
  });

  group("comparing one command's output", () {
    test('trailing whitespace and trailing blank lines are ignored', () {
      expect(normalizePtOutput(['a  ', '  b\t', '', '  ']), ['a', '  b']);
      expect(normalizePtOutput(['', '']), []);
      expect(
        comparePtOutput(
          ['Interface   ', 'Fa0/0  ', '', ''],
          ['Interface', 'Fa0/0'],
        ),
        (match: true, strictMatch: false),
      );
      expect(comparePtOutput(['a', 'b'], ['a', 'b']), (
        match: true,
        strictMatch: true,
      ));
    });

    test('blank lines inside the output, leading spaces and case are kept', () {
      expect(normalizePtOutput(['a', '', '  b']), ['a', '', '  b']);
      expect(comparePtOutput(['a', '', 'b'], ['a', 'b']).match, isFalse);
      expect(comparePtOutput(['  up'], ['up']).match, isFalse);
      expect(comparePtOutput(['YES'], ['yes']).match, isFalse);
    });

    test('a different line count or wording is a miss on both measures', () {
      expect(comparePtOutput(['a', 'b'], ['a', 'c']), (
        match: false,
        strictMatch: false,
      ));
      expect(comparePtOutput(['a'], ['a', 'b']).match, isFalse);
    });
  });

  group('scoring', () {
    test('results are grouped by deviceClass/mode, in name order', () {
      final report = PtParityReport.of([
        _result('Router/privileged', match: true, strict: true),
        _result('Switch/user'),
        _result('Router/privileged', command: 'show ip route'),
        _result('Pc/command-prompt', match: true),
      ], skipped: 2);
      expect(
        [for (final group in report.groups) group.group],
        ['Pc/command-prompt', 'Router/privileged', 'Switch/user'],
      );
      expect(report.group('Router/privileged')?.counts, {
        'total': 2,
        'pass': 1,
        'strictPass': 1,
      });
      expect(
        report.group('Router/privileged')?.failures.single.command,
        'show ip route',
      );
      expect(report.group('Switch/user')?.counts, {
        'total': 1,
        'pass': 0,
        'strictPass': 0,
      });
      expect(report.total, 4);
      expect(report.pass, 2);
      expect(report.strictPass, 1);
      expect(report.skipped, 2);
      expect(report.group('Router/config'), isNull);
    });

    test('a report survives the JSON the replay worker writes', () {
      final report = PtParityReport.of(
        [
          _result('Router/privileged', match: true),
          _result(
            'Router/privileged',
            command: 'show ip route',
            captureFile: 'cli/lab/D1.json',
          ),
        ],
        skipped: 1,
        loadErrors: {'lab': 'not a save'},
      );
      final restored = PtParityReport.fromJson(
        jsonDecode(jsonEncode(report.toJson())),
      );
      expect(restored.toJson(), report.toJson());
      expect(restored.skipped, 1);
      expect(restored.loadErrors, {'lab': 'not a save'});
      expect(
        restored.group('Router/privileged')?.failures.single.id,
        'cli/lab/D1.json #1',
      );
    });

    test('the table lists each group and the overall score', () {
      final report = PtParityReport.of([
        _result('Router/privileged', match: true),
        _result('Router/privileged', command: 'show ip route'),
        _result('Switch/user', command: 'show version'),
      ]);
      final lines = ptScoreTable(report).split('\n');
      expect(lines.first, contains('Group'));
      expect(lines[1], startsWith('Router/privileged'));
      expect(lines[1], contains('   1/2'));
      expect(lines[1], contains('  50%'));
      expect(lines[2], startsWith('Switch/user'));
      expect(lines.last, startsWith('OVERALL'));
      expect(lines.last, contains('   1/3'));
      expect(lines.last, contains('  33%'));
    });
  });

  group('the baseline', () {
    test(
      'round-trips through JSON with per group counts and an overall block',
      () {
        final report = PtParityReport.of([
          _result('Router/privileged', match: true, strict: true),
          _result('Switch/user'),
        ]);
        final baseline = _recording(report);
        final json = baseline.toJson();
        expect(json.keys, [
          'schema',
          'generatedAt',
          'appVersion',
          'overall',
          'groups',
        ]);
        expect(json['groups'], {
          'Router/privileged': {'total': 1, 'pass': 1, 'strictPass': 1},
          'Switch/user': {'total': 1, 'pass': 0, 'strictPass': 0},
        });
        expect(json['overall'], {'total': 2, 'pass': 1, 'strictPass': 1});
        final restored = PtBaseline.fromJson(jsonDecode(jsonEncode(json)));
        expect(restored.toJson(), json);
      },
    );

    test('a malformed baseline names the field that is wrong', () {
      expect(
        () => PtBaseline.fromJson({'schema': 2}),
        throwsA(
          isA<PtFixtureException>().having(
            (error) => error.message,
            'message',
            '`schema` is 2, expected 1.',
          ),
        ),
      );
      expect(
        () => PtBaseline.fromJson({
          'schema': 1,
          'groups': {
            'Router/user': {'total': 3, 'pass': 4},
          },
          'overall': {'total': 3, 'pass': 4, 'strictPass': 0},
        }),
        throwsA(
          isA<PtFixtureException>().having(
            (error) => error.message,
            'message',
            contains('groups["Router/user"]'),
          ),
        ),
      );
      expect(
        () => PtBaseline.fromJson({'schema': 1, 'groups': <String, Object?>{}}),
        throwsA(isA<PtFixtureException>()),
      );
    });
  });

  group('the ratchet', () {
    final today = PtParityReport.of([
      _result('Router/privileged', match: true, strict: true),
      _result('Router/privileged', command: 'show ip route'),
      _result('Switch/user', command: 'show version'),
      _result('Pc/command-prompt', match: true, command: 'ipconfig'),
    ]);

    test('holds while every group keeps its passes', () {
      final verdict = judgePtParity(today, _recording(today));
      expect(verdict.ok, isTrue);
      expect(verdict.regressed, isEmpty);
      expect(verdict.unbaselined, isEmpty);
      expect(verdict.vanished, isEmpty);
    });

    test('fails a group that lost passes, naming the commands that fail', () {
      final richer = PtParityReport.of([
        _result('Router/privileged', match: true, strict: true),
        _result('Router/privileged', match: true, command: 'show ip route'),
        _result('Switch/user', command: 'show version'),
        _result('Pc/command-prompt', match: true, command: 'ipconfig'),
      ]);
      final baseline = _recording(richer);
      final verdict = judgePtParity(today, baseline);
      expect(verdict.ok, isFalse);
      expect(
        [for (final group in verdict.regressed) group.group],
        ['Router/privileged'],
      );
      final text = describePtRatchet(
        verdict,
        baseline,
        baselinePath: 'baseline.json',
      );
      expect(text, contains('Baseline: baseline.json'));
      expect(text, contains('generated 2026-12-13 for app 1.3.1+8'));
      expect(text, contains('Router/privileged: pass 1 of 2, baseline 2 of 2'));
      expect(text, contains('  cli/lab/D1.json #1 [show] at [] show ip route'));
      expect(text, contains('    expected (1 line):\n      |expected'));
      expect(text, contains('    actual (1 line):\n      |actual'));

      final silent = PtParityReport.of([
        _result('Router/privileged', actual: const []),
      ]);
      expect(
        describePtRatchet(
          judgePtParity(silent, baseline),
          baseline,
          baselinePath: 'baseline.json',
        ),
        contains('    actual (0 lines): nothing'),
      );
    });

    test('long outputs and long lists of failures are listed only partly', () {
      final failing = PtParityReport.of([
        for (var i = 0; i < 10; i++)
          _result(
            'Switch/user',
            command: 'show $i',
            expected: List.generate(10, (line) => 'expected $line'),
            actual: List.generate(10, (line) => 'actual $line'),
          ),
      ]);
      final baseline = PtBaseline(
        generatedAt: '2026-12-13',
        appVersion: '1.3.1+8',
        groups: {
          'Switch/user': PtBaselineCount(total: 1, pass: 1, strictPass: 0),
        },
        overall: PtBaselineCount(total: 1, pass: 1, strictPass: 0),
      );
      final text = describePtRatchet(
        judgePtParity(failing, baseline),
        baseline,
        baselinePath: 'baseline.json',
        maxCommands: 3,
        maxLines: 2,
      );
      expect(text, contains('  ... and 7 more failing commands'));
      expect(text, contains('      ... and 8 more lines'));
      expect(text, isNot(contains('show 3')));
    });

    test('more passes, fewer strict passes or fewer entries do not fail', () {
      final morePasses = PtParityReport.of([
        _result('Router/privileged', match: true),
        _result('Router/privileged', match: true, command: 'show ip route'),
        _result('Switch/user', command: 'show version'),
        _result('Pc/command-prompt', match: true, command: 'ipconfig'),
      ]);
      expect(judgePtParity(morePasses, _recording(today)).ok, isTrue);

      // The baseline recorded one strict pass; now there is none, with the
      // same number of passes.
      final lessStrict = PtParityReport.of([
        _result('Router/privileged', match: true),
        _result('Router/privileged', command: 'show ip route'),
        _result('Switch/user', command: 'show version'),
        _result('Pc/command-prompt', match: true, command: 'ipconfig'),
      ]);
      expect(judgePtParity(lessStrict, _recording(today)).ok, isTrue);

      final fewerEntries = PtParityReport.of([
        _result('Router/privileged', match: true, strict: true),
        _result('Switch/user', command: 'show version'),
        _result('Pc/command-prompt', match: true, command: 'ipconfig'),
      ]);
      expect(judgePtParity(fewerEntries, _recording(today)).ok, isTrue);
    });

    test('a group on disk that the baseline lacks asks for the tool', () {
      final baseline = PtBaseline(
        generatedAt: '2026-12-13',
        appVersion: '1.3.1+8',
        groups: {
          'Router/privileged': PtBaselineCount.of(
            today.group('Router/privileged')!,
          ),
        },
        overall: PtBaselineCount(total: 2, pass: 1, strictPass: 1),
      );
      final verdict = judgePtParity(today, baseline);
      expect(verdict.ok, isFalse);
      expect(
        [for (final group in verdict.unbaselined) group.group],
        ['Pc/command-prompt', 'Switch/user'],
      );
      final text = describePtRatchet(verdict, baseline, baselinePath: 'b.json');
      expect(text, contains('Pc/command-prompt: 1 CLI entry on disk but no'));
      expect(text, contains('Switch/user: 1 CLI entry on disk but no entry'));
      expect(text, contains('Record the current fixture set'));
      expect(text, contains(ptBaselineToolCommand));
    });

    test('a baseline group with passes but nothing on disk does not pass', () {
      final smaller = PtParityReport.of([
        _result('Router/privileged', match: true, strict: true),
        _result('Router/privileged', command: 'show ip route'),
      ]);
      final verdict = judgePtParity(smaller, _recording(today));
      expect(verdict.ok, isFalse);
      expect(
        [for (final gone in verdict.vanished) gone.key],
        ['Pc/command-prompt'],
      );
      expect(
        describePtRatchet(verdict, _recording(today), baselinePath: 'b.json'),
        contains(
          'Pc/command-prompt: baseline.json records 1 pass, but no help, '
          'show or exec entry is on disk any more.',
        ),
      );
    });
  });

  group('version and date', () {
    test('the app version comes from the pubspec version line', () {
      final folder = Directory.systemTemp.createTempSync('pt_reference_');
      addTearDown(() => folder.deleteSync(recursive: true));
      final pubspec = File(p.join(folder.path, 'pubspec.yaml'))
        ..writeAsStringSync('name: net_builder\nversion: 1.3.1+8\n');
      expect(ptAppVersion(pubspec), '1.3.1+8');
      pubspec.writeAsStringSync('name: net_builder\n');
      expect(() => ptAppVersion(pubspec), throwsA(isA<PtFixtureException>()));
    });

    test('the generated date is the UTC date', () {
      expect(
        ptUtcDate(DateTime.parse('2026-12-13T23:30:00-05:00')),
        '2026-12-14',
      );
    });
  });
}

/// A fresh sample tree with [mutate] applied, removed when the test ends.
Directory sampleWith(void Function(Directory root) mutate) {
  final root = Directory.systemTemp.createTempSync('pt_reference_fixtures_');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  PtSampleTree.write(root);
  mutate(root);
  return root;
}

/// A file of the tree, its folders created if they are not there yet.
File fileAt(Directory root, String relative) =>
    File(p.joinAll([root.path, ...relative.split('/')]))
      ..parent.createSync(recursive: true);

/// Changes one JSON document of the tree in place.
void editJson(
  Directory root,
  String relative,
  void Function(Map<String, dynamic> json) edit,
) {
  final file = fileAt(root, relative);
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  edit(json);
  file.writeAsStringSync(jsonEncode(json));
}

Map<String, dynamic> object(Object? value) => value as Map<String, dynamic>;

List<dynamic> list(Object? value) => value as List<dynamic>;

/// Changes the sample's router capture in place.
void _editRouter(
  Directory root,
  void Function(Map<String, dynamic> capture) edit,
) => editJson(root, 'cli/ospf-correct/R1.json', (json) => edit(json));

/// One scored entry of a made-up capture `cli/lab/D1.json`.
PtEntryResult _result(
  String group, {
  bool match = false,
  bool strict = false,
  String command = 'show version',
  String captureFile = 'cli/lab/D1.json',
  List<String> expected = const ['expected'],
  List<String> actual = const ['actual'],
}) => PtEntryResult(
  captureFile: captureFile,
  topology: 'lab',
  device: 'D1',
  deviceClass: group.split('/').first,
  mode: group.split('/').last,
  kind: PtCliEntryKind.show,
  index: 0,
  at: const [],
  command: command,
  expected: expected,
  actual: actual,
  match: match,
  strictMatch: strict,
);

/// The baseline that records exactly what [report] scored.
PtBaseline _recording(PtParityReport report) =>
    PtBaseline.of(report, generatedAt: '2026-12-13', appVersion: '1.3.1+8');

/// One fixture rule and how the sample tree is broken to trip it.
final _rules = <_Rule>[
  (
    name: 'manifest: schema must be 1',
    problem: 'manifest.json: `schema` is 2, expected 1',
    mutate: (root) =>
        editJson(root, 'manifest.json', (json) => json['schema'] = 2),
  ),
  (
    name: 'manifest: topology ids are unique',
    problem: 'declares topology id "ospf-correct" a second time',
    mutate: (root) => editJson(root, 'manifest.json', (json) {
      final topologies = json['topologies'] as List<dynamic>;
      topologies.add(topologies.first);
    }),
  ),
  (
    name: 'manifest: a topology file must exist',
    problem:
        'topology "ospf-correct" lists `topologies/absent.pkt`, which does '
        'not exist',
    mutate: (root) => editJson(root, 'manifest.json', (json) {
      object(list(json['topologies']).first)['file'] = 'topologies/absent.pkt';
    }),
  ),
  (
    name: 'manifest: a listed capture must exist',
    problem: 'captures.ui[0] lists `ui/absent.json`, which does not exist',
    mutate: (root) => editJson(root, 'manifest.json', (json) {
      object(json['captures'])['ui'] = [
        {'file': 'ui/absent.json'},
      ];
    }),
  ),
  (
    name: 'manifest: a capture is listed under its own kind',
    problem:
        'captures.simulation[0] lists `cli/capture-plan.json`, which is '
        'not under `simulation/`',
    mutate: (root) => editJson(root, 'manifest.json', (json) {
      final captures = object(json['captures']);
      captures['simulation'] = [
        {'file': 'cli/capture-plan.json'},
      ];
      captures['cli'] = list(captures['cli']).sublist(1);
    }),
  ),
  (
    name: 'a file on disk is listed in the manifest',
    problem:
        'cli/ospf-correct/R2.json: on disk but not listed in manifest.json '
        '(captures.cli)',
    mutate: (root) =>
        fileAt(root, 'cli/ospf-correct/R2.json').writeAsStringSync(
          jsonEncode({...PtSampleTree.routerCapture, 'device': 'R2'}),
        ),
  ),
  (
    name: 'a file under simulation/ is listed in the manifest',
    problem:
        'simulation/extra.json: on disk but not listed in manifest.json '
        '(captures.simulation)',
    mutate: (root) =>
        fileAt(root, 'simulation/extra.json').writeAsStringSync('{}'),
  ),
  (
    name: 'only the capture plan sits directly under cli/',
    problem:
        'cli/R1.json: a CLI capture must be `cli/<topology>/<device>.json`',
    mutate: (root) => fileAt(
      root,
      'cli/R1.json',
    ).writeAsStringSync(jsonEncode(PtSampleTree.routerCapture)),
  ),
  (
    name: 'ui: id equals the file stem',
    problem:
        'ui/main-window.json: `id` is "main" but the file stem is '
        '"main-window"',
    mutate: (root) =>
        editJson(root, 'ui/main-window.json', (json) => json['id'] = 'main'),
  ),
  (
    name: 'ui: elements is a non-empty list',
    problem: 'ui/main-window.json: `elements` must be a non-empty list',
    mutate: (root) => editJson(
      root,
      'ui/main-window.json',
      (json) => json['elements'] = <Object?>[],
    ),
  ),
  (
    name: 'ui: element kind is a string',
    problem: 'ui/main-window.json: elements[0] needs a non-empty string `kind`',
    mutate: (root) => editJson(root, 'ui/main-window.json', (json) {
      object(list(json['elements'])[0])['kind'] = 7;
    }),
  ),
  (
    name: 'ui: element title is a string or null',
    problem:
        'ui/main-window.json: elements[1] `title` must be a string or '
        'null, found a number.',
    mutate: (root) => editJson(root, 'ui/main-window.json', (json) {
      object(list(json['elements'])[1])['title'] = 3;
    }),
  ),
  (
    name: 'ui: shot exists when it is set',
    problem:
        'ui/main-window.json: `shot` points at `shots/absent.png`, which '
        'does not exist under `ui/`',
    mutate: (root) => editJson(
      root,
      'ui/main-window.json',
      (json) => json['shot'] = 'shots/absent.png',
    ),
  ),
  (
    name: 'cli: the folder is the topology',
    problem:
        'cli/ospf-correct/R1.json: `topology` is "other" but the file '
        'sits in `cli/ospf-correct/`',
    mutate: (root) =>
        _editRouter(root, (capture) => capture['topology'] = 'other'),
  ),
  (
    name: 'cli: the file stem is the device',
    problem:
        'cli/ospf-correct/R1.json: `device` is "R9" but the file stem is '
        '"R1"',
    mutate: (root) => _editRouter(root, (capture) => capture['device'] = 'R9'),
  ),
  (
    name: 'cli: the topology is declared in the manifest',
    problem:
        'cli/other/R1.json: topology "other" is not declared in '
        'manifest.json',
    mutate: (root) {
      fileAt(root, 'cli/other/R1.json').writeAsStringSync(
        jsonEncode({...PtSampleTree.routerCapture, 'topology': 'other'}),
      );
      editJson(root, 'manifest.json', (json) {
        list(
          object(json['captures'])['cli'],
        ).add({'file': 'cli/other/R1.json'});
      });
    },
  ),
  (
    name: 'cli: kind is help, show, exec or config',
    problem:
        'cli/ospf-correct/R1.json: entry 1 has `kind` "run"; allowed: '
        'help, show, exec, config',
    mutate: (root) => _editRouter(
      root,
      (capture) => object(list(capture['entries'])[0])['kind'] = 'run',
    ),
  ),
  (
    name: 'cli: command is not empty',
    problem: 'cli/ospf-correct/R1.json: entry 2 needs a non-empty `command`',
    mutate: (root) => _editRouter(
      root,
      (capture) => object(list(capture['entries'])[1])['command'] = ' ',
    ),
  ),
  (
    name: 'cli: mode is not empty',
    problem: 'cli/ospf-correct/R1.json: entry 1 needs a non-empty `mode`',
    mutate: (root) => _editRouter(
      root,
      (capture) => object(list(capture['entries'])[0])['mode'] = '',
    ),
  ),
  (
    name: 'cli: at is a list of strings',
    problem: 'cli/ospf-correct/R1.json: entry 3 `at` must be a list of strings',
    mutate: (root) => _editRouter(
      root,
      (capture) => object(list(capture['entries'])[2])['at'] = 'enable',
    ),
  ),
  (
    name: 'cli: lines is a list of strings',
    problem:
        'cli/ospf-correct/R1.json: entry 3 `lines` must be a list of '
        'strings',
    mutate: (root) => _editRouter(
      root,
      (capture) => object(list(capture['entries'])[2])['lines'] = [1, 2],
    ),
  ),
  (
    name: 'cli: entries is a non-empty list',
    problem: 'cli/ospf-correct/R1.json: `entries` must be a non-empty list',
    mutate: (root) => _editRouter(root, (capture) => capture['entries'] = []),
  ),
  (
    name: 'cli: deviceClass is not empty',
    problem: 'cli/ospf-correct/R1.json: needs a non-empty `deviceClass`',
    mutate: (root) =>
        _editRouter(root, (capture) => capture['deviceClass'] = ''),
  ),
  (
    name: 'cli: schema is 1',
    problem: 'cli/ospf-correct/R1.json: `schema` is 3, expected 1',
    mutate: (root) => _editRouter(root, (capture) => capture['schema'] = 3),
  ),
  (
    name: 'inventory: source is present',
    problem: 'inventory/commands.json: needs a `source`',
    mutate: (root) => editJson(
      root,
      'inventory/commands.json',
      (json) => json['source'] = ' ',
    ),
  ),
  (
    name: 'inventory: main arrays are present and non-empty',
    problem: 'inventory/features.json: `pages` must be a non-empty list',
    mutate: (root) => editJson(
      root,
      'inventory/features.json',
      (json) => json['pages'] = <Object?>[],
    ),
  ),
  (
    name: 'inventory: schema is 1',
    problem: 'inventory/commands.json: `schema` is 7, expected 1',
    mutate: (root) =>
        editJson(root, 'inventory/commands.json', (json) => json['schema'] = 7),
  ),
  (
    name: 'a capture that is not JSON',
    problem: 'ui/main-window.json: is not valid JSON',
    mutate: (root) =>
        fileAt(root, 'ui/main-window.json').writeAsStringSync('{'),
  ),
];
