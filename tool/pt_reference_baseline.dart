// Regenerates test/fixtures/pt_reference/baseline.json: the passes each
// `deviceClass/mode` group of the Packet Tracer CLI captures reaches today,
// which test/pt_reference_parity_test.dart then refuses to let fall.
//
//   dart run tool/pt_reference_baseline.dart [--root <dir>] [--out <file>]
//
// Run it after CLI captures are added or changed (the gate fails until every
// group on disk is recorded) and after the app's output improves, to move
// the bar up. It prints a table of the scores and writes the baseline only
// when the fixture tree is valid and holds something to replay. Any group
// that scores lower than the baseline being replaced is called out, so the
// bar is never lowered unnoticed.
//
// Replaying a capture needs the app's plan model and device CLI simulator,
// and both import dart:ui, which the plain Dart VM cannot load. So this
// command runs the replay worker (test/support/pt_reference/
// pt_reference_replay_main.dart) under `flutter test` and reads the JSON it
// writes back. Everything else - reading the fixtures, scoring, the table -
// is the same pure Dart the tests use.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../test/support/pt_reference/pt_reference_fixtures.dart';

const _usage =
    'usage: dart run tool/pt_reference_baseline.dart '
    '[--root <fixture dir>] [--out <baseline file>]';

const _replayWorker = 'test/support/pt_reference/pt_reference_replay_main.dart';

Future<void> main(List<String> arguments) async {
  final options = _Options.parse(arguments, project: _projectRoot());
  final project = options.project;
  final fixtures = PtReferenceFixtures.root(options.root);
  final root = fixtures.root;
  final tree = readPtReferenceTree(root);
  if (tree.problems.isNotEmpty) {
    stderr.writeln(
      'The Packet Tracer reference fixtures break their own rules, so no '
      'baseline was written:',
    );
    for (final problem in tree.problems) {
      stderr.writeln('  - $problem');
    }
    exitCode = 1;
    return;
  }
  if (fixtures.cliCaptures.isEmpty) {
    stderr.writeln(ptNothingToReplayMessage(root, captures: 0));
    exitCode = 1;
    return;
  }
  final report = await _replayThroughFlutter(project, fixtures);
  if (report == null) {
    exitCode = 1;
    return;
  }
  if (report.total == 0) {
    stderr.writeln(
      ptNothingToReplayMessage(root, captures: fixtures.cliCaptures.length),
    );
    exitCode = 1;
    return;
  }
  final baseline = PtBaseline.of(
    report,
    generatedAt: ptUtcDate(DateTime.now()),
    appVersion: ptAppVersion(File(p.join(project.path, 'pubspec.yaml'))),
  );
  _warnAboutDrops(options.out, report);
  PtBaseline.write(options.out, baseline);
  stdout.writeln(ptScoreTable(report));
  if (report.skipped > 0) {
    stdout.writeln();
    stdout.writeln(
      '${report.skipped} config ${report.skipped == 1 ? 'entry' : 'entries'} '
      'read but not replayed.',
    );
  }
  for (final loaded in report.loadErrors.entries) {
    stderr.writeln(
      '! Topology "${loaded.key}" could not be loaded, so each of its '
      'entries counts as a miss: ${loaded.value}',
    );
  }
  stdout.writeln();
  stdout.writeln(
    'Wrote ${options.out.path} (generated ${baseline.generatedAt}, '
    'app ${baseline.appVersion}).',
  );
}

/// A regenerated baseline can move the bar down as well as up. That is what
/// rerunning after captures change is for, but it must not go unnoticed: each
/// group that scores lower than the baseline being replaced is named.
void _warnAboutDrops(File file, PtParityReport report) {
  if (!file.existsSync()) return;
  final PtBaseline previous;
  try {
    previous = PtBaseline.read(file);
  } on PtFixtureException catch (error) {
    stderr.writeln(
      '! The baseline being replaced could not be read, so today\'s scores '
      'were not compared with it: ${error.message}',
    );
    return;
  }
  final verdict = judgePtParity(report, previous);
  for (final score in verdict.regressed) {
    final recorded = previous.groups[score.group]!;
    stderr.writeln(
      '! ${score.group} scores ${score.pass} of ${score.total} now; the '
      'baseline being replaced recorded ${recorded.pass} of '
      '${recorded.total}.',
    );
  }
  for (final gone in verdict.vanished) {
    stderr.writeln(
      '! ${gone.key} recorded ${gone.value.pass} '
      '${gone.value.pass == 1 ? 'pass' : 'passes'} in the baseline being '
      'replaced, but no entry is on disk any more.',
    );
  }
  if (verdict.regressed.isNotEmpty || verdict.vanished.isNotEmpty) {
    stderr.writeln(
      'The new baseline records these lower scores. If that is not what was '
      'meant, put the previous baseline.json back.',
    );
  }
}

