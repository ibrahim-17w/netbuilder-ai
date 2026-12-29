import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/raw_optic_lane_reader.dart';

const _cmd = 'tester@switch> show interfaces diagnostics optics et-0/0/25';
const _port = 'Physical interface: et-0/0/25';
const _lane0 =
    '      Lane 0\n        Laser receiver power : 0.016 mW / -18.00 dBm';
const _lane1 =
    '      Lane 1\n        Laser receiver power : 0.501 mW / -3.00 dBm';
const _bounds = '''
    Laser rx power high alarm threshold : 2.000 mW / 3.00 dBm
    Laser rx power low alarm threshold : 0.032 mW / -15.00 dBm
    Laser rx power high warning threshold : 1.259 mW / 1.00 dBm
    Laser rx power low warning threshold : 0.063 mW / -12.00 dBm''';

String reply(String capture, {bool arabic = false}) => RawOpticLaneReader.reply(
  '${arabic ? 'قراءة بصريات Junos' : 'Read Junos optics'}:\n$capture',
  arabic: arabic,
)!;

void main() {
  test('requires exact opt-in marker and leaves ordinary chat alone', () {
    expect(
      RawOpticLaneReader.reply('$_cmd\n$_port\n$_lane0', arabic: false),
      isNull,
    );
    expect(
      RawOpticLaneReader.reply(
        'Read Junos optics in this question\n$_port\n$_lane0',
        arabic: false,
      ),
      isNull,
    );
  });

  test(
    'extracts both lanes with source line numbers and matching Rx bounds',
    () {
      final out = reply('$_cmd\n$_port\n$_bounds\n$_lane0\n$_lane1');
      expect(out, contains('et-0/0/25'));
      expect(
        out,
        contains(
          'Lane 0: -18.00 dBm [line 8]. below low alarm; below low warning.',
        ),
      );
      expect(
        out,
        contains(
          'Lane 1: -3.00 dBm [line 10]. No crossing of the shown bounds.',
        ),
      );
      expect(out, contains('low alarm -15.00 dBm [line 4]'));
      expect(out, contains('does not establish the current link state'));
    },
  );

  test(
    'one-sided evidence uses that bound but never fabricates the others',
    () {
      final out = reply(
        '$_port\nLaser rx power low warning threshold: -18.00 dBm\n$_lane0',
      );
      expect(out, contains('at low warning'));
      expect(out, contains('Missing bounds were not inferred'));
      expect(out, isNot(contains('low alarm')));
      expect(out, isNot(contains('below low warning')));
    },
  );

  test('TX, lane warning flags, and unrelated counters are not bounds or Rx', () {
    final noTx = reply(
      '$_cmd\n$_port\nLane 0\nLaser output power : 0.016 mW / -18.00 dBm',
    );
    expect(noTx, contains('no unambiguous Rx reading'));
    final extra = reply(
      '$_cmd\n$_port\nLaser output power low warning threshold : 0.050 mW / -13.00 dBm\n'
      '$_lane0\nLaser receiver power low warning : On\n'
      'tester@switch> show interfaces et-0/0/25 extensive\nFEC Uncorrected Errors : 900\n'
      'Lane 0\nLaser receiver power : -100.0 dBm',
    );
    expect(extra, contains('No usable transceiver Rx thresholds'));
    expect(extra, isNot(contains('-100.0 dBm')));
    expect(extra, isNot(contains('900')));
  });

  test(
    'port mismatch, duplicate capture, and duplicate lane are not merged',
    () {
      for (final capture in [
        '$_cmd\nPhysical interface: et-0/0/26\n$_lane0',
        '$_port\n$_lane0\n$_port\n$_lane1',
        '$_port\n$_lane0\n$_lane0',
        '$_cmd\n$_port\n$_lane0\n$_cmd\n$_port\n$_lane1',
      ]) {
        expect(reply(capture), startsWith('Paste one Junos'));
      }
    },
  );

  test('invalid/reversed or unscoped thresholds do not yield conclusions', () {
    for (final capture in [
      '$_port\nLaser rx power low warning threshold : -1 dBm\nLaser rx power high warning threshold : -3 dBm\n$_lane0',
      '$_port\nLaser rx power high warning threshold : N/A\n$_lane0',
      '$_port\n$_lane0\nLaser rx power high warning threshold : -3 dBm',
      '$_port\nLaser rx power high warning threshold : -3 dBm\nLaser rx power high warning threshold : -2 dBm\n$_lane0',
    ]) {
      final out = reply(capture);
      expect(out, contains('No threshold conclusion'));
      expect(out, isNot(contains('No crossing')));
    }
  });

  test('accepts a documented zero power reading but does not convert it', () {
    final zero = reply(
      '$_port\n$_bounds\nLane 0\nLaser receiver power : 0.000 mW / - Inf dBm',
    );
    expect(zero, contains('Lane 0: -Inf dBm'));
    expect(zero, contains('below low alarm'));
  });

  test('does not trust repeated receive rows or guess units, with Arabic UI', () {
    final out = reply(
      '$_port\n$_lane0\nLaser receiver power : -10 dBm\n'
      'Lane 1\nLaser receiver power : -3 dB\nLane 2\nLaser receiver power : 0.1 mW / -10 dBm',
      arabic: true,
    );
    expect(out, contains('المسار 0: لا توجد قراءة استقبال واضحة'));
    expect(out, contains('المسار 1: لا توجد قراءة استقبال واضحة'));
    expect(out, contains('المسار 2: -10 dBm'));
  });
}
