import 'network_study_entry.dart';

/// Offline enterprise design scenarios; examples refer to planned or simulated networks.
const networkStudyDesign = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "design-ha-shared-conduit",
    title: "Two backup fibers share one conduit",
    titleAr: "وصلا ألياف احتياطيان في قناة واحدة",
    aliases: [
      "redundant fiber same physical duct",
      "Two backup fibers share one conduit",
      "وصلا ألياف احتياطيان في قناة واحدة",
    ],
    english:
        "Treat both fibers as one failure domain if they enter through the same duct. Mark physical path, building entrance, and aggregation switch separately, then exercise each declared failure on a topology copy.",
    arabic:
        "اعتبر الليفين ضمن نطاق عطل واحد إذا دخلا من القناة نفسها. وثّق المسار المادي ومدخل المبنى ومبدّل التجميع كلّاً على حدة، ثم جرّب أثر كل عطل في نسخة من المخطط.",
    sourceLabel: "Cisco Campus LAN and Wireless LAN Solution Design Guide",
  ),
  NetworkStudyEntry(
    id: "design-ha-shared-ups",
    title: "Dual switches share one upstream UPS",
    titleAr: "مبدّلان احتياطيان على وحدة UPS واحدة",
    aliases: [
      "both distribution switches same ups feed",
      "Dual switches share one upstream UPS",
      "مبدّلان احتياطيان على وحدة UPS واحدة",
    ],
    english:
        "Separate switches protect against one switch failing, but a shared UPS remains a single power failure domain: one outage there can affect both switches. Trace each chassis through its outlet, PDU, UPS and circuit. Have facilities verify that the alternative supply is independent and can support the intended load; test failover only in an authorized maintenance window.",
    arabic:
        "السويتشات المنفصلة بتحميك من عطل سويتش واحد، بس UPS مشترك بيضل نقطة عطل واحدة ممكن تطفي الاثنين. تتبّع كل سويتش من المقبس إلى PDU وUPS والقاطع. خلّي فريق المرافق يتأكد إن التغذية البديلة مستقلة وبتتحمل الحمل، ولا تختبر القطع إلا بوقت صيانة مصرّح فيه.",
    sourceLabel:
        "https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst9400/hardware/install/b_c9400_hig/b_c9400_hig_chapter_01.html",
  ),
  NetworkStudyEntry(
    id: "design-ha-vrrp-wrong-vlan",
    title: "Only one VLAN fails over to the wrong gateway",
    titleAr: "شبكة افتراضية واحدة تتبدّل إلى البوابة الخطأ",
    aliases: [
      "single vlan vrrp wrong virtual router failover",
      "Only one VLAN fails over to the wrong gateway",
      "شبكة افتراضية واحدة تتبدّل إلى البوابة الخطأ",
    ],
    english:
        "Check the virtual gateway IP, VLAN, address family, virtual router identifier, and current active router together. A healthy VRRP instance on another VLAN does not validate the one those clients use.",
    arabic:
        "تحقق معاً من عنوان البوابة الافتراضية والشبكة الافتراضية وعائلة العنوان ومعرّف الموجّه الافتراضي والموجّه النشط. سلامة مثيل VRRP في شبكة أخرى لا تثبت سلامة مثيل هؤلاء العملاء.",
    sourceLabel: "RFC 9568, VRRPv3",
  ),
  NetworkStudyEntry(
    id: "design-ha-vrrp-boundary",
    title: "Virtual gateway survives but the uplink does not",
    titleAr: "البوابة الافتراضية حية لكن الوصلة العليا متوقفة",
    aliases: [
      "vrrp lan still active wan path dead",
      "Virtual gateway survives but the uplink does not",
      "البوابة الافتراضية حية لكن الوصلة العليا متوقفة",
    ],
    english:
        "VRRP on the LAN does not prove the active router still has an upstream route. In the lab, separate gateway-election state from route reachability and verify the platform-specific health-tracking policy before relying on failover.",
    arabic:
        "عمل VRRP على الشبكة المحلية لا يثبت أن الموجّه النشط ما زال يملك مساراً خارجياً. في المختبر افصل حالة انتخاب البوابة عن إمكانية الوصول، وتحقق من سياسة تتبّع الصحة الخاصة بالمنصة قبل الاعتماد على التحويل.",
    sourceLabel: "RFC 9568, VRRPv3",
  ),
  NetworkStudyEntry(
    id: "design-ha-return-to-primary",
    title: "Prefer stable recovery over immediate preemption",
    titleAr: "التعافي المستقر أفضل من العودة الفورية إلى الرئيسي",
    aliases: [
      "ha primary returns then flaps preemption delay",
      "Prefer stable recovery over immediate preemption",
      "التعافي المستقر أفضل من العودة الفورية إلى الرئيسي",
    ],
    english:
        "A recovered primary can be reachable locally before its dependencies settle. Compare behavior with supported hold-down or delayed preemption in a disconnected lab, and define the stable observations required before returning traffic.",
    arabic:
        "قد يصبح الرئيسي قابلاً للوصول محلياً قبل استقرار الأنظمة التي يعتمد عليها. قارن سلوكه في مختبر معزول مع تأخير العودة إذا دعمته المنصة، وحدد المؤشرات المستقرة المطلوبة قبل إعادة الحركة.",
    sourceLabel: "RFC 9568, VRRPv3; platform-specific timers",
  ),
  NetworkStudyEntry(
    id: "design-ha-bfd-detect-vs-restore",
    title: "Fast failure detection is not fast service restoration",
    titleAr: "كشف العطل السريع لا يعني عودة الخدمة بسرعة",
    aliases: [
      "bfd goes down milliseconds app recovery slower",
      "Fast failure detection is not fast service restoration",
      "كشف العطل السريع لا يعني عودة الخدمة بسرعة",
    ],
    english:
        "Log detection time, route installation time, and first successful application response separately. BFD detects loss on a monitored path; it does not itself replace a route, restore NAT state, or prove an application is available.",
    arabic:
        "سجّل أزمنة كشف العطل وتثبيت المسار وأول استجابة ناجحة للتطبيق بصورة منفصلة. يكشف BFD فقدان المسار المراقب؛ لكنه لا يستبدل المسار ولا يستعيد حالة NAT ولا يثبت توفر التطبيق بذاته.",
    sourceLabel: "RFC 5880, BFD; RFC 9355, OSPF BFD strict mode",
  ),
  NetworkStudyEntry(
    id: "design-ha-dns-shared-dependency",
    title: "Two authoritative DNS servers depend on the same platform",
    titleAr: "خادما DNS موثوقان يعتمدان على منصة واحدة",
    aliases: [
      "redundant dns same hypervisor dependency",
      "Two authoritative DNS servers depend on the same platform",
      "خادما DNS موثوقان يعتمدان على منصة واحدة",
    ],
    english:
        "Inventory both authoritative servers, their hypervisors, and how outside resolvers reach them. A second IP on the same failing host leaves the same single point of failure; in the model verify that each server can independently answer for the same zone.",
    arabic:
        "احصر خادمي DNS الموثوقين ومنصات تشغيلهما ومسارات المحلّلات الخارجية إليهما. عنوان ثانٍ على المضيف المعطّل نفسه لا يلغي نقطة الفشل الوحيدة؛ تحقق في النموذج من أن كلاً منهما يستطيع الإجابة بصورة مستقلة عن النطاق نفسه.",
    sourceLabel: "RFC 2182, Selection and Operation of Secondary DNS Servers",
  ),
  NetworkStudyEntry(
    id: "design-ha-dhcp-relay-both-paths",
    title: "Surviving router has no working DHCP relay path",
    titleAr: "الموجّه المتبقي لا يملك مسار DHCP Relay صالحاً",
    aliases: [
      "redundant gateway failover no dhcp relay path",
      "Surviving router has no working DHCP relay path",
      "الموجّه المتبقي لا يملك مسار DHCP Relay صالحاً",
    ],
    english:
        "An existing client lease can hide a relay outage. In an offline lab validate a fresh client from each VLAN after each gateway failure, checking the relay address, server return path, and correct subnet pool independently.",
    arabic:
        "قد يخفي إيجار عميل قائم عطل الترحيل. في مختبر معزول اختبر عميلاً جديداً في كل شبكة افتراضية بعد تعطل كل بوابة، وتحقق من عنوان المرحّل ومسار عودة الخادم ومجموعة العناوين المناسبة بصورة مستقلة.",
    sourceLabel: "RFC 2131, DHCP; RFC 1542, BOOTP relay behavior",
  ),
  NetworkStudyEntry(
    id: "design-ha-stateful-nat-move",
    title: "New sessions work after failover but old ones drop",
    titleAr: "جلسات جديدة تعمل بعد التحويل لكن القديمة تنقطع",
    aliases: [
      "stateful nat failover existing sessions lost",
      "New sessions work after failover but old ones drop",
      "جلسات جديدة تعمل بعد التحويل لكن القديمة تنقطع",
    ],
    english:
        "Routing recovery can move traffic to a different translator without its old mappings. Check whether state is replicated and whether the standby can keep the same usable public address; measure fresh connections and existing sessions separately.",
    arabic:
        "قد ينقل تعافي التوجيه الحركة إلى مترجم لا يملك الارتباطات القديمة. تحقق من تكرار الحالة ومن قدرة الاحتياطي على الاحتفاظ بالعنوان العام نفسه، وقِس الاتصالات الجديدة والجلسات القائمة بشكل منفصل.",
    sourceLabel: "RFC 3022, Traditional IP Network Address Translator",
  ),
  NetworkStudyEntry(
    id: "design-ha-virtual-chassis-split",
    title: "A peer-link outage is not a chassis outage",
    titleAr: "عطل وصلة النظير يختلف عن عطل الجهاز",
    aliases: [
      "mlag peer link fails keepalive split brain plan",
      "A peer-link outage is not a chassis outage",
      "عطل وصلة النظير يختلف عن عطل الجهاز",
    ],
    english:
        "Design separate scenarios for loss of the peer link, loss of the keepalive, loss of both, and loss of one chassis. The standby-port and isolation behavior is platform-specific; distinct physical failure scenarios need distinct expected results.",
    arabic:
        "صمّم سيناريوهات منفصلة لانقطاع وصلة النظير، وانقطاع نبض المتابعة، وانقطاعهما معاً، وتعطل جهاز واحد. سلوك المنافذ الاحتياطية والعزل يعتمد على المنصة؛ ولكل عطل مادي نتيجة متوقعة مختلفة.",
    sourceLabel: "Cisco Nexus vPC Configuration Guide, peer link and keepalive",
  ),
  NetworkStudyEntry(
    id: "design-ha-failover-budget",
    title: "The backup link cannot carry the remaining demand",
    titleAr: "وصلة الاحتياط لا تستوعب الحمل المتبقي",
    aliases: [
      "n minus one uplink capacity residual peak load",
      "The backup link cannot carry the remaining demand",
      "وصلة الاحتياط لا تستوعب الحمل المتبقي",
    ],
    english:
        "An 800 Mb/s critical load does not fit on a surviving 500 Mb/s path. Define a degraded-mode budget with critical service priorities, validate the surviving bottleneck, and do not call the lab design resilient merely because its route stays up.",
    arabic:
        "حمل حرج مقداره 800 ميغابت في الثانية لا يناسب مساراً متبقياً سعته 500. حدّد ميزانية تشغيل متدهور وأولويات الخدمات، وتحقق من أضيق نقطة في المسار المتبقي؛ استمرار المسار وحده لا يثبت المتانة.",
    sourceLabel:
        "Cisco Campus LAN and Wireless LAN Solution Design Guide; RFC 2475, Differentiated Services",
  ),
  NetworkStudyEntry(
    id: "design-isp-different-directions",
    title: "Outbound exit is fixed but inbound keeps changing",
    titleAr: "المسار الصادر ثابت لكن الوارد يتغيّر",
    aliases: [
      "dual isp inbound vs outbound independent goals",
      "Outbound exit is fixed but inbound keeps changing",
      "المسار الصادر ثابت لكن الوارد يتغيّر",
    ],
    english:
        "Treat outbound choice and inbound arrival as separate measurements. A local decision cannot dictate how a remote network selects its route; document what each upstream supports and verify the two directions separately in the emulator.",
    arabic:
        "اعتبر اختيار المسار الصادر ووصول الحركة الواردة قياسين مستقلين. القرار المحلي لا يفرض كيفية اختيار المسار في شبكة بعيدة؛ وثّق ميزات كل مزوّد وتحقق من الاتجاهين في المحاكي بصورة منفصلة.",
    sourceLabel: "RFC 4271, BGP-4 decision process",
  ),
  NetworkStudyEntry(
    id: "design-isp-route-groups",
    title: "Choose full tables, partial routes, or two defaults",
    titleAr:
        "الاختيار بين الجداول الكاملة والمسارات الجزئية وبوابتين افتراضيتين",
    aliases: [
      "dual upstream full table partial routes default only tradeoffs",
      "Choose full tables, partial routes, or two defaults",
      "الاختيار بين الجداول الكاملة والمسارات الجزئية وبوابتين افتراضيتين",
    ],
    english:
        "Use two defaults when policy only needs primary versus backup and memory is tight. A larger route view supports more destination-specific choices but needs forwarding capacity and tests for received route counts, churn, and convergence.",
    arabic:
        "استخدم مسارين افتراضيين عندما يلزم اختيار رئيسي واحتياطي فقط وتكون الذاكرة محدودة. تتيح الجداول الأوسع قرارات أكثر تخصيصاً للوجهات، لكنها تتطلب سعة تحويل واختبارات لعدد المسارات وتغيّرها وزمن التعافي.",
    sourceLabel:
        "RFC 4271, BGP-4; RFC 3222, Forwarding Information Base benchmarking terminology",
  ),
  NetworkStudyEntry(
    id: "design-isp-next-hop-edge-and-core",
    title: "Two exit routers disagree on the preferred border",
    titleAr: "اختلاف موجّهي الخروج على الحافة المفضلة",
    aliases: [
      "dual isp internal clients disagree border choice policy",
      "Two exit routers disagree on the preferred border",
      "اختلاف موجّهي الخروج على الحافة المفضلة",
    ],
    english:
        "Compare accepted paths for one exact prefix on the edge routers and then compare the installed next hop on two internal routers. The disagreement may be deliberate, such as hot-potato egress, or a missing common policy; decide before forcing one exit.",
    arabic:
        "قارن المسارات المقبولة لبادئة محدّدة على موجّهات الحافة، ثم قارن القفزة التالية المثبّتة على موجّهين داخليين. قد يكون الاختلاف مقصوداً مثل اختيار أقرب مخرج، أو ناتجاً عن غياب سياسة موحّدة؛ حدّد ذلك قبل فرض مخرج واحد.",
    sourceLabel: "RFC 4271, BGP-4 decision process",
  ),
  NetworkStudyEntry(
    id: "design-isp-drain-before-maintenance",
    title: "Drain an upstream before the maintenance window",
    titleAr: "إفراغ حركة مزوّد قبل نافذة الصيانة",
    aliases: [
      "bgp graceful shutdown lower preference planned maintenance",
      "Drain an upstream before the maintenance window",
      "إفراغ حركة مزوّد قبل نافذة الصيانة",
    ],
    english:
        "In a disconnected exercise model the lower preference before removing the session, then inspect whether the alternative was actually installed. Graceful shutdown depends on policy and peer support; it cannot be promised to eliminate loss.",
    arabic:
        "في تمرين معزول مثّل خفض الأفضلية قبل إزالة الجلسة، ثم افحص ما إذا تم تثبيت البديل فعلاً. يتوقف الإغلاق التدريجي على السياسة ودعم النظير، ولا يجوز ضمان انعدام الفقد.",
    sourceLabel: "RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "design-isp-no-transit-matrix",
    title: "Two upstreams do not make the enterprise a transit carrier",
    titleAr: "وجود مزوّدين لا يجعل المؤسسة ناقل عبور",
    aliases: [
      "prevent accidental dual isp transit export matrix",
      "Two upstreams do not make the enterprise a transit carrier",
      "وجود مزوّدين لا يجعل المؤسسة ناقل عبور",
    ],
    english:
        "Build a local import/export table listing the enterprise-owned test prefixes allowed out to each upstream. A route learned from upstream A must not appear in the supplied outbound snapshot for B unless intentional transit is documented.",
    arabic:
        "ابنِ جدول استيراد وتصدير محلياً يسرد بادئات الاختبار التي تملكها المؤسسة والمسموح بإرسالها لكل مزوّد. لا ينبغي أن يظهر مسار تعلّمته من المزوّد A في لقطة التصدير إلى B إلا إذا كان العبور مقصوداً وموثّقاً.",
    sourceLabel:
        "RFC 8212, External BGP propagation policy; RFC 7908, Route Leaks",
  ),
  NetworkStudyEntry(
    id: "design-isp-provider-communities",
    title: "The same community number means different things",
    titleAr: "رقم BGP Community نفسه قد يحمل معنيين مختلفين",
    aliases: [
      "bgp provider communities meanings different two isps",
      "The same community number means different things",
      "رقم BGP Community نفسه قد يحمل معنيين مختلفين",
    ],
    english:
        "A provider-specific community is interpreted by that provider's documented policy, not by its numeric resemblance to another provider's tag. Compare each simulated provider's contract and retain an explicit unknown result if the meaning is not documented.",
    arabic:
        "يفسّر المزوّد وسم Community حسب سياسته الموثّقة، لا بناءً على تشابه رقمه مع وسم مزوّد آخر. قارن عقد كل مزوّد في المحاكاة واترك النتيجة غير معروفة إذا لم يكن المعنى موثقاً.",
    sourceLabel: "RFC 1997, BGP Communities Attribute",
  ),
  NetworkStudyEntry(
    id: "design-isp-no-advertise-none",
    title: "A local advertisement snapshot proves only one viewpoint",
    titleAr: "لقطة إعلان محلية تثبت نقطة مراقبة واحدة فقط",
    aliases: [
      "adj rib out does not prove provider accepted prefix",
      "A local advertisement snapshot proves only one viewpoint",
      "لقطة إعلان محلية تثبت نقطة مراقبة واحدة فقط",
    ],
    english:
        "The border router's advertised view shows what its export logic selected. Separate that from the upstream's received/accepted view and a downstream forwarding sample; these answer different questions and may disagree without contradicting one another.",
    arabic:
        "يبين العرض المُعلَن من موجّه الحافة ما اختارته سياسة التصدير. افصل ذلك عن المسارات المستلمة والمقبولة لدى المزوّد وعن عينة التحويل في الجهة الأخرى؛ تلك زوايا مختلفة وقد تختلف من دون تناقض.",
    sourceLabel: "RFC 4271, BGP-4 conceptual RIBs",
  ),
  NetworkStudyEntry(
    id: "design-isp-default-one-family",
    title: "IPv4 backs up successfully but IPv6 has no standby",
    titleAr: "احتياط IPv4 يعمل لكن IPv6 لا يملك بديلاً",
    aliases: [
      "dual isp only ipv4 default backup ipv6 missing",
      "IPv4 backs up successfully but IPv6 has no standby",
      "احتياط IPv4 يعمل لكن IPv6 لا يملك بديلاً",
    ],
    english:
        "Audit the IPv4 and IPv6 routes separately. An IPv4 standby default says nothing about IPv6 policy, reachability, or a valid IPv6 default; demand evidence for both address families in each failure state.",
    arabic:
        "دقّق في مسارات IPv4 وIPv6 كلّاً على حدة. وجود مسار IPv4 افتراضي احتياطي لا يثبت سياسة IPv6 أو إمكانية وصوله أو وجود مساره الافتراضي؛ اطلب أدلة للعائلتين في كل حالة عطل.",
    sourceLabel: "RFC 4760, Multiprotocol Extensions for BGP-4",
  ),
  NetworkStudyEntry(
    id: "design-isp-two-healthy-defaults",
    title: "Stable peer, unstable destination set",
    titleAr: "النظير مستقر لكن مجموعة الوجهات غير مستقرة",
    aliases: [
      "bgp stable session prefixes fluctuate separate metrics",
      "Stable peer, unstable destination set",
      "النظير مستقر لكن مجموعة الوجهات غير مستقرة",
    ],
    english:
        "Do not use BGP session uptime as the convergence metric. Compare timestamped received and installed prefix counts, exact route changes, and synthetic destination results after an event. These isolate policy churn from transport uptime.",
    arabic:
        "لا تستخدم مدة تشغيل جلسة BGP كمقياس للتعافي. قارن عدد البادئات المستلمة والمثبّتة بالتوقيت، وتغيّر المسار المحدّد، ونتائج الوجهات الاصطناعية بعد الحدث. بذلك تفصل تغير السياسة عن استمرار جلسة النقل.",
    sourceLabel: "RFC 4271, BGP-4; RFC 9232, Network Telemetry Framework",
  ),
  NetworkStudyEntry(
    id: "design-isp-renumbering-pi-pa",
    title: "Provider-assigned addressing may not survive provider loss",
    titleAr: "عناوين مزوّد الخدمة قد لا تستمر عند فقده",
    aliases: [
      "provider assigned ipv6 prefix portable dual isp plan",
      "Provider-assigned addressing may not survive provider loss",
      "عناوين مزوّد الخدمة قد لا تستمر عند فقده",
    ],
    english:
        "Confirm contract and routing policy before assuming a prefix from provider A will route through B. Plan independent addressing or deliberate source-prefix routing and renumbering when appropriate; validate both sources in the disconnected model.",
    arabic:
        "تحقق من العقد وسياسة التوجيه قبل افتراض أن بادئة المزوّد A ستعمل عبر B. صمّم عناوين مستقلة أو توجيهاً مدروساً حسب بادئة المصدر وإعادة ترقيم عند الحاجة؛ اختبر المصدرين في النموذج المعزول.",
    sourceLabel:
        "RFC 7381, Enterprise IPv6 Deployment Guidelines; RFC 8678, Enterprise Multihoming using Provider-Assigned IPv6 Addresses",
  ),
  NetworkStudyEntry(
    id: "design-isp-lab-downstream-loss",
    title: "A check at the provider edge misses a downstream outage",
    titleAr: "فحص حافة المزوّد لا يكشف عطلاً بعدها",
    aliases: [
      "dual isp lab upstream heartbeat hides remote dependency failure",
      "A check at the provider edge misses a downstream outage",
      "فحص حافة المزوّد لا يكشف عطلاً بعدها",
    ],
    english:
        "A successful check to the next hop does not prove service beyond it. Use clearly labeled synthetic probes at each logical dependency and define what loss each probe is allowed to trigger rather than relying on one distant target.",
    arabic:
        "نجاح فحص القفزة التالية لا يثبت توفر الخدمة بعدها. استخدم مراقبة اصطناعية واضحة لكل اعتماد منطقي وحدد أي فقد يسمح لكل منها بإطلاق التحويل بدلاً من الاعتماد على هدف بعيد واحد.",
    sourceLabel: "RFC 9232, Network Telemetry Framework",
  ),
  NetworkStudyEntry(
    id: "design-ipv6-first-pilot",
    title: "Choose a pilot with an actual rollback path",
    titleAr: "اختيار مشروع IPv6 تجريبي يمكن التراجع عنه فعلاً",
    aliases: [
      "enterprise ipv6 pilot waves rollback application owner",
      "Choose a pilot with an actual rollback path",
      "اختيار مشروع IPv6 تجريبي يمكن التراجع عنه فعلاً",
    ],
    english:
        "Select one representative segment with a known owner and a parallel IPv4 path. Record address, DNS, gateway, and application acceptance separately before enabling the next wave; this identifies exactly which layer failed in the model.",
    arabic:
        "اختر مقطعاً ممثلاً له مسؤول معروف ومسار IPv4 موازٍ. سجّل قبول العنوان وDNS والبوابة والتطبيق كلّاً على حدة قبل الموجة التالية لتحديد الطبقة التي تعطلت في النموذج بدقة.",
    sourceLabel: "RFC 7381, Enterprise IPv6 Deployment Guidelines",
  ),
  NetworkStudyEntry(
    id: "design-ipv6-aaaa-visibility",
    title: "The application looks healthy because IPv4 wins",
    titleAr: "التطبيق يبدو سليماً لأن IPv4 يفوز بالمحاولة",
    aliases: [
      "happy eyeballs hides broken ipv6 rollout browser fallback",
      "The application looks healthy because IPv4 wins",
      "التطبيق يبدو سليماً لأن IPv4 يفوز بالمحاولة",
    ],
    english:
        "An application may use IPv4 despite receiving AAAA. In a controlled exercise compare IPv6-only and IPv4-only trials, then use dual-stack as a separate user-experience check, not proof that both families work.",
    arabic:
        "قد يستخدم التطبيق IPv4 رغم تلقي سجل AAAA. في تمرين مضبوط قارن اختبار IPv6 فقط باختبار IPv4 فقط، ثم اختبر التشغيل الثنائي كتجربة استخدام منفصلة لا كدليل على عمل العائلتين.",
    sourceLabel: "RFC 8305, Happy Eyeballs v2",
  ),
  NetworkStudyEntry(
    id: "design-ipv6-late-dns-withdraw",
    title: "Why a removed AAAA still attracts some clients",
    titleAr: "لماذا يتصل بعض العملاء بسجل AAAA المحذوف",
    aliases: [
      "withdraw aaaa ipv6 migration stale resolver cache",
      "Why a removed AAAA still attracts some clients",
      "لماذا يتصل بعض العملاء بسجل AAAA المحذوف",
    ],
    english:
        "Resolvers and apps can retain the previous record until its cache lifetime expires. Record the previous TTL and observed answer times, and align any planned withdrawal with when clients actually stop using the old address.",
    arabic:
        "قد يحتفظ المحلّل والتطبيق بالسجل السابق حتى انتهاء مدة تخزينه. سجّل TTL السابق وأوقات الإجابات المرصودة، ونسّق سحب السجل مع الوقت الذي يتوقف فيه العملاء فعلياً عن استخدام العنوان القديم.",
    sourceLabel:
        "RFC 1035, DNS implementation; RFC 7381, Enterprise IPv6 Deployment",
  ),
  NetworkStudyEntry(
    id: "design-ipv6-server-two-sources",
    title: "The new source IPv6 address changes the return path",
    titleAr: "عنوان IPv6 الجديد للمصدر يغيّر طريق العودة",
    aliases: [
      "ipv6 multiple source prefixes choose address return path",
      "The new source IPv6 address changes the return path",
      "عنوان IPv6 الجديد للمصدر يغيّر طريق العودة",
    ],
    english:
        "With old and new prefixes on a host, evaluate which source the application chose for each destination. Compare the chosen address with the source-policy and return route rather than assuming the numerically lowest address wins.",
    arabic:
        "عند وجود بادئتين قديمة وجديدة على المضيف، قيّم عنوان المصدر الذي اختاره التطبيق لكل وجهة. قارنه بسياسة المصدر وطريق العودة ولا تفترض أن أصغر عنوان رقمي هو المختار.",
    sourceLabel:
        "RFC 6724, Default Address Selection; RFC 8678, Enterprise Multihoming",
  ),
  NetworkStudyEntry(
    id: "design-ipv6-dual-site-address-budget",
    title: "Reserve headroom before dividing a /48",
    titleAr: "احجز مساحة نمو قبل تقسيم بادئة /48",
    aliases: [
      "ipv6 address hierarchy reserve fifth site /48 design",
      "Reserve headroom before dividing a /48",
      "احجز مساحة نمو قبل تقسيم بادئة /48",
    ],
    english:
        "A /48 contains 256 /56s or 65,536 /64s. Assign summarizable site blocks, for example a /56 for a small site that needs up to 256 /64s, and leave contiguous expansion space instead of handing out adjacent space casually.",
    arabic:
        "تحتوي /48 على 256 بادئة /56 أو 65536 بادئة /64. خصص كتل مواقع قابلة للتلخيص، مثل /56 لموقع صغير يحتاج حتى 256 شبكة /64، واترك مساحة نمو متجاورة بدلاً من توزيع البادئات المحيطة عشوائياً.",
    sourceLabel: "RFC 6177, IPv6 Address Assignment to End Sites",
  ),
  NetworkStudyEntry(
    id: "design-ipv6-link-p2p-vs-lan",
    title: "Keep /127 transit off the host LAN template",
    titleAr: "لا تستخدم /127 الخاصة بالعبور في قالب شبكة المضيفين",
    aliases: [
      "mix ipv6 /127 router links and slaac /64 lan templates",
      "Keep /127 transit off the host LAN template",
      "لا تستخدم /127 الخاصة بالعبور في قالب شبكة المضيفين",
    ],
    english:
        "Use a /127 only for supported router-to-router point-to-point links, and retain /64 for ordinary SLAAC host LANs. Allocate these out of separately labeled pools so no access VLAN accidentally inherits a transit template.",
    arabic:
        "استخدم /127 فقط على وصلات نقطة إلى نقطة بين موجّهين يدعمانها، وأبقِ /64 لشبكات المضيفين التي تستخدم SLAAC. خصص العناوين من مجموعات معنونة منفصلة حتى لا تتلقى شبكة وصول قالب عبور بالخطأ.",
    sourceLabel:
        "RFC 6164, IPv6 Router-to-Router Links; RFC 7421, IPv6 64-bit Boundary",
  ),
  NetworkStudyEntry(
    id: "design-ipv6-ula-merger-plan",
    title: "Two merging sites each use a local IPv6 prefix",
    titleAr: "موقعان يندمجان ولكل منهما بادئة IPv6 محلية",
    aliases: [
      "ipv6 ula merger collision assumptions plan",
      "Two merging sites each use a local IPv6 prefix",
      "موقعان يندمجان ولكل منهما بادئة IPv6 محلية",
    ],
    english:
        "Inventory the actual ULA prefixes before merging routes. A well-generated local prefix reduces collision risk but does not make it impossible; if overlap exists, renumber one side or maintain separation with explicit service routing.",
    arabic:
        "احصر بادئات ULA الفعلية قبل دمج التوجيه. توليد بادئة محلية بطريقة سليمة يقلل احتمال التعارض لكنه لا يلغيه؛ إذا وجدت تداخلاً فأعد ترقيم أحد الجانبين أو حافظ على الفصل بتوجيه خدمات واضح.",
    sourceLabel: "RFC 4193, Unique Local IPv6 Unicast Addresses",
  ),
  NetworkStudyEntry(
    id: "design-ipv6-prefix-rotation-lan",
    title: "WAN delegated prefix rotates before branch clients update",
    titleAr: "تتغير البادئة المفوّضة للفرع قبل تحديث العملاء",
    aliases: [
      "dhcpv6 pd rotation coordinate lan downstream lifetimes",
      "WAN delegated prefix rotates before branch clients update",
      "تتغير البادئة المفوّضة للفرع قبل تحديث العملاء",
    ],
    english:
        "Observe upstream delegation and downstream advertised lifetimes separately. A new delegated prefix does not mean all hosts stopped using the old one; plan controlled deprecation and ensure the LAN never promises a lifetime longer than its upstream permits.",
    arabic:
        "راقب التفويض في جهة المزوّد والمدد المعلنة للمضيفين بصورة مستقلة. تفويض بادئة جديدة لا يعني توقف الجميع عن استخدام القديمة؛ خفّض صلاحيتها تدريجياً ولا تعد المضيفين بمدة أطول مما يسمح به التفويض.",
    sourceLabel: "RFC 9915, DHCPv6; RFC 9096, LAN-side renumbering",
  ),
  NetworkStudyEntry(
    id: "design-ipv6-parity-app-allowlist",
    title: "IPv4 filtering was reviewed but IPv6 is new",
    titleAr: "تمت مراجعة ترشيح IPv4 لكن IPv6 جديد",
    aliases: [
      "dual stack ipv6 policy parity allowlisted application flows",
      "IPv4 filtering was reviewed but IPv6 is new",
      "تمت مراجعة ترشيح IPv4 لكن IPv6 جديد",
    ],
    english:
        "List required flows by intent, then verify that each family expresses the same business boundaries without blindly copying syntax. Preserve the IPv6 control messages that operation requires and use explicit positive and negative expectations in the offline plan.",
    arabic:
        "اسرد تدفقات العمل المطلوبة، ثم تحقق من أن العائلتين تطبقان الحدود نفسها دون نسخ الصياغة حرفياً. احتفظ برسائل التحكم اللازمة لعمل IPv6، وأضف توقعات واضحة للمرور المسموح والمرفوض في المخطط المعزول.",
    sourceLabel:
        "RFC 7381, Enterprise IPv6 Deployment; RFC 4890, ICMPv6 filtering recommendations",
  ),
  NetworkStudyEntry(
    id: "design-ipv6-observability-separate-families",
    title: "IPv6 failures disappear in combined uptime charts",
    titleAr: "تختفي أعطال IPv6 في الرسوم الموحّدة للتوفّر",
    aliases: [
      "ipv6 telemetry dashboard split per family slo",
      "IPv6 failures disappear in combined uptime charts",
      "تختفي أعطال IPv6 في الرسوم الموحّدة للتوفّر",
    ],
    english:
        "Report separate per-family success rates and sample counts for each service/site, as well as combined user outcomes. Label a missing IPv6 measurement as unknown, not as zero failures or full uptime.",
    arabic:
        "اعرض نسب النجاح وأعداد العينات لكل عائلة عنوان ولكل خدمة وموقع، إلى جانب نتائج المستخدمين الموحّدة. صِف غياب قياس IPv6 بأنه غير معروف، لا بانعدام الأعطال أو التوفر الكامل.",
    sourceLabel:
        "RFC 9232, Network Telemetry Framework; RFC 7381, Enterprise IPv6 Deployment",
  ),
  NetworkStudyEntry(
    id: "design-ipv6-layer2-inventory-before-enabling",
    title: "Old access hardware does not have uniform IPv6 functions",
    titleAr: "عتاد الوصول القديم لا يدعم وظائف IPv6 بشكل موحّد",
    aliases: [
      "ipv6 rollout switch feature matrix access hardware version",
      "Old access hardware does not have uniform IPv6 functions",
      "عتاد الوصول القديم لا يدعم وظائف IPv6 بشكل موحّد",
    ],
    english:
        "Separate endpoint addressing, routing, and access control capability by actual hardware and software version. A switch that forwards IPv6 frames might not support the management visibility or safeguards of a newer platform; record that limitation before approving the wave.",
    arabic:
        "افصل دعم عنونة المضيف والتوجيه وضبط الوصول حسب العتاد وإصدار البرمجيات الفعليين. تمرير المبدّل لإطارات IPv6 لا يثبت امتلاكه أدوات الرصد أو الحماية الموجودة في منصة أحدث؛ وثّق الحد قبل اعتماد الموجة.",
    sourceLabel: "RFC 7381, Enterprise IPv6 Deployment Guidelines",
  ),
  NetworkStudyEntry(
    id: "design-seg-building-vs-function",
    title: "Separate by business function or by building",
    titleAr: "الفصل حسب الوظيفة أو حسب المبنى",
    aliases: [
      "vlan design building versus function worksheet",
      "Separate by business function or by building",
      "الفصل حسب الوظيفة أو حسب المبنى",
    ],
    english:
        "Determine which fault domain and access rules must be independent before assigning VLANs. Building-local access domains can simplify failure isolation, while shared functions can keep the same routing policy without stretching a Layer-2 VLAN across buildings.",
    arabic:
        "حدّد أولاً أين يلزم فصل نطاق العطل وقواعد الوصول قبل توزيع الشبكات الافتراضية. النطاق المحلي لكل مبنى يسهّل عزل الأعطال، ويمكن للوظائف المشتركة استعمال سياسة توجيه واحدة دون مدّ نطاق الطبقة الثانية بين المباني.",
    sourceLabel: "Cisco Campus LAN and Wireless LAN Solution Design Guide",
  ),
  NetworkStudyEntry(
    id: "design-seg-same-vlan-number-different-site",
    title: "Reused VLAN 20 does not imply one segment",
    titleAr: "إعادة استخدام VLAN 20 لا تعني أنها شبكة واحدة",
    aliases: [
      "same vlan id separate local site segments not stretched",
      "Reused VLAN 20 does not imply one segment",
      "إعادة استخدام VLAN 20 لا تعني أنها شبكة واحدة",
    ],
    english:
        "A VLAN identifier is local to the bridges that carry it. Two isolated sites can reuse 20 without sharing broadcasts, but the inventory must distinguish site and routing domain so a later connection does not merge them accidentally.",
    arabic:
        "رقم VLAN محلي للمبدّلات التي تمررها. يمكن لموقعين معزولين استعمال الرقم 20 بلا بث مشترك، لكن الجرد يجب أن يميز الموقع ونطاق التوجيه كي لا يدمجهما اتصال لاحق بالخطأ.",
    sourceLabel: "IEEE 802.1Q, Bridges and Bridged Networks",
  ),
  NetworkStudyEntry(
    id: "design-seg-guest-service-matrix",
    title: "Guest Wi-Fi needs Internet, not staff services",
    titleAr: "الضيوف يحتاجون الإنترنت لا خدمات الموظفين",
    aliases: [
      "guest staff routing separation required services matrix",
      "Guest Wi-Fi needs Internet, not staff services",
      "الضيوف يحتاجون الإنترنت لا خدمات الموظفين",
    ],
    english:
        "List required gateway, DNS and Internet-facing flows and explicitly exclude staff file, management and printer destinations. Verify a permitted guest service and an intentionally forbidden internal service in the offline model; a separate SSID alone does not prove isolation.",
    arabic:
        "اسرد تدفقات البوابة وDNS والإنترنت المطلوبة واستبعد بوضوح خوادم ملفات الموظفين والإدارة والطابعات. تحقق في نموذج معزول من خدمة ضيوف مسموحة وخدمة داخلية ممنوعة؛ اسم شبكة لاسلكية مستقل لا يثبت العزل.",
    sourceLabel:
        "Cisco Campus LAN and Wireless LAN Solution Design Guide, guest access",
  ),
  NetworkStudyEntry(
    id: "design-seg-iot-shared-dns-ntp",
    title: "IoT requires a small set of shared services",
    titleAr: "أجهزة إنترنت الأشياء تحتاج خدمات مشتركة محدودة",
    aliases: [
      "iot shared dns ntp narrow rules device segment",
      "IoT requires a small set of shared services",
      "أجهزة إنترنت الأشياء تحتاج خدمات مشتركة محدودة",
    ],
    english:
        "Write the few justified exceptions, such as named resolvers, time service and a controller, before allowing broader connectivity. Test required service reachability and prohibited peer or management paths separately in the plan.",
    arabic:
        "اكتب الاستثناءات المبررة أولاً، مثل محلّلات محددة وخدمة الوقت ووحدة التحكم، قبل السماح باتصال أوسع. اختبر الخدمات اللازمة ومسارات الإدارة أو الاتصال بين الأجهزة الممنوعة بصورة منفصلة.",
    sourceLabel: "RFC 8520, Manufacturer Usage Description Specification",
  ),
  NetworkStudyEntry(
    id: "design-seg-admin-oob-dependency",
    title: "Management should survive a user-plane outage",
    titleAr: "ينبغي أن تبقى الإدارة متاحة عند عطل شبكة المستخدمين",
    aliases: [
      "out of band management separate recovery dependencies",
      "Management should survive a user-plane outage",
      "ينبغي أن تبقى الإدارة متاحة عند عطل شبكة المستخدمين",
    ],
    english:
        "Map what the management workstation needs to reach a console or management interface during a user-plane failure. A different VLAN on the same failed switch or uplink is an in-band separation, not independent out-of-band access.",
    arabic:
        "حدّد ما تحتاجه محطة الإدارة للوصول إلى منفذ الإدارة أو وحدة التحكم عند تعطل شبكة المستخدمين. شبكة افتراضية مختلفة على المبدّل أو الوصلة المعطّلة نفسها فصل داخلي وليست إدارة مستقلة خارج المسار.",
    sourceLabel:
        "Cisco Nexus System Management Configuration Guide, management interfaces",
  ),
  NetworkStudyEntry(
    id: "design-seg-vrf-overlap-depot",
    title: "Two VRFs can reuse a prefix but shared services need care",
    titleAr: "يمكن تكرار البادئة في VRF مختلفتين مع الحذر من الخدمات المشتركة",
    aliases: [
      "overlapping vrfs shared dns service return ambiguity",
      "Two VRFs can reuse a prefix but shared services need care",
      "يمكن تكرار البادئة في VRF مختلفتين مع الحذر من الخدمات المشتركة",
    ],
    english:
        "Overlap is workable while forwarding tables are separate. A shared service must still distinguish both return paths, for example with carefully designed per-domain interfaces or translation; a simple route import can make an identical prefix ambiguous.",
    arabic:
        "يمكن التعامل مع التداخل عندما تبقى جداول التوجيه منفصلة. لكن على الخدمة المشتركة تمييز طريقي العودة، مثلاً عبر واجهات خاصة بكل نطاق أو الترجمة؛ استيراد المسار وحده قد يجعل البادئة المتطابقة مبهمة.",
    sourceLabel: "RFC 4364, BGP/MPLS IP VPNs, distinct forwarding tables",
  ),
  NetworkStudyEntry(
    id: "design-seg-unplanned-crossings",
    title: "An inter-segment exception needs a testable purpose",
    titleAr: "يحتاج الاستثناء بين المقاطع إلى غرض قابل للاختبار",
    aliases: [
      "inter vlan exception approval owner source destination return",
      "An inter-segment exception needs a testable purpose",
      "يحتاج الاستثناء بين المقاطع إلى غرض قابل للاختبار",
    ],
    english:
        "Before adding an exception to a lab design, write its owner, source subnet, destination service, protocol and when it should be removed. Define one adjacent flow that must still fail so success is not mistaken for a broader bypass.",
    arabic:
        "قبل إضافة استثناء في المخطط اكتب المسؤول وشبكة المصدر وخدمة الوجهة والبروتوكول وموعد الإزالة. حدّد أيضاً تدفقاً قريباً يجب أن يبقى ممنوعاً حتى لا يُساء تفسير النجاح على أنه سماح أوسع.",
    sourceLabel:
        "NIST SP 800-41 Rev. 1, Guidelines on Firewalls and Firewall Policy",
  ),
  NetworkStudyEntry(
    id: "design-seg-subnet-host-growth",
    title: "A 60-endpoint subnet has little growth room",
    titleAr: "شبكة تضم 60 طرفية تكاد تنفد من العناوين",
    aliases: [
      "sixty endpoints /26 growth gateway printers reserve planning",
      "A 60-endpoint subnet has little growth room",
      "شبكة تضم 60 طرفية تكاد تنفد من العناوين",
    ],
    english:
        "A conventional IPv4 /26 has 62 usable host addresses. Subtract gateway and infrastructure reservations before comparing demand; sixty endpoints plus two reserved devices already consumes all 62. Choose a larger boundary if growth is expected.",
    arabic:
        "توفر /26 التقليدية في IPv4 اثنين وستين عنوان مضيف صالحاً. اطرح عناوين البوابة والبنية التحتية قبل مقارنة الطلب؛ ستّون طرفية مع جهازين محجوزين تستهلك كامل السعة. اختر كتلة أوسع إذا كان النمو متوقعاً.",
    sourceLabel: "RFC 4632, Classless Inter-domain Routing",
  ),
  NetworkStudyEntry(
    id: "design-seg-consecutive-site-summary",
    title: "Leave contiguous growth space for branch summaries",
    titleAr: "ترك مساحة نمو متجاورة لتلخيص مسارات الفروع",
    aliases: [
      "site summary contiguous reserved future branch block",
      "Leave contiguous growth space for branch summaries",
      "ترك مساحة نمو متجاورة لتلخيص مسارات الفروع",
    ],
    english:
        "Allocate a branch a summarizable region before slicing subnets into departments. For example, reserve 198.51.100.0/25 for one modeled branch and keep vacant subnets inside it assigned to that branch, so later growth does not require scattered summaries.",
    arabic:
        "خصص للفرع نطاقاً قابلاً للتلخيص قبل تقسيمه بين الأقسام. مثلاً احجز 198.51.100.0/25 لفرع في النموذج وأبقِ الشبكات الفارغة ضمنه مخصّصة له حتى لا يتطلب نموه تلخيصات متناثرة.",
    sourceLabel:
        "RFC 4632, CIDR strategy; RFC 5737, IPv4 Documentation Address Blocks",
  ),
  NetworkStudyEntry(
    id: "design-seg-overlap-project-merger",
    title: "Two acquired sites reuse the same private /24",
    titleAr: "موقعان مدمجان يستعملان شبكة خاصة /24 نفسها",
    aliases: [
      "merger two sites overlapping same ipv4 private subnet plan",
      "Two acquired sites reuse the same private /24",
      "موقعان مدمجان يستعملان شبكة خاصة /24 نفسها",
    ],
    english:
        "List endpoints that must communicate across the merger and identify which side can renumber with least disruption. Until renumbering, keep routing domains distinct and model explicit translations only for agreed services instead of joining both broadcast domains.",
    arabic:
        "اسرد الطرفيات التي يجب أن تتواصل وحدد الجانب الأسهل في إعادة الترقيم بأقل تعطيل. حتى ذلك الوقت افصل نطاقات التوجيه ومثّل ترجمة صريحة للخدمات المتفق عليها فقط، بدلاً من دمج نطاقي البث.",
    sourceLabel:
        "RFC 1918, Address Allocation for Private Internets; RFC 4364, distinct forwarding tables",
  ),
  NetworkStudyEntry(
    id: "design-seg-change-number-without-change-subnet",
    title: "Changing a VLAN number is not automatically renumbering",
    titleAr: "تغيير رقم VLAN لا يعني بالضرورة إعادة ترقيم العناوين",
    aliases: [
      "vlan id renaming same subnet move cutover layers",
      "Changing a VLAN number is not automatically renumbering",
      "تغيير رقم VLAN لا يعني بالضرورة إعادة ترقيم العناوين",
    ],
    english:
        "If an isolated segment changes tag but keeps its subnet, the transition still needs aligned access port, trunk, and gateway mappings. Audit the cutover at Layer 2 and Layer 3 separately and avoid temporarily bridging both tag domains unless planned.",
    arabic:
        "إذا غيّر مقطع معزول وسمه وأبقى الشبكة الفرعية نفسها، فلا يزال الانتقال يتطلب تنسيق منافذ الوصول والجذوع والبوابة. دقّق في الطبقتين الثانية والثالثة منفصلتين ولا تربط الوسمين مؤقتاً إلا إذا كان ذلك مخططاً.",
    sourceLabel: "IEEE 802.1Q, Bridges and Bridged Networks",
  ),
];
