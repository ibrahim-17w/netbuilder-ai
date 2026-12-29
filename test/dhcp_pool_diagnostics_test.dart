import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/unified_cli_analyzer.dart';

void main() {
  test('each DHCP pool gets its own counts including exclusions', () {
    final report = UnifiedCliAnalyzer.analyze(
      '''
R1#show ip dhcp pool
Pool STAFF :
 Utilization mark (high/low) : 100 / 0
 Total addresses : 62
 Leased addresses : 58
 Excluded addresses : 4
Pool GUEST :
 Total addresses : 126
 Leased addresses : 20
 Excluded addresses : 6
R1#
'''
          .replaceAll('\n', '\r\n'),
    )!;
    expect(report.command, 'show ip dhcp pool');
    expect(report.findings, hasLength(2));
    expect(report.findings.first, contains('STAFF is exhausted'));
    expect(report.findings.first, contains('58 leased, 4 excluded'));
    expect(report.findings.last, contains('GUEST: 100 addresses'));
    expect(report.findings.last, contains('Check conflicts and policy'));
    expect(report.nextCommands, contains('show ip dhcp conflict'));
    expect(report.fixes, isEmpty);
    final arabic = report.toText(arabic: true);
    expect(arabic, contains('نفدت عناوين نطاق DHCP'));
    expect(arabic, contains('58 مؤجرة و4 مستثناة من أصل 62'));
    expect(arabic, contains('100 عنواناً غير مؤجر'));
    expect(arabic, contains('show ip dhcp conflict'));
    expect(arabic, isNot(contains('is exhausted')));
  });

  test('missing exclusions do not imply free capacity', () {
    final report = UnifiedCliAnalyzer.analyze('''
Pool STAFF :
 Total addresses : 20
 Leased addresses : 10
''')!;
    expect(report.findings.single, contains('headroom is not established'));
  });

  test('partial counters do not merge across pool or command boundaries', () {
    final report = UnifiedCliAnalyzer.analyze('''
Pool STAFF :
 Total addresses : 20
R1#show other-counters
 Leased addresses : 20
Pool GUEST :
 Leased addresses : 20
''')!;
    expect(report.findings, hasLength(2));
    expect(report.findings, everyElement(contains('no capacity conclusion')));
  });

  test('inconsistent or duplicated counters are not exhaustion evidence', () {
    final report = UnifiedCliAnalyzer.analyze('''
Pool STAFF :
 Total addresses : 20
 Leased addresses : 15
 Excluded addresses : 10
Pool GUEST :
 Total addresses : 20
 Leased addresses : 20
 Excluded addresses : 0
 Excluded addresses : 1
''')!;
    expect(report.findings, hasLength(2));
    expect(report.findings, everyElement(contains('no capacity conclusion')));
  });

  test('binding output is not mistaken for pool capacity', () {
    final report = UnifiedCliAnalyzer.analyze('''
R1#show ip dhcp binding
Bindings from all pools not associated with VRF:
IP address        Client-ID
192.168.1.2       0100.1122.3344.55
''')!;
    expect(report.command, 'show ip dhcp binding');
    expect(report.findings.single, contains('not pool capacity'));
    expect(report.nextCommands, contains('show ip dhcp pool'));
  });
  test(
    'offline replies surface conflicting and exhausted pools separately',
    () {
      const raw = '''
R1#show ip dhcp pool
Pool STAFF :
 Total addresses : 62
 Leased addresses : 58
 Excluded addresses : 4
Pool GUEST :
 Total addresses : 16
 Leased addresses : 14
 Excluded addresses : 5
''';
      final reply = OfflineAssistantService.reply(
        rawText: raw,
        normalized: CasualEnglish.normalize(raw),
        target: 'packet-tracer',
      );
      expect(reply.intent, 'howto');
      expect(reply.text, contains('STAFF is exhausted'));
      expect(
        reply.text,
        contains('GUEST: counters are incomplete or inconsistent'),
      );
      expect(reply.text, isNot(contains('expand mask')));
    },
  );
}
