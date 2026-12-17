import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/unified_cli_analyzer.dart';

void main() {
  test('debug a52 service reply', () {
    const paste = '''
Building configuration...

Current configuration : 980 bytes
!
hostname R1
!
interface GigabitEthernet0/0
 ip address 10.0.0.1 255.255.255.0
 no shutdown
!
line vty 0 4
 password letmein
 login
 transport input telnet
!
end
''';
    const raw = 'explain this, do not change my project\n\n$paste';
    final normalized = CasualEnglish.normalize(raw);
    // ignore: avoid_print
    print('ANALYZE: ${UnifiedCliAnalyzer.analyze(raw)?.runtimeType}');
    final reply = OfflineAssistantService.reply(
      rawText: raw,
      normalized: normalized,
      target: 'packet-tracer',
    );
    // ignore: avoid_print
    print('INTENT: ${reply.intent}');
    // ignore: avoid_print
    print('TEXT:\n${reply.text}');
  });
}
