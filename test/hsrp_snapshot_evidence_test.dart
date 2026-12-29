import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const _snapshot = '''
HSRP snapshot group=47 vlan=84 vip=192.0.2.129
CoreWest role=active base=138 effective=117 preempt=off track=down decrement=21
CoreEast role=standby base=109 effective=109 preempt=on track=up decrement=0
''';

AssistantReply _review(String paste) => OfflineAssistantService.reply(
  rawText: paste,
  normalized: paste,
  target: 'packet-tracer',
);

void main() {
  test('mixed captures in either order ask for one HSRP snapshot', () {
    const other =
        'edge-a# show ip route 192.0.2.129\n'
        'Routing entry for 192.0.2.128/25';
    for (final paste in ['$other\n$_snapshot', '$_snapshot\n$other']) {
      final result = _review(paste);
      expect(result.text, contains('Paste the HSRP snapshot separately'));
      expect(result.text, isNot(contains('138 - 21 = 117')));
      expect(result.repairedPlan, isNull);
    }
  });

  test('failed uplink but the active HSRP priority still wins', () {
    final result = _review('Why is failover not happening?\n$_snapshot');
    expect(result.text, contains('138 - 21 = 117'));
    expect(result.text, contains('CoreEast'));
    expect(result.text, contains('at least 30'));
    expect(result.text, contains('not prove traffic delivery'));
    expect(result.readOnlyDiagnostics, isTrue);
    expect(result.repairedPlan, isNull);
    expect(result.repairedFixes, isEmpty);
  });

  test('a higher standby priority without preempt is not enough', () {
    final result = _review(
      _snapshot
          .replaceFirst('effective=117', 'effective=103')
          .replaceFirst('decrement=21', 'decrement=35')
          .replaceFirst('preempt=on', 'preempt=off'),
    );
    expect(result.text, contains('preemption is off on CoreEast'));
    expect(result.text, isNot(contains('at least 30')));
  });

  test(
    'equal priority or contradictory observations never trigger a remedy',
    () {
      final tied = _review(
        _snapshot
            .replaceFirst('effective=117', 'effective=109')
            .replaceFirst('decrement=21', 'decrement=29'),
      );
      expect(tied.text, contains('equal effective priority'));
      final inconsistent = _review(
        _snapshot.replaceFirst('effective=117', 'effective=116'),
      );
      expect(inconsistent.text, contains('does not agree'));
      expect(inconsistent.text, isNot(contains('at least 30')));
      final missing = _review(_snapshot.split('CoreEast').first);
      expect(missing.text, contains('same group and time'));
      expect(missing.repairedPlan, isNull);
    },
  );

  test(
    'changing the fault and removing preempt evidence change the conclusion',
    () {
      final varied = _review(
        _snapshot
            .replaceFirst('CoreWest', 'Dist9')
            .replaceFirst('CoreEast', 'Dist11')
            .replaceFirst('base=138 effective=117', 'base=121 effective=100')
            .replaceFirst('preempt=on', 'preempt=unknown'),
      );
      expect(varied.text, contains('preemption is not confirmed on Dist11'));
      expect(varied.text, isNot(contains('at least')));
    },
  );

  test('Arabic case preserves the observed priorities and evidence limits', () {
    final result = _review(
      'لماذا لم تنتقل البوابة إلى الموجّه الاحتياطي؟\n$_snapshot',
    );
    expect(result.text, contains('138 - 21 = 117'));
    expect(result.text, contains('لا يثبت مرور حركة'));
    expect(result.readOnlyDiagnostics, isTrue);
    expect(result.repairedPlan, isNull);
  });
}
