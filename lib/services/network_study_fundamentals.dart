import 'network_study_entry.dart';

/// Protocol fundamentals grounded in indicated RFC sections. Examples are
/// fictional; no row executes commands or claims access to a live network.
const List<NetworkStudyEntry> networkStudyFundamentals = [
  NetworkStudyEntry(
    id: "fund-arp-next-hop",
    title: "Why ARP asks for the next hop",
    titleAr: "لماذا يطلب ARP عنوان القفزة التالية",
    aliases: [
      "arp next hop",
      "arp default gateway",
      "arp للقفزة التالية",
      "arp عنوان البوابة",
    ],
    english:
        "A host uses its IPv4 routing decision before ARP. On-link destinations resolve directly; an off-link packet keeps the remote destination IP but its outgoing Ethernet frame addresses the next-hop router. On the next routed link the link-layer addresses may change again.",
    arabic:
        "يختار المضيف مسار IPv4 قبل استخدام ARP. إذا كانت الوجهة على الوصلة نفسها يستعلم عن عنوانها مباشرةً. وإلا تبقى وجهة حزمة IP كما هي، لكن إطار Ethernet يُرسَل إلى عنوان MAC للموجّه التالي. قد تتغير عناوين طبقة الوصلة مرة أخرى بعد التوجيه.",
    sourceLabel: "RFC 826; RFC 1122 §3.3.1",
  ),
  NetworkStudyEntry(
    id: "fund-hop-not-latency",
    title: "Why a hop limit is not a time measurement",
    titleAr: "لماذا حد القفزات ليس مقياساً للزمن",
    aliases: [
      "hop limit not latency",
      "ttl hop counter",
      "هل ttl يقيس الزمن",
      "حد القفزات وزمن التأخير",
    ],
    english:
        "IPv6 Hop Limit is decremented by each forwarding node; when it reaches zero the packet is discarded. It bounds forwarding distance, not milliseconds, and cannot establish a path's latency. A separate timing measurement is needed.",
    arabic:
        "تُنقص كل عقدة توجيه قيمة حد القفزات في IPv6، وتُرفض الحزمة عند نفاد الحد. هذه القيمة تحد مسافة تمرير الحزمة ولا تقيس الزمن بالميلي ثانية. يحتاج التأخير إلى قياس مستقل.",
    sourceLabel: "RFC 8200 §3; RFC 4443 §3.3",
  ),
  NetworkStudyEntry(
    id: "fund-icmp-no-port",
    title: "Why ping has no TCP port",
    titleAr: "لماذا لا يستخدم ping منفذ TCP",
    aliases: [
      "ping has no port",
      "does ping use tcp port",
      "منفذ tcp الخاص ب ping",
      "هل ping يستخدم منفذ",
    ],
    english:
        "Ordinary IPv4 or IPv6 ping uses ICMP Echo Request and Echo Reply, not TCP or UDP ports. A successful reply shows an echo exchange, not that a web service is listening.",
    arabic:
        "يعتمد ping التقليدي على رسالتي طلب الصدى ورد الصدى في ICMP، لا على منافذ TCP أو UDP. نجاح الصدى لا يثبت أن خدمة الويب تعمل أو تستمع على منفذها.",
    sourceLabel: "RFC 792; RFC 4443 §4",
  ),
  NetworkStudyEntry(
    id: "fund-host-route",
    title: "Host routes and default routes",
    titleAr: "مسارات المضيف والمسارات الافتراضية",
    aliases: [
      "host route versus default route",
      "single host route prefix",
      "مسار مضيف مقابل مسار افتراضي",
      "بادئة مسار مضيف واحد",
    ],
    english:
        "A host route matches one address: IPv4 /32 or IPv6 /128. A default route is /0 and matches when no more-specific installed forwarding entry applies. Neither prefix alone proves that its next hop is reachable.",
    arabic:
        "يطابق مسار المضيف عنواناً واحداً: ‎/32‎ في IPv4 أو ‎/128‎ في IPv6. المسار الافتراضي ‎/0‎ ويُستخدم عند غياب مسار مُثبّت أكثر تحديداً. لا يثبت طول البادئة وحده إمكانية الوصول إلى القفزة التالية.",
    sourceLabel: "RFC 4632 §5; RFC 4291 §2.3",
  ),
  NetworkStudyEntry(
    id: "fund-routing-other-direction",
    title: "Why a route needs a return path",
    titleAr: "لماذا يحتاج الاتصال إلى مسار عودة",
    aliases: [
      "forward route but no return route",
      "one way routing reachability",
      "مسار ذهاب بلا عودة",
      "التوجيه من طرف واحد",
    ],
    english:
        "Forward and return forwarding decisions are separate. A path may take different intermediate routers in each direction; what matters for a request/reply flow is a usable route on both sides and any applicable policy. Do not infer symmetric routing from one local routing table.",
    arabic:
        "يُتخذ قرار التوجيه في اتجاه الذهاب بمعزل عن العودة. قد يمر كل اتجاه بموجّهات مختلفة؛ المهم لصلاحية الطلب والرد وجود مسار فعّال وسياسات تسمح به في الاتجاهين. لا يمكن استنتاج تماثل المسار من جدول توجيه محلي واحد.",
    sourceLabel: "RFC 1122 §3.3.1; RFC 1812 §5.2.4",
  ),
  NetworkStudyEntry(
    id: "fund-pmtu-ipv6",
    title: "IPv6 Path MTU without router fragmentation",
    titleAr: "حجم المسار الأقصى في IPv6 بلا تجزئة من الموجّه",
    aliases: [
      "ipv6 routers do not fragment",
      "ipv6 pmtu packet too big",
      "لماذا لا يجزئ الموجه ipv6",
      "حجم المسار الأقصى ipv6",
    ],
    english:
        "A router does not fragment IPv6 packets. If an outgoing link cannot carry one, the router reports ICMPv6 Packet Too Big; the sender can lower its estimate of the path MTU and adjust packet size. IPv6 fragmentation, when used, belongs at the source.",
    arabic:
        "لا يجزّئ الموجّه حزم IPv6. إذا تعذّر تمرير حزمة على وصلة لكونها كبيرة، يرسل الموجّه رسالة ICMPv6 Packet Too Big ليعدّل المرسل تقديره لأقصى حجم على المسار. التجزئة في IPv6، إن استُخدمت، تتم عند المصدر.",
    sourceLabel: "RFC 8200 §§4.5, 5; RFC 8201",
  ),
  NetworkStudyEntry(
    id: "fund-ipv4-31",
    title: "IPv4 /31 specifically on point-to-point links",
    titleAr: "بادئة IPv4 ‎/31‎ على الوصلات نقطة إلى نقطة",
    aliases: [
      "ipv4 /31 point to point",
      "two usable addresses /31",
      "عنوانين في /31 نقطة إلى نقطة",
      "بادئة /31 وصلة مباشرة",
    ],
    english:
        "RFC 3021 permits both addresses of a /31 on an IPv4 point-to-point link; there is no separate subnet-directed broadcast address there. Do not apply this exception to an ordinary multi-access LAN or assume every device supports it.",
    arabic:
        "يسمح RFC 3021 باستخدام العنوانين في بادئة IPv4 ‎/31‎ على وصلة نقطة إلى نقطة، دون تخصيص عنوان بث منفصل لتلك الشبكة. لا تعمّم الاستثناء على شبكة محلية متعددة الأجهزة، وتحقق من دعم الطرفين.",
    sourceLabel: "RFC 3021 §2",
  ),
  NetworkStudyEntry(
    id: "fund-prefix-alignment",
    title: "How to recognize a CIDR boundary",
    titleAr: "كيف نتعرّف على حد بادئة CIDR",
    aliases: [
      "cidr boundary alignment",
      "why /26 starts at 64",
      "حدود بادئة cidr",
      "أين تبدأ شبكة /26",
    ],
    english:
        "A prefix begins where every host bit is zero. For example, /26 divides the last octet into blocks of 64, so 192.0.2.70/26 lies in 192.0.2.64/26. The prefix is not the first host address someone happened to assign.",
    arabic:
        "تبدأ البادئة عند تصفير كل بتات جزء المضيف. مثلاً تقسم ‎/26‎ الخانة الأخيرة إلى مجموعات من 64 عنواناً، لذلك يقع العنوان 192.0.2.70 ضمن البادئة 192.0.2.64/26. بداية البادئة ليست أول عنوان اختاره المستخدم لجهاز.",
    sourceLabel: "RFC 4632 §3.1; RFC 5737 §3",
  ),
  NetworkStudyEntry(
    id: "fund-documentation-addrs",
    title: "Which addresses belong in examples",
    titleAr: "ما العناوين المخصصة للأمثلة",
    aliases: [
      "ipv4 ipv6 documentation address",
      "documentation reserved ranges",
      "عناوين مخصصة للتوثيق",
      "عناوين الأمثلة ipv4 ipv6",
    ],
    english:
        "Use IPv4 documentation blocks 192.0.2.0/24, 198.51.100.0/24 or 203.0.113.0/24, and the IPv6 documentation block 2001:db8::/32 for neutral examples. They are not substitutes for assigned Internet addresses or real internal production addressing plans.",
    arabic:
        "استخدم في الأمثلة المحايدة أحد نطاقات IPv4 الثلاثة: 192.0.2.0/24 أو 198.51.100.0/24 أو 203.0.113.0/24، ونطاق IPv6 المخصص للتوثيق 2001:db8::/32. لا تستخدمها بدلاً من عناوين الإنترنت المخصصة لك أو في خطة تشغيل فعلية.",
    sourceLabel: "RFC 5737 §3; RFC 3849 §2",
  ),
  NetworkStudyEntry(
    id: "fund-ipv4-link-local",
    title: "What a 169.254 IPv4 address means",
    titleAr: "ماذا يعني عنوان IPv4 من نطاق 169.254",
    aliases: [
      "169.254 ipv4 link local",
      "dhcp fallback 169.254",
      "لماذا حصلت على 169.254",
      "عنوان ipv4 محلي 169.254",
    ],
    english:
        "An address in 169.254/16 can be selected automatically for IPv4 link-local communication when ordinary configuration is unavailable. It stays on the local link and is not a substitute for a routed DHCP lease. The address alone does not prove why DHCP failed.",
    arabic:
        "قد يختار النظام عنواناً من 169.254/16 تلقائياً للتواصل على الوصلة المحلية عند تعذّر الإعداد المعتاد. لا يُوجَّه هذا العنوان عبر الشبكات ولا يعوّض إيجار DHCP قابلاً للتوجيه. وجوده لا يحدد وحده سبب تعطل DHCP.",
    sourceLabel: "RFC 3927 §§1, 2.7",
  ),
  NetworkStudyEntry(
    id: "fund-private-not-public",
    title: "Private IPv4 and independent forwarding policy",
    titleAr: "عناوين IPv4 الخاصة وسياسة التوجيه",
    aliases: [
      "rfc1918 private not security",
      "private ip reused across sites",
      "عنوان خاص ليس جدار حماية",
      "إعادة استخدام عناوين rfc1918",
    ],
    english:
        "RFC 1918 reserves 10/8, 172.16/12 and 192.168/16 for private use. Private IPv4 addresses are not routed on the public Internet; multiple office devices can commonly share a public IPv4 address through the edge router's NAT. Different organizations may reuse private addresses, so joining networks can cause overlap. Private addressing alone is not a firewall.",
    arabic:
        "يخصص RFC 1918 النطاقات 10/8 و172.16/12 و192.168/16 للاستخدام الخاص. لا تُوجّه عناوين IPv4 الخاصة على الإنترنت العام، ويمكن عادة لعدة أجهزة مشاركة عنوان IPv4 عام واحد باستخدام NAT عند الراوتر. قد تكرر مؤسسات مختلفة العناوين الخاصة، فيحدث تداخل عند ربطها. العنونة الخاصة ليست جداراً نارياً.",
    sourceLabel: "RFC 1918 §§2–3",
  ),
  NetworkStudyEntry(
    id: "fund-ipv6-canonical",
    title: "Canonical IPv6 zero compression",
    titleAr: "الصيغة القياسية لاختصار الأصفار في IPv6",
    aliases: [
      "ipv6 compress longest zero run",
      "ipv6 rfc5952 formatting",
      "اختصار أصفار ipv6",
      "صيغة rfc5952 للعناوين",
    ],
    english:
        "In canonical IPv6 text, remove leading zeroes within each group. Use double colon for the longest run of at least two all-zero groups; for equal lengths use the first run. Use lowercase hexadecimal and never use double colon twice in one address.",
    arabic:
        "في الصيغة القياسية لعنوان IPv6 احذف الأصفار البادئة من كل مجموعة. استخدم النقطتين المزدوجتين لأطول سلسلة من مجموعتين صفريتين أو أكثر، وعند التساوي اختر السلسلة الأولى. اكتب الحروف السداسية عشرية صغيرة ولا تستخدم النقطتين المزدوجتين مرتين في عنوان واحد.",
    sourceLabel: "RFC 5952 §4",
  ),
  NetworkStudyEntry(
    id: "fund-v6-link-local-scope",
    title: "Why IPv6 link-local may need an interface",
    titleAr: "لماذا قد يحتاج عنوان IPv6 المحلي للوصلة إلى واجهة",
    aliases: [
      "ipv6 link local interface zone",
      "fe80 percent interface",
      "عنوان fe80 مع الواجهة",
      "معرف نطاق عنوان ipv6 المحلي",
    ],
    english:
        "IPv6 link-local addresses are only meaningful on their link. The same textual address can exist on separate links, so a host may need a local interface or zone identifier when choosing the destination. A zone identifier is local context, not part of the IPv6 address bits.",
    arabic:
        "عنوان IPv6 المحلي للوصلة يُفسَّر ضمن وصلته فقط. قد يظهر النص نفسه على وصلتين مختلفتين، فيحتاج النظام إلى تحديد الواجهة أو النطاق المحلي. معرّف النطاق سياق محلي وليس جزءاً من بتات عنوان IPv6.",
    sourceLabel: "RFC 4291 §2.5.6; RFC 4007 §11",
  ),
  NetworkStudyEntry(
    id: "fund-v6-dad",
    title: "What IPv6 duplicate-address detection establishes",
    titleAr: "ماذا يثبت كشف تكرار العنوان في IPv6",
    aliases: [
      "ipv6 duplicate address detection",
      "what ipv6 dad does",
      "كشف تكرار عنوان ipv6",
      "ماذا يفعل dad في ipv6",
    ],
    english:
        "Before using a tentative address, IPv6 Duplicate Address Detection checks for another use of that address on the attached link. DAD is not a global uniqueness test and success does not prove DNS, a default route or Internet access.",
    arabic:
        "قبل استخدام عنوان مبدئي، تتحقق آلية DAD من عدم استخدامه من طرف آخر على الوصلة المتصلة. لا تفحص الآلية كل الشبكات؛ ونجاحها لا يثبت عمل DNS أو وجود مسار افتراضي أو إمكانية الوصول إلى الإنترنت.",
    sourceLabel: "RFC 4862 §5.4",
  ),
  NetworkStudyEntry(
    id: "fund-ra-onlink-slaac",
    title: "RA on-link and autonomous flags are different",
    titleAr: "اختلاف علامتي الوصلة والتهيئة الذاتية في RA",
    aliases: [
      "ipv6 ra l flag a flag",
      "on link versus autonomous ra",
      "الفرق بين علامتي a و l في ra",
      "بادئة ipv6 علامة الوصلة والتهيئة",
    ],
    english:
        "In an IPv6 RA Prefix Information option, L marks information for determining on-link destinations, and A allows that prefix to be used for SLAAC if the addressing rules are met. They are separate; L=0 does not assert that the prefix is off-link.",
    arabic:
        "في خيار معلومات البادئة ضمن إعلان الموجّه RA، تُستخدم العلامة L لتحديد الوجهات على الوصلة، بينما تسمح A بالتهيئة الذاتية SLAAC إذا استوفت البادئة قواعد العنونة. العلامتان مستقلتان، وعدم ضبط L لا يعني أن البادئة خارج الوصلة.",
    sourceLabel: "RFC 4861 §4.6.2; RFC 4862 §5.5.3",
  ),
  NetworkStudyEntry(
    id: "fund-ra-router-lifetime",
    title: "RA router lifetime versus prefix lifetime",
    titleAr: "مدة الموجّه مقابل مدة البادئة في RA",
    aliases: [
      "router lifetime zero prefix valid",
      "ra router lifetime versus prefix lifetime",
      "مدة الموجه صفر والبادئة صالحة",
      "عمر الموجه مقابل مدة البادئة",
    ],
    english:
        "An IPv6 RA router lifetime of zero says not to use that sender as a default router. It does not by itself invalidate the accompanying prefix information. A prefix has its own preferred and valid lifetimes.",
    arabic:
        "إذا كانت مدة الموجّه صفرًا في إعلان RA، فلا يُستخدم مُرسل الإعلان كموجّه افتراضي. لا يؤدي ذلك وحده إلى إلغاء معلومات البادئة المرفقة، فللبادئة مدة صلاحية ومدة تفضيل مستقلتان.",
    sourceLabel: "RFC 4861 §§4.2, 4.6.2",
  ),
  NetworkStudyEntry(
    id: "fund-v6-preferred-valid",
    title: "Preferred versus valid IPv6 address lifetimes",
    titleAr: "مدة التفضيل ومدة الصلاحية لعنوان IPv6",
    aliases: [
      "ipv6 preferred valid lifetime",
      "deprecated ipv6 still valid",
      "مدة التفضيل مقابل الصلاحية ipv6",
      "عنوان ipv6 قديم ما زال صالحا",
    ],
    english:
        "An IPv6 address whose preferred lifetime expired is deprecated: avoid it for new connections when a suitable preferred choice exists, but it can remain valid during transition. Expiry of the valid lifetime makes the address unusable.",
    arabic:
        "عند انتهاء مدة التفضيل يصبح عنوان IPv6 غير مفضّل. تجنّبه في الاتصالات الجديدة عندما يتوفر بديل مناسب، لكنه يظل صالحاً أثناء الانتقال حتى انتهاء مدة الصلاحية التي تمنع استخدامه.",
    sourceLabel: "RFC 4862 §§2, 5.5.4",
  ),
  NetworkStudyEntry(
    id: "fund-dhcpv6-gateway",
    title: "Where IPv6 gets a default gateway",
    titleAr: "من أين يحصل IPv6 على الموجّه الافتراضي",
    aliases: [
      "dhcpv6 does not give default gateway",
      "ipv6 address but no default route",
      "هل dhcpv6 يعطي البوابة الافتراضية",
      "عنوان ipv6 دون مسار افتراضي",
    ],
    english:
        "A host can have an IPv6 address from SLAAC, DHCPv6 or manual configuration without a usable default router. Ordinary IPv6 default-router discovery comes from Router Advertisements, not a DHCPv6 address lease. Check the link, received RAs and nonzero router lifetime.",
    arabic:
        "قد يحصل المضيف على عنوان IPv6 من SLAAC أو DHCPv6 أو إعداد يدوي دون وجود موجّه افتراضي فعّال. اختيار الموجّه الافتراضي عادةً يأتي من إعلانات RA، لا من إيجار عنوان DHCPv6. تحقق من الوصلة ووصول الإعلانات ومن أن مدة الموجّه ليست صفراً.",
    sourceLabel: "RFC 4861 §§4.2, 6.3; RFC 9915",
  ),
  NetworkStudyEntry(
    id: "fund-rdnss",
    title: "IPv6 DNS learned from RA",
    titleAr: "تعلّم إعداد DNS من إعلان IPv6",
    aliases: [
      "rdnss dns from router advertisement",
      "can ra advertise dns servers",
      "خادم dns من إعلان الموجه ipv6",
      "ما هو rdnss في ra",
    ],
    english:
        "An IPv6 Router Advertisement can carry recursive DNS server addresses using RDNSS and a DNS search list using DNSSL. This is separate from assigning an address or selecting a default router. Not every simulated target models those optional fields.",
    arabic:
        "يمكن لإعلان موجّه IPv6 أن يحمل عناوين خوادم DNS التكرارية في RDNSS، ولائحة لاحقات البحث في DNSSL. هذا مستقل عن تعيين عنوان أو اختيار موجّه افتراضي. قد لا ينفّذ بعض المحاكيات هذه الحقول الاختيارية.",
    sourceLabel: "RFC 8106 §§4–5",
  ),
  NetworkStudyEntry(
    id: "fund-prefix-delegation",
    title: "DHCPv6 prefix delegation versus a host address",
    titleAr: "تفويض بادئة DHCPv6 مقابل منح عنوان لمضيف",
    aliases: [
      "dhcpv6 prefix delegation vs address",
      "ia_pd and ia_na",
      "تفويض بادئة dhcpv6 مقابل عنوان",
      "فرق ia_pd و ia_na",
    ],
    english:
        "DHCPv6 prefix delegation supplies a prefix a downstream router can use on its other links, rather than simply setting one host address on its upstream interface. IA_PD carries delegated prefixes; IA_NA is for non-temporary addresses.",
    arabic:
        "يمنح تفويض البادئة في DHCPv6 بادئةً لموجّه تابع كي يستخدمها على وصلاته الأخرى، لا مجرد عنوان مضيف على واجهته العليا. تُستخدم IA_PD لتفويض البادئات وIA_NA للعناوين غير المؤقتة.",
    sourceLabel: "RFC 9915 §§6, 21",
  ),
  NetworkStudyEntry(
    id: "fund-v6-no-broadcast",
    title: "IPv6 multicast instead of broadcast",
    titleAr: "البث المتعدد بدلاً من البث العام في IPv6",
    aliases: [
      "ipv6 no broadcast multicast",
      "ipv6 solicited node multicast purpose",
      "لماذا لا يوجد بث عام في ipv6",
      "اكتشاف الجيران ipv6 بث متعدد",
    ],
    english:
        "IPv6 has no broadcast addresses. Neighbor Discovery uses scoped multicast where appropriate, such as solicited-node multicast for address resolution, and uses unicast where the procedure calls for it. That does not make every IPv6 discovery packet visible across routed links.",
    arabic:
        "لا توجد في IPv6 عناوين بث عام. يستخدم اكتشاف الجيران البث المتعدد محدود النطاق عند الحاجة، مثل مجموعة العقدة المطلوبة لاستبانة العنوان، ويستخدم البث الأحادي عندما تتطلبه الآلية. لذلك لا تنتشر كل رسائل الاكتشاف عبر الموجّهات.",
    sourceLabel: "RFC 4291 §§2, 2.7.1; RFC 4861 §7.2",
  ),
  NetworkStudyEntry(
    id: "fund-tcp-stream-boundaries",
    title: "Why a TCP read may not equal one write",
    titleAr: "لماذا لا تقابل قراءة TCP كتابةً واحدة",
    aliases: [
      "tcp read boundaries byte stream",
      "tcp one write multiple reads",
      "حدود الرسائل في tcp",
      "لماذا تقسم tcp الكتابة",
    ],
    english:
        "TCP delivers an ordered byte stream, not application-message boundaries. A receiving read can split or combine the bytes from writes; applications define framing, for example with a length field or delimiter. TCP segments are not an application's message format.",
    arabic:
        "يقدّم TCP تدفقاً مرتّباً من البايتات من دون حدود رسائل التطبيق. قد تقسم عملية القراءة بايتات كتابة واحدة أو تجمع بايتات عدة كتابات، لذلك على التطبيق تعريف حدود رسائله بطول أو فاصل مثلاً. مقاطع TCP ليست صيغة رسائل التطبيق.",
    sourceLabel: "RFC 9293 §§2.2, 3.8",
  ),
  NetworkStudyEntry(
    id: "fund-udp-ordering",
    title: "What UDP does not guarantee",
    titleAr: "ما الذي لا يضمنه UDP",
    aliases: [
      "udp ordering delivery guarantee",
      "does udp retry or reorder",
      "هل يضمن udp ترتيب الرسائل",
      "هل يعيد udp الإرسال",
    ],
    english:
        "UDP preserves individual datagrams when delivered but does not guarantee delivery, order or duplicate suppression. If a protocol needs those properties it must provide them above UDP or choose another transport. Receipt of a UDP datagram alone does not confirm a peer received anything earlier.",
    arabic:
        "يحافظ UDP على حدود كل رُزمة عند وصولها، لكنه لا يضمن التسليم ولا الترتيب ولا منع التكرار. إذا احتاج البروتوكول إلى تلك الخصائص فعليه توفيرها فوق UDP أو اختيار بروتوكول نقل آخر. وصول رُزمة واحدة لا يثبت وصول الرُزم الأقدم للطرف الآخر.",
    sourceLabel: "RFC 768; RFC 8085 §3",
  ),
  NetworkStudyEntry(
    id: "fund-tcp-five-tuple",
    title: "Why clients can share a remote TCP port",
    titleAr: "كيف تتشارك اتصالات TCP منفذ الوجهة نفسه",
    aliases: [
      "tcp same destination port different connections",
      "tcp connection socket pair",
      "كيف تتشارك اتصالات tcp منفذا واحدا",
      "تمييز اتصالات tcp على نفس المنفذ",
    ],
    english:
        "A TCP connection is identified by a pair of endpoint sockets: each socket has an IP address and port. Multiple clients can use the same server IP and port because their source address or source port differs. UDP is a different transport namespace.",
    arabic:
        "يتميّز اتصال TCP بزوج من مقابس الطرفين، ولكل مقبس عنوان IP ورقم منفذ. يمكن لعدة عملاء الاتصال بعنوان الخادم ومنفذه نفسيهما إذا اختلف عنوان المصدر أو منفذه. منافذ UDP تنتمي إلى بروتوكول نقل مختلف.",
    sourceLabel: "RFC 9293 §§2.1, 3.10.1",
  ),
  NetworkStudyEntry(
    id: "fund-tcp-flow-v-congestion",
    title: "TCP flow control versus congestion control",
    titleAr: "التحكم في التدفق مقابل التحكم في الازدحام في TCP",
    aliases: [
      "tcp flow versus congestion",
      "receive window vs congestion window",
      "نافذة الاستقبال مقابل نافذة الازدحام",
      "الفرق بين التحكم في التدفق والازدحام",
    ],
    english:
        "The advertised receive window reflects what the peer can buffer; the sender's congestion window limits traffic according to inferred network conditions. Both can limit data in flight. A small receive window alone does not establish congestion on the network.",
    arabic:
        "تعكس نافذة الاستقبال المعلنة مقدار البيانات الذي يستطيع الطرف الآخر تخزينه. أما نافذة الازدحام لدى المرسل فتحد الإرسال وفق ظروف الشبكة المستنتجة. قد تقيّد النافذتان البيانات قيد النقل، ولا يثبت صغر نافذة الاستقبال وحده وجود ازدحام.",
    sourceLabel: "RFC 9293 §3.8.6; RFC 5681 §2",
  ),
  NetworkStudyEntry(
    id: "fund-tcp-ack-not-app",
    title: "TCP acknowledgment is not application completion",
    titleAr: "إقرار TCP ليس تأكيداً لانتهاء التطبيق",
    aliases: [
      "tcp ack not application completion",
      "does tcp ack mean saved",
      "هل ack في tcp يعني أن التطبيق حفظ",
      "إقرار الاستلام ليس إنهاء العملية",
    ],
    english:
        "A TCP ACK reports receipt of stream sequence space by the peer TCP endpoint. It does not prove the receiving application read, validated, acted on or persisted the data. Those conclusions require an application-level response.",
    arabic:
        "يُخبر ACK في TCP بأن طرف النقل المقابل استلم بيانات تصل حتى موضع معيّن في التدفق. لا يثبت أن التطبيق قرأها أو تحقّق منها أو نفّذ المطلوب أو خزّنها. تحتاج هذه الاستنتاجات إلى رد من مستوى التطبيق.",
    sourceLabel: "RFC 9293 §§3.1, 3.3.1",
  ),
  NetworkStudyEntry(
    id: "fund-dns-recursive-authoritative",
    title: "Recursive resolver versus authoritative server",
    titleAr: "المحلّل التكراري مقابل خادم DNS الموثوق للنطاق",
    aliases: [
      "dns recursive authoritative difference",
      "resolver versus authoritative dns",
      "فرق خادم dns التكراري والموثوق",
      "محلل dns مقابل الخادم المسؤول عن النطاق",
    ],
    english:
        "A recursive resolver pursues an answer on the client's behalf and may cache it. An authoritative server serves information for zones it hosts; it need not perform recursion for that client. Seeing a cached answer from a resolver is not a direct observation of the authoritative server.",
    arabic:
        "يبحث المحلّل التكراري عن الإجابة نيابة عن العميل وقد يخزنها مؤقتاً. يقدّم الخادم الموثوق بيانات النطاقات التي يديرها، دون أن يكون ملزماً بالبحث نيابة عن العميل. قراءة إجابة مخزنة لا تعني أنك سألت الخادم الموثوق مباشرة.",
    sourceLabel: "RFC 1034 §§2.4, 4.3",
  ),
  NetworkStudyEntry(
    id: "fund-dns-nxdomain-nodata",
    title: "DNS NXDOMAIN versus no data",
    titleAr: "عدم وجود الاسم مقابل عدم وجود نوع السجل في DNS",
    aliases: [
      "dns nxdomain versus nodata",
      "domain exists no aaaa record",
      "فرق nxdomain و nodata",
      "اسم موجود بدون سجل aaaa",
    ],
    english:
        "NXDOMAIN indicates the queried name does not exist in the applicable DNS view. A NOERROR response without an answer for the requested type can be NODATA: the name exists but that record type is absent; check that it is not a referral or alias chain before concluding. Neither is a packet timeout.",
    arabic:
        "تشير NXDOMAIN إلى أن الاسم المطلوب غير موجود في منظور DNS المعني. أما NOERROR من دون سجل من النوع المطلوب فقد تعني NODATA: الاسم موجود لكن نوع السجل غائب، بعد التحقق من أن الرد ليس إحالة أو سلسلة أسماء مستعارة. لا تعني أي منهما انتهاء مهلة الشبكة.",
    sourceLabel: "RFC 2308 §§2–3",
  ),
  NetworkStudyEntry(
    id: "fund-dns-negative-cache",
    title: "Why a newly created DNS record can still look absent",
    titleAr: "لماذا قد يبقى سجل DNS الجديد غير ظاهر",
    aliases: [
      "dns negative cache new record",
      "nxdomain cache after adding record",
      "تخزين عدم وجود سجل dns",
      "سجل dns جديد ما زال غير ظاهر",
    ],
    english:
        "A resolver may keep a previous negative answer for a bounded time. For an authoritative NXDOMAIN or NODATA response with an SOA, RFC 2308 derives that cache lifetime from the smaller of the SOA record TTL and its MINIMUM field. Other resolvers may see the new record sooner.",
    arabic:
        "قد يحتفظ محلّل DNS بإجابة سلبية سابقة لوقت محدد. مع رد موثوق من نوع NXDOMAIN أو NODATA يتضمن سجل SOA، يحدد RFC 2308 هذه المدة بالأصغر بين TTL لسجل SOA وحقل MINIMUM فيه. قد ترى محلّلات أخرى السجل الجديد في وقت أبكر.",
    sourceLabel: "RFC 2308 §§3, 5; RFC 9520",
  ),
  NetworkStudyEntry(
    id: "fund-dns-tcp-fallback",
    title: "When classic DNS needs TCP",
    titleAr: "متى يحتاج DNS التقليدي إلى TCP",
    aliases: [
      "dns truncation tcp fallback",
      "dns tc bit use tcp",
      "إشارة tc في dns",
      "متى ينتقل dns من udp إلى tcp",
    ],
    english:
        "Classic DNS can use either UDP or TCP. The TC flag in a UDP response signals truncation; retrying over TCP can obtain the complete response. Therefore allowing only UDP port 53 can leave some classic DNS queries broken even if others work.",
    arabic:
        "يعمل DNS التقليدي عبر UDP أو TCP. تشير علامة TC في رد UDP إلى أن الرد مبتور، ويمكن إعادة الاستعلام عبر TCP للحصول على الرد الكامل. لذلك قد يفشل بعض الاستعلامات إذا سُمح فقط بمنفذ UDP رقم 53 رغم نجاح غيرها.",
    sourceLabel: "RFC 1035 §4.2; RFC 7766 §6",
  ),
  NetworkStudyEntry(
    id: "fund-dns-ttl-v-ip-ttl",
    title: "DNS TTL and packet TTL are unrelated",
    titleAr: "مدة تخزين DNS لا تساوي حد قفزات الحزمة",
    aliases: [
      "dns ttl versus ip ttl",
      "dns cache ttl vs hop limit",
      "فرق ttl في dns و ip",
      "مدة ذاكرة dns وحد القفزات",
    ],
    english:
        "DNS TTL is a caching duration in seconds for a DNS record. IPv4 TTL and IPv6 Hop Limit bound how far packets can be forwarded. Decreasing the DNS record TTL does not change the number of routers a packet can cross.",
    arabic:
        "مدة TTL في DNS هي مدة التخزين المؤقت لسجل بالثواني. أما IPv4 TTL وحد القفزات في IPv6 فتحدد مدى تمرير الحزمة. تقليل TTL لسجل DNS لا يغيّر عدد الموجّهات التي تستطيع الحزمة عبورها.",
    sourceLabel: "RFC 1035 §3.2.1; RFC 8200 §3; RFC 1812 §5.3.1",
  ),
  NetworkStudyEntry(
    id: "fund-dns-cname-address",
    title: "Why a CNAME is not an IP address record",
    titleAr: "لماذا لا يُعد CNAME سجل عنوان IP",
    aliases: [
      "dns cname versus address record",
      "cname points to name not ip",
      "هل cname يشير إلى عنوان ip",
      "فرق cname عن a aaaa",
    ],
    english:
        "A CNAME declares one DNS name an alias of another name, not an IP value. A and AAAA hold IPv4 and IPv6 addresses respectively. A client asking for an address may see the alias chain resolved before the final address record.",
    arabic:
        "يعرّف CNAME اسماً مستعاراً يشير إلى اسم DNS آخر، لا إلى قيمة IP. يحمل A عنوان IPv4 ويحمل AAAA عنوان IPv6. قد يتبع المحلّل سلسلة الأسماء المستعارة قبل الوصول إلى سجل العنوان النهائي.",
    sourceLabel: "RFC 1034 §3.6.2; RFC 1035 §3.4.1; RFC 3596 §2",
  ),
  NetworkStudyEntry(
    id: "fund-dhcp-lease-renew-rebind",
    title: "DHCPv4 renewal versus rebinding",
    titleAr: "تجديد إيجار DHCPv4 مقابل إعادة الارتباط",
    aliases: [
      "dhcp t1 t2 renewal rebinding",
      "dhcp renew versus rebind",
      "فرق t1 و t2 في dhcp",
      "تجديد الإيجار مقابل إعادة الارتباط",
    ],
    english:
        "At T1 the DHCPv4 client normally tries to renew with the server that granted the lease. If that does not succeed, at T2 it enters rebinding and can seek renewal from any suitable server. An expired lease does not authorize continued ordinary use of the address.",
    arabic:
        "عند T1 يحاول عميل DHCPv4 عادةً التجديد مع الخادم الذي منحه الإيجار. إذا لم ينجح يدخل عند T2 مرحلة إعادة الارتباط ويطلب التجديد من أي خادم مناسب. انتهاء الإيجار لا يجيز الاستمرار في استخدام العنوان بصورة عادية.",
    sourceLabel: "RFC 2131 §4.4.5",
  ),
  NetworkStudyEntry(
    id: "fund-dhcp-offer-not-lease",
    title: "Why a DHCP offer is not a completed lease",
    titleAr: "لماذا لا يُعد عرض DHCP إيجاراً مكتملاً",
    aliases: [
      "dhcp offer no ack",
      "does dhcpoffer mean complete lease",
      "عرض dhcp دون ack",
      "هل dhcpoffer يعني اكتمل الإيجار",
    ],
    english:
        "A DHCPv4 OFFER proposes terms. In the normal initial exchange the client chooses and requests an offer, and a matching ACK confirms the assignment. One observed OFFER is evidence that a server responded, not proof that the client successfully completed address configuration.",
    arabic:
        "يقترح DHCPv4 OFFER إعدادات الإيجار. في التبادل الأولي المعتاد يختار العميل عرضاً ثم يطلبه، ويؤكد ACK المطابق التخصيص. رؤية عرض وحده تثبت أن خادماً أجاب، لا أن العميل أكمل إعداد عنوانه.",
    sourceLabel: "RFC 2131 §3.1",
  ),
  NetworkStudyEntry(
    id: "fund-dhcp-local-relay-scope",
    title: "How a DHCPv4 relay identifies the client network",
    titleAr: "كيف يحدد مرحّل DHCPv4 شبكة العميل",
    aliases: [
      "dhcp relay giaddr scope selection",
      "how giaddr chooses dhcp pool",
      "كيف giaddr يحدد نطاق dhcp",
      "مرحّل dhcp يحدد شبكة العميل",
    ],
    english:
        "A relay forwards the local client's DHCP message to a server across routed links. In ordinary relayed DHCPv4, the relay's giaddr provides the server with the client's network context for selecting a subnet and returning the reply. A successful relay still needs the right server pool and a return path.",
    arabic:
        "يمرّر المرحّل رسالة DHCP المحلية إلى خادم عبر الوصلات الموجّهة. في الترحيل المعتاد يزوّد حقل giaddr الخادم بسياق شبكة العميل ليختار الشبكة الفرعية ويرد عبر المرحّل. يبقى وجود نطاق مناسب ومسار عودة شرطين لنجاح العملية.",
    sourceLabel: "RFC 2131 §§3.1, 4.1; RFC 1542 §4.1",
  ),
  NetworkStudyEntry(
    id: "fund-dhcp-dns-options",
    title: "DHCPv4 router and DNS options are independent",
    titleAr: "خيار الموجّه منفصل عن خيار DNS في DHCPv4",
    aliases: [
      "dhcp option 3 versus option 6",
      "which dhcp option router dns",
      "فرق خيار dhcp 3 و6",
      "خيار dhcp للبوابة مقابل dns",
    ],
    english:
        "In DHCPv4, option 3 lists routers and option 6 lists DNS servers. A valid address lease can still advertise an incorrect router or resolver. Check the actual options received as distinct settings, not only the address field.",
    arabic:
        "في DHCPv4 يسرد الخيار 3 الموجّهات ويسرد الخيار 6 خوادم DNS. قد يكون إيجار العنوان صحيحاً مع الإعلان عن موجّه أو محلّل خاطئ. تحقق مما تلقّاه العميل لكل خيار على حدة، لا من حقل العنوان وحده.",
    sourceLabel: "RFC 2132 §§3.5, 3.8",
  ),
];
