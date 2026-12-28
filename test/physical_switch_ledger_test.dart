import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_port_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (text, arabic, expected) in [
    (
      "One switch has 12 ports, the other has 19. A single Ethernet cable connects them, taking one port per switch. 3 ports go to the router. How many ports are left for devices?",
      false,
      "26 physical switch ports remain",
    ),
    (
      "One swtich has 7 sockets, another has 13. One cable joins them and uses a soket at each end. Two more sockets for the router links. How many sockets remain?",
      false,
      "16 physical switch ports remain",
    ),
    (
      "عنا سويتش فيه ٧ منافذ والتاني فيه ١٢. كبل واحد بياخد منفذ من كل سويتش وبدي ٣ منافذ للراوتر. قديش بقي للأجهزة؟",
      true,
      "بقي 14 منافذ",
    ),
    (
      "After the router, we have only 2 unused sockets with the current gear. We're adding 9 more wired computers. How many more sockets are we short?",
      false,
      "7 additional physical switch sockets",
    ),
    (
      "بعد الراوتر بقي ٣ منافذ فاضية، وبدنا نزيد ٥ كمبيوترات بكابل. كم فتحة ناقصنا؟",
      true,
      "ناقصك 2 منافذ",
    ),
    (
      "One switch has 8 ports, another has 13. One cable joins them using dedicated SFP sockets at each end. One more port for the router. How many sockets remain?",
      false,
      null,
    ),
    (
      "Build a network: one switch has 8 ports, another has 13. One cable joins them and consumes one at each end. 2 ports for the router. How many ports remain?",
      false,
      null,
    ),
    (
      "One switch has 16 ports and another has 24. How many ports remain?",
      false,
      null,
    ),
    (
      "One switch has 8 powered ports with a 50 W PoE budget. How many sockets remain?",
      false,
      null,
    ),
  ]) {
    test(text, () {
      if (expected == null) {
        expect(BeginnerPortBudget.explicitLedger(text, arabic: arabic), isNull);
        return;
      }
      final r = OfflineAssistantService.reply(
        rawText: text,
        normalized: CasualEnglish.normalize(text),
        target: 'Packet Tracer',
      );
      expect(r.text, contains(expected));
      expect(r.repairedPlan, isNull);
    });
  }
}
