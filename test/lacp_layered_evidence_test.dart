import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const _bundle = '''
LACP snapshot vlan=283
WestStack port=Po23 state=down bundled=1 min-links=2 allowed=38,280-285
EastStack port=Po9 state=down bundled=1 min-links=2 allowed=38
''';

AssistantReply _review(String paste) => OfflineAssistantService.reply(
  rawText: paste,
  normalized: paste,
  target: 'packet-tracer',
);

void main() {
  test('one outage can conceal a separate VLAN restriction', () {
    final result = _review('Do we just need to bring the bundle up?\n$_bundle');
    expect(result.text, contains('1 bundled below the minimum of 2'));
    expect(result.text, contains('VLAN 283 is not allowed on EastStack Po9'));
    expect(result.text, contains('even after the bundle recovers'));
    expect(result.text, contains('does not show why a member is not bundled'));
    expect(result.readOnlyDiagnostics, isTrue);
    expect(result.repairedPlan, isNull);
    expect(result.repairedFixes, isEmpty);
  });

  test('down with enough members leaves cause unproved', () {
    final result = _review(_bundle.replaceAll('bundled=1', 'bundled=2'));
    expect(result.text, contains('minimum alone does not explain'));
    expect(result.text, isNot(contains('below the minimum')));
  });

  test('up and allowed still requires effective forwarding evidence', () {
    final result = _review(
      _bundle
          .replaceAll('state=down bundled=1', 'state=up bundled=2')
          .replaceFirst('allowed=38\n', 'allowed=38,283\n'),
    );
    expect(result.text, contains('does not prove VLAN forwarding'));
    expect(result.text, isNot(contains('is not allowed')));
  });

  test('an up bundle below threshold makes the snapshot inconsistent', () {
    final result = _review(_bundle.replaceFirst('state=down', 'state=up'));
    expect(result.text, contains('observations disagree'));
    expect(result.text, isNot(contains('even after the bundle recovers')));
  });

  test('Arabic diagnosis remains scoped to the reported bundle and VLAN', () {
    final result = _review('هل عودة الحزمة تكفي؟\n$_bundle');
    expect(result.text, contains('VLAN 283 غير مسموح بها'));
    expect(result.text, contains('EastStack Po9'));
    expect(result.readOnlyDiagnostics, isTrue);
    expect(result.repairedPlan, isNull);
  });
}
