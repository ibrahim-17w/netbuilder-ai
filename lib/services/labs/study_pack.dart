/// Original CCNA-level practice questions with explanations and topic tags.
///
/// Nothing here is copied from Cisco, Boson or any exam provider. The tags
/// name the published exam domain a question belongs to, so a learner can see
/// the scope of the pack; the questions themselves are written for NetBuilder.
///
/// A small CCNP Enterprise pilot is included only for topics this app can also
/// assess in a saved lab (OSPF metrics, trunking, spanning tree).
library;

part 'study_pack_extended.dart';
part 'study_pack_encor.dart';

class StudyQuestion {
  final String id;
  final String topic;
  final String level;
  final String objective;
  final String prompt;
  final String promptAr;
  final List<String> choices;
  final List<String> choicesAr;
  final int firstDisplayedChoice;
  final int answer;
  final String explanation;
  final String explanationAr;
  final List<String> topology;
  final String evidence;
  final String evidenceAr;
  final String referenceUrl;

  const StudyQuestion({
    required this.id,
    required this.topic,
    required this.level,
    required this.objective,
    required this.prompt,
    required this.promptAr,
    required this.choices,
    required this.choicesAr,
    this.firstDisplayedChoice = 0,
    required this.answer,
    required this.explanation,
    required this.explanationAr,
    this.topology = const [],
    this.evidence = '',
    this.evidenceAr = '',
    this.referenceUrl = '',
  });

  /// Use the English content when a new question has no translation yet.
  const StudyQuestion.english({
    required this.id,
    required this.topic,
    required this.level,
    required this.objective,
    required this.prompt,
    required this.choices,
    required this.answer,
    required this.explanation,
    this.firstDisplayedChoice = 0,
    this.topology = const [],
    this.evidence = '',
    this.evidenceAr = '',
    this.referenceUrl = '',
  }) : promptAr = prompt,
       choicesAr = choices,
       explanationAr = explanation;

  /// Answer indexes are stored in attempts. Rotate only the display order.
  Iterable<int> get displayedChoiceIndices sync* {
    for (var offset = 0; offset < choices.length; offset++) {
      yield (firstDisplayedChoice + offset) % choices.length;
    }
  }
}

class StudyPack {
  const StudyPack._();

  static const ccna = 'CCNA';
  static const ccnpPilot = 'CCNP pilot';

  static const topics = [
    'Subnetting',
    'Switching',
    'Routing',
    'IP Services',
    'Operations',
  ];
  static const levels = [ccna, ccnpPilot];

