import 'network_study_entry.dart';

/// Worked comparisons that distinguish same-flow evidence from coincidence.
const List<NetworkStudyEntry> networkStudyPairedEvidence = [
  NetworkStudyEntry(
    id: "paired-trunk-two-ends",
    title: "A VLAN forwards at only one end of a trunk",
    titleAr: "شبكة VLAN تمر من أحد طرفي الوصلة فقط",
    aliases: [
      "Why is VLAN 42 forwarding on switch A but only allowed on switch B?",
      "لماذا تمر VLAN 42 على المبدل الأول وهي مسموحة فقط على المبدل الثاني؟",
      "compare the same VLAN on opposite trunk endpoints",
      "مقارنة نفس الشبكة الافتراضية على طرفي الوصلة",
    ],
    english:
        "First identify the two ports that actually face each other. In a worked example SW1 Gi1/0/24 lists VLAN 42 as forwarding, while SW2 Gi0/1 lists 42 as allowed and active but omits it from its complete forwarding-and-not-pruned list. SW2 does not report forwarding VLAN 42 on that port. The two snippets alone cannot distinguish STP blocking from pruning. Check the STP state for VLAN 42 on SW2 Gi0/1 and the pruning state before changing the allowed list. Without the peer port or a complete section, the comparison is inconclusive.",
    arabic:
        "حدِّد أولاً المنفذين المتصلين فعلاً. في هذا المثال يدرج SW1 Gi1/0/24 الشبكة VLAN 42 ضمن الشبكات التي يمررها. على الطرف المقابل يدرج SW2 Gi0/1 الشبكة 42 ضمن المسموح والنشط فقط، وتغيب عن القائمة الكاملة للشبكات التي يمررها ولم تُستبعد بالتقليم. لا يبيّن هذا وحده هل منعها STP أم استبعدها التقليم. افحص حالة STP للشبكة 42 على منفذ SW2 نفسه وحالة التقليم قبل تعديل قائمة السماح. إذا غاب اسم منفذ النظير أو كانت القائمة ناقصة فلا يمكن الجزم.",
    sourceLabel:
        "https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst4500/XE3-11-0E/command/reference/xe-311-cmd/show1.pdf#page=98",
  ),
  NetworkStudyEntry(
    id: "paired-reverse-selected-source",
    title: "Pair source-specific lookups in both directions",
    titleAr: "مطابقة استعلامي المسار بعنوان المصدر في الاتجاهين",
    aliases: [
      "How do I pair forward and return route lookups for the same two Linux endpoints?",
      "كيف أطابق مسار الذهاب والعودة للزوج نفسه من مضيفي لينكس؟",
      "two source-bound route lookups for one conversation",
      "التحقق من مسار العودة بنفس عنوان المصدر",
    ],
    english:
        "On endpoint A, `ip route get 198.51.100.9 from 192.0.2.7` describes a local decision toward B. For the reply, look on B for `ip route get 192.0.2.7 from 198.51.100.9` in the corresponding routing context. A lookup on A with the addresses swapped is not evidence from B. Different next hops are not inherently a fault. Two successful lookups select local paths; neither sends a packet or proves the intermediate hops delivered it. Account for VRF or policy selectors before comparing results.",
    arabic:
        "على المضيف A يعرض `ip route get 198.51.100.9 from 192.0.2.7` قرار التوجيه المحلي نحو B. للتحقق من العودة يلزم على B الاستعلام `ip route get 192.0.2.7 from 198.51.100.9` في سياق التوجيه المناسب. عكس العنوانين على A لا يعطي دليلاً من B. وليس اختلاف القفزة التالية خطأ بحد ذاته. يختار كل استعلام مساراً محلياً من دون إرسال حزمة؛ ولا يثبت نجاحهما أن الحزمة اجتازت الأجهزة الوسيطة. انتبه إلى VRF وشروط سياسة التوجيه عند المقارنة.",
    sourceLabel: "https://man7.org/linux/man-pages/man8/ip-route.8.html",
  ),
  NetworkStudyEntry(
    id: "paired-dhcp-relay-pair",
    title: "Match one DHCP offer across the relay",
    titleAr: "تتبّع عرض DHCP واحد عبر المرحّل",
    aliases: [
      "How do I match a DHCP offer on the server side with the client's discovery across a relay?",
      "كيف أربط عرض DHCP من جهة الخادم بطلب العميل عبر المرحّل؟",
      "same DHCP transaction across two capture points",
      "مطابقة معاملة DHCP بين نقطتي التقاط",
    ],
    english:
        "Match the DHCPv4 transaction ID (xid), client hardware address or client identifier where present, and time window, not just the offered IP. In a relayed exchange, the server-facing request can have a nonzero giaddr even though the original client's request had zero. An OFFER leaving the server toward the relay is not an OFFER seen by the client. Compare the client-facing capture for that transaction. A different client or xid is a separate lead, not proof of where this offer disappeared. To compare packet summaries in NetBuilder, start the two blocks with DHCPv4 client-link <name>: and DHCPv4 server-link <name>:. Use one DISCOVER or OFFER per line, with xid=, chaddr= and giaddr= in any order. Append server-id= and yiaddr= for an OFFER. Use the same capture window and one client transaction per paste.",
    arabic:
        "طابق معرّف معاملة DHCPv4 ‏(xid) وعنوان عتاد العميل أو معرّفه حيث يتوفر، ضمن الفترة الزمنية نفسها، لا بعنوان IP المعروض وحده. قد يضع المرحّل عنواناً غير صفري في giaddr في النسخة المتجهة للخادم بينما كان صفراً في طلب العميل الأصلي. رؤية OFFER يغادر الخادم نحو المرحّل لا تعني وصوله إلى العميل. طابق المعاملة نفسها في الالتقاط على جهة العميل. اختلاف العميل أو xid لا يحدد أين اختفى هذا العرض. في NetBuilder ابدأ المقتطفين بالسطرين DHCPv4 client-link <name>: وDHCPv4 server-link <name>:. اكتب رسالة DISCOVER أو OFFER واحدة في كل سطر، ثم الحقول xid= وchaddr= وgiaddr= بأي ترتيب. أضف server-id= وyiaddr= عند عرض OFFER. استخدم فترة الالتقاط نفسها ومعاملة عميل واحدة.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc2131.html#section-4.1",
  ),
  NetworkStudyEntry(
    id: "paired-paired-gap-delay",
    title: "Use two packet gaps when capture clocks disagree",
    titleAr: "استخدام الفاصل بين حزمتين عند اختلاف ساعتي الالتقاط",
    aliases: [
      "How can I compare delay changes if the sender and receiver capture clocks disagree?",
      "كيف أقيس تغير التأخير إذا اختلفت ساعتا الالتقاط عند المرسل والمستقبل؟",
      "packet spacing at source versus destination",
      "الفاصل بين حزمتين عند المصدر والوجهة",
    ],
    english:
        "Match the same two packets in the same direction, for example by flow and sequence numbers. If they left 20 ms apart and arrived 34 ms apart, the second packet spent about 14 ms longer in transit than the first. This is a change in delay, not a 14 ms one-way delay. A constant offset between clocks cancels when comparing intervals; skew, a clock adjustment, different capture points or mismatched packets can invalidate this estimate. The difference alone does not locate the bottleneck.",
    arabic:
        "حدّد الحزمتين نفسيهما في الاتجاه نفسه باستخدام التدفق وأرقام التسلسل مثلاً. إذا كان الفاصل عند الإرسال 20 مللي ثانية وعند الوصول 34 مللي ثانية فقد استغرقت الثانية في العبور نحو 14 مللي ثانية أكثر من الأولى. هذا فرق بين زمنَي العبور وليس تأخيراً مطلقاً قدره 14 مللي ثانية. عند مقارنة الفترتين يُلغى فرق التوقيت الثابت، لكن اختلاف سرعة الساعتين أو ضبط إحدى الساعتين أثناء القياس أو تغيير موضع الالتقاط أو اختيار حزمتين مختلفتين قد يفسد التقدير. لا تحدد هذه النتيجة وحدها موضع الاختناق.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc3393.html#section-5.1",
  ),
  NetworkStudyEntry(
    id: "paired-static-prefix-loop",
    title: "How can two routers send the same IPv4 packet back and forth?",
    titleAr: "هل يمكن لمسار ثابت أكثر تحديداً أن يسبب حلقة توجيه؟",
    aliases: [
      "How can two routers send the same IPv4 packet back and forth",
      "هل يمكن لمسار ثابت أكثر تحديداً أن يسبب حلقة توجيه",
    ],
    english:
        "Yes. If R1 sends traffic for 192.0.2.0/24 to R2, but R2 selects a 192.0.2.10/32 route back to R1, packets for that host loop until their IPv4 TTL expires. A covering /24 on R2 does not prevent the loop because the installed /32 is more specific. Check the selected next hop for the exact destination on each router, then repeat separately for the return traffic.",
    arabic:
        "نعم. إذا أرسل R1 حركة 192.0.2.0/24 إلى R2، لكن R2 اختار المسار 192.0.2.10/32 عائداً إلى R1، تدور حزم ذلك المضيف حتى تنتهي قيمة TTL. وجود مسار /24 على R2 لا يمنع الحلقة لأن المسار المثبّت /32 أكثر تحديداً. تحقّق من القفزة التالية للوجهة الدقيقة على كل موجّه، ثم افحص مسار العودة بصورة مستقلة.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc1812.html#section-5.2.4.3",
  ),
  NetworkStudyEntry(
    id: "paired-junos-ospf-version",
    title: "Which Junos commands distinguish OSPFv2 from OSPFv3?",
    titleAr: "ما أوامر Junos التي تميّز بين OSPFv2 وOSPFv3؟",
    aliases: [
      "Which Junos commands distinguish OSPFv2 from OSPFv3",
      "ما أوامر Junos التي تميّز بين OSPFv2 وOSPFv3",
    ],
    english:
        "In Junos operational mode, use show ospf neighbor and show ospf interface detail for OSPFv2. For OSPFv3 use show ospf3 neighbor and show ospf3 interface detail. Match the peer and logical interface before comparing the two sides, and use the correct routing instance if it is not the default. An empty result from the other protocol version does not establish that the intended neighbor is down.",
    arabic:
        "في وضع التشغيل على Junos استخدم show ospf neighbor وshow ospf interface detail مع OSPFv2. ومع OSPFv3 استخدم show ospf3 neighbor وshow ospf3 interface detail. حدّد الجار والواجهة المنطقية قبل مقارنة الطرفين، واستخدم نسخة التوجيه الصحيحة إذا لم تكن الافتراضية. النتيجة الفارغة عند فحص إصدار آخر لا تثبت أن الجار المطلوب متوقف.",
    sourceLabel:
        "https://www.juniper.net/documentation/us/en/software/junos/ospf/topics/topic-map/configuring-ospf-areas.html",
  ),
  NetworkStudyEntry(
    id: "paired-hsrp-tracked-failover",
    title:
        "Why did the HSRP active router keep its role after a tracked uplink failed?",
    titleAr: "لماذا بقي موجّه HSRP نشطاً بعد تعطل الوصلة الخاضعة للتتبّع؟",
    aliases: [
      "HSRP tracked uplink priority decrement failover review",
      "تحليل خصم أولوية HSRP عند تعطل الوصلة المتتبّعة",
      "compare HSRP standby effective priorities after a tracked failure",
      "قارن أولوية HSRP الفعلية بعد تعطل الوصلة",
    ],
    english:
        "Compare both routers in the same VLAN, virtual IP and group after the same event. With one failed tracked item, subtract its configured decrement from the active router's base priority and verify the result against the reported effective priority. The standby must outrank the active router and have preempt enabled to take over from a still-active peer on priority; check any delay. To compare in NetBuilder, paste HSRP snapshot group=<id> vlan=<id> vip=<IPv4>, followed by two lines of the form <name> role=active|standby base=<configured priority> effective=<observed priority> preempt=on|off|unknown track=up|down decrement=<value>. Use a single confirmed track per router in this format. A role change does not prove client traffic can transit; verify both directions and recovery from the affected client.",
    arabic:
        "قارن الموجّهين في مجموعة HSRP نفسها وعلى شبكة VLAN والعنوان الافتراضي نفسيهما، وفي الوقت نفسه بعد العطل. عند وجود عنصر تتبّع واحد تعطّل، اطرح قيمة الخصم من الأولوية الأساسية وقارن الناتج بالأولوية المرصودة. لاستبدال موجّه لا يزال نشطاً بناءً على الأولوية، يجب أن يتفوّق البديل في الأولوية وأن يكون الاستباق مفعّلاً عليه؛ تحقّق أيضاً من مهلته. في NetBuilder ابدأ بـ HSRP snapshot group=<id> vlan=<id> vip=<IPv4> ثم سطر لكل موجّه بصيغة <name> role=active|standby base=<priority> effective=<priority> preempt=on|off|unknown track=up|down decrement=<value>. استخدم عنصراً واحداً مؤكّداً للتتبّع لكل موجّه في هذه الصيغة. انتقال الدور وحده لا يثبت مرور حركة العميل؛ اختبر المسار في الاتجاهين وسلوك الاستعادة.",
    sourceLabel:
        "https://www.cisco.com/c/en/us/support/docs/ip/hot-standby-router-protocol-hsrp/13780-6.html",
  ),

  NetworkStudyEntry(
    id: "paired-lacp-masked-vlan",
    title: "A down LACP bundle can hide a VLAN restriction",
    titleAr: "قد يخفي تعطّل حزمة LACP تقييداً مستقلاً لشبكة VLAN",
    aliases: [
      "LACP min links masks a separate VLAN allow list fault",
      "حد روابط LACP يخفي مشكلة مستقلة في قائمة سماح VLAN",
      "compare bundled members and configured VLAN allowance on both ends",
      "قارن أعضاء LACP المجمّعين وقائمة سماح VLAN على الطرفين",
    ],
    english:
        "Separate bundle availability from VLAN allowance. Compare the configured min-links with the actual bundled count on both ends. If a required VLAN is omitted from either configured allow-list, restoring the bundle does not restore that VLAN. A threshold shortfall does not identify why a member failed to bundle. Review physical link and LACP peer/member state before changing the minimum; verify the service's intended VLAN and its active, forwarding state on both ends before changing the allow-lists. In NetBuilder, use LACP snapshot vlan=<id> followed by one line per known trunk endpoint: <name> port=Po<id> state=up|down bundled=<count> min-links=<count> allowed=<IDs/ranges/all/none>.",
    arabic:
        "افصل بين جاهزية الحزمة والسماح بمرور VLAN. قارن الحد الأدنى min-links بعدد الأعضاء المنضمين فعلياً على الطرفين. إذا غابت VLAN المطلوبة عن قائمة السماح المهيّأة على أحد الطرفين، فعودة الحزمة لا تعيد تمريرها. نقص الأعضاء لا يبيّن سبب عدم انضمام أحدهم؛ افحص حالة الوصلات والنظير في LACP قبل تعديل الحد الأدنى. تحقّق من حاجة الخدمة إلى VLAN ومن كونها نشطة وممرَّرة على الطرفين قبل تعديل قوائم السماح. في NetBuilder استخدم LACP snapshot vlan=<id> ثم سطراً لكل طرف معروف: <name> port=Po<id> state=up|down bundled=<count> min-links=<count> allowed=<IDs/ranges/all/none>.",
    sourceLabel:
        "https://www.cisco.com/c/en/us/td/docs/switches/lan/c9000/lyr2-fwd/etherchannel/etherchannel-configuration-guide/m_ethernetchannel.html",
  ),

  NetworkStudyEntry(
    id: "paired-ios-vrf-directions",
    title: "Compare exact forward and return lookups inside one IOS VRF",
    titleAr: "قارن البحث الدقيق في مسارَي الذهاب والعودة داخل VRF واحدة",
    aliases: [
      "IOS VRF same tenant exact forward and return routing evidence",
      "مقارنة مسارَي الذهاب والعودة داخل جدول VRF نفسه",
      "global route exists but named VRF exact lookup does not",
      "المسار موجود في الجدول العام لكنه غائب داخل VRF",
    ],
    english:
        "An address can occur in more than one VRF. Compare the source gateway's exact lookup for the destination and the destination gateway's exact lookup for the source inside the intended routing table. A route in the global or another tenant's table does not substitute for either direction. In NetBuilder label the paste Flow VRF <name>: <source gateway> <source IP> -> <destination gateway> <destination IP>, followed by each named gateway's show ip route vrf <name> <host> output. A missing route does not establish that inter-VRF access is intended. Verify the service requirements, intended access boundary and next hop in the correct table before approving any repair.",
    arabic:
        "يمكن أن يتكرر عنوان في أكثر من VRF. قارن بحث بوابة المصدر عن عنوان الوجهة ببحث بوابة الوجهة عن عنوان المصدر داخل جدول التوجيه المقصود. لا يعوّض المسار الموجود في الجدول العام أو في جدول مستأجر آخر أياً من البحثين. في NetBuilder ابدأ بـ Flow VRF <name>: <source gateway> <source IP> -> <destination gateway> <destination IP> ثم أرفق ناتج show ip route vrf <name> <host> لكل بوابة مع اسمها. لا يدل غياب المسار على أن الربط بين جداول التوجيه مسموح. تحقّق من متطلبات الخدمة وحدود الوصول والقفزة التالية في الجدول الصحيح قبل اعتماد أي إصلاح.",
    sourceLabel:
        "https://www.cisco.com/c/en/us/td/docs/routers/sdwan/command/iosxe/qualified-cli-command-reference-guide/m-troubleshooting-commands.pdf#page=174",
  ),

  NetworkStudyEntry(
    id: "read-ios-hsrp-standby",
    title: "What Cisco HSRP output should I paste to troubleshoot failover?",
    titleAr: "ما المخرجات التي أرسلها لتشخيص تبديل البوابة في Cisco HSRP؟",
    aliases: [
      "read two raw Cisco show standby outputs",
      "اقرأ ناتج Cisco show standby من الموجهين",
      "paste full HSRP output with router names",
      "ألصق مخرجات HSRP الكاملة مع أسماء الموجهات",
    ],
    english:
        "Paste the complete Cisco show standby command and response from both named routers on the same segment, collected at about the same time. Do not replace it with show standby brief. Keep interface, group, virtual IP, local and peer roles, priority, preemption, and tracking lines. If more than one group matches, paste the affected group from each router. NetBuilder compares reported effective priorities and checks whether the shown tracking decrements reconcile. A conflicting peer priority may be a timing issue; compare fresh captures before adjusting priorities. HSRP state is not a test of client forwarding.",
    arabic:
        "ألصق أمر Cisco show standby ومخرجاته الكاملة من موجّهين معروفين على الشبكة نفسها وفي الوقت نفسه تقريباً. لا تستبدله بـ show standby brief. احتفظ بالواجهة والمجموعة والعنوان الافتراضي والدور المحلي ودور النظير والأولوية والاستباق والتتبّع. إذا تطابقت مجموعات متعددة، فأرسل المجموعة المتأثرة من كل موجّه. يقارن NetBuilder الأولويات الفعلية ويتحقق من اتساق خصومات التتبّع الظاهرة. قد يكون اختلاف أولوية النظير سببه توقيت الالتقاط؛ أعد جمع المخرجين قبل تعديل الأولويات. حالة HSRP لا تثبت تمرير بيانات العميل.",
    sourceLabel:
        "https://www.cisco.com/c/en/us/support/docs/ip/hot-standby-router-protocol-hsrp/13780-6.html",
  ),

  NetworkStudyEntry(
    id: "read-ios-lacp-with-scope",
    title: "What Cisco output should I paste to troubleshoot an LACP trunk?",
    titleAr: "ما مخرجات Cisco المطلوبة لتشخيص وصلة LACP؟",
    aliases: [
      "paste Cisco EtherChannel summary and raw port channel configuration",
      "ألصق ملخص EtherChannel وإعداد حزمة Cisco",
      "read raw LACP minimum links and VLAN allow list",
      "اقرأ الحد الأدنى لروابط LACP وقائمة سماح VLAN من المخرجات",
    ],
    english:
        "Identify both ends of the affected trunk and the VLAN before comparing the two captures. In NetBuilder, start with LACP capture VLAN=<id>: <switch> Po<id> <-> <switch> Po<id>. Start each side with Captured <switch> at <YYYY-MM-DDTHH:MM:SSZ>, within 60 seconds of each other. Paste the unfiltered show etherchannel summary and show running-config interface Port-channel<number> output under their device prompts. The bundle state and a configured VLAN restriction are separate findings. If the minimum or allow-list is absent or incomplete, do not infer it from an unrelated port; verify active and forwarding VLANs separately.",
    arabic:
        "حدّد طرفَي الوصلة المعنية وشبكة VLAN قبل مقارنة المخرجين. في NetBuilder ابدأ بـ LACP capture VLAN=<id>: <switch> Po<id> <-> <switch> Po<id>. ابدأ كل طرف بـ Captured <switch> at <YYYY-MM-DDTHH:MM:SSZ> بفارق لا يزيد على 60 ثانية. ألصق المخرجات غير المفلترة لأمرَي show etherchannel summary وshow running-config interface Port-channel<number> مع اسم الجهاز. حالة الحزمة وتقييد VLAN في الإعدادات نتيجتان منفصلتان. إذا غاب الحد الأدنى أو قائمة السماح أو كان الناتج ناقصاً، فلا تستنتجه من منفذ آخر؛ تحقّق من الشبكات النشطة والممرَّرة على حدة.",
    sourceLabel:
        "https://www.cisco.com/c/en/us/td/docs/switches/lan/c9000/lyr2-fwd/etherchannel/etherchannel-configuration-guide/m_ethernetchannel.html",
  ),

  NetworkStudyEntry(
    id: "infer-ipv4-route-withdrawal",
    title: "Derive which IPv4 destinations change after a next hop fails",
    titleAr: "استنتج الوجهات التي يتغيّر مسارها بعد تعطّل القفزة التالية",
    aliases: [
      "derive a routing counterfactual from candidate facts",
      "استنتج أثر تعطل القفزة التالية من مسارات IPv4 المرشّحة",
      "route candidates unusable versus most specific installed route",
    ],
    english:
        "Treat installation and forwarding as two steps. Within one exact prefix, compare the eligible route sources; a lower administrative distance does not make a less-specific installed route win forwarding. Then choose the longest installed match for each destination. Repeat after removing the failed next hop. If the leading candidate's reachability is unknown, show the outcomes that are still possible rather than presenting a guess as installed. In NetBuilder start with Routing candidates: followed by lines such as 192.0.2.0/24 via 203.0.113.8 AD 110 ready. Add Destinations: with comma-separated IPv4 addresses and optionally If 203.0.113.8 fails. Omitted status means unknown. Equal ranks alone do not establish ECMP.",
    arabic:
        "افصل بين تثبيت المسار والتمرير. قارن المسارات المؤهّلة داخل البادئة نفسها؛ لا تجعل المسافة الإدارية الأصغر مساراً مثبّتاً أقل تخصيصاً يفوز في التمرير. ثم اختر أطول بادئة مثبّتة مطابقة لكل وجهة. أعد الحساب بعد إزالة القفزة المتعطّلة. إذا كانت قابلية الوصول إلى القفزة الأعلى ترتيباً مجهولة، اعرض النتائج المحتملة بدلاً من الادّعاء بتثبيت المسار. في NetBuilder ابدأ بـ Routing candidates: ثم أسطر مثل 192.0.2.0/24 via 203.0.113.8 AD 110 ready. أضف Destinations: للوجهات، ويمكن إضافة If 203.0.113.8 fails. عدم ذكر الحالة يعني أنها مجهولة، والتعادل وحده لا يثبت ECMP.",
    sourceLabel:
        "https://www.cisco.com/c/en/us/support/docs/ip/border-gateway-protocol-bgp/15986-admin-distance.html",
  ),

  NetworkStudyEntry(
    id: "infer-dhcp-lease-milestones",
    title: "Derive DHCP renewal, rebinding and expiry from lease facts",
    titleAr: "استنتج مواعيد تجديد إيجار DHCP وإعادة الارتباط وانتهائه",
    aliases: [
      "calculate DHCP renewal rebind and expiry from the binding facts",
      "احسب توقيت التجديد وإعادة الارتباط وانتهاء إيجار DHCP",
    ],
    english:
        "A failed renewal alone does not end a valid DHCPv4 lease. Calculate T1, T2 and expiry from the client lease start. DHCP options 58/59 can override the nominal defaults of one half and seven eighths. When only the ACK receive timestamp is known, use it as an estimate, not an exact lease start. In NetBuilder use DHCP timeline, then Lease start: (or ACK:), Lease:, Observed:, and Timers: defaults or explicit T1/T2 offsets. Include dates and timezone offsets across midnight. A newer ACK, a NAK or a release may change the conclusion.",
    arabic:
        "فشل محاولة التجديد لا ينهي بمفرده إيجار DHCPv4 الساري. احسب T1 وT2 والانتهاء من بداية الإيجار لدى العميل. قد يغيّر الخياران 58 و59 القيم الاسمية الافتراضية وهي نصف المدة وسبعة أثمانها. إذا عرفت وقت استلام ACK فقط فاعتبره تقديراً لبداية الإيجار، لا وقتاً دقيقاً. في NetBuilder استخدم DHCP timeline ثم Lease start: أو ACK: وLease: وObserved: مع Timers: defaults أو قيم T1 وT2 الصريحة. أدرج التاريخ والمنطقة الزمنية عند عبور منتصف الليل. قد تغيّر رسالة ACK أحدث أو NAK أو تحرير العنوان النتيجة.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc2131.html#section-4.4.5",
  ),

  NetworkStudyEntry(
    id: "infer-dhcp-local-capacity",
    title:
        "Calculate DHCP capacity without double-counting or borrowing from a failed peer",
    titleAr: "احسب سعة DHCP دون تكرار الخصم أو الاقتراض من خادم متعطّل",
    aliases: [
      "derive DHCP local pool demand and independent peer outage",
      "احسب سعة نطاق DHCP المحلي عند تعطل خادم نظير مستقل",
    ],
    english:
        "Start with the local server's assignable host ranges. Clip the pool to its subnet, subtract reserved ranges and any overlap with independent peer ownership, then subtract the union of active bindings and conflicts from the same snapshot. An address listed twice is still one address. A configured size is an upper bound when the current inventory or peer ownership is incomplete. An independent peer going offline does not transfer its scope or terminate active leases. In NetBuilder use DHCP capacity: <subnet/CIDR> and named Pool, Exclusions, Bindings, Conflicts, Demand and Inventory fields. Use inclusive ranges and mark missing inventory unknown. Peer: unavailable non-synchronizing and Peer pool: can describe a split scope. A sufficient count never proves the client can reach the server or receive a lease.",
    arabic:
        "ابدأ بنطاقات عناوين المضيفين التي يحق للخادم المحلي توزيعها. احصر النطاق ضمن شبكته الفرعية واطرح المحجوز وأي تداخل مع نطاق النظير المستقل، ثم اطرح اتحاد الإيجارات الفعالة والتعارضات من جرد واحد متزامن. العنوان المكرر يُحسب مرة واحدة. السعة المضبوطة سقف أعلى إذا كان الجرد أو توزيع ملكية النطاق غير مكتمل. تعطل النظير المستقل لا ينقل نطاقه ولا ينهي الإيجارات السارية. في NetBuilder استخدم DHCP capacity: <subnet/CIDR> ثم الحقول Pool وExclusions وBindings وConflicts وDemand وInventory. اكتب النطاقات الشاملة واذكر أن الجرد مجهول عندما يكون ناقصاً. استخدم Peer: unavailable non-synchronizing وPeer pool: لوصف النطاق المقسّم. كفاية العدد لا تثبت وصول العميل إلى الخادم أو استلامه إيجاراً.",
    sourceLabel:
        "https://www.cisco.com/c/en/us/td/docs/routers/ios/config/17-x/ip-addressing/b-ip-addressing/m_config-dhcp-server-xe.html",
  ),

  NetworkStudyEntry(
    id: "infer-dhcp-selection-versus-capacity",
    title:
        "A DHCP pool has free leases, but is it the pool the client reaches?",
    titleAr: "توجد عناوين حرة في نطاق DHCP، لكن هل هو نطاق العميل؟",
    aliases: [
      "deduce DHCP relay pool selection despite enough expected addresses",
      "استنتج اختيار نطاق DHCP من عنوان المرحل رغم وجود عناوين حرة",
    ],
    english:
        "Calculate capacity and establish pool selection separately. An expected pool can have free addresses while the server selects another link for this request. A server-side giaddr is evidence about the relay, not automatically proof of the pool when the server honors link selection or uses shared-network or classification policy. For a DHCP capacity case, add Relay address: with the nonzero server-side giaddr. Add Selection: giaddr-only only when you know the ordinary single-subnet selection rule applies without overrides, or use Selection: link-selection with Selection address: for a server-honored address. If policy is unknown, the reported count remains a fact about the expected pool, not an answer for this client. Match the request across relay captures and inspect server scope selection before changing VLANs or pool sizes.",
    arabic:
        "احسب السعة وتحقّق من اختيار النطاق على حدة. قد تتوفر عناوين في النطاق المتوقع بينما يختار الخادم رابطاً آخر لهذا الطلب. عنوان giaddr الظاهر قرب الخادم دليل على المرحّل، وليس وحده إثباتاً للنطاق عند استخدام خيار اختيار الرابط أو سياسة الشبكات المشتركة أو تصنيف العملاء. في حالة DHCP capacity أضف Relay address: لعنوان المرحّل غير الصفري. لا تكتب Selection: giaddr-only إلا عند معرفة أن الخادم يستخدم شبكة فرعية واحدة بلا تجاوزات، أو استخدم Selection: link-selection مع Selection address: إذا ثبت أن الخادم يستخدم هذا العنوان. عند غياب دليل السياسة تبقى السعة المعروضة للنطاق المتوقع فقط. طابق الطلب في التقاطات المرحّل وافحص اختيار الخادم قبل تعديل VLAN أو حجم النطاق.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc3527.html#section-3",
  ),
];

