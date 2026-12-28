import 'network_study_entry.dart';

// Original teaching scenarios, not live measurements or certification questions.
// Public scope (not affiliation): https://learningnetwork.cisco.com/s/ccna-exam-topics
// Switching:
// https://www.cisco.com/c/en/us/td/docs/switches/lan/c9000/lyr2-fwd/vlan/vlan-configuration-guide/configure-vlan-trunks.html
// https://www.cisco.com/c/en/us/td/docs/switches/lan/c9000/lyr2-fwd/stp/stp-configuration-guide/m-stp.html
// https://www.cisco.com/c/en/us/support/docs/lan-switching/inter-vlan-routing/14976-50.html
// Routing and diagnostics: https://www.rfc-editor.org/info/rfc1812
// https://www.cisco.com/c/en/us/support/docs/ip/enhanced-interior-gateway-routing-protocol-eigrp/8651-21.html
// DHCP: https://www.rfc-editor.org/info/rfc2131
// https://www.cisco.com/c/en/us/support/docs/ip/dynamic-host-configuration-protocol-dhcp-dhcpv6/217055-operate-and-troubleshoot-dhcp-snooping.html
// IPv6: https://www.rfc-editor.org/info/rfc4291
// https://datatracker.ietf.org/doc/html/rfc4861
// https://datatracker.ietf.org/doc/html/rfc3493
// OSPF: https://www.rfc-editor.org/info/rfc2328
// https://www.cisco.com/c/en/us/support/docs/ip/open-shortest-path-first-ospf/13699-29.html
// https://www.cisco.com/c/en/us/support/docs/ip/open-shortest-path-first-ospf/13684-12.html
// https://www.cisco.com/c/en/us/td/docs/switches/lan/c9000/lyr3-fwd/ospf/ospf-configuration-guide/ospf.html