  static const all = <StudyQuestion>[..._foundation, ..._expanded, ..._encor];
  static const _foundation = <StudyQuestion>[
    StudyQuestion(
      id: 'subnet-hosts-27',
      firstDisplayedChoice: 3,
      topic: 'Subnetting',
      level: ccna,
      objective:
          'CCNA 200-301 v1.1 · 1.0 Network Fundamentals · IPv4 '
          'subnetting',
      prompt: 'How many usable host addresses does 192.168.10.0/27 provide?',
      promptAr: 'كم عدد عناوين الأجهزة القابلة للاستخدام في 192.168.10.0/27؟',
      choices: ['14', '30', '32', '62'],
      choicesAr: ['14', '30', '32', '62'],
      answer: 1,
      explanation:
          'A /27 leaves 5 host bits: 2^5 = 32 addresses, minus the '
          'network and broadcast addresses = 30 usable.',
      explanationAr:
          'القناع /27 يترك 5 بتات للأجهزة: 2^5 = 32 عنواناً، '
          'ناقص عنوان الشبكة والبث = 30 عنواناً قابلاً للاستخدام.',
    ),
    StudyQuestion(
      id: 'subnet-50-hosts',
      firstDisplayedChoice: 1,
      topic: 'Subnetting',
      level: ccna,
      objective:
          'CCNA 200-301 v1.1 · 1.0 Network Fundamentals · IPv4 '
          'subnetting',
      prompt:
          'Which prefix gives at least 50 usable hosts per subnet with '
          'the least wasted address space?',
      promptAr:
          'أي بادئة تمنح 50 عنوان جهاز قابلاً للاستخدام على الأقل لكل '
          'شبكة فرعية مع أقل هدر للعناوين؟',
      choices: ['/25', '/26', '/27', '/28'],
      choicesAr: ['/25', '/26', '/27', '/28'],
      answer: 1,
      explanation:
          '/26 leaves 6 host bits: 64 addresses, 62 usable. /27 has '
          'only 30 usable, and /25 wastes more than needed.',
      explanationAr:
          'القناع /26 يترك 6 بتات: 64 عنواناً، منها 62 قابلاً '
          'للاستخدام. /27 يمنح 30 فقط، و/25 يهدر أكثر من اللازم.',
    ),
    StudyQuestion(
      id: 'subnet-130-25',
      firstDisplayedChoice: 2,
      topic: 'Subnetting',
      level: ccna,
      objective:
          'CCNA 200-301 v1.1 · 1.0 Network Fundamentals · IPv4 '
          'subnetting',
      prompt: 'To which subnet does 192.168.4.130/25 belong?',
      promptAr: 'إلى أي شبكة فرعية ينتمي 192.168.4.130/25؟',
      choices: [
        '192.168.4.0/25',
        '192.168.4.128/25',
        '192.168.4.0/24',
        '192.168.4.128/26',
      ],
      choicesAr: [
        '192.168.4.0/25',
        '192.168.4.128/25',
        '192.168.4.0/24',
        '192.168.4.128/26',
      ],
      answer: 1,
      explanation:
          'The /25 subnet boundaries are .0 and .128. The .130 address '
          'is in 192.168.4.128/25, whose usable addresses run from .129 to .254.',
      explanationAr:
          'تبدأ شبكتا /25 عند ‎.0 و‎.128. يقع العنوان ‎.130 في '
          '192.168.4.128/25، وعناوينها القابلة للاستخدام تمتد من ‎.129 إلى ‎.254.',
    ),
    StudyQuestion(
      id: 'switch-access-vlan',
      topic: 'Switching',
      level: ccna,
      objective: 'CCNA 200-301 v1.1 · 2.1.a Network Access · access ports',
      prompt:
          'VLAN 30 already exists on a Cisco switch. Which interface commands '
          'make FastEthernet0/5 an access port in VLAN 30?',
      promptAr:
          'VLAN 30 موجودة مسبقاً على سويتش Cisco. ما الأوامر التي تُضبط على '
          'واجهة FastEthernet0/5 لتحويلها إلى منفذ Access في VLAN 30؟',
      choices: [
        'switchport trunk allowed vlan 30',
        'switchport mode access, then switchport access vlan 30',
        'switchport mode trunk, then switchport trunk native vlan 30',
        'vlan 30 on the physical interface only',
      ],
      choicesAr: [
        'switchport trunk allowed vlan 30',
        'switchport mode access ثم switchport access vlan 30',
        'switchport mode trunk ثم switchport trunk native vlan 30',
        'vlan 30 على الواجهة الفيزيائية فقط',
      ],
      answer: 1,
      explanation:
          'An access port is pinned to one VLAN with '
          '`switchport mode access` and `switchport access vlan 30`. The trunk '
          'allow-list controls a trunk, not an access port.',
      explanationAr:
          'يُثبَّت منفذ Access على VLAN واحد بالأمرين '
          '`switchport mode access` و`switchport access vlan 30`. قائمة allow '
          'تخص الـ Trunk وليس منفذ Access.',
    ),
    StudyQuestion(
      id: 'switch-trunk-allow',
      firstDisplayedChoice: 2,
      topic: 'Switching',
      level: ccna,
      objective: 'CCNA 200-301 v1.1 · 2.2.a Network Access · trunk ports',
      prompt:
          'VLAN 20 works on the local Cisco switch but not across a trunk to '
          'the next switch. Which command shows whether VLAN 20 is allowed on '
          'the trunk?',
      promptAr:
          'VLAN 20 تعمل محلياً على سويتش Cisco لكنها لا تعبر الـ Trunk إلى السويتش '
          'التالي. أي أمر يبيّن هل VLAN 20 مسموح على الـ Trunk؟',
      choices: [
        'show ip route',
        'show interfaces trunk',
        'show mac address-table',
        'show vtp status',
      ],
      choicesAr: [
        'show ip route',
        'show interfaces trunk',
        'show mac address-table',
        'show vtp status',
      ],
      answer: 1,
      explanation:
          '`show interfaces trunk` shows the native VLAN, the allowed VLANs '
          'and which VLANs are forwarding. If VLAN 20 is missing from the '
          'allowed list on either end, its traffic cannot cross that trunk.',
      explanationAr:
          'يعرض الأمر `show interfaces trunk` الـ VLAN الأصلية والمسموحة '
          'والتي تُمرَّر عبرها الإطارات. إذا غابت VLAN 20 عن قائمة السماح عند '
          'أيٍّ من الطرفين، فلن تعبر إطاراتها ذلك الـ Trunk.',
    ),
    StudyQuestion(
      id: 'switch-untagged',
      firstDisplayedChoice: 3,
      topic: 'Switching',
      level: ccna,
      objective: 'CCNA 200-301 v1.1 · 2.1.a Network Access · access ports',
      prompt:
          'A port is configured `switchport mode access` and '
          '`switchport access vlan 20`. What does the switch do with an '
          'untagged frame arriving on it?',
      promptAr:
          'منفذ مُهيأ بـ `switchport mode access` و'
          '`switchport access vlan 20`. ماذا يفعل السويتش بإطار غير موسوم '
          'يصل عليه؟',
      choices: [
        'Drops it because access ports need tags',
        'Places it in VLAN 20',
        'Places it in VLAN 1',
        'Sends it to every trunk unchanged',
      ],
      choicesAr: [
        'يسقطه لأن منافذ Access تحتاج وسوماً',
        'يضعه في VLAN 20',
        'يضعه في VLAN 1',
        'يرسله إلى كل Trunk دون تغيير',
      ],
      answer: 1,
      explanation:
          'The switch classifies incoming untagged data frames into the '
          'access VLAN configured on that port, which is VLAN 20.',
      explanationAr:
          'يصنّف السويتش إطارات البيانات الواردة غير الموسومة ضمن VLAN '
          'المضبوطة على منفذ Access، وهي VLAN 20.',
    ),
    StudyQuestion(
      id: 'ospf-network-statement',
      topic: 'Routing',
      level: ccna,
      objective: 'CCNA 200-301 v1.1 · 3.0 IP Connectivity · OSPFv2',
      prompt:
          'Which Cisco IOS OSPFv2 network statement matches exactly the '
          'primary interface addresses in 10.1.0.0/16 and assigns them to area 0?',
      promptAr:
          'أي أمر network في OSPFv2 على Cisco IOS يطابق عناوين الواجهات '
          'الأساسية الواقعة تحديداً ضمن 10.1.0.0/16 ويضمّها إلى المنطقة 0؟',
      choices: [
        'network 10.1.0.0 0.0.0.255 area 0',
        'network 10.1.0.0 0.0.255.255 area 0',
        'network 10.1.0.0/16 area 0',
        'network 10.1.0.0 255.255.0.0 area 0',
      ],
      choicesAr: [
        'network 10.1.0.0 0.0.0.255 area 0',
        'network 10.1.0.0 0.0.255.255 area 0',
        'network 10.1.0.0/16 area 0',
        'network 10.1.0.0 255.255.0.0 area 0',
      ],
      answer: 1,
      explanation:
          'The wildcard 0.0.255.255 fixes the first two octets and lets the '
          'last two vary. The statement enables OSPF on matching interfaces '
          'in area 0. The interface masks determine their advertised prefixes.',
      explanationAr:
          'يثبّت القناع العكسي 0.0.255.255 أول جزأين من العنوان ويسمح بتغيّر '
          'الجزأين الأخيرين. يفعّل الأمر OSPF على الواجهات المطابقة في المنطقة 0، '
          'وتحدّد أقنعة الواجهات البادئات التي يُعلَن عنها.',
    ),
    StudyQuestion(
      id: 'ospf-wrong-area',
      firstDisplayedChoice: 2,
      topic: 'Routing',
      level: ccna,
      objective: 'CCNA 200-301 v1.1 · 3.0 IP Connectivity · single-area OSPF',
      prompt:
          'Two Cisco routers form an OSPFv2 adjacency over an area 0 link. '
          'A LAN uses 192.168.10.0/24 and is matched by `network 192.168.10.0 '
          '0.0.0.255 area 1`. All OSPF interfaces must be in area 0. What is '
          'wrong with the LAN configuration?',
      promptAr:
          'أقام راوتران من Cisco علاقة تجاور OSPFv2 عبر رابط في المنطقة 0. '
          'تستخدم شبكة LAN البادئة 192.168.10.0/24 ويطابقها الأمر '
          '`network 192.168.10.0 0.0.0.255 area 1`. يجب أن تكون كل واجهات '
          'OSPF في المنطقة 0. ما الخطأ في إعداد واجهة LAN؟',
      choices: [
        'The wildcard mask is wrong',
        'The LAN interface is assigned to area 1 instead of area 0',
        'OSPF needs a static route to the LAN',
        'The adjacency cannot form without area 1',
      ],
      choicesAr: [
        'قناع wildcard خاطئ',
        'واجهة LAN مضبوطة على المنطقة 1 بدلاً من المنطقة 0',
        'يحتاج OSPF مساراً ثابتاً إلى الشبكة',
        'لا يمكن تشكيل الجيرة دون المنطقة 1',
      ],
      answer: 1,
      explanation:
          'The transit interfaces can form an adjacency because both are '
          'in area 0. The LAN command assigns that separate interface to '
          'area 1. Change its area to 0 to match the design.',
      explanationAr:
          'يمكن أن تتجاور الواجهتان على رابط العبور لأنهما في المنطقة 0. '
          'يضع أمر network واجهة LAN المنفصلة في المنطقة 1. غيّر منطقة '
          'تلك الواجهة إلى 0 لتطابق التصميم.',
    ),
    StudyQuestion(
      id: 'ospf-ad',
      firstDisplayedChoice: 2,
      topic: 'Routing',
      level: ccna,
      objective: 'CCNA 200-301 v1.1 · 3.0 IP Connectivity · routing table',
      prompt:
          'What is the default administrative distance of OSPF on Cisco IOS?',
      promptAr: 'ما المسافة الإدارية الافتراضية لـ OSPF على Cisco IOS؟',
      choices: ['1', '90', '110', '120'],
      choicesAr: ['1', '90', '110', '120'],
      answer: 2,
      explanation:
          'OSPF is 110. Connected is 0, static is 1, internal EIGRP is 90 and '
          'RIP is 120.',
      explanationAr:
          'OSPF قيمته 110. المتصل 0، والثابت 1، وEIGRP الداخلي 90، '
          'وRIP ‏120.',
    ),
    StudyQuestion(
      id: 'dhcp-relay-boundary',
      firstDisplayedChoice: 3,
      topic: 'IP Services',
      level: ccna,
      objective: 'CCNA 200-301 v1.1 · 4.0 IP Services · DHCP relay',
      prompt:
          'Clients on VLAN 30 must use a DHCP server on another subnet. '
          'Where should the relay be configured?',
      promptAr:
          'تحتاج أجهزة VLAN 30 إلى خادم DHCP في شبكة فرعية أخرى. أين يضبط ترحيل DHCP؟',
      choices: [
        'On the Layer 3 interface that receives the client broadcasts',
        'On each client access port',
        'On the DNS server interface',
        'On the router’s loopback interface',
      ],
      choicesAr: [
        'على واجهة الطبقة الثالثة التي تستقبل بث العملاء',
        'على كل منفذ وصول للعميل',
        'على واجهة خادم DNS',
        'على واجهة Loopback للراوتر',
      ],
      answer: 0,
      explanation:
          'Configure relay on the routed interface facing the client VLAN. '
          'It receives the broadcasts and relays them to the DHCP server.',
      explanationAr:
          'اضبط الترحيل على الواجهة الموجّهة نحو VLAN العملاء. '
          'فهي تستقبل بثهم وترسل طلباتهم إلى خادم DHCP.',
    ),
    StudyQuestion(
      id: 'ipv4-off-subnet-arp',
      firstDisplayedChoice: 1,
      topic: 'Switching',
      level: ccna,
      objective:
          'CCNA 200-301 v1.1 · 1.0 Network Fundamentals · IPv4 forwarding',
      prompt:
          'A PC has a connected route and a default route. It sends a unicast '
          'IPv4 packet outside its subnet. Whose MAC address does it need '
          'to send the frame on the local LAN?',
      promptAr:
          'لدى حاسوب مسار لشبكته المتصلة ومسار افتراضي. يرسل حزمة IPv4 '
          'أحادية الوجهة إلى خارج شبكته الفرعية. ما الجهاز الذي يحتاج إلى عنوان '
          'MAC الخاص به لإرسال الإطار على الشبكة المحلية؟',
      choices: [
        'The remote destination',
        'The default gateway',
        'The DHCP server',
        'The switch management interface',
      ],
      choicesAr: [
        'الجهاز البعيد',
        'البوابة الافتراضية',
        'خادم DHCP',
        'واجهة إدارة السويتش',
      ],
      answer: 1,
      explanation:
          'The default gateway is the next hop. If its MAC address is '
          'unknown, the PC uses ARP to resolve it. The destination IP address '
          'in the packet is still that of the remote host.',
      explanationAr:
          'البوابة الافتراضية هي القفزة التالية. إذا لم يعرف الحاسوب عنوان '
          'MAC الخاص بها، يستخدم ARP لمعرفة العنوان. تبقى وجهة IP في الحزمة '
          'هي عنوان الجهاز البعيد.',
    ),
    StudyQuestion(
      id: 'ipv4-longest-match',
      firstDisplayedChoice: 3,
      topic: 'Routing',
      level: ccna,
      objective:
          'CCNA 200-301 v1.1 · 3.0 IP Connectivity · forwarding decision',
      prompt:
          'A router has installed routes for 10.20.0.0/16, 10.20.30.0/24, '
          '10.20.30.0/26, and 0.0.0.0/0. Which route matches 10.20.30.70 most specifically?',
      promptAr:
          'لدى الراوتر مسارات إلى 10.20.0.0/16 و10.20.30.0/24 و10.20.30.0/26 و0.0.0.0/0. '
          'ما المسار الأكثر تحديداً للعنوان 10.20.30.70؟',
      choices: ['10.20.0.0/16', '10.20.30.0/24', '10.20.30.0/26', '0.0.0.0/0'],
      choicesAr: [
        '10.20.0.0/16',
        '10.20.30.0/24',
        '10.20.30.0/26',
        '0.0.0.0/0',
      ],
      answer: 1,
      explanation:
          'The /26 covers .0 through .63, so it does not match .70. '
          'The /24 is the longest route prefix that does match.',
      explanationAr:
          'بادئة /26 تغطي العناوين من ‎.0 إلى ‎.63، لذا لا تطابق ‎.70. '
          'بادئة /24 هي الأطول بين المسارات المطابقة.',
    ),
    StudyQuestion(
      id: 'ospf-cost-100m',
      firstDisplayedChoice: 2,
      topic: 'Routing',
      level: ccnpPilot,
      objective:
          'CCNP ENCOR 350-401 v1.2 · 3.2.a Infrastructure · OSPF metrics',
      prompt:
          'A Cisco IOS router uses the default OSPF reference bandwidth of '
          '100 Mbps. What cost does it calculate for a 100 Mbps interface?',
      promptAr:
          'يستخدم راوتر Cisco IOS عرض النطاق المرجعي الافتراضي لـ OSPF '
          'وقدره 100 Mbps. ما التكلفة التي يحسبها لواجهة عرض نطاقها 100 Mbps؟',
      choices: ['0', '1', '10', '100'],
      choicesAr: ['0', '1', '10', '100'],
      answer: 1,
      explanation:
          'Cost = reference bandwidth / interface bandwidth = 100 / '
          '100 = 1. The minimum is 1 even on faster links unless the reference '
          'bandwidth is raised.',
      explanationAr:
          'التكلفة = عرض النطاق المرجعي ÷ عرض نطاق الواجهة = 100 ÷ '
          '100 = 1. الحد الأدنى 1 حتى على الروابط الأسرع ما لم يُرفع عرض '
          'النطاق المرجعي.',
    ),
    StudyQuestion(
      id: 'stp-root-ports',
      firstDisplayedChoice: 1,
      topic: 'Switching',
      level: ccnpPilot,
      objective: 'CCNP ENCOR 350-401 v1.2 · 3.1.c Infrastructure · RSTP',
      prompt:
          'In a converged Rapid Spanning Tree instance, what role does '
          'the root bridge’s port take on a point-to-point link to a different bridge?',
      promptAr:
          'بعد استقرار بروتوكول شجرة الامتداد السريع (RSTP)، ما دور منفذ '
          'الجسر الجذري على رابط نقطة إلى نقطة يصل إلى جسر آخر؟',
      choices: ['Root', 'Designated', 'Alternate', 'Blocked'],
      choicesAr: ['Root', 'Designated', 'Alternate', 'Blocked'],
      answer: 1,
      explanation:
          'The root bridge advertises a root-path cost of zero and wins the '
          'designated role on that link. A root port is a non-root bridge’s '
          'best path toward the root.',
      explanationAr:
          'يعلن الجسر الجذري عن تكلفة مسار إلى الجذر تساوي صفراً، فيصبح '
          'منفذه على هذا الرابط Designated. منفذ Root هو أفضل مسار إلى الجذر '
          'على جسر غير جذري.',
    ),
    StudyQuestion(
      id: 'trunk-native-vlan',
      firstDisplayedChoice: 2,
      topic: 'Switching',
      level: ccnpPilot,
      objective: 'CCNP ENCOR 350-401 v1.2 · 3.1.a Infrastructure · 802.1Q',
      prompt:
          'On a Cisco 802.1Q trunk that uses default native VLAN tagging '
          'behavior, what does `switchport trunk native vlan 99` control?',
      promptAr:
          'ما الذي يضبطه الأمر `switchport trunk native vlan 99` على رابط '
          'Cisco 802.1Q يستخدم السلوك الافتراضي لوسم إطارات الـ VLAN الأصلية؟',
      choices: [
        'The VLAN used for untagged frames on the trunk',
        'The only VLAN the trunk may carry',
        'The management IP address of the switch',
        'The VLAN used by access ports only',
      ],
      choicesAr: [
        'الـ VLAN المستخدمة للأطر غير الموسومة على الـ Trunk',
        'الـ VLAN الوحيدة التي قد يحملها الـ Trunk',
        'عنوان إدارة السويتش',
        'الـ VLAN التي تستخدمها منافذ Access فقط',
      ],
      answer: 0,
      explanation:
          'Incoming untagged data frames are classified into VLAN 99. By '
          'default, outgoing VLAN 99 frames are untagged on this trunk. Set '
          'the same native VLAN at both ends.',
      explanationAr:
          'تُصنّف إطارات البيانات الواردة غير الموسومة ضمن VLAN 99. وبشكل '
          'افتراضي، تخرج إطارات VLAN 99 من هذا الرابط دون وسم. اضبط الـ VLAN '
          'الأصلية نفسها عند الطرفين.',
    ),
  ];

  static List<StudyQuestion> filtered({String? topic, String? level}) => [
    for (final question in all)
      if ((topic == null || question.topic == topic) &&
          (level == null || question.level == level))
        question,
  ];
}
