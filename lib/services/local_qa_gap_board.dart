import 'dart:convert';

enum LocalQaSignal { failed, notRun, noFixture, passed }

typedef LocalQaScenario = ({String title, String axis, String? fixture});

const localQaScenarios = <LocalQaScenario>[
  (
    title: '241-device offline validation and payload',
    axis: 'Device count · synthetic',
    fixture:
        '241 devices is not rejected for count by offline validation or payload',
  ),
  (
    title: 'Separate Android sample review',
    axis: 'Workflow · synthetic',
    fixture:
        'More opens size review and a separate companion only after opt-in',
  ),
  (
    title: 'Arabic narrow logical diagram',
    axis: 'RTL and screen size · synthetic',
    fixture: 'Arabic notice fits a narrow window with large text',
  ),
  (
    title: 'Decoded .pkt drawing label',
    axis: 'Built-in reader · local fixture',
    fixture:
        'decoded lab viewer labels saved coordinates and the drawing limits',
  ),
  (
    title: 'Exact parallel cable focus',
    axis: 'Local topology · synthetic',
    fixture:
        'actual link focus distinguishes parallel ports and dims everything unrelated',
  ),
  (
    title: 'Independent target preference on reopen',
    axis: 'Local storage · synthetic',
    fixture:
        'Android preflight flags only explicit saved mismatch and retains scope on reopen',
  ),
  (
    title: 'Arrange lanes and undo',
    axis: 'Local editing · synthetic',
    fixture:
        'organize action is explicit and one Undo restores the former drawing',
  ),
  (
    title: 'Reopen large campus in native Android Packet Tracer',
    axis: 'External app version and hardware',
    fixture: null,
  ),
  (
    title: 'Verify on low-storage Android device',
    axis: 'Native filesystem and hardware',
    fixture: null,
  ),
  (
    title: 'External Packet Tracer release interoperability',
    axis: 'Native application version',
    fixture: null,
  ),
];

typedef LocalQaReview = ({
  Map<String, LocalQaSignal> signals,
  bool complete,
  int recognized,
});

LocalQaReview reviewLocalQaMachineLog(String raw) {
  if (raw.length > 1024 * 1024) throw const FormatException('QA log too long.');
  final known = {for (final row in localQaScenarios) row.fixture};
  final names = <int, String>{};
  final finished = <String, LocalQaSignal>{};
  var complete = false;
  var count = 0;
  for (final line in const LineSplitter().convert(raw)) {
    if (line.trim().isEmpty) continue;
    if (++count > 10000) throw const FormatException('Too many QA events.');
    if (line.length > 65536) throw const FormatException('QA event too long.');
    final row = jsonDecode(line);
    if (row is! Map) {
      throw const FormatException('Expected Flutter machine JSON lines.');
    }
    switch (row['type']) {
      case 'testStart':
        final test = row['test'];
        if (test is Map &&
            test['id'] is int &&
            test['name'] is String &&
            known.contains(test['name'])) {
          names[test['id'] as int] = test['name'] as String;
        }
      case 'testDone':
        final id = row['testID'];
        final name = names[id];
        if (name == null || row['hidden'] == true || row['skipped'] == true) {
          continue;
        }
        final result = row['result'];
        if (result == 'error' || result == 'failure') {
          finished[name] = LocalQaSignal.failed;
        } else if (result == 'success' &&
            finished[name] != LocalQaSignal.failed) {
          finished[name] = LocalQaSignal.passed;
        }
      case 'done':
        if (row['success'] is bool) complete = true;
    }
  }
  return (
    complete: complete,
    recognized: finished.length,
    signals: {
      for (final expected in localQaScenarios)
        expected.title: expected.fixture == null
            ? LocalQaSignal.noFixture
            : finished[expected.fixture] == LocalQaSignal.failed
            ? LocalQaSignal.failed
            : complete && finished[expected.fixture] == LocalQaSignal.passed
            ? LocalQaSignal.passed
            : LocalQaSignal.notRun,
    },
  );
}