const List<NetworkStudyEntry> networkStudyExamEvidence = [
  // switching
  NetworkStudyEntry(
    id: 'exam-evidence-mac-scope-vlan',
    title: "MAC learning proves the ingress VLAN, not IP reachability",
    titleAr: "تعلّم MAC يثبت VLAN الدخول لا وصول IP",
    aliases: [
      "mac learned wrong vlan",
      "mac table ingress vlan",
      "عنوان ماك في شبكة خاطئة",
      "جدول ماك",
    ],
    english:
        "Switch A lists the printer MAC on VLAN 40 via Gi0/1, but the failing client is on VLAN 50. This neither puts both hosts in one broadcast domain nor proves a route. Verify the expected VLAN and learned port on each hop; then check the gateway and return path if the hosts are meant to be routed.",
    arabic:
        "يسجل المبدّل A عنوان MAC للطابعة ضمن VLAN 40 على Gi0/1، لكن العميل المتعطل ضمن VLAN 50. لا يضع هذا الجهازين في نطاق بث واحد ولا يثبت وجود مسار. تحقق من VLAN والمنفذ المتعلّم عند كل قفزة، ثم افحص البوابة ومسار العودة إن كان المطلوب توجيه الحركة بينهما.",
    sourceLabel:
        "Cisco Catalyst VLAN, LAN switching and spanning-tree configuration guides",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-access-operational-mode',
    title: "Administrative mode and operational mode can disagree",
    titleAr: "الوضع الإداري للمنفذ ليس دائماً وضعه التشغيلي",
    aliases: [
      "dynamic auto pair operational access",
      "operational mode auto auto",
      "dynamic auto الوضع التشغيلي",
      "تفاوض لا يبدأ عند الطرفين",
    ],
    english:
        "The interface is set to dynamic auto at both ends and the operational mode is access. On Cisco platforms supporting DTP, neither dynamic-auto endpoint initiates trunk negotiation. An allow-list in saved configuration cannot prove an operational trunk. Compare both operational modes before checking VLAN forwarding across it.",
    arabic:
        "الوضع الإداري dynamic auto عند الطرفين بينما يظهر الوضع التشغيلي access. على أجهزة Cisco التي تدعم DTP لا يبدأ أي من الطرفين التفاوض في هذه الحالة. قائمة السماح في الإعداد لا تثبت أن الوصلة trunk فعلياً. قارن الوضع التشغيلي عند الطرفين قبل فحص مرور VLAN عبرها.",
    sourceLabel:
        "Cisco Catalyst VLAN, LAN switching and spanning-tree configuration guides",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-dot1q-suffix-encapsulation',
    title: "Read the 802.1Q tag, not the subinterface suffix",
    titleAr: "اقرأ وسم 802.1Q لا لاحقة اسم الواجهة الفرعية",
    aliases: [
      "subinterface suffix differs tag",
      "dot1q tag disagrees subinterface name",
      "لاحقة الواجهة تختلف عن الوسم",
      "وسم غير رقم الواجهة",
    ],
    english:
        "A router subinterface Gi0/0.20 has an explicit encapsulation dot1q 30 command. It handles tagged VLAN 30, not VLAN 20 merely because its name ends in .20. Match the shown encapsulation to the switch trunk and the gateway subnet before deciding which logical interface serves a client.",
    arabic:
        "تحمل الواجهة الفرعية Gi0/0.20 الأمر الصريح encapsulation dot1q 30. لذلك تعالج VLAN 30 الموسومة لا VLAN 20 لمجرد أن اسمها ينتهي بـ .20. طابق التغليف الظاهر مع وصلة trunk وشبكة البوابة قبل تحديد الواجهة التي تخدم العميل.",
    sourceLabel:
        "Cisco support: Configure Inter VLAN Routing with the Use of an External Router (14976)",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-switchport-mode-table',
    title: "Absence from VLAN brief does not rule out a trunk",
    titleAr: "غياب المنفذ من ملخص VLAN لا ينفي أنه وصلة trunk",
    aliases: [
      "trunk absent from vlan brief",
      "show vlan brief trunk missing port",
      "ترنك غائب من ملخص VLAN",
      "منفذ الربط غير ظاهر في الجدول",
    ],
    english:
        "An uplink does not appear in the access-port membership column of show vlan brief. That display alone cannot tell whether the uplink carries the VLAN. Check show interfaces trunk and the VLAN's per-port forwarding state; validate access membership on an access port separately.",
    arabic:
        "لا يظهر منفذ الربط في عمود عضوية منافذ الوصول في show vlan brief. لا يحدد هذا العرض وحده هل يحمل منفذ الربط تلك الشبكة. افحص show interfaces trunk وحالة تمرير VLAN على المنفذ، وتحقق من عضوية منافذ الوصول بشكل منفصل.",
    sourceLabel:
        "Cisco Catalyst VLAN, LAN switching and spanning-tree configuration guides",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-stp-tie-neighbor-bridge-id',
    title: "An equal root path cost is not the end of STP selection",
    titleAr: "تساوي التكلفة إلى الجذر لا يحسم اختيار STP",
    aliases: [
      "stp equal cost lower sending bridge id",
      "root port stp tie upstream bridge",
      "تعادل تكلفة الجذر ومعرف المرسل",
      "رقم المبدل المرسل يحسم",
    ],
    english:
        "On one non-root switch, two ports in the same tree receive BPDUs advertising the same root and produce equal total root path cost. If the sending bridge IDs differ, prefer the lower sending bridge ID before using port-ID tie-breaks. Do not pick the physically closest cable or the smaller local port number first.",
    arabic:
        "يتلقى منفذان في مبدّل غير جذري رسائل BPDU تعرض الجذر نفسه وتنتج عنهما تكلفة إجمالية متساوية. عند اختلاف معرّفَي المبدّل المرسل يُفضَّل المعرّف الأدنى قبل مقارنة معرّفات المنافذ. لا تختَر الكابل الأقرب أو رقم المنفذ المحلي الأصغر أولاً.",
    sourceLabel:
        "Cisco STP Configuration Guide: spanning-tree port roles and BPDU priority vectors",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-stp-root-port-on-root',
    title: "A root bridge does not have a root port in that tree",
    titleAr: "المبدّل الجذري لا يملك منفذ جذر في شجرته",
    aliases: [
      "root bridge has no root port",
      "local bridge id equals root id roles",
      "المبدل الجذري بلا منفذ جذر",
      "تساوي المعرف والجذر",
    ],
    english:
        "SW1's bridge ID equals the root ID for VLAN 18. A lab diagram that labels its uplink Root for that same tree is inconsistent: a root port points toward the root on a non-root bridge. Compare IDs and the specific VLAN before explaining a port role; the same switch can have a root port in another tree.",
    arabic:
        "يتطابق معرّف SW1 مع معرّف الجذر في VLAN 18. إذا سمّى رسم المختبر منفذ الربط فيه Root للشجرة نفسها فهذا تناقض: منفذ الجذر يتجه نحو الجذر من مبدّل غير جذري. قارن المعرفات وVLAN المقصودة؛ فقد يملك المبدّل منفذ جذر في شجرة أخرى.",
    sourceLabel:
        "Cisco Catalyst VLAN, LAN switching and spanning-tree configuration guides",
  ),
  // routing
  NetworkStudyEntry(
    id: 'exam-evidence-same-prefix-vs-lookup',
    title: "Route installation and packet lookup use different comparisons",
    titleAr: "اختيار المسار المثبّت يختلف عن البحث لتوجيه الرزمة",
    aliases: [
      "administrative distance versus longer prefix",
      "ospf /25 static /24",
      "المسافة الإدارية وأطول بادئة",
      "لماذا مسار أطول يفوز",
    ],
    english:
        "The table contains an OSPF /25 and a static /24 for the same address range. If the destination matches both, the /25 forwards the packet even if the /24 has lower administrative distance. Use distance between eligible sources for the same prefix and length, then find the longest matching installed prefix.",
    arabic:
        "يحتوي الجدول مسار OSPF بطول /25 ومساراً ثابتاً بطول /24 يغطي النطاق نفسه. إذا طابقت الوجهة الاثنين يُستعمل /25 رغم أن المسافة الإدارية لـ /24 أقل. قارن المسافة بين المصادر المؤهلة للبادئة والطول نفسيهما، ثم ابحث عن أطول بادئة مثبتة تطابق الوجهة.",
    sourceLabel: "Cisco Route Selection; RFC 1812, section 5.2.4",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-return-route-probe-source',
    title: "A router ping can pass while an end host still fails",
    titleAr: "قد ينجح ping من الموجّه ويفشل من العميل",
    aliases: [
      "router ping works pc fails source",
      "return path source interface",
      "بنغ الموجه ينجح والعميل يفشل",
      "مسار العودة",
    ],
    english:
        "An ordinary router ping to a server succeeds using a transit source address; a host in 192.0.2.0/24 fails. These probes need different return routes. Check the server-side route to the host subnet and, in the authorized lab, use a probe sourced from the intended interface. The transit result does not validate client reachability.",
    arabic:
        "ينجح ping عادي من الموجّه إلى الخادم مستخدماً عنوان وصلة عبور، لكنه يفشل من عميل ضمن 192.0.2.0/24. الاختباران يحتاجان إلى مساري عودة مختلفين. افحص مسار جهة الخادم إلى شبكة العميل، واستخدم في المختبر المصرّح اختباراً من الواجهة المناسبة. نجاح عنوان العبور لا يثبت وصول العملاء.",
    sourceLabel: "Cisco Route Selection; RFC 1812, section 5.2.4",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-local-mask-disagreement',
    title: "An oversized host mask can make off-link traffic go to ARP",
    titleAr: "قناع عميل واسع قد يوجّه الطلب إلى ARP بدل البوابة",
    aliases: [
      "wrong mask arp remote subnet",
      "host treating remote ip on-link",
      "قناع عريض العميل يطلب ارب",
      "عنوان خارج الشبكة",
    ],
    english:
        "Client 192.0.2.20/24 targets 192.0.2.150 although the intended LAN is 192.0.2.0/25. The client treats .150 as on-link and normally ARPs for it, rather than addressing the Ethernet frame to its gateway. Check the client's route/mask and ARP target before blaming the remote router; proxy ARP can obscure the symptom.",
    arabic:
        "يريد العميل 192.0.2.20/24 الوصول إلى 192.0.2.150، بينما الشبكة المقصودة 192.0.2.0/25. يعتبر العميل .150 محلياً ويرسل ARP له عادةً بدلاً من إرسال إطار Ethernet إلى البوابة. افحص قناع العميل ومساره وهدف ARP أولاً؛ قد يخفي Proxy ARP هذا العرض.",
    sourceLabel: "Cisco Route Selection; RFC 1812, section 5.2.4",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-local-vs-connected-route',
    title: "Distinguish a local host route from a connected subnet",
    titleAr: "فرّق بين مسار عنوان الواجهة ومسار الشبكة المتصلة",
    aliases: [
      "connected local /32 c l routing table",
      "ios local host route",
      "مسار محلي ومسار متصل",
      "عنوان واجهة /32",
    ],
    english:
        "Cisco IOS may show C 192.0.2.0/24 and L 192.0.2.1/32 for IP 192.0.2.1/24. The /32 delivers traffic to the router itself; it is not a route to another host or a second attached subnet. Ask which entry matches the specific destination before interpreting the letter.",
    arabic:
        "قد يعرض Cisco IOS المسارين C 192.0.2.0/24 وL 192.0.2.1/32 للعنوان 192.0.2.1/24. ينتهي المسار /32 عند الموجّه نفسه وليس عند عميل آخر ولا يمثل شبكة متصلة ثانية. حدّد السطر الذي يطابق عنوان الوجهة قبل تفسير الرمز.",
    sourceLabel: "Cisco Route Selection; RFC 1812, section 5.2.4",
  ),
  // dhcp
  NetworkStudyEntry(
    id: 'exam-evidence-dhcp-conflict-versus-exhaustion',
    title: "DHCP conflict records do not equal ordinary active leases",
    titleAr: "تعارض DHCP ليس إيجاراً نشطاً عادياً",
    aliases: [
      "dhcp conflicts vs bindings",
      "dynamic address conflict excluded scope",
      "تعارض عناوين DHCP",
      "تعارض وليس نفاد",
    ],
    english:
        "A pool reports several free-looking addresses, but some of them are in the conflict list and no offer is sent. Investigate overlapping static addresses or duplicate use; do not assume those addresses are currently usable or blindly clear the conflicts. Compare exclusions, bindings, and conflict records in the same scope.",
    arabic:
        "يعرض النطاق عناوين تبدو شاغرة، لكن بعضها في قائمة التعارض ولا يصدر Offer. تحرَّ عن تداخل العناوين الثابتة أو التكرار؛ لا تفترض أن هذه العناوين متاحة أو تمسح التعارضات دون تشخيص. قارن الاستثناءات والإيجارات وسجلات التعارض في النطاق نفسه.",
    sourceLabel: "RFC 2131, section 4; Cisco IOS XE DHCP server configuration",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-pool-capacity-overlap',
    title:
        "Count reserved DHCP addresses as a union, not as independent totals",
    titleAr: "احسب محجوزات DHCP دون عد العنوان نفسه مرتين",
    aliases: [
      "dhcp capacity gateway already excluded count",
      "overlap exclusions and bindings dhcp",
      "الاستثناءات تشمل البوابة",
      "حساب عدد عناوين DHCP دون تكرار",
    ],
    english:
        "A /28 pool has 14 ordinary usable addresses, .1 through .14. The excluded set is .1–.3; .1 is the gateway, and an active binding uses .4. With no other reservations or conflicts, 10 remain: subtract four distinct addresses, not five. Check real scope bounds before applying this count.",
    arabic:
        "يحوي نطاق /28 المعتاد 14 عنواناً صالحاً من .1 إلى .14. الاستثناءات من .1 إلى .3، والبوابة .1 ضمنها، وهناك إيجار نشط للعنوان .4. دون محجوزات أو تعارضات أخرى يبقى 10: اطرح أربعة عناوين مختلفة لا خمسة. تحقق من حدود النطاق الفعلية أولاً.",
    sourceLabel: "RFC 2131, sections 3 and 4; Cisco IOS XE DHCP configuration",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-dhcp-nak-versus-decline',
    title: "Use direction to distinguish DHCPNAK from DHCPDECLINE",
    titleAr: "استعمل اتجاه الرسالة للتمييز بين DHCPNAK وDHCPDECLINE",
    aliases: [
      "dhcpnak vs dhcpdecline sender",
      "decline client nak server",
      "الفرق بين رفض DHCP من الخادم والعميل",
      "مرسل DHCPNAK و DHCPDECLINE",
    ],
    english:
        "A server sends DHCPNAK when a request cannot be honored, for example an old address on the wrong subnet. A client sends DHCPDECLINE when it detects a problem with the assigned address, such as an address conflict. Identify sender and transaction before deciding whether to inspect scope selection or local address use.",
    arabic:
        "يرسل الخادم DHCPNAK عند تعذّر تلبية الطلب، مثل طلب عنوان قديم من شبكة أخرى. يرسل العميل DHCPDECLINE إذا اكتشف مشكلة في العنوان المخصّص مثل التعارض. حدّد المرسل والمعاملة قبل تقرير فحص اختيار النطاق أو استعمال العنوان محلياً.",
    sourceLabel: "RFC 2131, sections 3 and 4; Cisco IOS XE DHCP configuration",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-dhcp-snoop-direction-relay',
    title: "A configured DHCP pool does not establish the server-reply path",
    titleAr: "ضبط نطاق DHCP لا يثبت مسار عودة رد الخادم",
    aliases: [
      "dhcp snooping reply dropped server facing",
      "dhcp offer arrives untrusted uplink",
      "ردود DHCP تسقط على الربط",
      "جهة دخول رد الخادم",
    ],
    english:
        "In a supervised VLAN lab, the uplink on a switch is configured untrusted for DHCP snooping and counters show server replies discarded there. A valid server pool cannot fix that observation. Compare the server-facing arrival direction with the approved trust topology rather than marking unrelated client ports trusted.",
    arabic:
        "في مختبر VLAN مصرح به يظهر منفذ الربط غير موثوق في DHCP snooping، وتبيّن العدادات إسقاط ردود الخادم عليه. لا يعالج النطاق الصحيح هذا الدليل. طابق جهة دخول الردود من ناحية الخادم مع تصميم الثقة المعتمد بدلاً من جعل منافذ العملاء غير ذات الصلة موثوقة.",
    sourceLabel:
        "Cisco support: Operate and Troubleshoot DHCP Snooping on Catalyst 9000 Switches (217055)",
  ),
  // ipv6
  NetworkStudyEntry(
    id: 'exam-evidence-ipv6-slash64-subnet-count',
    title: "Count IPv6 LANs from the prefix-length difference",
    titleAr: "عدّ شبكات IPv6 بحسب فرق طولي البادئة",
    aliases: [
      "ipv6 56 64 fourth hextet count",
      "256 lan prefixes from slash 56",
      "عدد شبكات 64 من بادئة 56",
      "الحقل الرابع لشبكات ipv6",
    ],
    english:
        "A site receives 2001:db8:5a00::/56 and assigns /64 per LAN. It has 2^(64−56) = 256 such LAN prefixes, from fourth hextet 0000 through 00ff. The number counts subnets, not host addresses. Increment the variable subnet bits without changing the delegated /56.",
    arabic:
        "تسلّم موقع البادئة 2001:db8:5a00::/56 وخصّص /64 لكل LAN. يمكنه إنشاء 2^(64−56) = 256 بادئة شبكات من الحقل الرابع 0000 إلى 00ff. هذا عدد الشبكات لا عدد عناوين الأجهزة. تزداد بتات الشبكة الفرعية من دون تغيير البادئة الممنوحة /56.",
    sourceLabel: "RFC 4291 / RFC 4861 (IPv6 addressing and neighbor discovery)",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-ipv6-mapped-vs-native',
    title: "An IPv4-mapped IPv6 string does not prove an IPv6 packet",
    titleAr: "صيغة IPv6 المعيّنة لـ IPv4 لا تثبت مرور رزمة IPv6",
    aliases: [
      "ipv4 mapped ipv6 socket log traffic version",
      "::ffff address log not on wire",
      "عنوان معيّن لا يثبت ipv6",
      "صيغة ffff في سجل المقبس",
    ],
    english:
        "A dual-stack application's socket log prints ::ffff:192.0.2.7. That can represent an IPv4 peer through an IPv6 socket API; the application's notation is not a packet capture. Compare the socket family behavior and the IP version on the wire before reporting IPv6 coverage.",
    arabic:
        "يعرض سجل مقبس تطبيق مزدوج المكدس ::ffff:192.0.2.7. قد تمثل الصيغة طرف IPv4 داخل واجهة برمجة مقابس IPv6؛ السجل ليس التقاط رزم. قارن سلوك المقابس وإصدار IP في الرزمة قبل إعلان تغطية IPv6.",
    sourceLabel: "RFC 4291, section 2.5.5.2; RFC 3493, section 3.7",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-ipv6-ns-na-vs-destination',
    title: "For off-link IPv6, the neighbor lookup targets the router",
    titleAr: "في IPv6 خارج الوصلة يُبحث عن جار الموجّه",
    aliases: [
      "ipv6 neighbor discovery off link target router",
      "ns next hop not final ipv6 destination",
      "اكتشاف الجار للموجه لا للوجهة",
      "عنوان إطار ووجهة ipv6",
    ],
    english:
        "A host routes 2001:db8:2::8 through a default router FE80::1 on its Ethernet interface. It resolves the router's link-layer address using Neighbor Discovery; the packet's outer Ethernet destination changes to that router, but its IPv6 destination stays 2001:db8:2::8. A missing remote-host neighbor entry is not the failure.",
    arabic:
        "يوجّه العميل الحركة إلى 2001:db8:2::8 عبر الموجّه FE80::1 على Ethernet. يستخدم اكتشاف الجيران لتحديد عنوان طبقة الربط للموجّه؛ يذهب إطار Ethernet إلى الموجّه بينما تبقى وجهة IPv6 هي 2001:db8:2::8. غياب عنوان العميل البعيد من جدول الجيران ليس العطل.",
    sourceLabel: "RFC 4291 / RFC 4861 (IPv6 addressing and neighbor discovery)",
  ),
  // ospf
  NetworkStudyEntry(
    id: 'exam-evidence-ospf-exstart-evidence',
    title:
        "OSPF ExStart is a database exchange clue, not proof of an MTU fault",
    titleAr:
        "حالة ExStart قرينة في تبادل قاعدة البيانات وليست إثباتاً لخلل MTU",
    aliases: [
      "ospf exstart exchange mtu evidence",
      "ospf database description stuck",
      "توقف ExStart واختلاف MTU",
      "تبادل وصف قاعدة البيانات",
    ],
    english:
        "Neighbors can hear each other but repeatedly stop in ExStart/Exchange. Compare the link MTUs and inspect Database Description exchange; the state is consistent with an MTU mismatch but also has other causes. Fix a confirmed underlying mismatch, not a guessed one.",
    arabic:
        "يسمع الجاران أحدهما الآخر لكنهما يتوقفان مراراً عند ExStart أو Exchange. قارن MTU للواجهتين وافحص تبادل Database Description؛ تتوافق الحالة مع اختلاف MTU لكنها لا تثبت السبب. أصلح الاختلاف بعد تأكيده لا بناءً على التخمين.",
    sourceLabel:
        "Cisco support: Troubleshoot OSPF Neighbors Stuck in Exstart/Exchange State (13684-12); RFC 2328, section 10.6",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-ospf-full-not-prefix-proof',
    title: "OSPF Full does not prove a required route is installed",
    titleAr: "الحالة OSPF Full لا تثبت تثبيت البادئة المطلوبة",
    aliases: [
      "ospf full missing route lsdb",
      "neighbor full route not installed",
      "مجاورة كاملة والمسار مفقود",
      "بادئة غائبة من الجدول",
    ],
    english:
        "The neighbor is Full but the target prefix is absent from the routing table. Inspect origination/LSDB, route calculation, and whether another source won the same prefix before blaming adjacency. Full says that the pair completed the database exchange; it says nothing by itself about a required route or application reachability.",
    arabic:
        "الجار في حالة Full لكن البادئة المطلوبة غائبة عن جدول التوجيه. افحص إعلانها وقاعدة LSDB وحساب المسار واحتمال تفوّق مصدر آخر للبادئة نفسها قبل لوم المجاورة. تعني Full اكتمال تبادل قاعدة البيانات بين الطرفين؛ لا تثبت وجود مسار معين أو وصول التطبيق.",
    sourceLabel:
        "RFC 2328, sections 9 and 10; Cisco IOS OSPF configuration and troubleshooting",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-ospf-process-id-local',
    title: "The Cisco OSPF process ID is local, unlike the area ID",
    titleAr: "معرّف عملية OSPF في Cisco محلي بخلاف معرّف المنطقة",
    aliases: [
      "ospf process id local different same area",
      "ospf 7 22 process match",
      "اختلاف رقم عملية OSPF",
      "معرف العملية لا يحتاج للتطابق",
    ],
    english:
        "One router runs process 7 and its directly connected neighbor runs process 22; their shared interfaces both use area 0. The process number does not need to match between routers. Do not renumber the process to repair adjacency; check actual requirements such as area, hello/dead timers and unique router IDs.",
    arabic:
        "يشغّل موجّه العملية 7 ويشغّل جاره المتصل مباشرة العملية 22، وتستخدم الواجهتان Area 0. لا يلزم تطابق رقم العملية بين الموجّهات. لا تعِد ترقيم العملية لإصلاح المجاورة؛ افحص شروطها مثل المنطقة ومؤقتات Hello وDead وفرادة معرّفات الموجّهات.",
    sourceLabel:
        "RFC 2328, sections 9 and 10; Cisco IOS OSPF configuration and troubleshooting",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-ospf-wildcard-host-selection',
    title: "An OSPF host wildcard selects an interface, not a host route",
    titleAr: "قناع OSPF الدقيق يختار واجهة ولا يعلن مسار مضيف",
    aliases: [
      "ospf wildcard zero does not advertise host route",
      "ospf network statement selects interface",
      "قناع صفري لا يعلن مسار مضيف",
      "أمر OSPF يحدد الواجهة",
    ],
    english:
        "A Cisco OSPFv2 network statement matches 192.0.2.6 with wildcard 0.0.0.0. On an ordinary Ethernet interface addressed 192.0.2.6/27 it selects the interface for the area; it does not turn the interface network into /32. Inspect the interface mask and network type to evaluate advertising behavior.",
    arabic:
        "يطابق أمر network في Cisco OSPFv2 العنوان 192.0.2.6 بقناع wildcard قيمته 0.0.0.0. على واجهة Ethernet عادية تحمل 192.0.2.6/27 يختار الأمر الواجهة للمنطقة ولا يحوّل شبكتها إلى /32. افحص قناع الواجهة ونوع الشبكة لتفسير الإعلان.",
    sourceLabel:
        "RFC 2328, sections 9 and 10; Cisco IOS OSPF configuration and troubleshooting",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-ospf-hello-one-way-init',
    title: "OSPF Init means the receiving neighbor has not seen itself listed",
    titleAr: "حالة OSPF Init تعني أن المستقبِل لم يرَ معرّفه ضمن الجيران",
    aliases: [
      "ospf init receiving own id missing",
      "ospf one way hello init",
      "حالة init ومعرف جاري",
      "لم ير الجار معرف الموجه",
    ],
    english:
        "R1 lists R2 in Init in an OSPFv2 lab. R1 has received R2's Hello, but the Hello does not yet list R1's router ID. Check the opposite direction and the neighbor's observations. This is different from an ExStart problem and is not evidence the Database Description exchange failed.",
    arabic:
        "يعرض R1 جاره R2 في الحالة Init داخل مختبر OSPFv2. استقبل R1 رسالة Hello من R2، لكنها لا تعرض معرّف R1 بعد. افحص الاتجاه المقابل وما يراه الجار. تختلف هذه الحالة عن ExStart ولا تثبت فشل تبادل وصف قاعدة البيانات.",
    sourceLabel:
        "RFC 2328, sections 9 and 10; Cisco IOS OSPF configuration and troubleshooting",
  ),
  NetworkStudyEntry(
    id: 'exam-evidence-ospf-area-number-repr',
    title: "OSPF numeric and dotted area IDs can be the same value",
    titleAr: "قد يتطابق معرّف منطقة OSPF الرقمي والمنقّط",
    aliases: [
      "ospf dotted area 0.0.0.1 same area 1",
      "ospf numeric dotted area id",
      "رقم منطقة منقط أو عشري",
      "منطقة واحد بصيغتين",
    ],
    english:
        "One configuration shows area 1 and another shows area 0.0.0.1 on the shared link. These represent the same unsigned 32-bit area ID; do not call it an area mismatch from formatting alone. Area 0.0.1.0 would instead be 256. Interpret any area-type settings separately.",
    arabic:
        "يظهر في طرف الوصلة Area 1 وفي الطرف الآخر Area 0.0.0.1. يمثل الشكلان معرّف المنطقة نفسه كعدد غير موقّع من 32 بت؛ اختلاف التنسيق ليس تناقضاً. أما 0.0.1.0 فيساوي 256. افحص إعدادات نوع المنطقة بصورة مستقلة.",
    sourceLabel:
        "RFC 2328, sections 9 and 10; Cisco IOS OSPF configuration and troubleshooting",
  ),
];
