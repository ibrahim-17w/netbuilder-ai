import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_port_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (text, arabic, expected) in [
    (
      "People on rotating shifts share the same 6 cabled PCs plus 3 cabled printers. How many ports for endpoints, excluding uplinks?",
      false,
      "9 wired switch ports",
    ),
    (
      "عنا ٤٠ موظف ع ورديات بيتشاركوا نفس ٧ كمبيوترات موصولين بكابل وفي ٢ طابعة بكابل. كم منفذ للأجهزة بدون وصلات؟",
      true,
      "بدك 9 منافذ",
    ),
    (
      "11 phones are Wi-Fi-only, four PCs on Ethernet, and three access points with Ethernet uplinks. How many sockets for the wired devices?",
      false,
      "7 wired switch sockets",
    ),
    (
      "في ١٠ موبيل عالوايفاي بس و٥ كمبيوترات بكابل و٢ أجهزة واي فاي بدها كابل. كم فتحة للأجهزة غير وصلة الراوتر؟",
      true,
      "بدك 7 منافذ",
    ),
    (
      "Two rooms with three cabled desks per room, plus four wired cash registers. How many ports are taken before the uplink?",
      false,
      "10 device cables",
    ),
    (
      "عندي ٣ غرف بكل غرفه ٢ مكاتب موصولة وبرا في ٣ أجهزة كاش بكبل. كم كبل أجهزة للسويتش قبل وصلة الرواتر؟",
      true,
      "بدك 9 كبل",
    ),
    (
      "We share the same 8 wired computers and 2 wired printers on shifts, plus 4 wired cameras. How many sockets do these devices need, excluding uplinks?",
      false,
      null,
    ),
    (
      "There are 6 Wi-Fi-only phones, 4 PCs wired by Ethernet and 2 Wi-Fi boxes that get battery power. How many sockets for just those wired devices?",
      false,
      null,
    ),
    (
      "Two rooms with 3 wired desks per room, plus 4 wired tills or 2 wired tills. How many cables before the uplink?",
      false,
      null,
    ),
    (
      "Build an office network for 2 rooms with 3 wired desks per room, plus 4 wired tills. How many cables before the uplink?",
      false,
      null,
    ),
  ]) {
    test(text, () {
      if (expected == null) {
        expect(BeginnerPortBudget.explicitLedger(text, arabic: arabic), isNull);
        return;
      }
      final reply = OfflineAssistantService.reply(
        rawText: text,
        normalized: CasualEnglish.normalize(text),
        target: 'Packet Tracer',
      );
      expect(reply.text, contains(expected));
      expect(reply.repairedPlan, isNull);
    });
  }
}
