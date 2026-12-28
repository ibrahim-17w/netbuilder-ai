import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/build_request_reader.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/sizing_service.dart';

void main() {
  const questions = <(String, String, String)>[
    (
      "uplink",
      "Which router do I need if the landlord provides the internet connection?",
      "router|firewall|wan|isp|provider|internet|uplink|bandwidth",
    ),
    (
      "uplink",
      "Is my provider's box enough as a router for a one-room office?",
      "router|firewall|wan|isp|provider|internet|uplink|bandwidth",
    ),
    (
      "uplink",
      "What router would you recommend for a shop that also has guest Wi-Fi?",
      "router|firewall|wan|isp|provider|internet|uplink|bandwidth",
    ),
    (
      "uplink",
      "Should I plug the switch straight into the ISP box or buy a router?",
      "router|firewall|wan|isp|provider|internet|uplink|bandwidth",
    ),
    (
      "uplink",
      "What should I ask my ISP before I wire the office?",
      "router|firewall|wan|isp|provider|internet|uplink|bandwidth",
    ),
    (
      "uplink",
      "Do I need a separate firewall between our router and the internet?",
      "router|firewall|wan|isp|provider|internet|uplink|bandwidth",
    ),
    (
      "uplink",
      "How do we choose a router if the staff all take video calls?",
      "router|firewall|wan|isp|provider|internet|uplink|bandwidth",
    ),
    (
      "uplink",
      "Can two internet connections keep our shop online if one stops?",
      "router|firewall|wan|isp|provider|internet|uplink|bandwidth",
    ),
    (
      "uplink",
      "What kind of router should I buy to link a second office later?",
      "router|firewall|wan|isp|provider|internet|uplink|bandwidth",
    ),
    (
      "uplink",
      "Do I need a business router or is a home one okay for a tiny team?",
      "router|firewall|wan|isp|provider|internet|uplink|bandwidth",
    ),
    (
      "ports",
      "What switch should I choose if I have phones that get power from the cable?",
      "switch|ethernet|port|cable|copper|fiber|poe",
    ),
    (
      "ports",
      "How many switch ports do I need for my desks and two access points?",
      "switch|ethernet|port|cable|copper|fiber|poe",
    ),
    (
      "ports",
      "Do I need a managed switch if customers will be on a separate network?",
      "switch|ethernet|port|cable|copper|fiber|poe",
    ),
    (
      "ports",
      "What kind of switch would you choose for an office with a shared printer?",
      "switch|ethernet|port|cable|copper|fiber|poe",
    ),
    (
      "ports",
      "Should I start with a cheap switch or get one with spare ports?",
      "switch|ethernet|port|cable|copper|fiber|poe",
    ),
    (
      "ports",
      "Can I use one switch for network phones and normal computers?",
      "switch|ethernet|port|cable|copper|fiber|poe",
    ),
    (
      "ports",
      "What switch would power my ceiling access points without extra outlets?",
      "switch|ethernet|port|cable|copper|fiber|poe",
    ),
    (
      "ports",
      "Which Ethernet cable should I run under the desks in the new room?",
      "switch|ethernet|port|cable|copper|fiber|poe",
    ),
    (
      "ports",
      "What cable do I need to reach the warehouse across the yard?",
      "switch|ethernet|port|cable|copper|fiber|poe",
    ),
    (
      "ports",
      "Should I use fiber or copper between my two buildings?",
      "switch|ethernet|port|cable|copper|fiber|poe",
    ),
    (
      "wireless",
      "How many access points would you plan for 18 staff in one room?",
      "wireless|wi-fi|access point|backhaul|coverage|roaming",
    ),
    (
      "wireless",
      "How many APs for 75 people across two office floors?",
      "wireless|wi-fi|access point|backhaul|coverage|roaming",
    ),
    (
      "wireless",
      "Which access point placement works when the walls are thick?",
      "wireless|wi-fi|access point|backhaul|coverage|roaming",
    ),
    (
      "wireless",
      "Should I use mesh Wi-Fi or wired access points for the new clinic?",
      "wireless|wi-fi|access point|backhaul|coverage|roaming",
    ),
    (
      "wireless",
      "What Wi-Fi would you recommend for a café where phones move between rooms?",
      "wireless|wi-fi|access point|backhaul|coverage|roaming",
    ),
    (
      "wireless",
      "Would you use one AP or several across a hallway and meeting rooms?",
      "wireless|wi-fi|access point|backhaul|coverage|roaming",
    ),
    (
      "wireless",
      "How should I choose access points for staff making Wi-Fi calls?",
      "wireless|wi-fi|access point|backhaul|coverage|roaming",
    ),
    (
      "wireless",
      "What AP plan makes sense if I have three floors but a small staff?",
      "wireless|wi-fi|access point|backhaul|coverage|roaming",
    ),
    (
      "wireless",
      "Does an office need Wi-Fi 7 or are cheaper access points enough?",
      "wireless|wi-fi|access point|backhaul|coverage|roaming",
    ),
    (
      "wireless",
      "What sort of wireless backhaul should I plan before drilling new cable runs?",
      "wireless|wi-fi|access point|backhaul|coverage|roaming",
    ),
    (
      "guests",
      "Should guest Wi-Fi be separate from the café's payment terminal?",
      "vlan|segmen|isolat|guest|firewall|acl",
    ),
    (
      "guests",
      "What setup would you recommend so customers can't see the staff computers?",
      "vlan|segmen|isolat|guest|firewall|acl",
    ),
    (
      "guests",
      "How much does a separate guest network matter in a tiny office?",
      "vlan|segmen|isolat|guest|firewall|acl",
    ),
    (
      "guests",
      "What firewall approach should I use when visitors bring their own laptops?",
      "vlan|segmen|isolat|guest|firewall|acl",
    ),
    (
      "guests",
      "Can I keep guest Wi-Fi and the office printer covered by different rules?",
      "vlan|segmen|isolat|guest|firewall|acl",
    ),
    (
      "guests",
      "Should the security cameras go in a separate VLAN from my work laptops?",
      "vlan|segmen|isolat|guest|firewall|acl",
    ),
    (
      "guests",
      "What network design would you use for a clinic with visitor Wi-Fi?",
      "vlan|segmen|isolat|guest|firewall|acl",
    ),
    (
      "guests",
      "Do we need VLANs so a customer can't open the shared office files?",
      "vlan|segmen|isolat|guest|firewall|acl",
    ),
    (
      "guests",
      "What switch configuration should I plan for a guest VLAN?",
      "vlan|segmen|isolat|guest|firewall|acl",
    ),
    (
      "guests",
      "What approach would keep the waiting-room tablets away from our staff PCs?",
      "vlan|segmen|isolat|guest|firewall|acl",
    ),
    (
      "site",
      "Which network design makes sense for a small two-floor office?",
      "layout|switch|router|network|rack|cable|ups|power|access point",
    ),
    (
      "site",
      "What network layout would you recommend for a front office and a warehouse?",
      "layout|switch|router|network|rack|cable|ups|power|access point",
    ),
    (
      "site",
      "Should I run every desk to one cabinet or put a switch on each floor?",
      "layout|switch|router|network|rack|cable|ups|power|access point",
    ),
    (
      "site",
      "What kind of rack and patch panel should we plan for a small office?",
      "layout|switch|router|network|rack|cable|ups|power|access point",
    ),
    (
      "site",
      "How would I choose a UPS for the router and the switch?",
      "layout|switch|router|network|rack|cable|ups|power|access point",
    ),
    (
      "site",
      "Do we need any network gear besides the router, switch, and access points?",
      "layout|switch|router|network|rack|cable|ups|power|access point",
    ),
    (
      "site",
      "What cabling setup would you recommend for a store with rooms in the back?",
      "layout|switch|router|network|rack|cable|ups|power|access point",
    ),
    (
      "site",
      "Where should the network cabinet go if the ISP enters at the front desk?",
      "layout|switch|router|network|rack|cable|ups|power|access point",
    ),
    (
      "site",
      "Should each branch have its own router before we link them?",
      "layout|switch|router|network|rack|cable|ups|power|access point",
    ),
    (
      "site",
      "What should we plan for Wi-Fi and cabling when moving to a larger office?",
      "layout|switch|router|network|rack|cable|ups|power|access point",
    ),
    (
      "services",
      "Do I need a dedicated server for addresses or can my router handle DHCP?",
      "dhcp|printer|dns|server|file shar|static|reserv",
    ),
    (
      "services",
      "What should I plan if two printers will be shared by all office PCs?",
      "dhcp|printer|dns|server|file shar|static|reserv",
    ),
    (
      "services",
      "What is the simplest way to set up a shared network printer?",
      "dhcp|printer|dns|server|file shar|static|reserv",
    ),
    (
      "services",
      "Do we need a separate DNS server just to use a shared printer?",
      "dhcp|printer|dns|server|file shar|static|reserv",
    ),
    (
      "services",
      "What DHCP range should I use for a small office with printers on fixed addresses?",
      "dhcp|printer|dns|server|file shar|static|reserv",
    ),
    (
      "services",
      "How do I keep the printer address from changing when power goes off?",
      "dhcp|printer|dns|server|file shar|static|reserv",
    ),
    (
      "services",
      "What service gives new laptops an address without typing one?",
      "dhcp|printer|dns|server|file shar|static|reserv",
    ),
    (
      "services",
      "How do I make sure visitor devices can't print on the staff printer?",
      "dhcp|printer|dns|server|file shar|static|reserv",
    ),
    (
      "services",
      "Should our small office host the file shares on one PC or use a server?",
      "dhcp|printer|dns|server|file shar|static|reserv",
    ),
    (
      "services",
      "What should I plan if there is no local server and we use cloud apps?",
      "dhcp|printer|dns|server|file shar|static|reserv",
    ),
  ];
  for (final row in questions) {
    test('zero-key advice ${row.$1}: ${row.$2}', () {
      final reply = OfflineAssistantService.reply(
        rawText: row.$2,
        normalized: NetworkIntent.bridgeBrief(row.$2),
        target: 'packet-tracer',
      );
      expect(
        reply.intent,
        isIn(['advice', 'howto', 'capability', 'question', 'vague']),
        reason: reply.text,
      );
      expect(reply.repairedPlan, isNull);
      expect(
        reply.text.toLowerCase(),
        contains(RegExp(row.$3)),
        reason: reply.text,
      );
      expect(reply.text.toLowerCase(), isNot(contains('file was built')));
    });
  }

  const sizing = <(String, int, int, bool)>[
    ('Build the office network for 9 employees with no Wi-Fi.', 9, 1, false),
    (
      'Plan a small company network for one floor and 16 employees.',
      16,
      1,
      true,
    ),
    ('Build a school network for 35 students in 3 classrooms.', 35, 3, true),
    ('Design a clinic network for 7 workers in 2 rooms.', 7, 2, true),
    (
      'Build an industrial network for 11 people on 3 floors with no wireless.',
      11,
      3,
      false,
    ),
    ('Plan internet for 17 employees and 5 rooms at a business.', 17, 5, true),
    ('Build my law office network for 13 staff with no wifi.', 13, 1, false),
    ('Build a company network for 22 staff in 4 rooms.', 22, 4, true),
    ('Design the office network for 32 workers on 2 floors.', 32, 2, true),
    ('Build a network for 27 staff on 3 floors; no wi-fi.', 27, 3, false),
    ('Build a law office network for 14 workers across 2 floors.', 14, 2, true),
    (
      'Build one network for our clinic, 15 employees in 3 rooms, no wireless.',
      15,
      3,
      false,
    ),
  ];
  for (final row in sizing) {
    test('business sizing: ${row.$1}', () {
      final s = SizingService.forBrief(NetworkIntent.bridgeBrief(row.$1))!;
      expect(s.people, row.$2);
      expect(s.zones, row.$3);
      expect(s.accessPoints > 0, row.$4);
      expect(s.reasons, isNotEmpty);
      final intent = NetworkIntent.parseSimple('beginner example', row.$1);
      expect(intent.nodes.where((n) => n.type == 'pc'), hasLength(row.$2));
      expect(
        intent.nodes.where((n) => n.type == 'wireless'),
        hasLength(s.accessPoints),
      );
    });
  }

  const handoffs = <(String, bool)>[
    ('Please export my current Packet Tracer lab file now.', true),
    ('Go ahead and save the current topology file.', true),
    ('Kindly create our current pkt file.', true),
    ('Save the standing lab as a Packet Tracer file.', false),
    // Question-shaped requests discuss export; no file is written until an
    // unmistakable action such as "Export the current Packet Tracer file."
    ('Would you build the pkt file for me?', false),
    ('Can you show me the layout before exporting the pkt?', false),
    ('Keep the draft. Do not save a lab file yet.', false),
    ('Could you export the file after adding another switch?', false),
  ];
  for (final row in handoffs) {
    test('the export reader separates consent from discussion: ${row.$1}', () {
      expect(BuildRequestReader.matches(row.$1), row.$2);
    });
  }
}
