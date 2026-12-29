part of 'wired_failure_knowledge.dart';

/// Worked operational scenarios that compare evidence at two layers, rather
/// than duplicating the protocol definitions or claiming to have read a file.
final _enterpriseFailureCases = <WiredFailureCase>[
  WiredFailureCase(
    id: 'wired-case-ipv6-lease-no-default',
    preferBeforeConcept: true,
    title: _l(
      'DHCPv6 leased an address, but the host has no default router',
      'حصل المضيف على عنوان DHCPv6 ولكن لا يوجد موجّه افتراضي',
    ),
    signals: [
      'dhcpv6 lease but no default route',
      'dhcpv6 lease but no default gateway',
      'dhcpv6 gives an address but no default gateway',
      'dhcpv6 works but there is no ipv6 default route',
      'dhcpv6 عنوان موجود لكن لا توجد بوابة افتراضية',
      'حصلت على عنوان dhcpv6 لكن لا يوجد مسار افتراضي',
    ],
    symptom: _l(
      'An IPv6 address and a usable default router are independent. An ordinary DHCPv6 address lease does not create a default route; hosts normally learn a default router from Router Advertisements (RAs).',
      'الحصول على عنوان IPv6 ووجود موجّه افتراضي أمران مستقلان. تأجير عنوان عبر DHCPv6 لا ينشئ مساراً افتراضياً؛ يتعلّم المضيف البوابة عادةً من إعلانات الموجّه (RA).',
    ),
    lookalikes: _l(
      'No RA on the affected interface: check the router and whether the advertisement reaches the link. RA with Router Lifetime 0: the sender is not offering itself as a default router, even if prefixes or the Managed flag are present. Positive lifetime but no default: inspect host acceptance, interface and valid RA fields.',
      'عدم وصول RA إلى الواجهة يستدعي فحص الموجّه ومسار الإعلان. وصول RA بقيمة Router Lifetime تساوي صفراً يعني أن مرسله لا يعرض نفسه كموجّه افتراضي، حتى مع وجود البادئة أو علم Managed. إذا كانت المدة موجبة ولا يظهر المسار فافحص قبول المضيف للإعلان وصحة حقوله والواجهة المستقبلة.',
    ),
    observe: _l(
      'On Linux, read `ip -6 route show default`. Observe a local RA (ICMPv6 type 134) on that interface and read the source link-local address and Router Lifetime. Compare the affected VLAN with a working one; a DHCPv6 Reply is not that evidence.',
      'في لينكس اقرأ `ip -6 route show default`. افحص إعلان RA المحلي (ICMPv6 نوع 134) على الواجهة نفسها وسجّل عنوان المصدر المحلي للوصلة وقيمة Router Lifetime. قارن مع VLAN سليمة؛ رسالة DHCPv6 Reply ليست بديلاً عن هذه المعلومة.',
    ),
    example: _l(
      'In a practice VLAN, the client has 2001:db8:30::40. An RA from fe80::1 shows Router Lifetime 0 and there is no configured default. That RA cannot keep fe80::1 in the Default Router List.',
      'في شبكة تدريبية عنوان العميل 2001:db8:30::40. إعلان fe80::1 يعرض Router Lifetime بقيمة صفر ولا يوجد مسار افتراضي يدوي. لا يحافظ هذا الإعلان على fe80::1 في قائمة الموجّهات الافتراضية.',
    ),
    fix: _l(
      'If this authorized router should be the default, correct its RA lifetime or delivery only after confirming the cause. Do not disable RA Guard globally. If another router is supposed to be the default, trace that router’s RA instead.',
      'إذا كان هذا الموجّه المعتمد هو الافتراضي المقصود، صحّح مدة RA أو وصوله بعد التحقق. لا تعطّل RA Guard على الشبكة كلها. وإن كان الموجّه الافتراضي جهازاً آخر، فتتبّع إعلان ذلك الجهاز.',
    ),
    verify: _l(
      'Look for the expected link-local next hop on the affected interface; then test an off-link IPv6 address before diagnosing DNS.',
      'تحقق من ظهور عنوان القفزة التالية المحلي للوصلة على الواجهة المتأثرة، ثم اختبر عنوان IPv6 خارج الشبكة قبل فحص DNS.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc4861.html#section-6.3.4',
  ),
  WiredFailureCase(
    id: 'wired-case-ipv6-link-mtu-versus-path',
    preferBeforeConcept: true,
    title: _l(
      'A 1500-byte IPv6 LAN has a smaller path MTU',
      'شبكة IPv6 محلية بحد 1500 بايت ومسار بحدّ أقل',
    ),
    signals: [
      'ipv6 link mtu 1500 but packet too big',
      'ipv6 small packets work but large packets stall over the tunnel',
      'ipv6 lan mtu but tunnel path mtu',
      'ipv6 الرزم الصغيرة تمر لكن الكبيرة تتوقف عبر النفق',
      'ipv6 حد mtu المحلي اعلى من حد المسار',
    ],
    symptom: _l(
      'The link MTU describes one link. Path MTU is the smallest supported IP packet size along that path. An RA reporting 1500 does not validate a remote tunnel. IPv6 routers do not fragment forwarded packets.',
      'حد MTU المحلي يخص وصلة واحدة. حد المسار هو أصغر حد لحجم رزمة IP عبر الوصلات. إعلان RA بقيمة 1500 لا يثبت سعة نفق بعيد. موجّهات IPv6 لا تجزّئ الرزم أثناء التمرير.',
    ),
    lookalikes: _l(
      'A valid ICMPv6 Packet Too Big (PTB) for the tested flow proves a reported bottleneck; if the sender keeps sending oversize packets, inspect reframing or feedback handling. Absence of PTB at the sender is not proof of filtering without a second observation. Application timeout or general loss alone cannot diagnose PMTU.',
      'رسالة Packet Too Big (PTB) المطابقة للتدفق تدلّ على حد معلن في المسار. إذا استمر المرسل بإرسال رزم أكبر فافحص استجابته للتغذية الراجعة. غياب الرسالة عند المرسل لا يثبت الفلترة دون ملاحظة ثانية؛ ومهلة التطبيق أو الفقد العام لا تكفي للتشخيص.',
    ),
    observe: _l(
      'Compare the sender interface MTU, tunnel effective MTU, and a passive capture of the same flow. Find ICMPv6 type 2 and read its MTU field and quoted packet. Compare IP packet sizes, not application or ping payload sizes.',
      'قارن MTU لواجهة المرسل والحد الفعلي للنفق والتقاطاً سلبياً للتدفق نفسه. في ICMPv6 نوع 2 اقرأ حقل MTU والرزمة المقتبسة. قارن حجم رزمة IP الكلي لا حجم حمولة التطبيق أو Ping.',
    ),
    example: _l(
      'In a lab, a 1450-byte IPv6 packet enters a 1500-byte LAN, but the tunnel hop returns PTB with MTU 1420 quoting that packet. A 1380-byte IPv6 packet working along the same path supports the size boundary, not a broken local link.',
      'في المختبر تصل رزمة IPv6 بحجم 1450 بايت إلى وصلة حدها 1500، لكن عقدة النفق تعيد PTB بحد 1420 مقتبسة الرزمة. نجاح رزمة IPv6 بحجم 1380 على المسار نفسه ينسجم مع حد الحجم، وليس عطل الوصلة المحلية.',
    ),
    fix: _l(
      'Correct the specific tunnel MTU design issue or restore needed ICMPv6 feedback according to policy. Do not drop all ICMPv6 or apply a blanket TCP-only workaround: UDP and other IPv6 traffic also need a working path.',
      'صحّح حد النفق في التصميم أو أعد إتاحة تغذية ICMPv6 المطلوبة ضمن السياسة المعتمدة. لا تحجب ICMPv6 كله ولا تعتمد حلاً عاماً يخص TCP فقط؛ فتدفقات UDP وغيرها تحتاج المسار أيضاً.',
    ),
    verify: _l(
      'In your lab, confirm the sender adjusts to the reported packet limit and the original transfer completes. Repeat on the affected direction, since the reverse path can differ.',
      'في مختبرك تأكد من أن المرسل خفّض حجم الرزمة إلى الحد المعلن وأن النقل يكتمل. اختبر الاتجاه المتأثر لأن مسار العودة قد يختلف.',
    ),
    source: 'https://www.rfc-editor.org/rfc/rfc8201.html#section-3',
  ),
  WiredFailureCase(
    id: 'wired-case-ospf-path-type-before-cost',
    title: _l(
      'OSPF picks the higher-numbered metric for the same prefix',
      'يختار OSPF المقياس العددي الأعلى لنفس البادئة',
    ),
    signals: [
      'ospf picks the higher cost intra area route',
      'ospf chooses higher cost intra area over external',
      'ospf chooses the expensive intra area route',
      'ospf اختار المسار داخل المنطقة رغم ان الخارجي اقل تكلفة',
      'ospf يفضل مسارا داخليا اعلى تكلفة على مسار خارجي',
    ],
    symptom: _l(
      'For the same destination prefix within one OSPFv2 process, path type is compared before its metric. A smaller external metric does not beat a valid intra-area route.',
      'للبادئة نفسها ضمن عملية OSPFv2 واحدة، تسبق مقارنة نوع المسار مقارنة المقياس. المقياس الخارجي الأقل لا يتغلب على مسار صالح داخل المنطقة.',
    ),
    lookalikes: _l(
      'A more-specific prefix is a different route: forwarding can choose it by longest prefix match. If different routing sources compete for exactly one prefix on IOS, check administrative distance. Neither rule makes the smaller external OSPF metric win within one OSPF process.',
      'البادئة الأكثر تخصيصاً مسار مختلف وقد تُختار وفق أطول تطابق. إذا تنافست مصادر توجيه مختلفة على البادئة نفسها في IOS، فافحص المسافة الإدارية. لا تجعل أي قاعدة هنا المقياس الخارجي الأصغر يفوز ضمن عملية OSPF واحدة.',
    ),
    observe: _l(
      'On IOS, read `show ip route <prefix>`, identify O versus O IA versus O E1/E2, and confirm prefix length and routing instance. Use `show ip ospf database` to see whether the external LSA exists; an LSA present in the database is not proof that its route won.',
      'على IOS اقرأ `show ip route <prefix>` وميّز O عن O IA وعن O E1/E2، وتأكد من طول البادئة وعملية التوجيه. افحص `show ip ospf database` لتعرف إن كان LSA الخارجي موجوداً؛ وجوده لا يعني أن مساره هو المختار.',
    ),
    example: _l(
      'For 198.51.100.0/24 there are two valid candidates from one OSPF process: intra-area cost 90, external type 2 metric 5. The intra-area route wins this comparison. A /25 to a subset of those addresses is a separate forwarding lookup.',
      'للبادئة 198.51.100.0/24 يوجد مرشحان صالحان في عملية OSPF واحدة: داخل المنطقة بتكلفة 90، وخارجي من النوع 2 بمقياس 5. يفوز الأول في هذه المقارنة. المسار /25 لجزء من العناوين قرار تمرير منفصل.',
    ),
    fix: _l(
      'If this matches the design, nothing needs fixing. If the preferred topology is wrong, review area placement or redistribution policy with the topology owner; changing a link cost alone cannot reverse this path-type preference.',
      'إذا طابقت النتيجة التصميم فلا يوجد عطل. إذا كان المطلوب مساراً آخر، راجع توزيع المناطق أو سياسة إعادة التوزيع مع صاحب الشبكة؛ تغيير تكلفة وصلة وحده لا يعكس أولوية النوع.',
    ),
    verify: _l(
      'Confirm the actual destination lookup and its installed route/type before and after any approved change. Do not reset neighbors just to test route selection.',
      'تحقق من البحث عن الوجهة ومن المسار المثبّت ونوعه قبل أي تغيير معتمد وبعده. لا تعِد تهيئة الجيران فقط لاختبار الاختيار.',
    ),
    source: 'https://datatracker.ietf.org/doc/html/rfc2328#section-11',
  ),
  WiredFailureCase(
    id: 'wired-case-voice-ef-versus-queue',
    title: _l(
      'Voice is marked EF, but that does not prove priority queuing',
      'حزم الصوت موسومة EF؛ هذا لا يثبت دخول طابور الأولوية',
    ),
    signals: [
      'voice is marked ef but the priority queue is empty',
      'voice dscp ef but priority counters stay at zero',
      'voice is marked ef but still drops in the output queue',
      'الصوت موسوم ef لكن عداد طابور الاولوية لا يزيد',
      'حزم الصوت تحمل ef لكن طابور الاولوية فارغ',
    ],
    symptom: _l(
      'DSCP EF (46) is a marking, not direct evidence that the intended class admitted the traffic or had space. Measure class matches and drops on the actual egress during the same call.',
      'قيمة DSCP EF (‏46) وسم وليست دليلاً على دخول الفئة المقصودة أو توفر سعة. قِس فروق عدادات المطابقة والفقد على منفذ الخروج الفعلي خلال المكالمة نفسها.',
    ),
    lookalikes: _l(
      'The egress EF class is not increasing: check the policy direction, class match and where the mark was observed. Matched packets and priority exceed drops both increase: the class was selected; investigate its configured rate and offered traffic. Matches rise with no local drops: look further along the path.',
      'إذا لم يزد عداد فئة EF على الخروج، فافحص اتجاه السياسة وشروط المطابقة ومكان رصد الوسم. إذا زادت المطابقات وإسقاطات تجاوز حد الأولوية معاً، فالفئة اختيرت؛ افحص حد المعدل والحمل. زيادة المطابقات بلا إسقاطات محلية توجه الفحص إلى مرحلة أخرى.',
    ),
    observe: _l(
      'On supported IOS XE, take two snapshots of `show policy-map interface <egress> output`, before and during one test call. Compare policy direction, class match counters, class-default and drops. Check the same RTP flow’s DSCP just before the bottleneck where capture is available.',
      'على IOS XE عند توفر الأمر، خذ قراءتين من `show policy-map interface <egress> output` قبل مكالمة اختبارية وخلالها. قارن الاتجاه ومطابقات الفئة وclass-default والفقد. إن أمكن الالتقاط فافحص DSCP لتدفق RTP نفسه قبل الاختناق مباشرةً.',
    ),
    example: _l(
      'A lab call is observed as EF at ingress. During the call, the correct WAN output class matches 600 additional packets and its priority bandwidth-exceed counter rises by 38: classification worked locally, and this policy reports exceeding its rate. This is not an ingress trust failure.',
      'في المختبر تظهر حزم المكالمة بوسم EF عند الدخول. خلال المكالمة زاد عداد المطابقات على خروج WAN بمقدار 600 وعداد تجاوز معدل فئة الأولوية بمقدار 38؛ إذن نجح التصنيف محلياً وتشير السياسة إلى تجاوز حدها، لا إلى فقد الثقة عند الدخول.',
    ),
    fix: _l(
      'Repair classification or attachment only if it is wrong. If the measured class is over limit, review offered call load and approved reservation before adjusting it. Do not mark all traffic EF or remove existing controls.',
      'صحّح التصنيف أو مكان تطبيق السياسة فقط إذا ثبت خطؤه. إذا تجاوزت الفئة حدها، راجع حمل المكالمات والحجز المسموح قبل تغييره. لا تسم كل الحركة EF ولا تزل الضوابط القائمة.',
    ),
    verify: _l(
      'Repeat during a comparable load and compare counter deltas and call jitter/loss. If your simulator does not model these counters, record that limitation rather than claiming the queue was tested.',
      'أعد القياس عند حمل مماثل وقارن فروق العدادات وتذبذب التأخير والفقد. إذا لم يحاكِ البرنامج العدادات فسجّل القيد ولا تدّعِ اختبار الطابور.',
    ),
    source:
        'https://www.cisco.com/c/en/us/support/docs/routers/asr-1000-series-ios-xe-sd-wan/224129-troubleshoot-interface-packet-drops-in.pdf#page=4',
  ),
];
