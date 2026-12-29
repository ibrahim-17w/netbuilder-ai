import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/platform_command_evidence.dart';

const prompt = '''
Platform command check:
Platform: packet-tracer
Version: 9.0.0
Model: 2811
Command: show ip ospf neighbor
''';

void main() {
  test(
    'answers only about an exact captured profile and read-only command',
    () {
      expect(
        PlatformCommandEvidence.reply(prompt, arabic: false),
        contains('lists <cr>'),
      );
      expect(
        PlatformCommandEvidence.reply(
          prompt.replaceFirst('9.0.0', '8.2.2'),
          arabic: false,
        ),
        contains('No matching offline reference'),
      );
      expect(
        PlatformCommandEvidence.reply(
          prompt.replaceFirst('2811', '2960-24TT'),
          arabic: false,
        ),
        contains('does not confirm'),
      );
      expect(
        PlatformCommandEvidence.reply(
          prompt.replaceFirst('show ip ospf neighbor', 'configure terminal'),
          arabic: false,
        ),
        contains('one read-only command'),
      );
    },
  );
}
