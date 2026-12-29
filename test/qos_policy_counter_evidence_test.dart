import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/cross_device_evidence.dart';
import 'package:net_builder/services/qos_policy_counter_evidence.dart';

String block({
  String capture = 'A',
  String time = '2026-12-29T09:00:00Z',
  String device = 'EDGE1',
  String iface = 'GigabitEthernet0/0/0',
  String direction = 'output',
  String policy = 'OFFICE-QOS',
  String queue = '4/14/3',
  String priority = '2',
  String classifier = 'dscp ef (46)',
  String packets = '18446744073709550000',
}) =>
    '''
Capture $capture: $device $time
EDGE1#show policy-map interface gi0/0/0 $direction
$iface
 Service-policy $direction: $policy
   queue stats for all priority classes:
     (queue depth/total drops/no-buffer drops) 8/900/72
   Class-map: VOICE (match-any)
     $packets packets, 333 bytes
     Match: $classifier
     Priority: Strict, b/w exceed drops: $priority
     queue limit 4166 packets
     (queue depth/total drops/no-buffer drops) $queue
     (pkts output/bytes output) 50/555
   Class-map: class-default (match-any)
     10 packets, 101 bytes
     (queue depth/total drops/no-buffer drops) 7/366/70
EDGE1#
''';

String input(String body, {String continuity = 'confirmed'}) =>
    'QoS counter evidence:\nClass: VOICE\nContinuity: $continuity\n$body';
String? parse(String raw, {bool ar = false}) =>
    QosPolicyCounterEvidence.reply(raw, arabic: ar);

void main() {
  test(
    'takes only the named real class counters, not aggregates or class-default',
    () {
      final answer = parse(input(block()))!;
      expect(answer, contains('queue total drops: 14'));
      expect(answer, contains('queue no-buffer drops: 3'));
      expect(answer, contains('priority bandwidth-exceed drops: 2'));
      expect(answer, contains('queue depth (instant): 4'));
      expect(answer, isNot(contains('queue total drops: 900')));
      expect(answer, isNot(contains('queue total drops: 366')));
      expect(answer, contains('One cumulative snapshot'));
      expect(answer, contains('not proof of which flow'));
    },
  );

  test('compares matching direction and scope with explicit continuity', () {
    final a = block();
    final b = block(
      capture: 'B',
      time: '2026-12-29T09:01:33Z',
      iface: 'Gi0/0/0',
      queue: '0/29/5',
      priority: '8',
      packets: '18446744073709550012',
    );
    final answer = parse(input('$a\n$b'))!;
    expect(answer, contains('Change over 93 seconds'));
    expect(answer, contains('queue total drops: +15'));
    expect(answer, contains('queue no-buffer drops: +2'));
    expect(answer, contains('priority bandwidth-exceed drops: +6'));
    expect(answer, contains('matched packets: +12'));
    expect(answer, isNot(contains('queue depth (instant): +')));
    expect(
      parse(input('$a\n$b', continuity: 'unknown')),
      contains('Counter continuity is not confirmed'),
    );
  });

  test(
    'no deltas for reversed time, reset, direction, class signature or device mismatch',
    () {
      final a = block();
      final fixtures = [
        block(capture: 'B', time: '2026-12-29T08:59:59Z'),
        block(capture: 'B', time: '2026-12-29T09:00:10Z', queue: '0/1/0'),
        block(capture: 'B', time: '2026-12-29T09:00:10Z', direction: 'input'),
        block(
          capture: 'B',
          time: '2026-12-29T09:00:10Z',
          classifier: 'dscp af31 (26)',
        ),
        block(capture: 'B', time: '2026-12-29T09:00:10Z', device: 'EDGE2'),
        block(capture: 'B', time: '2026-12-29T09:00:10Z', policy: 'OTHER-QOS'),
        block(capture: 'B', time: '2026-12-29T09:00:10Z', iface: 'Gi0/0/1'),
      ];
      for (final b in fixtures) {
        expect(parse(input('$a\n$b')), isNot(contains('Change over')));
      }
    },
  );

  test(
    'declines unsupported nesting, duplicate selected class or invalid day',
    () {
      final a = block();
      expect(
        parse(
          input(
            a.replaceFirst(
              'Class-map: class-default',
              'Service-policy output: CHILD\n   Class-map: class-default',
            ),
          ),
        ),
        contains('unsupported'),
      );
      expect(
        parse(input(a.replaceFirst('class-default (', 'VOICE ('))),
        contains('ambiguous'),
      );
      expect(
        parse(input(block(time: '2026-02-30T09:00:00Z'))),
        contains('Use Class:'),
      );
      expect(
        parse(input(block(queue: '0/18446744073709551616/0'))),
        contains('unsupported'),
      );
    },
  );

  test('dispatch is opt-in and works in Arabic without mutation', () {
    expect(parse('How does QoS classify a flow?\n${block()}'), isNull);
    final answer = CrossDeviceEvidence.review(
      input(
        block(),
      ).replaceFirst('QoS counter evidence:', 'أدلة عدادات جودة الخدمة:'),
      arabic: true,
    );
    expect(answer?.command, 'Scoped network evidence');
    expect(answer?.text, contains('إجمالي إسقاطات الطابور: 14'));
    expect(answer?.text, contains('لم يُغيّر أي إعداد للشبكة'));
  });
}
