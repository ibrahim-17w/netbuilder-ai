import 'network_study_entry.dart';

/// Offline routing and switching design diagnostics, in English and Arabic.
const List<NetworkStudyEntry> networkStudyRouting = [
  NetworkStudyEntry(
    id: "rib-fib-gap",
    title: "Route installed but packets still fail",
    titleAr: "المسار موجود لكن الحزم لا تصل",
    aliases: [
      "route in routing table but no forwarding",
      "rib entry but fib failure",
      "المسار موجود والحزم لا تصل",
    ],
    english:
        "An installed route selects a next hop, not a successful delivery. Compare the forwarding entry, outgoing interface and ARP or IPv6 neighbor state. Then check the return route independently; an empty neighbor entry and a missing return route fail at different steps.",
    arabic:
        "وجود المسار يحدد القفزة التالية ولا يثبت وصول الحزمة. قارن جدول التمرير وواجهة الخروج وحالة ARP أو الجار في IPv6، ثم تحقق من مسار العودة بشكل مستقل. عدم حل الجار يختلف عن غياب مسار العودة.",
    sourceLabel: "Cisco IOS XE forwarding documentation",
  ),
  NetworkStudyEntry(
    id: "floating-route-not-failover",
    title: "A floating route stays idle after a remote failure",
    titleAr: "المسار الاحتياطي لا يعمل عند عطل بعيد",
    aliases: [
      "floating static route does not fail over",
      "remote link failed primary route still installed",
      "تعطل رابط بعيد والمسار الاحتياطي لم يعمل",
    ],
    english:
        "The backup wins only after the preferred route is no longer eligible. An Ethernet interface can stay up after a remote failure, and a recursive next hop may still resolve. In an offline lab, compare next-hop resolution before and after the modeled failure instead of assuming carrier-down.",
    arabic:
        "المسار الاحتياطي لا يُختار طالما المسار المفضّل صالح. قد تبقى واجهة Ethernet فعّالة بعد عطل بعيد، وقد تبقى القفزة التالية قابلة للحل بشكل تكراري. في المختبر قارن حل القفزة قبل العطل وبعده ولا تفترض سقوط الرابط.",
    sourceLabel: "Cisco IOS XE IP Routing Protocol-Independent Features",
  ),
  NetworkStudyEntry(
    id: "aggregate-hole-discard",
    title: "An aggregate announces networks that do not exist",
    titleAr: "إعلان تجميعي يشمل شبكات غير موجودة",
    aliases: [
      "aggregate route advertises missing subnets",
      "null route inside advertised aggregate",
      "مسار تجميعي يعلن شبكات غير موجودة",
    ],
    english:
        "Summarization can attract packets for uncovered addresses. An aggregate discard route prevents those unmatched packets from falling back toward a default route, while more-specific installed routes still win. Verify the component prefixes, not just the summary, before calling the design reachable.",
    arabic:
        "قد يجذب التلخيص حزمًا لعناوين لا تغطيها مسارات فعلية. يمنع مسار الإسقاط الخاص بالتجميع ارتداد هذه الحزم إلى المسار الافتراضي، وتبقى المسارات الأكثر تخصيصًا أولى. افحص الشبكات المكوّنة للتجميع قبل اعتبارها قابلة للوصول.",
    sourceLabel: "RFC 4632 §5.1",
  ),
  NetworkStudyEntry(
    id: "static-self-recursion",
    title: "A static next hop resolves through the destination itself",
    titleAr: "القفزة التالية تعتمد على مسار الوجهة نفسه",
    aliases: [
      "static route self recursion",
      "next hop recursive loop in static routes",
      "حل تكراري يعود للمسار نفسه",
    ],
    english:
        "Follow the next-hop lookups until an eligible connected interface is reached. If the lookup comes back to the same route, the dependency is circular and the route cannot provide forwarding. Check the next hop against independently reachable prefixes in the plan.",
    arabic:
        "تتبّع عمليات البحث عن القفزة التالية حتى تصل إلى واجهة متصلة وصالحة. إذا عادت إلى المسار نفسه، فالتبعية دائرية ولا تصلح للتمرير. تحقق من أن القفزة التالية تقع ضمن شبكة يمكن الوصول إليها بشكل مستقل.",
    sourceLabel: "Cisco IOS XR Implementing Static Routes",
  ),
  NetworkStudyEntry(
    id: "asymmetric-return-diagnostic",
    title: "The forward route exists but only the return path fails",
    titleAr: "المسار الأمامي يعمل بينما يفشل مسار العودة",
    aliases: [
      "asymmetric return path ping replies missing",
      "forward path works return path fails",
      "مسار العودة غير متماثل وفشل الرد",
    ],
    english:
        "Treat a ping as request plus reply. Trace the reply from the destination toward the exact source address, and consider any modeled stateful policy separately. Asymmetry by itself is valid routing; failure needs an observable missing route, rejected policy, or unresolved next hop.",
    arabic:
        "اختبار ping يحتاج طلبًا وردًا. تتبّع الرد من الوجهة نحو عنوان المصدر الفعلي، وافحص أي سياسة تحفظ حالة الاتصال بشكل مستقل. عدم التماثل ليس خطأ بحد ذاته؛ ابحث عن مسار غائب أو سياسة تمنع الرد أو قفزة تالية غير قابلة للحل.",
    sourceLabel: "Cisco IOS XE IP forwarding",
  ),
  NetworkStudyEntry(
    id: "ecmp-flow-imbalance",
    title: "Equal-cost paths do not split one flow evenly",
    titleAr: "المسارات متساوية الكلفة لا تقسم اتصالًا واحدًا بالتساوي",
    aliases: [
      "ecmp one flow uses only one path",
      "equal cost path uneven utilization",
      "مساران متساويان لكن اتصال واحد يستخدم مسارا واحدا",
    ],
    english:
        "Many forwarding engines select an ECMP member using a flow hash. A single long flow can stay on one path; equal metrics do not guarantee equal byte counts. Compare several independent modeled flows and verify that all expected next hops are actually installed.",
    arabic:
        "تختار محركات تمرير كثيرة أحد المسارات المتساوية باستخدام تجزئة تعتمد على التدفق. قد يبقى تدفق طويل واحد على مسار واحد، وتساوي الكلفة لا يعني تساوي الأحجام. قارن تدفقات مستقلة وتحقق من وجود القفزات المتوقعة في جدول التمرير.",
    sourceLabel: "Cisco IOS XE CEF Load Balancing",
  ),
  NetworkStudyEntry(
    id: "ospf-two-way-expected",
    title: "OSPF 2-Way can be normal on a broadcast LAN",
    titleAr: "حالة OSPF ‏2-Way قد تكون طبيعية",
    aliases: [
      "ospf 2 way between drothers normal",
      "2-way not full on broadcast ospf",
      "لماذا ospf حالة 2-way بين راوترين",
    ],
    english:
        "On a broadcast segment, two DROthers normally stop at 2-Way with each other while forming full adjacencies with the DR and BDR. Check the roles and network type first; do not change timers merely to force every neighbor pair to Full.",
    arabic:
        "على شبكة بث، قد يبقى الجاران غير المنتخبين عند 2-Way فيما يصلان إلى Full مع DR وBDR. افحص أدوار الجيران ونوع الشبكة أولًا، ولا تغيّر المؤقتات لمجرد جعل كل زوج يصل إلى Full.",
    sourceLabel: "RFC 2328 §§7.5, 10.4",
  ),
  NetworkStudyEntry(
    id: "ospf-no-dr-all-zero",
    title: "All OSPF priorities are zero and no DR appears",
    titleAr: "كل أولويات OSPF صفر ولا يوجد DR",
    aliases: [
      "no ospf dr all priorities zero",
      "ospf broadcast no eligible designated router",
      "لا يوجد در وكل الاولويات صفر ospf",
    ],
    english:
        "Priority zero makes a router ineligible to become DR or BDR. If every router on a broadcast segment is ineligible, there is no elected DR/BDR to anchor full adjacencies. Verify that the segment is really modeled as broadcast before selecting an eligible router.",
    arabic:
        "الأولوية صفر تمنع انتخاب الموجّه كـ DR أو BDR. عندما تكون كل الموجّهات على شبكة البث غير مؤهلة، لا يوجد موجّه منتخب لبناء التجاور الكامل. تحقق أولًا أن الشبكة مصممة فعلًا كنمط بث.",
    sourceLabel: "RFC 2328 §9.4",
  ),
  NetworkStudyEntry(
    id: "ospf-nonpreempt-dr",
    title: "A higher-priority OSPF router does not take over as DR",
    titleAr: "الأولوية الأعلى لا تزيح DR الحالي في OSPF",
    aliases: [
      "ospf higher priority router does not become dr",
      "ospf dr election not preemptive",
      "الأولوية أعلى لكن لم ينتخب موجها معينا ospf",
    ],
    english:
        "A router joining a settled broadcast segment does not normally preempt the current DR merely because it has higher priority. The result reflects the existing election state. Validate the expected winner in a fresh offline election rather than turning healthy links off just to retest.",
    arabic:
        "انضمام موجّه ذي أولوية أعلى إلى شبكة بث مستقرة لا يزيح عادةً DR الحالي لمجرد الأولوية. النتيجة تتأثر بحالة الانتخاب القائمة. اختبر الفائز المتوقع بانتخاب جديد في المختبر بدل تعطيل روابط سليمة.",
    sourceLabel: "RFC 2328 §9.4",
  ),
  NetworkStudyEntry(
    id: "ospf-unidirectional-cost",
    title: "OSPF forward and return costs can differ",
    titleAr: "كلفة OSPF قد تختلف في الاتجاهين",
    aliases: [
      "ospf interface cost one direction only",
      "different ospf forward return path costs",
      "كلفة ospf مختلفة ذهابا وإيابا",
    ],
    english:
        "OSPF link costs are directional: each router advertises its own cost to use a link. An identical diagram does not imply symmetric shortest paths. Read the advertised cost on both ends and compare the complete accumulated paths.",
    arabic:
        "كلفة رابط OSPF اتجاهية؛ كل موجّه يعلن كلفته لاستخدام الرابط. الرسم نفسه لا يضمن تماثل أقصر المسارات. اقرأ الكلفة المعلنة عند الطرفين وقارن مجموع الكلفة على المسارين.",
    sourceLabel: "RFC 2328 §§2, 16.1",
  ),
  NetworkStudyEntry(
    id: "ospf-passive-advertised",
    title: "A passive OSPF interface still advertises its subnet",
    titleAr: "واجهة OSPF الصامتة قد تظل تعلن شبكتها",
    aliases: [
      "passive ospf interface advertises network but no neighbor",
      "ospf passive connected route still advertised",
      "واجهة ospf صامتة تعلن الشبكة دون جار",
    ],
    english:
        "On Cisco IOS XE, making an OSPF interface passive suppresses OSPF neighbor formation on that interface. A subnet enabled for OSPF can still be advertised as a stub network. That suits a host-facing subnet but not a link that is supposed to form a routing adjacency.",
    arabic:
        "في Cisco IOS XE، وضع واجهة OSPF في النمط الصامت يمنع تشكيل الجيران عليها. إذا كانت شبكتها مفعّلة في OSPF فقد تبقى مُعلنة كشبكة طرفية. يناسب ذلك شبكة المضيفين، لا الرابط الذي يُفترض أن يُشكّل تجاورًا توجيهيًا.",
    sourceLabel: "Cisco IOS XE Default Passive Interface",
  ),
  NetworkStudyEntry(
    id: "ospf-area-range-hole",
    title: "An OSPF area summary hides a missing component prefix",
    titleAr: "تلخيص منطقة OSPF يخفي غياب شبكة فرعية",
    aliases: [
      "ospf abr area summary missing specific prefix",
      "ospf routing inter area range disappears only last prefix",
      "ملخص منطقة ospf يخفي شبكة فرعية مفقودة",
    ],
    english:
        "An ABR can continue advertising a configured active area range while only some component networks remain reachable. A remote router that sees the summary cannot infer that every subnet behind it exists. Compare the source area's component routes with the inter-area summary.",
    arabic:
        "قد يستمر موجّه حدود المناطق في إعلان نطاق تجميعي مفعّل رغم بقاء بعض الشبكات فقط قابلة للوصول. لا يستطيع الموجّه البعيد استنتاج وجود كل شبكة من الملخص وحده. قارن مسارات المنطقة الأصلية مع الإعلان بين المناطق.",
    sourceLabel: "RFC 2328 §§3.5, 12.4.3",
  ),
  NetworkStudyEntry(
    id: "ospf-nssa-translation",
    title: "An NSSA external route is Type 7 locally and Type 5 outside",
    titleAr: "مسار NSSA الخارجي نوع 7 داخليًا ونوع 5 خارجيًا",
    aliases: [
      "nssa type 7 route not type 5 inside",
      "why nssa ab r translates type 7",
      "لماذا ospf nssa نوع سبعة يتحول لخمسة",
    ],
    english:
        "An NSSA can carry local external advertisements as Type 7 LSAs. An eligible translating ABR may re-advertise a suitable Type 7 as Type 5 outside the NSSA. Compare both sides and the translation eligibility before treating different LSA types as a missing route.",
    arabic:
        "تستطيع منطقة NSSA حمل الإعلانات الخارجية المحلية كإعلانات نوع 7. وقد يعيد موجّه حدود مؤهل إعلان إعلان مناسب كنوع 5 خارجها. قارن الجانبين وشروط الترجمة قبل اعتبار اختلاف النوع مشكلة فقدان مسار.",
    sourceLabel: "RFC 3101 §§2, 3",
  ),
  NetworkStudyEntry(
    id: "ospf-v3-link-local",
    title: "OSPFv3 neighbors can use link-local addresses",
    titleAr: "جيران OSPFv3 يمكن أن يستخدموا عناوين محلية للرابط",
    aliases: [
      "ospfv3 neighbor is link local expected",
      "ospf v3 adjacency no global ipv6 subnet",
      "جار ospfv3 عنوان محلي للرابط",
    ],
    english:
        "On ordinary OSPFv3 links, routers use IPv6 link-local addresses for neighbor exchanges. A link-local neighbor is not evidence of missing global prefixes in routing. Verify interface and area association, then verify separately that the desired IPv6 prefixes appear in the model.",
    arabic:
        "في روابط OSPFv3 العادية تستخدم الموجّهات عناوين IPv6 المحلية للرابط لتبادل رسائل التجاور. ظهور عنوان محلي لا يعني فقدان الشبكات العامة في التوجيه. تحقق من الواجهة والمنطقة أولًا، ثم من ظهور الشبكات المطلوبة في النموذج.",
    sourceLabel: "RFC 5340 §§2.1, 2.5",
  ),
  NetworkStudyEntry(
    id: "ipv6-next-hop-zone",
    title: "An IPv6 link-local next hop needs the correct interface",
    titleAr: "القفزة التالية المحلية في IPv6 تحتاج الواجهة الصحيحة",
    aliases: [
      "ipv6 static link local next hop specify outgoing interface",
      "same fe80 address on two links",
      "عنوان fe80 للقفزة التالية يحتاج الواجهة",
    ],
    english:
        "A link-local address is meaningful only on its own link. The same textual address can exist on two different links, so a route using one needs an outgoing-interface context. Verify the intended neighbor on that interface rather than routing solely by the address string.",
    arabic:
        "العنوان المحلي للرابط صالح ضمن رابطه فقط. وقد يظهر النص نفسه على رابطين مختلفين؛ لذا يحتاج المسار الذي يستخدمه إلى سياق واجهة الخروج. تحقق من الجار المقصود على تلك الواجهة بدل الاعتماد على نص العنوان وحده.",
    sourceLabel: "RFC 4007 §6; RFC 4861 §5.2",
  ),
  NetworkStudyEntry(
    id: "bgp-established-no-prefix",
    title: "Established BGP does not prove route acceptance",
    titleAr: "جلسة BGP مستقرة لا تثبت قبول الشبكات",
    aliases: [
      "bgp established zero accepted routes",
      "bgp established but no prefixes in table",
      "جلسة bgp تعمل لكن لا تستقبل مسارات",
    ],
    english:
        "Separate the session, advertised address family, accepted prefixes and installed routes. A working BGP session can carry no useful prefixes because the family or policy differs. If a prefix is accepted but not installed, inspect next-hop reachability and the local selection criteria instead.",
    arabic:
        "افصل بين حالة الجلسة وعائلة العناوين والإعلانات المقبولة والمسارات المثبّتة. قد تعمل جلسة BGP بلا شبكات مفيدة بسبب اختلاف العائلة أو السياسة. إذا قُبل الإعلان ولم يُثبّت، افحص قابلية الوصول للقفزة التالية وقواعد الاختيار المحلية.",
    sourceLabel: "RFC 4271 §§8, 9; RFC 4760",
  ),
  NetworkStudyEntry(
    id: "bgp-localpref-med-scope",
    title: "Local Preference and MED point in different directions",
    titleAr: "‏Local Preference وMED يؤثران في اتجاهين مختلفين",
    aliases: [
      "local preference internal exit med neighbor inbound preference",
      "bgp localpref med different direction",
      "الفرق في الاتجاه بين local preference و med",
    ],
    english:
        "Local Preference expresses your AS’s preferred exit and is carried to iBGP peers. MED suggests which entry the neighboring AS might prefer, subject to its policy; normal comparison is limited to comparable neighboring-AS paths. Neither proves that a remote AS will follow your plan.",
    arabic:
        "تعبّر Local Preference عن المخرج المفضّل داخل نظامك المستقل وتُعلن لأقران iBGP. يقترح MED مدخلًا للنظام المجاور بحسب سياسته، والمقارنة المعتادة تخص المسارات المتقابلة من النظام المجاور نفسه. أيّ منهما لا يضمن أن يلتزم الجار بتصميمك.",
    sourceLabel: "RFC 4271 §§5.1.4–5.1.5, 9.1.2",
  ),
  NetworkStudyEntry(
    id: "bgp-conditional-ibgp-next-hop",
    title: "An iBGP-advertised route has an unreachable external next hop",
    titleAr: "مسار معلن عبر iBGP له قفزة خارجية لا يمكن الوصول إليها",
    aliases: [
      "ibgp next hop external unreachable in internal router",
      "ibgp route received not installed next hop",
      "مسار ibgp معلن لكن القفزة التالية الخارجية غير قابلة للوصول",
    ],
    english:
        "An iBGP speaker commonly preserves the advertised next hop when it passes a route internally. Interior routers still need an independent route to that next-hop address, or a deliberate design change that makes the border a reachable next hop. Check both, rather than assuming the iBGP session is the forwarding path.",
    arabic:
        "غالبًا يحتفظ موجّه iBGP بالقفزة التالية عند إعلان المسار داخليًا. ما زالت الموجّهات الداخلية تحتاج مسارًا مستقلًا إليها، أو تصميمًا يجعل موجّه الحدود نفسه قفزة قابلة للوصول. جلسة iBGP ليست دليلًا على مسار تمرير الحزمة.",
    sourceLabel: "RFC 4271 §§5.1.3, 9.1.2",
  ),
  NetworkStudyEntry(
    id: "vlan-svi-autostate-path",
    title: "An enabled SVI remains down without a forwarding path",
    titleAr: "واجهة SVI مفعّلة لكن بروتوكول الخط متوقف",
    aliases: [
      "svi line protocol down vlan active no forwarding ports",
      "catalyst svi autostate line down",
      "واجهة svi لا تعمل رغم تفعيل vlan",
    ],
    english:
        "On Catalyst platforms using SVI autostate, an administratively enabled SVI may still be down unless its active VLAN has an eligible forwarding Layer 2 port. Verify VLAN creation, allowed trunk membership and STP forwarding state; exact autostate behavior can depend on platform configuration.",
    arabic:
        "على محوّلات Catalyst التي تستخدم autostate قد تبقى SVI متوقفة رغم تفعيلها إداريًا إذا لم يوجد منفذ طبقة ثانية مؤهل يمرّر VLAN. تحقق من وجود VLAN والسماح بها على الوصلة وحالة STP؛ التفاصيل تختلف بحسب المنصة والإعداد.",
    sourceLabel: "Cisco Catalyst SVI autostate documentation",
  ),
  NetworkStudyEntry(
    id: "vlan-one-path-only",
    title: "Only one VLAN fails over an otherwise working trunk",
    titleAr: "شبكة VLAN واحدة تفشل على وصلة trunk تعمل للبقية",
    aliases: [
      "one vlan fails trunk others work allowed list",
      "vlan works on one switch but disappears across uplink",
      "شبكة vlan واحدة لا تعبر الترنك",
    ],
    english:
        "A trunk interface being up does not prove every VLAN is forwarded. Compare the affected VLAN on each hop: configured, allowed, active, and forwarding for that VLAN. Then verify access port membership and avoid changing unrelated VLANs.",
    arabic:
        "عمل واجهة trunk لا يثبت مرور كل VLAN. تتبّع VLAN المتأثرة على كل وصلة: هل هي موجودة ومسموح بها ونشطة وفي حالة تمرير؟ ثم تحقق من عضوية منفذ الوصول دون تغيير الشبكات غير المتأثرة.",
    sourceLabel: "Cisco Catalyst Layer 2 trunk guide",
  ),
  NetworkStudyEntry(
    id: "lag-member-speed-single-flow",
    title: "One flow does not add up all EtherChannel member speeds",
    titleAr: "اتصال واحد لا يجمع سرعات كل أعضاء EtherChannel",
    aliases: [
      "etherchannel 2 links one stream half bandwidth",
      "lacp single flow one member bandwidth",
      "اتصال واحد لا يستخدم مجموع سرعات تجميع الروابط",
    ],
    english:
        "EtherChannel usually sends one traffic flow over one selected member to preserve order. Aggregate capacity is shared across many flows; a single flow may be limited to the chosen member. Inspect member state and compare varied flows before diagnosing a faulty bundle.",
    arabic:
        "يُرسل EtherChannel عادةً التدفق الواحد عبر عضو محدد لتجنب إعادة ترتيب الحزم. تظهر السعة الإجمالية مع تدفقات متعددة، أما التدفق الواحد فقد يتقيد بسرعة العضو. افحص حالة الأعضاء وقارن تدفقات مختلفة قبل تشخيص خلل في التجميع.",
    sourceLabel: "Cisco Catalyst EtherChannel configuration guide",
  ),
  NetworkStudyEntry(
    id: "lag-wrong-logical-peer",
    title:
        "Two cables reach different switches and cannot form one ordinary LAG",
    titleAr: "وصلتان لمحوّلين مختلفين لا تشكلان تجميعًا عاديًا واحدًا",
    aliases: [
      "lacp ports connect to two switches different system ids",
      "port channel split across independent switches",
      "تجميع lacp على محولين ليسا جهازا واحدا",
    ],
    english:
        "A conventional LACP bundle expects members to reach the same logical partner. Independent switches generally have different partner system IDs. A stack or supported multi-chassis design can provide a common logical partner, but two separate boxes alone do not.",
    arabic:
        "يتوقع تجميع LACP التقليدي أن تصل أعضاؤه إلى الشريك المنطقي نفسه. عادةً للمحوّلات المستقلة معرّفات شركاء مختلفة. قد تدعم منصات التكديس أو التجميع متعدد الأجهزة شريكًا منطقيًا واحدًا، لكن وجود جهازين منفصلين وحده لا يكفي.",
    sourceLabel: "Cisco Catalyst EtherChannel configuration guide",
  ),
  NetworkStudyEntry(
    id: "stp-alternate-expected",
    title: "An alternate STP port is not a broken redundant link",
    titleAr: "منفذ STP الاحتياطي ليس رابطًا مكسورًا",
    aliases: [
      "stp alternate port expected redundant link",
      "why rstp alternate is discarding normally",
      "منفذ stp alternate في حالة عدم تمرير لماذا",
    ],
    english:
        "An alternate port can be intentionally discarding to avoid a Layer 2 loop while keeping a replacement path to the root. Determine the role for the exact VLAN or instance and see what should happen when the active path is removed in the model.",
    arabic:
        "قد يمتنع المنفذ الاحتياطي عن التمرير عمدًا لمنع حلقة طبقة ثانية مع إبقاء مسار بديل نحو الجذر. حدد دوره ضمن VLAN أو المثيل الصحيح، ثم تحقق من السلوك المتوقع عندما يُزال المسار النشط في النموذج.",
    sourceLabel: "Cisco STP design and troubleshooting guide",
  ),
  NetworkStudyEntry(
    id: "stp-vlan-other-root",
    title: "Different VLANs choose different STP roots",
    titleAr: "شبكات VLAN قد تختار جذور STP مختلفة",
    aliases: [
      "different root bridge per vlan is normal",
      "stp root differs for vlan 10 and vlan 20",
      "جذر stp مختلف حسب vlan",
    ],
    english:
        "With per-VLAN STP variants, each VLAN may elect a different root and use a different uplink. With MST, VLANs mapped to the same instance share its topology. Compare the exact VLAN or instance instead of assuming one switch is root for the whole design.",
    arabic:
        "في أنماط STP الخاصة بكل VLAN قد تنتخب كل شبكة جذرًا مختلفًا وتسلك وصلة صاعدة مختلفة. وفي MST تشترك الشبكات المرتبطة بالمثيل نفسه في شجرته. قارن VLAN أو المثيل المحدد بدل افتراض جذر واحد للتصميم كله.",
    sourceLabel: "Cisco Catalyst PVST+ and MST documentation",
  ),
  NetworkStudyEntry(
    id: "rip-infinity-16",
    title: "A RIP metric of 16 is not another usable hop",
    titleAr: "‏RIP بقيمة 16 لا يضيف قفزة قابلة للاستخدام",
    aliases: [
      "rip metric 16 means unreachable",
      "rip 15 hops 16 infinity",
      "لماذا مقياس rip ستة عشر يعني غير قابل للوصول",
    ],
    english:
        "RIPv2 defines 16 as infinity, so only metrics up to 15 may represent reachable destinations. A network that needs a better scaling envelope should not rely on extending the metric beyond the protocol limit; compare the planned hop count and routing architecture.",
    arabic:
        "يعرّف RIPv2 القيمة 16 بأنها اللانهاية، لذلك تمثل القيم حتى 15 فقط وجهات قابلة للوصول. إذا احتاج التصميم إلى توسع أكبر فلا تعتمد على تجاوز حد البروتوكول؛ قارن عدد القفزات المخطط وبنية التوجيه.",
    sourceLabel: "RFC 2453 §§2, 3.4.2",
  ),
  NetworkStudyEntry(
    id: "pmtt-small-ping-big-failure",
    title: "Small pings work but larger packets stall",
    titleAr: "حزم ping الصغيرة تعمل بينما تتوقف الحزم الكبيرة",
    aliases: [
      "small ping works large packets fail path mtu",
      "ipv6 packet too big missing small ping works",
      "حزم صغيرة تصل وحزم كبيرة تفشل بسبب mtu",
    ],
    english:
        "Small probes can fit on every link even when larger packets meet a smaller path MTU. In a simulator, compare link MTUs and modeled tunnel overhead and check how needed ICMP feedback is represented. A successful small ping does not prove large transfer behavior.",
    arabic:
        "قد تمر الحزم الصغيرة عبر كل الروابط بينما تتجاوز الحزم الكبيرة أصغر MTU على المسار. في المحاكي قارن قيم MTU وعبء الترويسات للنفق، وافحص كيف يمثل النموذج رسائل ICMP اللازمة. نجاح ping صغير لا يثبت نجاح نقل البيانات الكبيرة.",
    sourceLabel: "RFC 1191; RFC 8201",
  ),
  NetworkStudyEntry(
    id: "default-route-not-bidirectional",
    title: "One default route does not provide the return route",
    titleAr: "المسار الافتراضي في اتجاه لا يكفي للعودة",
    aliases: [
      "default route configured but return subnet missing",
      "one default route not enough two routers return route",
      "ضبط المسار الافتراضي لكن لا يوجد مسار عودة",
    ],
    english:
        "A default route only gives that router a fallback for destinations without a more-specific entry. The other side must still know how to reach the sender’s network. In a two-router exercise, trace the return lookup from the remote router toward the exact source prefix.",
    arabic:
        "المسار الافتراضي يمنح الموجّه منفذًا احتياطيًا للوجهات التي لا يملك لها مسارًا أدق. يظل الطرف الآخر بحاجة إلى طريق لشبكة المرسل. في تمرين من موجّهين تتبّع مسار العودة من الموجّه البعيد إلى بادئة المصدر الفعلية.",
    sourceLabel: "RFC 4632 §5.1; RFC 1812 §5.2.4.3",
  ),
  NetworkStudyEntry(
    id: "trunk-portchannel-members",
    title: "Trunk settings disagree between EtherChannel members",
    titleAr: "إعدادات trunk لا تتطابق بين أعضاء EtherChannel",
    aliases: [
      "etherchannel member suspended inconsistent trunk settings",
      "port channel up member not bundling vlan mismatch",
      "عضو etherchannel معلق بسبب اختلاف إعدادات الترنك",
    ],
    english:
        "A port-channel can remain active on one member while another is excluded because its Layer 2 mode or VLAN settings differ. Compare the port-channel and each member on both modeled ends. Do not infer membership from physical link-up alone.",
    arabic:
        "قد يبقى port-channel عاملًا عبر عضو واحد بينما يُستبعد آخر لاختلاف نمط الطبقة الثانية أو إعداد VLAN. قارن التجميع وكل عضو عند طرفي النموذج، ولا تعتبر ارتفاع الرابط الفيزيائي دليلًا كافيًا على عضويته.",
    sourceLabel: "Cisco Catalyst EtherChannel configuration guide",
  ),
];
