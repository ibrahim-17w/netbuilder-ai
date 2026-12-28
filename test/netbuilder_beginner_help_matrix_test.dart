// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  test(
    '100 distinct beginner setup and troubleshooting prompts reach offline reply',
    () {
      final cases = _cases.trim().split('\n');
      expect(cases, hasLength(100));
      expect(cases.map((c) => c.split('~')[1]).toSet(), hasLength(100));
      final missingCases = <int>[];
      final timings = <int>[];
      for (var i = 0; i < cases.length; i++) {
        final (topic, q, rubric) = switch (cases[i].split('~')) {
          [final topic, final q, final rubric] => (topic, q, rubric),
          _ => throw FormatException('Invalid test case ${i + 1}'),
        };
        final elapsed = Stopwatch()..start();
        final answer = OfflineAssistantService.reply(
          rawText: q,
          normalized: CasualEnglish.normalize(q),
          target: 'packet-tracer',
        );
        elapsed.stop();
        if (i > 0) timings.add(elapsed.elapsedMicroseconds);
        String normalize(String s) => s
            .toLowerCase()
            .replaceAll(RegExp(r'[\u064b-\u065f\u0640]'), '')
            .replaceAll(RegExp(r'[\u0622\u0623\u0625]'), '\u0627');
        final text = normalize(answer.text);
        final missing = rubric
            .split(';')
            .where(
              (group) => !group
                  .split('|')
                  .any((part) => text.contains(normalize(part))),
            )
            .toList();
        if (missing.isNotEmpty ||
            ['offtopic', 'unknown', 'plan', 'build'].contains(answer.intent)) {
          final snippet = answer.text.replaceAll(RegExp(r'\s+'), ' ');
          print(
            'BEGINNER_GAP ${jsonEncode([i + 1, topic, q, answer.intent, missing, snippet.length > 420 ? snippet.substring(0, 420) : snippet])}',
          );
          missingCases.add(i + 1);
        }
      }
      timings.sort();
      print(
        'BEGINNER_EVIDENCE ${100 - missingCases.length}/100, sequential warm median ${timings[timings.length ~/ 2]}us; p95 ${timings[(timings.length * 0.95).ceil() - 1]}us',
      );
      expect(missingCases, _knownGaps);
    },
  );
}

const _knownGaps = <int>[];

