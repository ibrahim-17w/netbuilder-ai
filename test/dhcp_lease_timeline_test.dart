import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/dhcp_lease_timeline.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const original = '''
DHCP timeline
ACK: 08:00
Lease: 8h
Observed: 15:20
Timers: defaults
Latest ACK: unknown
Renewal: failed
''';

String read(String input, {bool arabic = false}) =>
    DhcpLeaseTimeline.reply(input, arabic: arabic)!;

void main() {
  test('nominal T2 boundary is not an observed client transition', () {
    final result = read(original.replaceFirst('15:20', '15:00'));
    expect(result, contains('T2: 15:00:00'));
    expect(result, contains('Default timers are nominal'));
    expect(result, contains('Calculated window, not observed client state'));
    expect(result, contains('A timeout is not the same as a valid DHCPNAK'));
  });

  test('offline chat derives a new lease timeline from differing facts', () {
    const facts = '''
DHCP timeline
Lease start: 13:13
Lease: 3h20m
Observed: 16:08
T1: 55m
T2: 2h51m
Latest ACK: confirmed
''';
    final a = OfflineAssistantService.reply(
      rawText: facts,
      normalized: facts,
      target: 'packet-tracer',
    );
    expect(a.text, contains('T1: 14:08:00'));
    expect(a.text, contains('T2: 16:04:00'));
    expect(a.text, contains('Expiry: 16:33:00'));
    expect(a.text, contains('rebinding window'));
    expect(a.readOnlyDiagnostics, isTrue);
    expect(a.repairedPlan, isNull);
  });

  test('default timer derivation does not end the lease on failed renewal', () {
    final result = read(original);
    expect(result, contains('T1: 12:00:00'));
    expect(result, contains('T2: 15:00:00'));
    expect(result, contains('Expiry: 16:00:00'));
    expect(result, contains('observation is in the rebinding window'));
    expect(result, contains('failed renewal alone does not terminate'));
    expect(result, contains('if no newer valid ACK'));
  });

  test('absent timer facts yield conditional estimates, not a phase claim', () {
    final result = read(original.replaceFirst('Timers: defaults\n', ''));
    expect(result, contains('T1 unverified (default estimate only: 12:00:00)'));
    expect(result, contains('T2 unverified (default estimate only: 15:00:00)'));
    expect(result, contains('prevents identifying the exact phase'));
    expect(result, isNot(contains('observation is in the rebinding window')));
  });

  test('explicit timers and offsets work across midnight', () {
    final result = read('''
DHCP timeline
ACK: 2026-12-29T22:30:00+03:00
Lease: 6h
Observed: 2026-12-30T02:45:00+03:00
T1: 2h
T2: 3h
Latest ACK: confirmed
''');
    expect(result, contains('T1: 2026-12-29T21:30:00Z'));
    expect(result, contains('T2: 2026-12-29T22:30:00Z'));
    expect(result, contains('Expiry: 2026-12-30T01:30:00Z'));
    expect(result, contains('observation is in the rebinding window'));
    expect(result, isNot(contains('if no newer valid ACK')));
  });

  test(
    'ambiguous undated midnight or contradictory timer order is rejected',
    () {
      final undated = read(original.replaceFirst('15:20', '00:10'));
      expect(undated, contains('cannot be ordered safely'));
      expect(undated, isNot(contains('Expiry:')));
      final invalid = read(
        original.replaceFirst('Timers: defaults', 'T1: 7h\nT2: 5h'),
      );
      expect(invalid, contains('no phase was inferred'));
    },
  );

  test('one known override suppresses an impossible missing-timer default', () {
    final result = read(original.replaceFirst('Timers: defaults', 'T1: 7h30m'));
    expect(result, contains('T1: 15:30:00'));
    expect(result, contains('T2 unverified; the default would conflict'));
    expect(result, contains('before the scheduled renewal time'));
  });

  test(
    'actual expiry is conditional on the latest ACK, even without T1/T2',
    () {
      final result = read(
        original
            .replaceFirst('Timers: defaults\n', '')
            .replaceFirst('15:20', '16:00'),
      );
      expect(result, contains('Without a new valid ACK'));
      expect(result, contains('stop using that leased address'));
      expect(result, contains('Calculated milestones are not a packet trace'));
    },
  );

  test('Arabic fields, digits, and units reach the same renewal diagnosis', () {
    final result = read('''
توقيت إيجار DHCP
وقت الإقرار: ٠٨:٠٠
مدة الإيجار: ٨ ساعات
وقت الرصد: ١٤:٣٥
المؤقتات: افتراضية
أحدث إقرار: غير مؤكد
التجديد: فشل
''', arabic: true);
    expect(result, contains('T1: 12:00:00'));
    expect(result, contains('نافذة التجديد'));
    expect(result, contains('فشل التجديد وحده لا ينهي'));
  });

  test(
    'unrelated pastes are not consumed and mixed fields do not manufacture evidence',
    () {
      expect(
        DhcpLeaseTimeline.reply('show ip dhcp binding', arabic: false),
        isNull,
      );
      final mixed = read('$original\nR1#show ip dhcp binding');
      expect(mixed, contains('Use one'));
      expect(mixed, isNot(contains('T1: 12:00:00')));
    },
  );
}
