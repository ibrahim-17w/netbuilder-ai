import 'network_study_entry.dart';

const networkStudyIpv6Transition = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "ipv6x-ra-router-zero",
    title: "RA zero router lifetime with valid prefix",
    titleAr: "عمر الراوتر صفر مع استمرار البادئة",
    aliases: [
      "RA zero router lifetime with valid prefix",
      "عمر الراوتر صفر مع استمرار البادئة",
    ],
    english:
        "A zero Router Lifetime removes that advertiser as a default router. It does not independently withdraw its prefix, DNS options, or particular routes; examine each option’s lifetime and any other advertisers before explaining which paths remain.",
    arabic:
        "عمر الراوتر صفر يستبعد هذا المعلِن من قائمة البوابات الافتراضية. لا يسحب تلقائياً البادئة أو خيارات DNS أو المسارات الخاصة؛ اقرأ عمر كل خيار وتحقّق من المعلنين الآخرين.",
    sourceLabel: "IETF RFC 4861",
  ),
  NetworkStudyEntry(
    id: "ipv6x-ra-a-l-flags",
    title: "Independent IPv6 A and L flags",
    titleAr: "استقلال علمي A وL في إعلان IPv6",
    aliases: [
      "Independent IPv6 A and L flags",
      "استقلال علمي A وL في إعلان IPv6",
    ],
    english:
        "The L flag describes whether a prefix is advertised as on-link. A indicates suitability for autonomous address configuration. Do not assume either flag implies the other when a host can assign an address but sends a neighbor through its router.",
    arabic:
        "العلم L يوضح اعتبار البادئة على الوصلة نفسها، بينما يسمح A بتكوين العنوان ذاتياً. لا تفترض أن أحدهما يعني الآخر إذا كوّن الجهاز عنوانه لكنه يرسل حركة الجار عبر الراوتر.",
    sourceLabel: "IETF RFC 4861",
  ),
  NetworkStudyEntry(
    id: "ipv6x-deprecate-preferred",
    title: "IPv6 preferred lifetime runs out without address removal",
    titleAr: "انتهاء العمر المفضل دون إزالة عنوان IPv6",
    aliases: [
      "IPv6 preferred lifetime runs out without address removal",
      "انتهاء العمر المفضل دون إزالة عنوان IPv6",
    ],
    english:
        "An address with expired preferred lifetime but remaining valid lifetime is deprecated rather than invalid. Existing communication can continue; new sessions normally prefer a suitable non-deprecated address. Test an old and a new session separately during renumbering.",
    arabic:
        "العنوان الذي انتهى عمره المفضّل وما زال صالحاً يصبح مهملاً ولا يختفي فوراً. يمكن استمرار الاتصال القائم، بينما تفضّل الجلسات الجديدة عنواناً مناسباً غير مهمل. اختبر جلسة قديمة وأخرى جديدة أثناء تغيير الترقيم.",
    sourceLabel: "IETF RFC 4862",
  ),
  NetworkStudyEntry(
    id: "ipv6x-slaac-tentative",
    title: "Tentative IPv6 address during duplicate detection",
    titleAr: "عنوان IPv6 مبدئي أثناء كشف التكرار",
    aliases: [
      "Tentative IPv6 address during duplicate detection",
      "عنوان IPv6 مبدئي أثناء كشف التكرار",
    ],
    english:
        "An address shown as tentative is not proof that it is ready for ordinary communication. Check whether duplicate-address detection finished, was disabled by policy, or reported a conflict before attributing reachability failure to the gateway.",
    arabic:
        "العنوان المبدئي لا يثبت الجاهزية للاتصال العادي. تحقّق هل انتهى كشف العناوين المكررة أو عُطّل وفق السياسة أو كشف تعارضاً قبل إلقاء اللوم على البوابة.",
    sourceLabel: "IETF RFC 4862",
  ),
  NetworkStudyEntry(
    id: "ipv6x-dad-repeated",
    title: "Understand repeated IPv6 duplicate address warnings after cloning",
    titleAr: "تحذيرات تكرار عنوان IPv6 بعد استنساخ جهاز",
    aliases: [
      "Understand repeated IPv6 duplicate address warnings after cloning",
      "تحذيرات تكرار عنوان IPv6 بعد استنساخ جهاز",
    ],
    english:
        "In a lab, a cloned interface can reuse address-generation inputs or duplicate a manually assigned address. Compare the addresses and VM identity on the affected link, then assign distinct identities and verify duplicate detection clears; do not disable it to hide the symptom.",
    arabic:
        "في المختبر قد ترث الواجهة المستنسخة مدخلات تكوين العنوان أو عنواناً ثابتاً مكرراً. قارن العناوين وهويات الآلات على الوصلة، واجعل الهويات فريدة وتحقّق من زوال الإنذار بدلاً من تعطيل الكشف.",
    sourceLabel: "IETF RFC 4862",
  ),
  NetworkStudyEntry(
    id: "ipv6x-nud-stale",
    title: "IPv6 neighbor STALE versus genuinely unreachable",
    titleAr: "حالة جار IPv6 قديم مقابل غير قابل للوصول",
    aliases: [
      "IPv6 neighbor STALE versus genuinely unreachable",
      "حالة جار IPv6 قديم مقابل غير قابل للوصول",
    ],
    english:
        "STALE means recent reachability evidence is absent, not that the node is known to be down. Observe the transition when legitimate traffic resumes and distinguish it from unresolved link-layer addressing or a failed probe.",
    arabic:
        "تعني STALE أن الدليل الحديث على الوصول غير متوفر، لا أن الجهاز متوقف. راقب الحالة عند عودة الحركة الشرعية وميّزها عن عدم حل عنوان طبقة الوصلة أو فشل الفحص.",
    sourceLabel: "IETF RFC 4861",
  ),
  NetworkStudyEntry(
    id: "ipv6x-ipv6-link-scope",
    title: "Same IPv6 link-local on two interfaces requires zone",
    titleAr: "عنوان IPv6 محلي مكرر على واجهتين يحتاج نطاقاً",
    aliases: [
      "Same IPv6 link-local on two interfaces requires zone",
      "عنوان IPv6 محلي مكرر على واجهتين يحتاج نطاقاً",
    ],
    english:
        "A link-local address has meaning within a particular link. On a multihomed host, specify the relevant interface or scope zone so the operating system can pick the intended link; a successful check on one link does not validate the other.",
    arabic:
        "العنوان المحلي للوصلة له معنى داخل وصلة محددة. على جهاز متعدد الواجهات حدّد الواجهة أو نطاقها ليختار النظام الوصلة المقصودة، ولا تعتبر نجاح الاختبار على وصلة إثباتاً للثانية.",
    sourceLabel: "IETF RFC 4007",
  ),
  NetworkStudyEntry(
    id: "ipv6x-temp-next",
    title: "IPv6 privacy address rotates while router identity stays",
    titleAr: "تغير عنوان الخصوصية مع ثبات هوية الراوتر",
    aliases: [
      "IPv6 privacy address rotates while router identity stays",
      "تغير عنوان الخصوصية مع ثبات هوية الراوتر",
    ],
    english:
        "Temporary addresses may rotate for new outbound communication without changing the network prefix or router identity. For troubleshooting, match the flow’s observed source and time; use an authorized stable service identifier rather than treating the temporary address as a device name.",
    arabic:
        "قد تتبدّل العناوين المؤقتة للاتصالات الصادرة الجديدة دون تغيير البادئة أو هوية الراوتر. طابق المصدر المرصود والزمن، واستخدم معرّف خدمة ثابتاً ومصرّحاً به بدلاً من اعتبار العنوان المؤقت اسم الجهاز.",
    sourceLabel: "IETF RFC 8981",
  ),
  NetworkStudyEntry(
    id: "ipv6x-source-policy",
    title: "IPv6 source selection on hosts with multiple prefixes",
    titleAr: "اختيار مصدر IPv6 على جهاز متعدد البادئات",
    aliases: [
      "IPv6 source selection on hosts with multiple prefixes",
      "اختيار مصدر IPv6 على جهاز متعدد البادئات",
    ],
    english:
        "A host can have several valid source addresses behind the same interface. Check the actual selected source, destination scope, deprecation, and address-selection policy before blaming a DNS response for a connection that takes an unexpected path.",
    arabic:
        "قد تملك الواجهة الواحدة عدة عناوين مصدر صالحة. افحص عنوان المصدر المختار ونطاق الوجهة وحالة الإهمال وسياسة الاختيار قبل اعتبار رد DNS سبب المسار غير المتوقع.",
    sourceLabel: "IETF RFC 6724",
  ),
  NetworkStudyEntry(
    id: "ipv6x-rdnss-separate",
    title: "IPv6 RDNSS lifetime versus online default router",
    titleAr: "عمر خادم DNS المعلن مستقل عن بوابة IPv6",
    aliases: [
      "IPv6 RDNSS lifetime versus online default router",
      "عمر خادم DNS المعلن مستقل عن بوابة IPv6",
    ],
    english:
        "DNS server addresses learned from Router Advertisements have separate lifetimes. A host can have a usable route while an advertised DNS address is expiring or obsolete. Compare the client’s active resolver list with the actual RDNSS advertisements.",
    arabic:
        "لعناوين خوادم DNS الواردة في إعلانات الراوتر مدد مستقلة. قد يعمل المسار بينما عنوان خادم معلن منتهي أو قديم. قارن قائمة الخوادم الفعلية لدى العميل مع خيارات RDNSS التي وصلت إليه.",
    sourceLabel: "IETF RFC 8106",
  ),
  NetworkStudyEntry(
    id: "ipv6x-pref64-copy",
    title: "PREF64 advertisement versus a DNS64 server",
    titleAr: "الفرق بين إعلان PREF64 وخادم DNS64",
    aliases: [
      "PREF64 advertisement versus a DNS64 server",
      "الفرق بين إعلان PREF64 وخادم DNS64",
    ],
    english:
        "PREF64 tells a host the translation prefix; it is not a recursive DNS server. Verify separately that the network advertises the intended prefix, a translator serves it, and clients use appropriate DNS when the workflow relies on synthesis.",
    arabic:
        "يخبر PREF64 الجهاز ببادئة الترجمة ولا يعمل كخادم DNS تكراري. تحقّق بشكل منفصل من البادئة المعلنة وعمل المترجم واختيار DNS الصحيح إن كان المسار يعتمد على تركيب العناوين.",
    sourceLabel: "IETF RFC 8781",
  ),
  NetworkStudyEntry(
    id: "ipv6x-dns64-prefers-real",
    title: "Native AAAA answer on a DNS64 network",
    titleAr: "وجود سجل AAAA أصلي على شبكة DNS64",
    aliases: [
      "Native AAAA answer on a DNS64 network",
      "وجود سجل AAAA أصلي على شبكة DNS64",
    ],
    english:
        "A usable native AAAA normally means the name can use its real IPv6 address, not a synthesized NAT64 address. Compare the authoritative AAAA and the client's result before assuming any IPv6 DNS answer proves translation was used.",
    arabic:
        "وجود سجل AAAA أصلي مناسب يعني عادة استخدام عنوان IPv6 الحقيقي بدلاً من عنوان NAT64 مركب. قارن السجل لدى الخادم المخوّل بنتيجة العميل قبل اعتبار أي رد IPv6 دليلاً على الترجمة.",
    sourceLabel: "IETF RFC 6147",
  ),
  NetworkStudyEntry(
    id: "ipv6x-dns64-foreign",
    title: "Foreign recursive resolver on a DNS64-only design",
    titleAr: "محلل DNS خارجي على شبكة تعتمد DNS64",
    aliases: [
      "Foreign recursive resolver on a DNS64-only design",
      "محلل DNS خارجي على شبكة تعتمد DNS64",
    ],
    english:
        "The resolver must provide the intended synthesis when the design relies on DNS64. An alternate resolver may return an A record without the necessary synthesized AAAA. Confirm the actual configured resolver and response in an isolated test before changing the network.",
    arabic:
        "يجب أن ينفّذ المحلل تركيب العناوين المطلوب عندما يعتمد التصميم على DNS64. قد يُعيد المحلل البديل سجل A بلا سجل AAAA مركب. تحقّق من المحلل النشط وردّه في اختبار معزول قبل تعديل الشبكة.",
    sourceLabel: "IETF RFC 6147",
  ),
  NetworkStudyEntry(
    id: "ipv6x-clat-literal",
    title: "Why IPv4 literals need a different IPv6-only compatibility path",
    titleAr: "سبب حاجة IPv4 المكتوب صراحة لمسار توافق مختلف",
    aliases: [
      "Why IPv4 literals need a different IPv6-only compatibility path",
      "سبب حاجة IPv4 المكتوب صراحة لمسار توافق مختلف",
    ],
    english:
        "An application using an IPv4 literal makes no DNS lookup for DNS64 to synthesize. A supported CLAT can translate its IPv4 packets toward a provider-side translator. Confirm that both translation layers exist before promising compatibility.",
    arabic:
        "التطبيق الذي يتصل بعنوان IPv4 مكتوب صراحة لا يسأل DNS كي يركّب DNS64 عنواناً له. يمكن لطبقة CLAT المدعومة ترجمة حزم IPv4 نحو مترجم المزوّد. تحقّق من وجود الطبقتين قبل ضمان التوافق.",
    sourceLabel: "IETF RFC 6877",
  ),
  NetworkStudyEntry(
    id: "ipv6x-clat-position",
    title: "464XLAT client translator versus provider translator",
    titleAr: "مترجم العميل ومترجم المزود في 464XLAT",
    aliases: [
      "464XLAT client translator versus provider translator",
      "مترجم العميل ومترجم المزود في 464XLAT",
    ],
    english:
        "CLAT is the client-side function that turns eligible IPv4 traffic into IPv6; PLAT is the provider-side stateful IPv6-to-IPv4 translator. A working CLAT without a reachable PLAT cannot prove end-to-end IPv4 service.",
    arabic:
        "CLAT هو جانب العميل الذي يحوّل حركة IPv4 المناسبة إلى IPv6، بينما PLAT مترجم المزوّد ذو الحالة من IPv6 إلى IPv4. عمل CLAT وحده لا يثبت وصول الخدمة إلى IPv4.",
    sourceLabel: "IETF RFC 6877",
  ),
  NetworkStudyEntry(
    id: "ipv6x-dhcp-v6pref",
    title: "IPv6-only preferred timer from DHCPv4",
    titleAr: "مؤقت تفضيل IPv6 فقط الوارد من DHCPv4",
    aliases: [
      "IPv6-only preferred timer from DHCPv4",
      "مؤقت تفضيل IPv6 فقط الوارد من DHCPv4",
    ],
    english:
        "A capable client can signal interest in the option and defer IPv4 configuration for the indicated interval where appropriate. Other clients and later policy can differ. Check the client’s actual capability and lease exchange before concluding IPv4 was switched off for everybody.",
    arabic:
        "يمكن للعميل الداعم طلب الخيار وتأجيل إعداد IPv4 للمدة المحددة عندما ينطبق ذلك. قد يختلف سلوك العملاء الآخرين. تحقّق من دعم العميل وتبادل DHCP قبل اعتبار IPv4 معطلاً للجميع.",
    sourceLabel: "IETF RFC 8925",
  ),
  NetworkStudyEntry(
    id: "ipv6x-ipv6-pmtu-ptb",
    title: "IPv6 file transfer stalls after small handshake succeeds",
    titleAr: "توقف نقل ملف IPv6 رغم نجاح المصافحة الصغيرة",
    aliases: [
      "IPv6 file transfer stalls after small handshake succeeds",
      "توقف نقل ملف IPv6 رغم نجاح المصافحة الصغيرة",
    ],
    english:
        "A successful small packet does not prove larger packets fit. IPv6 routers do not fragment transit packets. Inspect the approved sender and receiver evidence for a constraining hop, valid Packet Too Big feedback and the endpoint reaction, rather than guessing an MTU for the entire network. For supported Linux iputils IPv6 ping output, paste one complete run including the PING header and the Packet Too Big or local error line. A local send error is not evidence of a new router response. If you have a packet capture instead, paste IPv6 MTU evidence: then use separate lines for Probe data:, Extension headers:, Reported MTU:, Quoted packet:, and Same probe:. Use bytes and quote the original IPv6 packet length from its header, not captured quote length. Say yes only after confirming it is the same Echo probe.",
    arabic:
        "نجاح حزمة صغيرة لا يضمن مرور الحزم الكبيرة. أجهزة التوجيه لا تجزئ حزم IPv6 العابرة. راجع دليل المرسل والمستقبل لمسار ضيق ورسالة Packet Too Big صالحة واستجابة الطرف، بدلاً من تخمين قيمة واحدة لكل الشبكة. في مخرجات IPv6 ping المدعومة من iputils على لينكس، الصق محاولة واحدة كاملة مع سطر PING وسطر Packet Too Big أو الخطأ المحلي. الخطأ المحلي لا يثبت وصول رد جديد من الموجّه. إذا كان لديك التقاط للحزم بدلاً من ذلك، اكتب IPv6 MTU evidence: ثم ضع Probe data: وExtension headers: وReported MTU: وQuoted packet: وSame probe: في أسطر مستقلة. القيم بالبايت، وQuoted packet هو الطول الأصلي من الترويسة لا طول المقتطف. استخدم yes فقط عند التحقق من مطابقة فحص Echo نفسه.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc8201.html#section-3",
  ),
  NetworkStudyEntry(
    id: "ipv6x-pmtu-direction",
    title: "Path MTU measurement can differ by direction",
    titleAr: "اختلاف قياس حجم الحزمة على المسار ذهاباً وإياباً",
    aliases: [
      "Path MTU measurement can differ by direction",
      "اختلاف قياس حجم الحزمة على المسار ذهاباً وإياباً",
    ],
    english:
        "Path MTU applies to a path; opposite directions need not traverse the same links or tunnels. Compare the two authorized test directions, recording endpoints, size and time rather than inferring both from one transfer.",
    arabic:
        "قيمة MTU تخص المسار. قد يسلك الاتجاه المعاكس وصلات أو أنفاقاً مختلفة. قارن اتجاهي الاختبار المصرح به مع تسجيل الطرفين والحجم والزمن بدلاً من استنتاجهما من نقل واحد.",
    sourceLabel: "IETF RFC 8201",
  ),
  NetworkStudyEntry(
    id: "ipv6x-renum-reset",
    title: "Router reboot renumbers IPv6 with old addresses still visible",
    titleAr: "إعادة تشغيل الراوتر تترك عناوين IPv6 القديمة بعد تغيير الترقيم",
    aliases: [
      "Router reboot renumbers IPv6 with old addresses still visible",
      "إعادة تشغيل الراوتر تترك عناوين IPv6 القديمة بعد تغيير الترقيم",
    ],
    english:
        "Prefix information can outlive a reboot at clients. A router that lost prior delegation state may no longer advertise the old prefix correctly. Verify lifetime changes and forwarding in addition to the interface address list during renumbering.",
    arabic:
        "قد تبقى معلومات البادئة لدى العملاء بعد إعادة تشغيل الراوتر. إذا فقد الراوتر حالة التفويض السابقة فقد لا يعلن البادئة القديمة بصورة مناسبة. افحص تغيّر الأعمار والتمرير إضافة إلى قائمة العناوين.",
    sourceLabel: "IETF RFC 9096",
  ),
  NetworkStudyEntry(
    id: "ipv6x-pd-child-renumber",
    title:
        "Delegated prefix changes while downstream subnet configuration remains",
    titleAr: "تغير البادئة المفوضة مع بقاء إعداد شبكة فرعية",
    aliases: [
      "Delegated prefix changes while downstream subnet configuration remains",
      "تغير البادئة المفوضة مع بقاء إعداد شبكة فرعية",
    ],
    english:
        "Distinguish the global parent prefix from stable local subnet identifiers. Compare the new delegation, derived subnets, downstream advertisements and retired route state. A correct upstream delegation does not prove the LAN has followed it.",
    arabic:
        "ميّز البادئة العامة الأصلية عن معرّفات الشبكات الفرعية المحلية الثابتة. قارن التفويض الجديد والبادئات المشتقة والإعلانات الداخلية وحالة المسارات القديمة. التفويض الصحيح لا يثبت أن الشبكة الداخلية تبعته.",
    sourceLabel: "IETF RFC 9096",
  ),
  NetworkStudyEntry(
    id: "ipv6x-dns64-lifetime-roll",
    title: "Translation prefix rotation with cached synthetic DNS answers",
    titleAr: "تبديل بادئة الترجمة مع بقاء سجلات DNS المركبة مخزنة",
    aliases: [
      "Translation prefix rotation with cached synthetic DNS answers",
      "تبديل بادئة الترجمة مع بقاء سجلات DNS المركبة مخزنة",
    ],
    english:
        "During a planned transition, a client may still cache a synthesized address with the previous prefix. Compare the returned record, its TTL and existing forwarding before retiring the old prefix; evaluate new and cached requests separately.",
    arabic:
        "خلال انتقال مجدول قد يحتفظ العميل بعنوان مركب من البادئة السابقة. قارن السجل ومدة تخزينه ومساره قبل إيقاف البادئة القديمة، واختبر الطلبات الجديدة والمخزنة بشكل منفصل.",
    sourceLabel: "IETF RFC 6147",
  ),
  NetworkStudyEntry(
    id: "ipv6x-nat64-return",
    title: "IPv6 client traffic reaches a NAT64 translator but reply is absent",
    titleAr: "وصول حركة عميل IPv6 إلى NAT64 دون رجوع الرد",
    aliases: [
      "IPv6 client traffic reaches a NAT64 translator but reply is absent",
      "وصول حركة عميل IPv6 إلى NAT64 دون رجوع الرد",
    ],
    english:
        "Translator reachability is just the first half. Correlate an authorized test flow’s source and destination on both sides, verify state exists, and distinguish a missing IPv4 return path from a translator policy or resource issue.",
    arabic:
        "وصول الحركة إلى المترجم نصف المسار فقط. طابق مصدر ووجهة اتصال اختباري مصرح به على الجانبين وتحقّق من وجود الحالة وميّز غياب مسار الرجوع IPv4 عن مشكلة سياسة أو موارد بالمترجم.",
    sourceLabel: "IETF RFC 6146",
  ),
  NetworkStudyEntry(
    id: "ipv6x-ra-m-router",
    title: "IPv6 managed flag does not hand out a default gateway",
    titleAr: "علم الإدارة في IPv6 لا يوزع بوابة افتراضية",
    aliases: [
      "IPv6 managed flag does not hand out a default gateway",
      "علم الإدارة في IPv6 لا يوزع بوابة افتراضية",
    ],
    english:
        "The managed flag signals that address configuration is available through DHCPv6. It does not contain a default gateway, and DHCPv6 address success does not replace Router Advertisement-based default-router discovery. Record both independently.",
    arabic:
        "يشير علم الإدارة إلى توفر إعداد العنوان عبر DHCPv6. لا يحمل العلم بوابة افتراضية، ونجاح تخصيص العنوان لا يغني عن اكتشاف الراوتر الافتراضي من إعلانه. سجل الدليلين منفصلين.",
    sourceLabel: "IETF RFC 4861",
  ),
  NetworkStudyEntry(
    id: "ipv6x-ipv6-prefix-expire",
    title: "Two IPv6 routers advertise different prefix lifetimes",
    titleAr: "راوتران يعلنان مدد حياة مختلفة لبادئة IPv6",
    aliases: [
      "Two IPv6 routers advertise different prefix lifetimes",
      "راوتران يعلنان مدد حياة مختلفة لبادئة IPv6",
    ],
    english:
        "Separate advertisements by interface, router and observation time. Do not average lifetimes or infer that two routers always agree; inspect what the client retained and test new sessions while correcting the configuration mismatch.",
    arabic:
        "افصل الإعلانات حسب الواجهة والراوتر ووقت الرصد. لا تحسب متوسط الأعمار ولا تفترض توافق الراوترين، بل افحص حالة العميل المتبقية واختبر الجلسات الجديدة أثناء معالجة عدم التطابق.",
    sourceLabel: "IETF RFC 4862",
  ),
];