/// Starts the replay worker under `flutter test` and reads its report back.
/// Null when that failed; the reason has been printed.
Future<PtParityReport?> _replayThroughFlutter(
  Directory project,
  PtReferenceFixtures fixtures,
) async {
  final worker = p.joinAll([project.path, ..._replayWorker.split('/')]);
  if (!File(worker).existsSync()) {
    stderr.writeln('$worker is missing, so nothing can replay the captures.');
    return null;
  }
  final out = File(
    p.join(
      Directory.systemTemp.path,
      'pt_reference_replay_${pid}_${DateTime.now().microsecondsSinceEpoch}.json',
    ),
  );
  stdout.writeln(
    'Replaying the CLI captures through `flutter test`; this takes a '
    'minute...',
  );
  final Process process;
  try {
    process = await Process.start(
      _flutterCommand(),
      ['test', '--no-pub', worker],
      workingDirectory: project.path,
      runInShell: true,
      environment: {
        ptReferenceRootVariable: fixtures.root.path,
        ptReferenceReplayOutVariable: out.path,
      },
    );
  } on ProcessException catch (error) {
    stderr.writeln('Flutter could not be started: $error');
    return null;
  }
  // Both streams are drained while the process runs, or a long one blocks.
  const decoded = Utf8Decoder(allowMalformed: true);
  final output = Future.wait<String>([
    process.stdout.transform(decoded).join(),
    process.stderr.transform(decoded).join(),
  ]);
  final code = await process.exitCode.timeout(
    const Duration(minutes: 30),
    onTimeout: () {
      process.kill();
      return -1;
    },
  );
  final printed = (await output)[0];
  final errors = (await output)[1];
  PtParityReport? report;
  String? unreadable;
  if (out.existsSync()) {
    try {
      // The worker wraps the report: `{"schema": 1, "report": {...}}`.
      final envelope = jsonDecode(out.readAsStringSync());
      report = PtParityReport.fromJson(
        envelope is Map ? envelope['report'] : null,
      );
    } on PtFixtureException catch (error) {
      unreadable = error.message;
    } on FormatException catch (error) {
      unreadable = 'the report is not valid JSON (${error.message}).';
    }
    out.deleteSync();
  }
  if (code != 0 || report == null) {
    final why = switch (code) {
      -1 => 'timed out after 30 minutes',
      0 =>
        'wrote no usable report${unreadable == null ? '' : ' ($unreadable)'}',
      _ => 'exited with code $code',
    };
    stderr.writeln('The replay under `flutter test` $why. Its output:');
    stdout.write(printed);
    stderr.write(errors);
    return null;
  }
  return report;
}

/// The `flutter` command: the one belonging to this Dart SDK when this is
/// Flutter's own `dart` (`<flutter>/bin/cache/dart-sdk/bin/dart`), else
/// whatever the PATH offers.
String _flutterCommand() {
  final flutterBin = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent;
  final script = p.join(
    flutterBin.path,
    Platform.isWindows ? 'flutter.bat' : 'flutter',
  );
  return File(script).existsSync() ? script : 'flutter';
}

/// The project root: the folder above this script when it holds the pubspec,
/// else the working directory.
Directory _projectRoot() {
  final above = File.fromUri(Platform.script).parent.parent;
  if (File(p.join(above.path, 'pubspec.yaml')).existsSync()) return above;
  return Directory.current;
}

class _Options {
  _Options({required this.project, required this.root, required this.out});

  factory _Options.parse(List<String> arguments, {required Directory project}) {
    var root = p.join(project.path, 'test', 'fixtures', 'pt_reference');
    String? out;
    var index = 0;
    while (index < arguments.length) {
      final argument = arguments[index];
      if (argument == '--help' || argument == '-h') {
        stdout.writeln(_usage);
        exit(0);
      }
      final takesValue =
          (argument == '--root' || argument == '--out') &&
          index + 1 < arguments.length;
      if (!takesValue) {
        stderr.writeln('Unknown or incomplete argument: $argument');
        stderr.writeln(_usage);
        exit(64);
      }
      final value = arguments[index + 1];
      if (argument == '--root') {
        root = value;
      } else {
        out = value;
      }
      index += 2;
    }
    final absoluteRoot = p.normalize(p.absolute(root));
    return _Options(
      project: project,
      root: Directory(absoluteRoot),
      out: File(
        p.normalize(
          p.absolute(out ?? p.join(absoluteRoot, PtBaseline.fileName)),
        ),
      ),
    );
  }

  final Directory project;
  final Directory root;
  final File out;
}
