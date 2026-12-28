import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_port_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

AssistantReply read(String q) => OfflineAssistantService.reply(
  rawText: q,
  normalized: CasualEnglish.normalize(q),
  target: 'packet-tracer',
);

void main() {
  test('held-out beginner advice names the right equipment without making a plan', () {
    final starter = read(
      'My company has 17 employees and two meeting rooms. What network equipment should we buy before opening?',
    );
    expect(
      starter.text,
      allOf(
        contains('switch'),
        contains('Ethernet'),
        contains('access points'),
      ),
    );
    expect(starter.repairedPlan, isNull);
    expect(
      read(
        'The router has no more LAN sockets. Can I add five wired PCs without replacing the router?',
      ).text,
      contains('connect a switch to one LAN port'),
    );
    expect(
      read(
        'Which Ethernet cable connects one desktop to a switch in Packet Tracer?',
      ).text,
      contains('Copper Straight-Through'),
    );
    expect(
      read(
        'Does a hidden SSID let us skip WPA2 to make visitor onboarding easier?',
      ).text,
      contains('does not replace'),
    );
  });

  test(
    'held-out switch sizing computes varied port needs rather than guessing',
    () {
      expect(
        read(
          'Would you start with a 24-port switch for 17 desks, three printers and four access points?',
        ).text,
        allOf(
          contains('25 switch ports'),
          contains('24-port switch is too small'),
        ),
      );
      expect(
        read(
          'Can I fit 5 PCs and two access points on an 8-port switch if the router cable also needs a port?',
        ).text,
        allOf(contains('8 switch ports total'), contains('0 ports remain')),
      );
      for (final q in [
        'Can I use a 16-port switch for 12 wireless phones?',
        'Would a 16-port switch fit 3 computers per floor across 7 floors?',
        'Build a lab with a 16-port switch for 8 PCs.',
      ]) {
        expect(BeginnerPortBudget.answer(q), isNull, reason: q);
      }
    },
  );

  test('held-out Arabic safety and basic gear questions stay on topic', () {
    expect(
      read('كيف أفصل الضيوف عن طابعة الموظفين على نفس الشبكة؟').text,
      allOf(contains('الضيوف'), contains('VLAN')),
    );
    expect(
      read('شو أعمل إذا كل الأجهزة السلكية فصلت والواي فاي شغال؟').text,
      allOf(contains('السويتش'), contains('الوصلة الصاعدة')),
    );
  });

  test(
    'specific beginner explanations never intercept direct build changes',
    () {
      for (final cmd in [
        'Can you build a lab with 8 PCs connected to a 16-port switch?',
        'Configure guest Wi-Fi and restrict it from every staff printer.',
        'Connect my printer to the staff switch by Ethernet.',
        'Move the Wi-Fi router to the upstairs office.',
        'Unplug the shop router to test the backup connection.',
      ]) {
        expect(NetworkStudy.isOperationalInquiry(cmd), isFalse, reason: cmd);
        expect(
          NetworkStudy.specificOperationalQuestion(cmd),
          isNull,
          reason: cmd,
        );
        expect(BeginnerPortBudget.answer(cmd), isNull, reason: cmd);
      }
    },
  );
}