// Each marker group is one expected subject/evidence distinction, not a test
// of every fact in the response or verification against real hardware.
const _cases = r'''
Starter gear~I'm setting up a company with 14 people in one rented office. We have internet coming next week. What network stuff do I actually need before move-in?~router|gateway|firewall;switch;wi-fi|wifi|access point;cabl|ethernet
Starter gear~There are six employees today, mostly laptops, and no room for a tech rack. Do I still need a separate router, switch and access point?~small|six|6;all-in-one|router;ports|switch
Starter gear~Can I put one internet router in the reception cupboard and use its Wi-Fi for everyone on two floors?~coverage|signal;access point|ap;floor|wired|cabl
Starter gear~I have 18 desks, four Ethernet printers and two access points. Would you start with a 16-port switch?~24|32|48;22|24|26|additional|uplink
Starter gear~My shop will have three tills, two office computers, and visitors asking for Wi-Fi. What's the simplest sensible network?~guest;till|pos|payment;separat|vlan
Starter gear~My ISP says they'll leave an ONT. Is that the box I plug all the office PCs into?~ont;router|gateway;switch|ports
Starter gear~What should I put on the UPS so staff can keep connected for a short power cut?~router|gateway;ont|modem;switch;ups|power
Starter gear~Do I need a network server just so my ten staff can get on the internet?~server;router|gateway;not|no
Starter gear~عندي مكتب صغير فيه ١٢ موظف وكلهم لابتوبات، شو بدي معدات للشبكة قبل ما افتح؟~راوتر|موجه|router;wifi|واي فاي|نقطة;سويتش|مبدل|switch
Starter gear~عنا محل وفي كاشير وشبكة للزباين، بدي أفهم كيف نفصلهم بدون ما أشتري خط إنترنت تاني.~ضيف|ضيوف|زباين|guest;vlan|عزل|فصل|معزولة
Connections and cabling~The new router only has four yellow LAN sockets. Where do I plug in number five?~switch;lan
Connections and cabling~What do people mean by the WAN socket on my home Wi-Fi box?~wan;internet|provider|isp
Connections and cabling~My landlord left Ethernet jacks in each room. What do I connect at the other end to make them useful?~patch|panel;switch|router
Connections and cabling~Can I buy one of those passive Ethernet splitters instead of a switch for two PCs?~switch;split|separate|passive|active
Connections and cabling~Why wouldn't I just plug one LAN cable from my switch back into itself to make it faster?~loop|spanning|stp;not|never|avoid|storm
Connections and cabling~A new desk needs Ethernet 120 metres away. Is longer copper cable all I should buy?~100|metre|meter;fiber|fibre|switch
Connections and cabling~What is the purpose of the patch panel? Is it another switch?~patch;passive|not a switch|terminat
Connections and cabling~I have a powered ceiling AP and no wall outlet near it. What does a PoE injector do?~power;injector|poe;ethernet
Connections and cabling~شو الفرق بين المنفذ LAN والمنفذ WAN بالراوتر؟~lan;wan
Connections and cabling~كبست الكيبل منيح بس ما في لمبة على منفذ الشبكة، من وين بلّش؟~كيبل|كابل|cable;لمبة|ضوء|light|منفذ
Planning capacity~We have 25 staff and about 55 connected things. Should I count people or connected things when sizing the network?~device|endpoint;staff|people;port|address|capacity
Planning capacity~An eight-port switch sounds fine for eight desktop PCs. Where does the router cable go?~uplink|router;port;extra|one|9|switch
Planning capacity~My switch says PoE on 24 ports. Does that mean all 24 cameras can draw full power at once?~poe;budget|watts;total|sum
Planning capacity~We expect to add 10 phones later. Should I leave free ports or can a switch make more ports by itself?~port;spare|growth|headroom|switch
Planning capacity~The internet plan says 300 down and 20 up. Which number should I look at if five staff send big videos out all day?~upload|upstream|20;download|300|outgoing
Planning capacity~Will adding a gigabit switch increase the speed of my 50 Mbps internet plan?~switch|lan;isp|internet;50|not
Planning capacity~How many addresses should I set aside for printers that must keep the same IP?~reservation|reserved|static;printer;dhcp|pool
Planning capacity~What is the difference between how fast the internet is and how long a video call takes to respond?~bandwidth|throughput;latency|delay
Planning capacity~كيف بعرف السويتش PoE بكفي لتشغيل الكاميرات كلها بنفس الوقت؟~poe;واط|ميزانية|watt|قدرة|budget
Planning capacity~عندي نسخة احتياطية عم تترفع بالنهار وبتخرّب المكالمات. شو لازم قيس؟~رفع|upload;تأخير|زمن|latency|ازدحام
Wi-Fi in practice~My laptop has good Wi-Fi next to the router, but weak Wi-Fi through two walls. Would a faster internet plan fix the dead spot?~coverage|signal|walls;not|access point|ap
Wi-Fi in practice~I want Wi-Fi in the garden. Is a mesh with a wireless connection as good as running an Ethernet cable to the access point?~backhaul|uplink;wired|ethernet;wireless
Wi-Fi in practice~How do I tell whether my phone is connected to the upstairs access point or downstairs one when the Wi-Fi name looks the same?~bssid|mac;ap|access point
Wi-Fi in practice~What does the guest network setting do, and why shouldn't I share the staff Wi-Fi password with customers?~guest;staff|internal;isolat|separat
Wi-Fi in practice~What does 'connected without internet' on a phone tell me about Wi-Fi versus the internet connection?~wi-fi|wifi|wireless;internet|upstream|gateway;not|association
Wi-Fi in practice~Will hiding the Wi-Fi name make it safe to use without WPA2 or WPA3?~ssid|name;not|no;wpa
Wi-Fi in practice~My Wi-Fi calls get worse when the café next door is busy. Why can their Wi-Fi affect mine without them knowing my password?~interference|channel;airtime|shared|overlap
Wi-Fi in practice~What is the point of wiring a printer when it already has Wi-Fi?~wired|ethernet;stable|reliab|signal|airtime
Wi-Fi in practice~الإشارة تمام جنب الراوتر بس ضعيفة بالغرفة التانية، شو الفرق بين نقطة وصول ومقوّي لاسلكي؟~نقطة|access point;مقوي|repeater|لاسلكي
Wi-Fi in practice~كيف بعرف الجهاز ماسك بالشبكة اللاسلكية بس المشكلة من الإنترنت نفسه؟~إنترنت|انترنت|internet;بوابة|راوتر|router|رابط
Basic address ideas~Each of my office computers has an IP address. Does that mean every one needs its own public Internet address?~private;public;nat|router
Basic address ideas~What does 192.168.1.x usually mean on my laptop? Is that something my provider can reach from the street?~private;internet|public|outside
Basic address ideas~What does a subnet mask do for someone who only wants their office printer to work?~local|same|subnet;gateway|part|address
Basic address ideas~Why would I use a DHCP reservation for the office printer instead of setting a random manual IP on it?~dhcp;reservation|same address;collision|conflict|stable|manage
Basic address ideas~Can both the office and my home use 192.168.1.0/24 if I later join them with a VPN?~overlap|same;route|renumber|conflict
Basic address ideas~What does a default gateway do while two PCs in the same local subnet are talking to each other?~local|same;gateway;not|direct
Basic address ideas~What is the difference between a MAC address printed on a switch and an IP address used to open its settings?~mac;ip;link|hardware|interface
Basic address ideas~Why do I get a different IP after I move my laptop from home to the office?~dhcp;network|subnet;lease|address
Basic address ideas~ليش الكمبيوتر بياخد عنوان مختلف لما انقله من شبكة البيت للشغل؟~dhcp|توزيع;شبكة|تأجير
Basic address ideas~شو يعني عنوان IP خاص وهل كل الأجهزة بالمحل لازم يكون عندها IP عام؟~خاص;عام;nat|موجّه|موجه|راوتر
Separating access~Should my IP cameras and office staff use the same network if staff only need to access the recorder?~vlan|separat|segment;camera;record|access|nvr
Separating access~How can I let visitors use the internet but not see the staff printer on the same physical switch?~guest;vlan|isolat|segment;printer|acl
Separating access~Do I need a separate physical switch for every VLAN?~vlan;switch;not|no|logical
Separating access~What does a managed switch let me do that a cheap unmanaged one usually cannot?~managed;vlan|monitor|config
Separating access~Can I split staff and visitors with two different Wi-Fi names and assume they're isolated?~ssid|wi-fi;vlan|isolat;not|alone
Separating access~What's the difference between using different IP ranges and using different VLANs?~vlan;layer|broadcast|logical;ip|subnet
Separating access~Who should be able to open the router settings page in a small office?~admin|it|authorized;management;guest|staff|restrict
Separating access~Can I add a second router behind the office router to create a guest network, or would that cause complications?~nat|double;guest;vlan|isolation|subnet
Separating access~هل لازم كل VLAN يكون إلها سويتش لحالها؟~vlan;سويتش|مبدل;لا|منطقي
Separating access~كيف خلّي شبكة الضيوف ما تشوف الطابعة تبع الموظفين؟~ضيف|ضيوف|guest;طابع|printer|عزل;vlan|عزل|فصل
Safe first checks~One laptop says no internet but its neighbour can browse. What's a safe first step before I reboot the whole office?~laptop|client|host;address|gateway|cable|wi-fi;same|local|first
Safe first checks~All my wired desktops are down but phones on Wi-Fi still work. Which bit should I check first?~switch|uplink;cable|power|link
Safe first checks~The printer used to work. Now only one staff member can't print, and others can. Does this mean the printer died?~client|computer|queue|driver;not|others|same
Safe first checks~My router has power but the internet light is off. What should I tell my ISP before they ask me to change everything?~isp|provider;light|status;wan|ont|modem
Safe first checks~Can I unplug the router at lunchtime to test an internet problem if the shop's payment terminals are open?~payment|terminal|pos;avoid|not|window|disrupt
Safe first checks~I plugged my desk cable into a new wall socket. What evidence helps tell me whether it was patched to the switch?~wall|jack|socket;patch|switch;light|link|label
Safe first checks~My new webcam works directly on the switch but not through one wall jack. Which fault did I narrow down?~jack|wall;cable|path|patch
Safe first checks~What do the green link lights actually prove when a wired laptop won't open a page?~link;physical|cable;not|does not|ip
Safe first checks~كل الأجهزة السلكية فصلت، الواي فاي شغال. شو أفحص أول شي؟~سويتش|مبدل|switch;طاقة|كابل|وصلة|كيبل
Safe first checks~موقع واحد ما بيفتح والباقي طبيعي، هل لازم أعمل إعادة ضبط للراوتر؟~موقع|خدمة|dns;لا|تغيير|إعادة
Beginner lab work~In Packet Tracer can I learn by connecting two PCs with one switch and no router?~switch;same subnet|same network|local;router|gateway
Beginner lab work~I can ping a PC in Packet Tracer. Does this prove my real switch and cables will behave the same?~simulat|packet tracer;real|physical;not|no
Beginner lab work~I saved my Packet Tracer file. Do I also need to save my router configuration if I want to test a reboot?~running|startup;copy|save
Beginner lab work~What's one simple test I should do after adding DHCP to my practice lab?~dhcp;lease|address;gateway|dns|mask
Beginner lab work~When I label the PCs in the diagram, does renaming them configure the IP addresses too?~name|label;ip;not|does not|separate
Beginner lab work~What's the difference between the cable drawing and an actual traffic path through a lab?~cable|physical|link;path|route;forward|return|packet
Beginner lab work~I don't know which cable to choose from Packet Tracer's toolbar for one desktop and one switch.~copper|ethernet;straight
Beginner lab work~What does Simulation mode show that a normal ping summary doesn't?~packet|event;step|flow|each
Beginner lab work~للتعلّم بس، فيني أوصل كمبيوترين بسويتش وأجرّب ping بدون راوتر؟~سويتش|switch;شبكة|subnet;راوتر|بوابة
Beginner lab work~إذا ملف Packet Tracer انفتح، هل معناها كل إعدادات الشبكة واصلة صح؟~ملف|packet tracer;لا|لا يثبت;إعداد|تشغيل
Resilience and monitoring~If my ISP goes down, will automatically plugging in a second ISP keep existing calls alive?~failover|isp;session|call|ip;not|may
Resilience and monitoring~Why can office Wi-Fi show full bars during a power problem in the storage room?~wi-fi|wifi|ap;upstream|internet|uplink|switch
Resilience and monitoring~What is one easy thing to record about the network before moving the business to a new office?~inventory|document|label;address|port|device|cabl
Resilience and monitoring~Do I need to test the backup internet before I let people depend on it?~backup;test;failover|switch|traffic
Resilience and monitoring~I'd like to check if the office internet briefly drops during the night. Is one speed test in the morning enough?~test;interval|over time|monitor|timestamp;not|no
Resilience and monitoring~What's the difference between backup internet and backup power for my Wi-Fi?~power|ups;internet|isp;backup
Resilience and monitoring~What can a network diagram give the new office manager that a photo of the rack cannot?~diagram|topology;links|connections|path;label|device|logical
Resilience and monitoring~Can I take photos before moving cables so I can put them back? What else would help?~label|port;photos|document;before|record
Resilience and monitoring~عندي خط احتياطي بس ما جربته. شو لازم أتأكد منه قبل ما أعتمد عليه؟~اختبار|جرب|تأكد;احتياط;تحويل|انتقال|مسار|خدمة
Resilience and monitoring~لو الكهرباء قطعت والسويتش شغال على UPS بس جهاز الإنترنت مطفي، رح يضل النت شغال؟~ups;انترنت|إنترنت|خط;لا|مودم|ont|مزود
Typos and basic help~Im opening a smal office with 11 employes, is the ISP box a routr or should i get a swich too?~router;switch;port|lan
Typos and basic help~i got 4 poe cams. does a normal ethernet swich power em?~poe;power;switch;not|no|injector
Typos and basic help~what is the defalt gatway for? only need the plain english meaning~gateway;outside|other|different|subnet
Typos and basic help~wat does DHCP do for new laptops when they walk into our office?~dhcp;address|ip;automat|lease
Typos and basic help~whats the differnce between a modem and a router if internet plugs into one ISP box?~modem;router;isp|provider|line|wan
Typos and basic help~the offce wifi says no internet but my phone shows full siggnal, how is that even possible?~wi-fi|wifi;internet|wan|upstream;signal|link
Typos and basic help~can a typod dns server address stop names working while ip addresses still work?~dns;name;resolver|address
Typos and basic help~what does an ip adress do? not asking for commands~ip;address|identif;network|route|packet
Typos and basic help~شو يعني defalt gateway؟ شرح بسيط من غير أوامر.~بوابة|gateway;شبكة|خارج|مسار
Typos and basic help~الـ swich بياخد إنترنت من الراوتر ولا بيوزع عناوين DHCP لحاله؟~dhcp;سويتش|switch;راوتر|router
''';
