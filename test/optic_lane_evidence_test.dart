import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/optic_lane_evidence.dart';

const _capture = '''
Optic lanes: West Eth1/17 lane=2 <-> East Eth2/14 lane=4
As of: 2026-12-29T21:01:20Z
Rx: West Eth1/17 lane=2 module=WEST-17 power=-11.5 low=-12 high=-1 dBm at=2026-12-29T21:00:57Z
Rx: East Eth2/14 lane=4 module=EAST-14 power=-17.2 low=-14 high=-1 dBm at=2026-12-29T21:01:00Z
Counter: East Eth2/14 lane=4 module=EAST-14 kind=rx-fec-corrected unit=codewords generation=gen9 count=120 at=2026-12-29T21:00:30Z
Counter: East Eth2/14 lane=4 module=EAST-14 kind=rx-fec-corrected unit=codewords generation=gen9 count=149 at=2026-12-29T21:01:10Z
''';

String read(String input, {bool arabic = false}) =>
    OpticLaneEvidence.reply(input, arabic: arabic)!;

void main() {
  test('offline chat reports scoped optics evidence without an edit', () {
    final a = OfflineAssistantService.reply(
      rawText: _capture,
      normalized: _capture,
      target: 'packet-tracer',
    );
    expect(a.text, contains('3.2 dB below its stated low bound'));
    expect(a.text, contains('+29 codewords'));
    expect(a.readOnlyDiagnostics, isTrue);
    expect(a.repairedPlan, isNull);
  });

  test('two unknown counter generations are not proof of continuity', () {
    final a = read(
      _capture.replaceAll('generation=gen9', 'generation=unknown'),
    );
    expect(a, contains('no usable delta'));
    expect(a, isNot(contains('+29 codewords')));
  });

  test(
    'aligns receiving direction, dBm bounds and the matching lane delta',
    () {
      final result = read('Which direction has evidence?\n$_capture');
      expect(result, contains('west eth1/17 lane 2 -> east eth2/14 lane 4'));
      expect(result, contains('3.2 dB below its stated low bound'));
      expect(result, contains('+29 codewords in 40 s'));
      expect(result, contains('coexist'));
      expect(result, contains('not proof that one caused the other'));
      expect(result, contains('Corrected FEC counts are not packet drops'));
    },
  );

  test('upper overload and equal boundaries remain distinct', () {
    final high = read(_capture.replaceFirst('power=-17.2', 'power=-0.4'));
    expect(high, contains('0.6 dB above its stated high bound'));
    final equal = read(_capture.replaceFirst('power=-17.2', 'power=-1.0'));
    expect(equal, contains('at a stated bound'));
    expect(equal, isNot(contains('coexist')));
  });

  test(
    'a new counter generation, module swap or decrease cannot produce delta',
    () {
      for (final capture in [
        _capture.replaceFirst(
          'generation=gen9 count=149',
          'generation=gen10 count=149',
        ),
        _capture.replaceFirst(
          'module=EAST-14 kind=rx-fec-corrected unit=codewords generation=gen9 count=149',
          'module=EAST-19 kind=rx-fec-corrected unit=codewords generation=gen9 count=149',
        ),
        _capture.replaceFirst('count=149', 'count=119'),
      ]) {
        final result = read(capture);
        expect(result, contains('no usable delta'));
        expect(result, isNot(contains('coexist')));
      }
    },
  );

  test(
    'counter interval must contain Rx and both Rx samples must be fresh',
    () {
      final before = read(_capture.replaceFirst('21:01:10Z', '21:00:56Z'));
      expect(before, contains('Do not correlate that delta'));
      expect(before, isNot(contains('coexist')));
      final stale = read(_capture.replaceFirst('21:00:57Z', '20:57:57Z'));
      expect(stale, contains('not fresh and time-aligned'));
      expect(stale, contains('+29 codewords'));
      expect(stale, isNot(contains('coexist')));
    },
  );

  test(
    'a mismapped lane, aggregate row, or duplicate endpoint never correlates',
    () {
      for (final capture in [
        _capture.replaceAll(
          'Counter: East Eth2/14 lane=4',
          'Counter: East Eth2/14 lane=3',
        ),
        _capture.replaceAll(
          'Counter: East Eth2/14 lane=4',
          'Counter: East Eth2/14',
        ),
        _capture.replaceFirst('East Eth2/14 lane=4', 'West Eth1/17 lane=4'),
      ]) {
        final result = read(capture);
        expect(result, contains('Use one mapped capture'));
        expect(result, isNot(contains('delta:')));
      }
    },
  );

  test('an unpaired snapshot is not compared with a different counter', () {
    final capture = _capture.replaceFirst(
      'rx-fec-corrected unit=codewords generation=gen9 count=149',
      'rx-fec-uncorrectable unit=codewords generation=gen9 count=149',
    );
    final result = read(capture);
    expect(
      result,
      contains('provide exactly two samples from the same counter'),
    );
    expect(result, isNot(contains('delta:')));
  });

  test('large 64-bit counts retain precision', () {
    final capture = _capture
        .replaceFirst('count=120', 'count=18446744073709551609')
        .replaceFirst('count=149', 'count=18446744073709551615');
    expect(read(capture), contains('+6 codewords in 40 s'));
  });

  test(
    'Arabic retains the direction, computed Delta and evidence boundary',
    () {
      final result = read(_capture, arabic: true);
      expect(result, contains('west eth1/17 lane 2 -> east eth2/14 lane 4'));
      expect(result, contains('3.2 dB'));
      expect(result, contains('29 codewords'));
      expect(result, contains('هذا لا يثبت'));
    },
  );

  test('mixed paste cannot be silently discarded', () {
    expect(
      read('SW#show inventory\nModel: XYZ\n$_capture'),
      contains('Use one mapped capture'),
    );
    expect(
      OpticLaneEvidence.reply('SW#show interfaces transceiver', arabic: false),
      isNull,
    );
  });
}
