import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/raw_interface_counter_evidence.dart';

const _header = '''
Raw interface counters:
Elapsed seconds: 120
Before epoch: boot7-clear3
After epoch: boot7-clear3
''';
const _before = '''
BR-SW#show interfaces Gi1/0/7
GigabitEthernet1/0/7 is up, line protocol is up (connected)
  Hardware is Gigabit Ethernet
  MTU 1500 bytes, BW 1000000 Kbit/sec, DLY 10 usec
  Last clearing of "show interface" counters never
  Input queue: 0/75/0/0 (size/max/drops/flushes); Total output drops: 20
  5 minute input rate 0 bits/sec, 0 packets/sec
     10 input errors, 3 CRC, 0 frame, 0 overrun, 0 ignored
     0 output errors, 0 collisions, 0 interface resets
''';
const _after = '''
BR-SW#show interface GigabitEthernet1/0/7
Gi1/0/7 is up, line protocol is up (connected)
  Last clearing of "show interface" counters never
  Input queue: 0/75/0/0 (size/max/drops/flushes); Total output drops: 24
     20 input errors, 9 CRC, 0 frame, 0 overrun, 0 ignored
''';

String read(String text, {bool arabic = false}) =>
    RawInterfaceCounterEvidence.reply(text, arabic: arabic)!;

void main() {
  test(
    'normalizes interface names and renders deltas beside verbatim IOS rows',
    () {
      final result = read('What grew on this port?\n$_header$_before$_after');
      expect(result, contains('BR-SW/gi1/0/7 crc: +6 over 120 s (3.00/min)'));
      expect(result, contains('input-errors: +10 over 120 s (5.00/min)'));
      expect(result, contains('output-drops: +4 over 120 s (2.00/min)'));
      expect(
        result,
        contains('     10 input errors, 3 CRC, 0 frame, 0 overrun, 0 ignored'),
      );
      expect(
        result,
        contains(
          '  Input queue: 0/75/0/0 (size/max/drops/flushes); Total output drops: 24',
        ),
      );
      expect(result, contains('not the cause'));
      expect(result, isNot(contains('Hardware is Gigabit Ethernet')));
    },
  );

  test('wrong device, command port, or output port is not comparable', () {
    for (final bad in [
      _after.replaceFirst('BR-SW#', 'ELSEWHERE#'),
      _after.replaceFirst('GigabitEthernet1/0/7', 'GigabitEthernet1/0/8'),
      _after.replaceFirst('Gi1/0/7 is up', 'Gi1/0/8 is up'),
    ]) {
      final result = read('$_header$_before$bad');
      expect(result, contains('Use Raw interface counters'));
      expect(result, isNot(contains('/min')));
    }
  });

  test(
    'unknown or changed epoch yields exact evidence, but no computed rates',
    () {
      for (final invalid in ['boot7-clear4', 'unknown']) {
        final header = _header.replaceFirst(
          'After epoch: boot7-clear3',
          'After epoch: $invalid',
        );
        final result = read('$header$_before$_after');
        expect(result, contains('continuity is not established'));
        expect(result, contains('20 input errors, 9 CRC'));
        expect(result, isNot(contains('/min')));
      }
    },
  );

  test(
    'a cumulative decrease or inconsistent clearing history overrides a matching epoch',
    () {
      final decrease = _after.replaceFirst('9 CRC', '2 CRC');
      final down = read('$_header$_before$decrease');
      expect(down, contains('one cumulative counter decreased'));
      expect(down, isNot(contains('/min')));
      final reset = _after.replaceFirst('counters never', 'counters 00:00:40');
      final changed = read('$_header$_before$reset');
      expect(changed, contains('last-clear ages conflict'));
      expect(changed, isNot(contains('/min')));
      final goodAges = read(
        '$_header${_before.replaceFirst('counters never', 'counters 01:10:05')}'
        '${_after.replaceFirst('counters never', 'counters 01:12:06')}',
      );
      expect(goodAges, contains('crc: +6'));
    },
  );

  test('a counter missing on one side is never treated as zero', () {
    final onlyErrors = _after.replaceFirst(
      RegExp(r'  Input queue:[^\n]+\n'),
      '',
    );
    final result = read('$_header$_before$onlyErrors');
    expect(result, contains('crc: +6'));
    expect(
      result,
      contains('Not compared (missing on one side): output-drops'),
    );
    expect(result, isNot(contains('output-drops: +')));
  });

  test('extra commands and other formats fail closed', () {
    for (final input in [
      '$_header$_before$_after\nBR-SW#show ip route',
      '$_header$_before$_after\nPING 192.0.2.1',
      '$_header$_before${_after.replaceFirst('BR-SW#', 'admin@srx> ')}',
      'Unrelated raw lines\n$_header$_before$_after',
    ]) {
      expect(read(input), contains('Use Raw interface counters'));
      expect(read(input), isNot(contains('/min')));
    }
    expect(RawInterfaceCounterEvidence.reply(_before, arabic: false), isNull);
  });

  test('64-bit counter input preserves an exact difference', () {
    final initial = _before.replaceFirst(
      'Total output drops: 20',
      'Total output drops: 18446744073709551612',
    );
    final later = _after.replaceFirst(
      'Total output drops: 24',
      'Total output drops: 18446744073709551615',
    );
    final result = read('$_header$initial$later');
    expect(result, contains('output-drops: +3 over 120 s'));
  });

  test('Arabic output retains raw source rows without translating them', () {
    final header = _header.replaceFirst(
      'Raw interface counters:',
      'عدادات الواجهة الخام:',
    );
    final result = read('$header$_before$_after', arabic: true);
    expect(result, contains('سطور IOS ذات الصلة'));
    expect(result, contains('20 input errors, 9 CRC'));
    expect(result, contains('+6 خلال 120 ثانية'));
  });
}
