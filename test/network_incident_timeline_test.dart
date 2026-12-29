import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/network_incident_timeline.dart';

void main() {
  String? parse(String body, {bool ar = false}) =>
      NetworkIncidentTimeline.reply(
        '${ar ? 'خط زمني للحادث:' : 'Incident timeline:'}\n$body',
        arabic: ar,
      );
  const a =
      'event A R1 2026-12-29T10:00:07Z link-down offset=+10s uncertainty=1s';
  const b =
      'event B R2 2026-12-29T10:00:00Z neighbor-down offset=-2s uncertainty=1s';
  test('does not intercept normal chat, including incidental keywords', () {
    expect(
      NetworkIncidentTimeline.reply(
        'What is an incident timeline?',
        arabic: false,
      ),
      isNull,
    );
    expect(
      NetworkIncidentTimeline.reply(
        'notes\nIncident timeline:\n$a\n$b',
        arabic: false,
      ),
      isNull,
    );
  });
  test('subtracts signed clock offsets; does not imply causation', () {
    final answer = parse('$b\n$a')!;
    expect(answer, contains('09:59:56.000Z .. 2026-12-29T09:59:58.000Z'));
    expect(answer, contains('10:00:01.000Z .. 2026-12-29T10:00:03.000Z'));
    expect(answer, contains('A before B.'));
    expect(answer, contains('does not establish a root cause'));
    expect(answer, equals(parse('$a\n$b')));
  });
  test('pairwise order survives touching and overlapping observations', () {
    const c =
        'event C R3 2026-12-29T10:00:00Z link-up offset=0s uncertainty=2s';
    final answer = parse('$a\n$b\n$c')!;
    expect(answer, contains('A / C: order uncertain'));
    expect(answer, contains('B / C: order uncertain'));
    expect(answer, contains('A before B.'));
  });
  test('uncalibrated clocks or missing error bounds never yield an order', () {
    for (final value in [
      b.replaceFirst('offset=-2s', 'offset=unknown'),
      b.replaceFirst('uncertainty=1s', 'uncertainty=unknown'),
    ]) {
      final answer = parse('$a\n$value')!;
      expect(answer, contains('A / B: order unknown'));
      expect(answer, isNot(contains('A before B.')));
    }
  });
  test(
    'invalid dates, duplicate IDs and malformed rows reject whole timeline',
    () {
      for (final value in [
        b.replaceFirst('12-29', '02-30'),
        b.replaceFirst('10:00:00', '10:60:00'),
        b.replaceFirst('10:00:00Z', '10:00:00'),
        b.replaceFirst('uncertainty=1s', 'uncertainty=-1s'),
        b.replaceFirst('B ', 'a '),
        b.replaceFirst('event ', 'note '),
      ]) {
        expect(
          parse('$a\n$value'),
          isNot(contains('Time order between events:')),
        );
      }
      expect(parse(a), contains('Supply 2'));
    },
  );
  test('millisecond records, midnight rollover, Arabic labels', () {
    final answer = parse(
      '${a.replaceFirst('10:00:07Z', '00:00:01.250Z')}\n$b',
      ar: true,
    )!;
    expect(answer, contains('2026-12-28T23:59:50.250Z'));
    expect(answer, contains('A قبل B.'));
    expect(answer, contains('لا تثبت السببية'));
  });
}