/// Guard incident matches by requiring evidence from each independent group.
const pairedEvidenceRules = <(String, List<List<String>>)>[
  (
    "paired-trunk-two-ends",
    [
      ["trunk", "وصلة الجذع"],
      ["vlan"],
      ["both switches", "two switches", "طرفي الوصلة", "المبدلين"],
      ["forwarding", "يمرر", "التمرير"],
      ["allowed", "مسموحة", "السماح"],
    ],
  ),
  (
    "paired-reverse-selected-source",
    [
      ["route get"],
      ["return", "reverse", "العودة", "العكسي"],
      ["source", "from", "المصدر"],
      ["both hosts", "other host", "two hosts", "المضيفين", "الطرف الآخر"],
    ],
  ),
  (
    "paired-dhcp-relay-pair",
    [
      ["xid"],
      ["giaddr"],
      ["relay", "المرحل"],
      ["offer", "العرض"],
      ["capture", "captures", "التقاط", "الالتقاط"],
    ],
  ),
  (
    "paired-paired-gap-delay",
    [
      ["packet spacing", "packet gap", "فاصل الإرسال", "الفاصل الزمني"],
      ["sender", "المرسل"],
      ["receiver", "المستقبل", "والمستقبل"],
      ["clock offset", "unsynchronized", "ساعة", "الساعتين"],
      ["delay", "التأخير"],
    ],
  ),
];
