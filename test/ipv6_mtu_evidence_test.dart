import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const report = '''
IPv6 MTU evidence:
Probe data: 1372
Extension headers: 16
Reported MTU: 1400
Quoted packet: 1436
Same probe: yes
''';

void main() {
  test('combines header sizes and a matching PTB offline without editing', () {
    final reply = OfflineAssistantService.reply(
      rawText: report,
      normalized: report,
      target: 'packet-tracer',
    );
    expect(reply.text, contains('= 1436 bytes'));
    expect(reply.text, contains('exceeds it by 36'));
    expect(reply.text, contains('1336 bytes of Echo data'));
    expect(reply.text, contains('does not prove a smaller probe will arrive'));
    expect(reply.readOnlyDiagnostics, isTrue);
    expect(reply.repairedPlan, isNull);
  });

  for (final invalid in [
    report.replaceFirst('Same probe: yes', 'Same probe: unknown'),
    report.replaceFirst('Extension headers: 16', 'Extension headers: 1'),
    'Other capture:\nRoute 2001:db8::/64\n$report',
    '$report\nOther capture:\nRoute 2001:db8::/64',
    report.replaceFirst('Quoted packet: 1436', 'Quoted packet: 1420'),
    report.replaceFirst('Reported MTU: 1400', 'Reported MTU: 1440'),
    report.replaceFirst('Reported MTU: 1400', 'Reported MTU: 1200'),
    '$report\nReported MTU: 1380',
  ]) {
    test(
      'does not endorse a threshold from inconsistent evidence: $invalid',
      () {
        final reply = OfflineAssistantService.reply(
          rawText: invalid,
          normalized: invalid,
          target: 'packet-tracer',
        );
        expect(reply.text, isNot(contains('bytes of Echo data fit')));
        expect(reply.repairedPlan, isNull);
      },
    );
  }

  for (final (headers, data, mtu, length, over, maxData) in [
    (0, 1452, 1280, 1500, 220, 1232),
    (8, 1444, 1492, 1500, 8, 1436),
    (24, 1398, 1460, 1470, 10, 1388),
    (32, 8920, 4470, 9000, 4530, 4390),
  ]) {
    test('fits reported MTU $mtu with $headers additional header bytes', () {
      final text = report
          .replaceFirst('1372', '$data')
          .replaceFirst('headers: 16', 'headers: $headers')
          .replaceFirst('1400', '$mtu')
          .replaceFirst('1436', '$length');
      final reply = OfflineAssistantService.reply(
        rawText: text,
        normalized: text,
        target: 'packet-tracer',
      );
      expect(reply.text, contains('= $length bytes'));
      expect(reply.text, contains('exceeds it by $over'));
      expect(reply.text, contains('$maxData bytes of Echo data fit'));
    });
  }

  test('retains packet arithmetic in Arabic', () {
    const arabic = 'ليش الفحص الكبير لا يمر؟\n$report';
    final reply = OfflineAssistantService.reply(
      rawText: arabic,
      normalized: arabic,
      target: 'packet-tracer',
    );
    expect(reply.text, contains('1436 بايت'));
    expect(reply.text, contains('1336 بايت'));
  });
}
