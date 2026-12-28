/// Original, text-only practice cases for fictional offline labs.
/// The reference URLs document concepts, not actual certification questions.
const List<Map<String, Object>> routingAssessmentBank = [
  {
    'id': "r-vlsm-exact-capacity",
    'domain': "addressing",
    'contextEn':
        "The lab owns 10.34.16.0/23. Two blocks are unavailable:\n10.34.16.0/25 is in use.\n10.34.16.192/26 is reserved.\nThe new LAN needs 61 client IPs and one gateway IP.",
    'contextAr':
        "يملك المختبر النطاق 10.34.16.0/23. وهناك نطاقان غير متاحين:\nالنطاق 10.34.16.0/25 مستخدم.\nالنطاق 10.34.16.192/26 محجوز.\nتحتاج الشبكة الجديدة إلى 61 عنوانًا للأجهزة وعنوان للبوابة.",
    'stemEn':
        "Use the smallest subnet that fits, then the lowest available aligned block. Which network and highest usable host IP result?",
    'stemAr':
        "اختر أصغر شبكة فرعية تكفي، ثم أقل عنوان شبكة صحيح متاح. ما عنوان الشبكة وأعلى عنوان صالح لجهاز فيها؟",
    'optionsEn': [
      "10.34.16.128/27 | 10.34.16.158",
      "10.34.16.128/26 | 10.34.16.190",
      "10.34.17.0/26 | 10.34.17.62",
      "10.34.16.128/26 | 10.34.16.191",
    ],
    'optionsAr': [
      "10.34.16.128/27 | 10.34.16.158",
      "10.34.16.128/26 | 10.34.16.190",
      "10.34.17.0/26 | 10.34.17.62",
      "10.34.16.128/26 | 10.34.16.191",
    ],
    'correct': 1,
    'explanationEn':
        "A /26 has 64 addresses, 62 usable. The first free aligned block spans .128 to .191. Its broadcast is .191, so its highest host IP is .190.",
    'explanationAr':
        "تحتوي ‎/26‎ على 64 عنوانًا، منها 62 صالحًا للأجهزة. تمتد أول كتلة متاحة عند حد صحيح من ‎.128‎ إلى ‎.191‎. وعنوان البث هو ‎.191‎، لذا أعلى عنوان صالح لجهاز هو ‎.190‎.",
    'sourceUrl': "https://www.rfc-editor.org/rfc/rfc4632.html#section-3.1",
  },
  {
    'id': "r-ipv6-site-index",
    'domain': "addressing",
    'contextEn':
        "A lab divides 2001:db8:4a:6b00::/56 into consecutive /64 LANs. Number them 0 through 255 in ascending order.",
    'contextAr':
        "يقسّم مختبر النطاق 2001:db8:4a:6b00::/56 إلى شبكات محلية متتالية ببادئة ‎/64‎، ويرقّمها تصاعديًا من 0 إلى 255.",
    'stemEn': "Which /64 belongs to LAN number 208 (decimal)?",
    'stemAr': "أي بادئة ‎/64‎ تُخصَّص للشبكة المحلية رقم 208 (بالنظام العشري)؟",
    'optionsEn': [
      "2001:db8:4a:6b20::/64",
      "2001:db8:4a:6b08::/64",
      "2001:db8:4a:6cd0::/64",
      "2001:db8:4a:6bd0::/64",
    ],
    'optionsAr': [
      "2001:db8:4a:6b20::/64",
      "2001:db8:4a:6b08::/64",
      "2001:db8:4a:6cd0::/64",
      "2001:db8:4a:6bd0::/64",
    ],
    'correct': 3,
    'explanationEn':
        "The /56 fixes the first three hextets and the high byte (6b) of the fourth. Decimal 208 is hexadecimal d0, so the fourth hextet for that /64 is 6bd0.",
    'explanationAr':
        "تثبّت البادئة ‎/56‎ المقاطع الست عشرية الثلاثة الأولى والبايت الأعلى (6b) من المقطع الرابع. الرقم 208 بالعشري يساوي d0 بالست عشري، فيصبح المقطع الرابع للشبكة ‎/64‎ هو 6bd0.",
    'sourceUrl': "https://www.rfc-editor.org/rfc/rfc4291.html#section-2.3",
  },
  {
    'id': "r-ipv4-installed-forwarding",
    'domain': "routing",
    'contextEn':
        "These four routes are already installed in R1 (prefix → next hop, [distance/metric]):\n172.22.40.0/21 → 10.5.0.2 [1/0]\n172.22.44.0/23 → 10.5.0.6 [90/30]\n172.22.45.64/26 → 10.5.0.10 [110/20]\n172.22.45.128/25 → 10.5.0.14 [1/0]",
    'contextAr':
        "هذه المسارات الأربعة مثبّتة في R1 (البادئة ثم القفزة التالية، وبين القوسين [المسافة الإدارية/الكلفة]):\n172.22.40.0/21 → 10.5.0.2 [1/0]\n172.22.44.0/23 → 10.5.0.6 [90/30]\n172.22.45.64/26 → 10.5.0.10 [110/20]\n172.22.45.128/25 → 10.5.0.14 [1/0]",
    'stemEn':
        "R1 forwards one packet to 172.22.45.126 and one to 172.22.45.62. Which next hops does it use, in that order?",
    'stemAr':
        "يوجّه R1 حزمة إلى 172.22.45.126 وأخرى إلى 172.22.45.62. ما القفزتان التاليتان بالترتيب؟",
    'optionsEn': [
      "10.5.0.2, then 10.5.0.2",
      "10.5.0.10, then 10.5.0.10",
      "10.5.0.10, then 10.5.0.6",
      "10.5.0.14, then 10.5.0.6",
    ],
    'optionsAr': [
      "10.5.0.2 ثم 10.5.0.2",
      "10.5.0.10 ثم 10.5.0.10",
      "10.5.0.10 ثم 10.5.0.6",
      "10.5.0.14 ثم 10.5.0.6",
    ],
    'correct': 2,
    'explanationEn':
        "Of installed routes, the longest matching prefix wins. The /26 covers .64–.127; .126 matches it. The .62 address matches the /23 but neither installed subnet more specific than it.",
    'explanationAr':
        "يُستخدم أطول بادئة مطابقة من المسارات المثبّتة. تغطّي ‎/26‎ العناوين من ‎.64‎ إلى ‎.127‎، فتطابق ‎.126‎. أما ‎.62‎ فيطابق ‎/23‎، ولا يطابق أيًّا من المسارين الأكثر تحديدًا.",
    'sourceUrl': "https://www.rfc-editor.org/rfc/rfc4632.html#section-5.1",
  },
  {
    'id': "r-ospf-outbound-cost",
    'domain': "routing",
    'contextEn':
        "In a single OSPF area, Edge reaches Hub along two paths. Outbound link costs:\nEdge → A → Hub: 3, 16\nEdge → B → C → Hub: 9, 2, 4\nHub advertises the destination LAN with cost 3. Both paths are up; there is no other route to the LAN.",
    'contextAr':
        "في منطقة OSPF واحدة، يصل Edge إلى Hub عبر مسارين. تكاليف الروابط في اتجاه الإرسال:\nEdge → A → Hub: 3, 16\nEdge → B → C → Hub: 9, 2, 4\nيعلن Hub عن شبكة الوجهة بكلفة 3. كلا المسارين يعمل، ولا يوجد مسار آخر إلى الشبكة.",
    'stemEn': "Which first hop and total OSPF cost does Edge use for the LAN?",
    'stemAr':
        "ما القفزة الأولى والكلفة الإجمالية التي يستخدمها Edge للوصول إلى الشبكة؟",
    'optionsEn': ["B, cost 18", "A, cost 22", "B, cost 15", "A, cost 19"],
    'optionsAr': [
      "B، الكلفة 18",
      "A، الكلفة 22",
      "B، الكلفة 15",
      "A، الكلفة 19",
    ],
    'correct': 0,
    'explanationEn':
        "Through A the cost is 3 + 16 + 3 = 22. Through B it is 9 + 2 + 4 + 3 = 18. OSPF chooses the lower total, even though that path has more router hops.",
    'explanationAr':
        "الكلفة عبر A هي 3 + 16 + 3 = 22، وعبر B هي 9 + 2 + 4 + 3 = 18. يختار OSPF الكلفة الإجمالية الأقل حتى لو مرّ المسار بعدد أكبر من الموجّهات.",
    'sourceUrl': "https://www.rfc-editor.org/rfc/rfc2328.html#section-11",
  },
  {
    'id': "r-floating-eligible-failover",
    'domain': "routing",
    'contextEn':
        "R1 has three candidates for 192.0.2.0/24:\nOSPF via 10.41.0.2, AD 110.\nStatic via 10.41.0.6, AD 125; next hop stays reachable.\nStatic via 10.41.0.10, AD 120; no route resolves its next hop in any phase.\nOnly the OSPF route is withdrawn and then relearned.",
    'contextAr':
        "لدى R1 ثلاثة مسارات مرشّحة إلى 192.0.2.0/24:\nمسار OSPF عبر 10.41.0.2، بمسافة إدارية 110.\nمسار ثابت عبر 10.41.0.6، بمسافة 125؛ تبقى قفزته التالية قابلة للوصول.\nمسار ثابت عبر 10.41.0.10، بمسافة 120؛ لا يوجد مسار يصل إلى قفزته التالية في أي مرحلة.\nيُسحب مسار OSPF وحده، ثم يتعلّمه R1 من جديد.",
    'stemEn':
        "Once each phase has converged, which next hops are used before withdrawal, after withdrawal, and after recovery?",
    'stemAr':
        "بعد استقرار التوجيه في كل مرحلة، ما القفزات التالية قبل السحب وبعده وبعد عودة مسار OSPF؟",
    'optionsEn': [
      "10.41.0.2 → 10.41.0.10 → 10.41.0.2",
      "10.41.0.6 → 10.41.0.6 → 10.41.0.2",
      "10.41.0.2 → 10.41.0.6 → 10.41.0.2",
      "10.41.0.2 → no route → 10.41.0.2",
    ],
    'optionsAr': [
      "10.41.0.2 ثم 10.41.0.10 ثم 10.41.0.2",
      "10.41.0.6 ثم 10.41.0.6 ثم 10.41.0.2",
      "10.41.0.2 ثم 10.41.0.6 ثم 10.41.0.2",
      "10.41.0.2 ثم لا مسار ثم 10.41.0.2",
    ],
    'correct': 2,
    'explanationEn':
        "AD 110 wins for the same prefix while OSPF is available. The AD 120 static route is ineligible because its next hop cannot resolve, so the usable AD 125 route takes over until OSPF returns.",
    'explanationAr':
        "عند توفّر مسار OSPF، يفوز للبادئة نفسها لأن مسافته الإدارية 110. لا يُثبَّت المسار الثابت ذو المسافة 120 لعدم إمكان الوصول إلى قفزته التالية، فيحلّ محل OSPF المسار الصالح ذو المسافة 125 إلى أن يعود مسار OSPF.",
    'sourceUrl':
        "https://www.cisco.com/c/en/us/support/docs/ip/border-gateway-protocol-bgp/15986-admin-distance.html",
  },
  {
    'id': "r-ospf-passive-exception",
    'domain': "routing",
    'contextEn':
        "R1 runs IOS OSPF on two interfaces in area 0.\nGi0/0 connects to R2; R2 is ready to form an adjacency.\nGi0/1 connects to a user LAN that must stay advertised.\nR1 has passive-interface default and only a Gi0/1 exception. Both links are up; all other OSPF settings match.",
    'contextAr':
        "يشغّل R1 بروتوكول OSPF في المنطقة 0 على واجهتين:\nGi0/0 تصل إلى R2، وهو جاهز لتكوين علاقة تجاور.\nGi0/1 تصل إلى شبكة المستخدمين التي يجب أن يستمر الإعلان عنها.\nيستخدم R1 الأمر passive-interface default، والاستثناء الوحيد هو Gi0/1. كلا الرابطين يعمل، وسائر إعدادات OSPF متطابقة.",
    'stemEn':
        "Which change on R1 allows the R2 adjacency while preventing OSPF Hellos on the user LAN, without withdrawing its prefix?",
    'stemAr':
        "أي تغيير على R1 يتيح التجاور مع R2 ويمنع إرسال رسائل OSPF Hello إلى شبكة المستخدمين، من دون سحب الإعلان عن بادئتها؟",
    'optionsEn': [
      "Keep the Gi0/1 exception and also exempt Gi0/0.",
      "Make Gi0/1 passive again; exempt Gi0/0 instead.",
      "Remove Gi0/1 from OSPF and exempt Gi0/0.",
      "Make Gi0/1 passive again; leave Gi0/0 passive.",
    ],
    'optionsAr': [
      "أبقِ استثناء Gi0/1 وأضف استثناءً للواجهة Gi0/0.",
      "أعِد Gi0/1 إلى الوضع الخامل، واستثنِ Gi0/0 بدلًا منها.",
      "أزل Gi0/1 من OSPF واستثنِ Gi0/0.",
      "أعِد Gi0/1 إلى الوضع الخامل واترك Gi0/0 خاملة.",
    ],
    'correct': 1,
    'explanationEn':
        "Exempting the router-facing interface restores its Hellos and adjacency. The user interface stays up and enabled in OSPF, so passive mode keeps advertising its prefix without Hellos there.",
    'explanationAr':
        "يعيد استثناء الواجهة المتصلة بالموجّه إرسال رسائل Hello ويتيح التجاور. تبقى واجهة المستخدمين عاملة ومفعّلة في OSPF، فيستمر إعلان بادئتها وهي في الوضع الخامل، من دون إرسال Hello إليها.",
    'sourceUrl':
        "https://www.cisco.com/c/en/us/td/docs/routers/ios/config/17-x/ip-routing/b-ip-routing/m_iri-default-passive-interface.html",
  },
  {
    'id': "r-link-local-static-next-hop",
    'domain': "routing",
    'contextEn':
        "An IOS lab router has two separate multiaccess Ethernet links.\nR2 is fe80::1 on Gi0/0.\nR3 is fe80::1 on Gi0/1.\nThe network 2001:db8:da:50::/64 is reachable only through R3. No global IPv6 next-hop address is available.",
    'contextAr':
        "لموجّه يعمل بنظام IOS في المختبر وصلتا إيثرنت منفصلتان ومتعددتا الوصول:\nعنوان R2 هو fe80::1 على Gi0/0.\nعنوان R3 هو fe80::1 على Gi0/1.\nلا يمكن الوصول إلى 2001:db8:da:50::/64 إلا عبر R3. ولا يتوافر عنوان IPv6 عالمي للقفزة التالية.",
    'stemEn':
        "Which command installs a fully specified static route to that LAN via R3?",
    'stemAr':
        "أي أمر يثبّت مسارًا ثابتًا محدّدًا بالكامل إلى تلك الشبكة عبر R3؟",
    'optionsEn': [
      "ipv6 route 2001:db8:da:50::/64 fe80::1",
      "ipv6 route 2001:db8:da:50::/64 Gi0/0 fe80::1",
      "ipv6 route 2001:db8:da:50::/64 Gi0/1",
      "ipv6 route 2001:db8:da:50::/64 Gi0/1 fe80::1",
    ],
    'optionsAr': [
      "ipv6 route 2001:db8:da:50::/64 fe80::1",
      "ipv6 route 2001:db8:da:50::/64 Gi0/0 fe80::1",
      "ipv6 route 2001:db8:da:50::/64 Gi0/1",
      "ipv6 route 2001:db8:da:50::/64 Gi0/1 fe80::1",
    ],
    'correct': 3,
    'explanationEn':
        "A link-local next hop only identifies a neighbor on one link. The fully specified form gives both the correct outgoing interface and fe80::1.",
    'explanationAr':
        "لا يحدّد عنوان القفزة التالية المحلي للرابط الجار إلا ضمن رابط واحد. لذلك يذكر المسار المحدّد بالكامل واجهة الخروج الصحيحة إلى جانب fe80::1.",
    'sourceUrl':
        "https://www.cisco.com/en/US/docs/ios-xml/ios/ipv6/configuration/15-0sy/ip6-stat-routes.html",
  },
  {
    'id': "r-relay-client-scope",
    'domain': "services",
    'contextEn':
        "A lab DHCP server at 10.60.200.10 receives a new client's DISCOVER. The relay's server-facing IP is 10.60.200.2; the message arrives with giaddr 10.60.14.97, the client VLAN's only gateway IP. No client reservation, requested address, or scope override applies.",
    'contextAr':
        "يتلقّى خادم DHCP في المختبر، وعنوانه 10.60.200.10، رسالة DISCOVER من عميل جديد. عنوان جهة الخادم في جهاز الترحيل هو 10.60.200.2، وتصل الرسالة بقيمة giaddr تساوي 10.60.14.97، وهي عنوان البوابة الوحيدة لشبكة VLAN الخاصة بالعميل. لا يوجد حجز للعميل أو عنوان مطلوب منه أو إعداد خاص يغيّر اختيار نطاق التوزيع.",
    'stemEn':
        "Which /27 scope and default gateway should the offer give the client?",
    'stemAr':
        "ما نطاق التوزيع ‎/27‎ والبوابة الافتراضية اللذان ينبغي استخدامهما في العرض المرسل إلى العميل؟",
    'optionsEn': [
      "10.60.200.0/27 | 10.60.200.2",
      "10.60.14.96/27 | 10.60.14.97",
      "10.60.14.64/27 | 10.60.14.65",
      "10.60.14.96/27 | 10.60.200.2",
    ],
    'optionsAr': [
      "10.60.200.0/27 | 10.60.200.2",
      "10.60.14.96/27 | 10.60.14.97",
      "10.60.14.64/27 | 10.60.14.65",
      "10.60.14.96/27 | 10.60.200.2",
    ],
    'correct': 1,
    'explanationEn':
        "For this relayed discover, the server uses nonzero giaddr to select the client subnet, not the relay's source IP. The /27 containing .97 starts at .96; .97 is the client-facing gateway.",
    'explanationAr':
        "عند ترحيل طلب الاكتشاف، يستخدم الخادم قيمة giaddr غير الصفرية لاختيار شبكة العميل، لا عنوان مصدر جهاز الترحيل. تبدأ ‎/27‎ التي تضم ‎.97‎ من ‎.96‎، و‎.97‎ هو عنوان البوابة المتصلة بشبكة العميل.",
    'sourceUrl': "https://www.rfc-editor.org/rfc/rfc2131.html#section-4.3.1",
  },
  {
    'id': "r-dns-ttl-cutover",
    'domain': "services",
    'contextEn':
        "At 09:00:00 a lab resolver caches the A record for lab.example as 192.0.2.10 (TTL 180 s). The authority switches it to 192.0.2.20 at 09:01:00 and stays reachable. The resolver neither refreshes early nor serves expired data. Queries go directly to that same resolver.",
    'contextAr':
        "عند 09:00:00 يخزّن محلّل DNS في المختبر سجل A للاسم lab.example بالعنوان 192.0.2.10 ومدة صلاحية 180 ثانية. عند 09:01:00 يغيّر الخادم الموثوق العنوان إلى 192.0.2.20 ويظل متاحًا. لا يحدّث المحلّل السجل مبكرًا ولا يعيد بيانات منتهية الصلاحية. تُرسل الاستعلامات مباشرةً إلى المحلّل نفسه.",
    'stemEn':
        "What does the resolver return at 09:02:10 (IP and remaining TTL), and which IP does it return at 09:03:01?",
    'stemAr':
        "ماذا يعيد المحلّل عند 09:02:10 (العنوان والمدة المتبقية)، وما العنوان الذي يعيده عند 09:03:01؟",
    'optionsEn': [
      "192.0.2.10, 50 s → 192.0.2.20",
      "192.0.2.10, 110 s → 192.0.2.10",
      "192.0.2.20, 50 s → 192.0.2.20",
      "192.0.2.10, 50 s → 192.0.2.10",
    ],
    'optionsAr': [
      "192.0.2.10، 50 ثانية ثم 192.0.2.20",
      "192.0.2.10، 110 ثوانٍ ثم 192.0.2.10",
      "192.0.2.20، 50 ثانية ثم 192.0.2.20",
      "192.0.2.10، 50 ثانية ثم 192.0.2.10",
    ],
    'correct': 0,
    'explanationEn':
        "The TTL starts when the resolver caches the original answer. At 09:02:10, 130 seconds have elapsed and 50 remain. The entry expires at 09:03:00; after that, the resolver fetches the updated answer.",
    'explanationAr':
        "يبدأ حساب مدة الصلاحية عند تخزين الرد الأصلي. عند 09:02:10 تكون قد مرّت 130 ثانية، وتبقى 50 ثانية. تنتهي صلاحية السجل عند 09:03:00؛ بعدها يجلب المحلّل الرد المحدّث.",
    'sourceUrl': "https://www.rfc-editor.org/rfc/rfc1035.html#section-3.2.1",
  },
  {
    'id': "r-pat-return-endpoint",
    'domain': "services",
    'contextEn':
        "The lab router shows two active UDP translations (inside global → inside local):\n203.0.113.45:51407 → 10.15.1.20:53000\n203.0.113.45:51408 → 10.15.1.19:53000\nBoth flows used the same outside server, 198.51.100.53:53.",
    'contextAr':
        "يعرض موجّه المختبر ترجمتين نشطتين لـ UDP، من العنوان الداخلي بعد الترجمة إلى العنوان الداخلي قبلها:\n203.0.113.45:51407 → 10.15.1.20:53000\n203.0.113.45:51408 → 10.15.1.19:53000\nاستخدم التدفقان الخادم الخارجي نفسه 198.51.100.53:53.",
    'stemEn':
        "Replies from that server arrive for ports 51408 and then 51407 at 203.0.113.45. What are the translated inside destinations, in order?",
    'stemAr':
        "يصل ردّان من ذلك الخادم إلى 203.0.113.45، الأول للمنفذ 51408 والثاني للمنفذ 51407. ما وجهتاهما الداخليتان بعد الترجمة بالترتيب؟",
    'optionsEn': [
      "10.15.1.20:53000, then 10.15.1.19:53000",
      "10.15.1.19:51408, then 10.15.1.20:51407",
      "10.15.1.19:53000, then 10.15.1.20:53000",
      "10.15.1.19:53, then 10.15.1.20:53",
    ],
    'optionsAr': [
      "10.15.1.20:53000 ثم 10.15.1.19:53000",
      "10.15.1.19:51408 ثم 10.15.1.20:51407",
      "10.15.1.19:53000 ثم 10.15.1.20:53000",
      "10.15.1.19:53 ثم 10.15.1.20:53",
    ],
    'correct': 2,
    'explanationEn':
        "The incoming destination IP and port match the inside-global fields of these active UDP rows. Each row maps back to the corresponding inside-local IP and original port.",
    'explanationAr':
        "يطابق عنوان الوجهة والمنفذ في كل ردّ حقول العنوان الداخلي بعد الترجمة لأحد السطرين النشطين. يعيد كل سطر الحزمة إلى عنوانها الداخلي الأصلي ومنفذها الأصلي.",
    'sourceUrl':
        "https://www.cisco.com/c/en/us/td/docs/ios-xml/ios/ipaddr/command/ipaddr-cr-book/ipaddr-cr-book_chapter_01000.html",
  },
];
