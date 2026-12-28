/// Original bilingual cases. Each key replaces one matching Form A case.
const Map<String, Map<String, Object>> retakeAssessmentBank = {
  "r-vlsm-exact-capacity": {
    "id": "b-lan-alignment",
    "domain": "addressing",
    "contextEn":
        "The lab owns 10.90.7.0/24. The blocks 10.90.7.0/26 and 10.90.7.64/27 are occupied. A new LAN needs 28 endpoints plus a gateway.",
    "contextAr":
        "يمتلك المختبر ‎10.90.7.0/24‎. الكتلتان ‎10.90.7.0/26‎ و‎10.90.7.64/27‎ مشغولتان. تحتاج الشبكة الجديدة إلى 28 جهازاً وبوابة.",
    "stemEn":
        "What is the lowest free block with the smallest sufficient allocation, and its last usable address?",
    "stemAr":
        "ما أول كتلة حرة بأصغر حجم كافٍ، وما آخر عنوان قابل للاستخدام فيها؟",
    "optionsEn": [
      "10.90.7.96/28 | 10.90.7.110",
      "10.90.7.96/27 | 10.90.7.126",
      "10.90.7.128/27 | 10.90.7.158",
      "10.90.7.96/27 | 10.90.7.127",
    ],
    "optionsAr": [
      "10.90.7.96/28 | 10.90.7.110",
      "10.90.7.96/27 | 10.90.7.126",
      "10.90.7.128/27 | 10.90.7.158",
      "10.90.7.96/27 | 10.90.7.127",
    ],
    "correct": 1,
    "explanationEn":
        "A /27 provides 30 host addresses. The first free aligned block begins at .96 and ends at broadcast .127.",
    "explanationAr":
        "توفر ‎/27‎ ثلاثين عنواناً للمضيفين. تبدأ أول كتلة حرة على الحد الصحيح عند ‎.96‎ وتنتهي بعنوان البث ‎.127‎.",
    "sourceUrl": "https://www.rfc-editor.org/rfc/rfc4632",
  },
  "r-ipv6-site-index": {
    "id": "b-ipv6-lan-block",
    "domain": "addressing",
    "contextEn":
        "The site prefix is 2001:db8:42:2b00::/56. A branch allocation begins at 2001:db8:42:2b20::/59.",
    "contextAr":
        "بادئة الموقع هي ‎2001:db8:42:2b00::/56‎. يبدأ تخصيص الفرع عند ‎2001:db8:42:2b20::/59‎.",
    "stemEn":
        "What is the highest /64 prefix included in this branch allocation?",
    "stemAr": "ما أعلى بادئة ‎/64‎ تدخل ضمن تخصيص هذا الفرع؟",
    "optionsEn": [
      "2001:db8:42:2b2f::/64",
      "2001:db8:42:2b40::/64",
      "2001:db8:42:2bff::/64",
      "2001:db8:42:2b3f::/64",
    ],
    "optionsAr": [
      "2001:db8:42:2b2f::/64",
      "2001:db8:42:2b40::/64",
      "2001:db8:42:2bff::/64",
      "2001:db8:42:2b3f::/64",
    ],
    "correct": 3,
    "explanationEn":
        "A /59 contains 32 /64s. Starting at hexadecimal 2b20, the final subnet is 2b3f; 2b40 starts the next block.",
    "explanationAr":
        "تتضمن ‎/59‎ اثنتين وثلاثين بادئة ‎/64‎. يبدأ العد الست عشري عند ‎2b20‎ وينتهي عند ‎2b3f‎، وتبدأ الكتلة التالية عند ‎2b40‎.",
    "sourceUrl": "https://www.rfc-editor.org/rfc/rfc4291",
  },
  "r-ipv4-installed-forwarding": {
    "id": "b-prefix-boundary",
    "domain": "routing",
    "contextEn":
        "Installed routes for the lab: 0.0.0.0/0 → R4; 198.51.100.0/24 → R2; 198.51.100.96/27 → R3. All next hops are usable.",
    "contextAr":
        "المسارات المثبتة في المختبر: ‎0.0.0.0/0‎ عبر R4؛ و‎198.51.100.0/24‎ عبر R2؛ و‎198.51.100.96/27‎ عبر R3. كل القفزات التالية متاحة.",
    "stemEn":
        "Which next hops carry packets to 198.51.100.126 and 198.51.100.130, respectively?",
    "stemAr":
        "عبر أي قفزتين تمر الحزم إلى ‎198.51.100.126‎ ثم ‎198.51.100.130‎، على الترتيب؟",
    "optionsEn": ["R2 / R3", "R2 / R2", "R3 / R2", "R3 / R4"],
    "optionsAr": ["R2 / R3", "R2 / R2", "R3 / R2", "R3 / R4"],
    "correct": 2,
    "explanationEn":
        "The /27 spans .96 to .127, so .126 uses R3. The second destination is outside /27 but inside /24.",
    "explanationAr":
        "تمتد ‎/27‎ من ‎.96‎ إلى ‎.127‎، لذا يستخدم ‎.126‎ المسار عبر R3. يقع العنوان الثاني خارج ‎/27‎ وداخل ‎/24‎.",
    "sourceUrl": "https://www.rfc-editor.org/rfc/rfc1812",
  },
  "r-ospf-outbound-cost": {
    "id": "b-ospf-two-paths",
    "domain": "routing",
    "contextEn":
        "All three OSPF paths from R1 to the same destination prefix are usable intra-area paths. Output shows the constituent costs: via R2: 8 + 11; via R3: 13 + 6; via R4: 17 + 5. R1 allows up to four equal-cost next hops.",
    "contextAr":
        "مسارات OSPF الثلاثة من R1 إلى البادئة نفسها متاحة وداخل المنطقة نفسها. تكاليف الوصلات: عبر R2 هي ‎8 + 11‎؛ وعبر R3 هي ‎13 + 6‎؛ وعبر R4 هي ‎17 + 5‎. يسمح R1 بأربع قفزات تالية متساوية التكلفة.",
    "stemEn": "Which next hops can be installed for this prefix?",
    "stemAr": "ما القفزات التالية التي يمكن تثبيتها لهذه البادئة؟",
    "optionsEn": ["R2 only", "R2 and R3", "R2 and R4", "All three"],
    "optionsAr": ["R2 فقط", "R2 وR3", "R2 وR4", "الثلاثة"],
    "correct": 1,
    "explanationEn":
        "The totals are 19, 19 and 22. Only the two tied lowest costs qualify.",
    "explanationAr":
        "المجاميع هي 19 و19 و22. يتأهل المساران المتساويان ذوا التكلفة الأقل فقط.",
    "sourceUrl": "https://www.rfc-editor.org/rfc/rfc2328",
  },
  "o-trunk-campus-allowlist": {
    "id": "b-trunk-forwarding-evidence",
    "domain": "switching",
    "contextEn":
        "A trunk output shows VLAN 37 in “allowed” and “allowed and active,” but not “forwarding and not pruned.” VLAN 58 appears in all three lists. No spanning-tree or pruning output has been collected.",
    "contextAr":
        "يظهر VLAN 37 في قائمتي «المسموح» و«المسموح والنشط»، لكنه يغيب عن قائمة «التمرير وغير المُزال». يظهر VLAN 58 في القوائم الثلاث. لم تُجمع مخرجات الشجرة الممتدة أو الإزالة بعد.",
    "stemEn": "What is the strongest conclusion supported by this output?",
    "stemAr": "ما أقوى استنتاج تدعمه هذه المخرجات؟",
    "optionsEn": [
      "VLAN 37 is missing from the allowed list.",
      "VLAN 37 must be missing from the switch database.",
      "VLAN 37 is not shown forwarding on this trunk; check its spanning-tree and pruning state before deciding why.",
      "VLAN 58 cannot use this trunk.",
    ],
    "optionsAr": [
      "يغيب VLAN 37 عن قائمة المسموح.",
      "لا بد أن VLAN 37 غير موجود في قاعدة بيانات المبدّل.",
      "لا يظهر VLAN 37 في حالة التمرير على هذه الوصلة؛ افحص الشجرة الممتدة وحالة الإزالة قبل تحديد السبب.",
      "لا يمكن لـ VLAN 58 استخدام هذه الوصلة.",
    ],
    "correct": 2,
    "explanationEn":
        "The two earlier lists are not proof of current forwarding; the third list does not distinguish the exact cause of absence.",
    "explanationAr":
        "لا تثبت القائمتان الأوليان حالة التمرير الحالية، ولا تحدد القائمة الثالثة وحدها سبب الغياب.",
    "sourceUrl":
        "https://www.cisco.com/c/en/us/td/docs/switches/lan/c9000/lyr2-fwd/vlan/vlan-configuration-guide/configure-vlan-trunks.html",
  },
  "o-lacp-initiation": {
    "id": "b-bundle-member-evidence",
    "domain": "switching",
    "contextEn":
        "A Cisco switch summary reads “Po12(SU) LACP Gi1/0/7(P) Gi1/0/8(s)”. The legend says P = bundled and s = suspended. Both links show physical carrier.",
    "contextAr":
        "يعرض ملخص المبدّل ‎Po12(SU) LACP Gi1/0/7(P) Gi1/0/8(s)‎. يوضح المفتاح أن P يعني عضواً في التجميع وأن s يعني موقوفاً. توجد إشارة مادية على الوصلتين.",
    "stemEn":
        "Before changing configuration, what should the incident handover record?",
    "stemAr": "قبل تغيير الإعدادات، ماذا يجب تدوينه في تسليم الحادثة؟",
    "optionsEn": [
      "Both links are carrying bundle traffic because they show carrier.",
      "The bundle has one confirmed member; compare the suspended port’s local and peer configuration.",
      "No member is bundled, so rebuild the port channel.",
      "The summary proves the peer is set to LACP passive.",
    ],
    "optionsAr": [
      "تحمل الوصلتان حركة التجميع لأن الإشارة المادية موجودة.",
      "يوجد عضو واحد مؤكد في التجميع؛ قارن إعدادات المنفذ الموقوف محلياً وعلى الطرف المقابل.",
      "لا يوجد عضو في التجميع؛ أعد إنشاء القناة.",
      "يثبت الملخص أن الطرف المقابل يعمل في وضع LACP السلبي.",
    ],
    "correct": 1,
    "explanationEn":
        "Only Gi1/0/7 is marked bundled. Physical carrier does not prove membership and the summary does not identify the peer mode.",
    "explanationAr":
        "المنفذ ‎Gi1/0/7‎ وحده موسوم بأنه ضمن التجميع. لا تثبت الإشارة المادية العضوية، ولا يكشف الملخص وضع الطرف المقابل.",
    "sourceUrl":
        "https://www.cisco.com/c/en/us/support/docs/lan-switching/etherchannel/12023-4.html",
  },
  "r-relay-client-scope": {
    "id": "b-pool-exhaustion",
    "domain": "services",
    "contextEn":
        "A DHCP server report for a classroom shows pool 192.0.2.34–192.0.2.46 inclusive. Addresses .34–.37 are excluded. The remaining pool has eight active leases and one declined address still unavailable. The discover reaches the right pool.",
    "contextAr":
        "يعرض تقرير DHCP للمختبر نطاقاً يشمل ‎192.0.2.34–192.0.2.46‎. العناوين ‎.34–.37‎ مستثناة، وفي الباقي ثمانية عقود نشطة وعنوان مرفوض لا يزال غير متاح. يصل طلب الاكتشاف إلى النطاق الصحيح.",
    "stemEn":
        "How many addresses can this pool assign to additional clients right now?",
    "stemAr": "كم عنواناً يستطيع هذا النطاق تخصيصه لأجهزة إضافية الآن؟",
    "optionsEn": ["0", "1", "4", "5"],
    "optionsAr": ["0", "1", "4", "5"],
    "correct": 0,
    "explanationEn":
        "There are 13 addresses inclusive, 9 after exclusions, and zero left after the 8 leases and 1 declined address.",
    "explanationAr":
        "النطاق يضم 13 عنواناً شاملاً الحدين، يبقى 9 بعد الاستثناءات، ولا يبقى شيء بعد العقود الثمانية والعنوان المرفوض.",
    "sourceUrl": "https://www.rfc-editor.org/rfc/rfc2131",
  },
  "r-dns-ttl-cutover": {
    "id": "b-dns-negative-cache",
    "domain": "services",
    "contextEn":
        "At 10:00 a recursive resolver cached NXDOMAIN for lab.example with an effective negative TTL of 180 seconds. At 10:01 the authoritative server starts serving an A answer. No cache flush, serve-stale behavior, or other client cache is in use.",
    "contextAr":
        "عند الساعة 10:00 خزّن المحلّل التكراري رد NXDOMAIN للاسم lab.example بمدة صلاحية سلبية فعلية قدرها 180 ثانية. عند 10:01 بدأ الخادم المرجعي بتقديم سجل A. لا يوجد مسح للذاكرة المؤقتة أو تقديم لردود منتهية أو تخزين مؤقت آخر على العميل.",
    "stemEn":
        "What can the resolver return for a query at 10:02:30, and when does that negative entry expire?",
    "stemAr":
        "ماذا يمكن للمحلّل أن يعيد عند ‎10:02:30‎، ومتى تنتهي صلاحية السجل السلبي؟",
    "optionsEn": [
      "The new A answer is required immediately at 10:01.",
      "Cached NXDOMAIN until 10:04.",
      "A referral until 10:03.",
      "Cached NXDOMAIN; it expires at 10:03.",
    ],
    "optionsAr": [
      "يجب إعادة سجل A الجديد فوراً عند ‎10:01‎.",
      "رد NXDOMAIN مخزن حتى ‎10:04‎.",
      "إحالة حتى ‎10:03‎.",
      "رد NXDOMAIN مخزن؛ تنتهي صلاحيته عند ‎10:03‎.",
    ],
    "correct": 3,
    "explanationEn":
        "The effective negative TTL started at 10:00, not when the authoritative record was created.",
    "explanationAr":
        "بدأت مدة الصلاحية السلبية الفعلية عند ‎10:00‎، وليس عند إنشاء السجل على الخادم المرجعي.",
    "sourceUrl": "https://www.rfc-editor.org/rfc/rfc2308",
  },
  "o-crc-rate-evidence": {
    "id": "b-interface-discards",
    "domain": "operations",
    "contextEn":
        "Two polls on the same interface, with no reboot or counter discontinuity: at 09:00 outDiscards=125, outErrors=4; at 09:05 outDiscards=155, outErrors=4.",
    "contextAr":
        "قراءتان للمنفذ نفسه دون إعادة تشغيل أو انقطاع العدادات: عند ‎09:00‎ كان outDiscards=125 وoutErrors=4؛ وعند ‎09:05‎ أصبح outDiscards=155 وبقي outErrors=4.",
    "stemEn": "Which observation belongs in the incident report?",
    "stemAr": "أي ملاحظة يجب تدوينها في تقرير الحادثة؟",
    "optionsEn": [
      "30 additional outbound discards, no increase in outbound errors; investigate queue and policy evidence.",
      "30 additional outbound errors; the cable is proven faulty.",
      "155 new discards occurred during the five-minute window.",
      "No traffic was discarded because outErrors did not increase.",
    ],
    "optionsAr": [
      "زادت حالات الإسقاط الصادر بمقدار 30 دون زيادة في أخطاء الإرسال؛ افحص أدلة الطوابير والسياسات.",
      "زادت أخطاء الإرسال بمقدار 30 ويثبت ذلك تلف الكابل.",
      "حدثت 155 حالة إسقاط جديدة خلال نافذة الدقائق الخمس.",
      "لم تُسقط أي حركة مرور لأن outErrors لم يزد.",
    ],
    "correct": 0,
    "explanationEn":
        "Counters are cumulative. The observed change is +30 discards and +0 errors. Neither counter alone proves a device-specific cause.",
    "explanationAr":
        "العدادات تراكمية. التغيّر المرصود هو 30 حالة إسقاط و0 أخطاء جديدة. لا يثبت أي منهما وحده السبب على الجهاز.",
    "sourceUrl": "https://www.rfc-editor.org/rfc/rfc2863",
  },
  "o-ai-stale-uplink": {
    "id": "b-log-time-normalization",
    "domain": "operations",
    "contextEn":
        "An incident timeline contains two trusted synchronized timestamps: link down at 2026-10-06T14:56:00+03:00 and route withdrawal at 2026-10-06T11:57:00Z. No other path evidence has been reviewed.",
    "contextAr":
        "يتضمن الخط الزمني طابعين موثوقين من ساعتين متزامنتين: سقوط الوصلة عند ‎2026-10-06T14:56:00+03:00‎ وسحب المسار عند ‎2026-10-06T11:57:00Z‎. لم تُراجع أدلة المسار الأخرى.",
    "stemEn": "What is the defensible timeline statement?",
    "stemAr": "ما العبارة التي يمكن إثباتها من الخط الزمني؟",
    "optionsEn": [
      "The withdrawal came first by 2 hours 59 minutes.",
      "The events were simultaneous.",
      "The link went down 1 minute before withdrawal; order by itself does not prove causation.",
      "The link went down 1 minute after withdrawal.",
    ],
    "optionsAr": [
      "حدث سحب المسار أولاً بفارق ساعتين و59 دقيقة.",
      "وقع الحدثان في اللحظة نفسها.",
      "سقطت الوصلة قبل سحب المسار بدقيقة؛ الترتيب وحده لا يثبت السببية.",
      "سقطت الوصلة بعد سحب المسار بدقيقة.",
    ],
    "correct": 2,
    "explanationEn":
        "14:56 at UTC+03:00 is 11:56 UTC, one minute before 11:57 UTC. Compare the actual routing evidence before asserting cause.",
    "explanationAr":
        "تعادل ‎14:56‎ بتوقيت ‎UTC+03:00‎ الساعة ‎11:56‎ بالتوقيت العالمي، قبل ‎11:57‎ بدقيقة. قارن أدلة التوجيه قبل الجزم بالسبب.",
    "sourceUrl": "https://www.rfc-editor.org/rfc/rfc5424",
  },
};
