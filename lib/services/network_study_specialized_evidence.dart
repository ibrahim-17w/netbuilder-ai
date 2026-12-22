import 'network_study_entry.dart';

/// Specific transport, timing and endpoint evidence gaps.
const List<NetworkStudyEntry> networkStudySpecializedEvidence = [
  NetworkStudyEntry(
    id: "special-evidence-gpon-ranging",
    title: "GPON ranging fails with usable optical receive power",
    titleAr: "فشل قياس GPON رغم أن قدرة الاستقبال الضوئي مقبولة",
    aliases: [
      "Why does a GPON optical network terminal fail ranging but show usable optical receive power?",
      "لماذا يفشل قياس التوقيت في GPON رغم قدرة استقبال ضوئية مقبولة؟",
      "GPON ranging fails with usable optical receive power lab evidence",
      "فشل قياس GPON رغم أن قدرة الاستقبال الضوئي مقبولة في المختبر",
    ],
    english:
        "The ONT reading is usually downstream receive evidence, not proof that the OLT receives the upstream ranging burst. Compare ONT activation state O3 versus O4, OLT-side burst evidence, and whether an equalization delay was assigned before calling the fiber healthy.",
    arabic:
        "غالبًا تقيس قراءة الطرف الضوئي الاستقبال النازل، ولا تثبت أن طرف الخط استقبل الدفعة الصاعدة اللازمة لقياس التوقيت. قارن مرحلتي التفعيل O3 وO4 ودليل الدفعة عند طرف الخط وتخصيص تأخير المعادلة قبل الحكم بسلامة وصلة الألياف.",
    sourceLabel:
        "ITU-T G.984.3 — GPON transmission convergence and ONU activation",
  ),
  NetworkStudyEntry(
    id: "special-evidence-gpon-equalization",
    title: "GPON equalization delay serves upstream slot alignment",
    titleAr: "تأخير المعادلة يضبط توقيت الفتحات الصاعدة في GPON",
    aliases: [
      "Why do GPON terminals on different fiber lengths need equalization delay?",
      "لماذا تحتاج أطراف GPON على مسافات مختلفة إلى تأخير المعادلة؟",
      "GPON equalization delay serves upstream slot alignment lab evidence",
      "تأخير المعادلة يضبط توقيت الفتحات الصاعدة في GPON في المختبر",
    ],
    english:
        "The OLT measures timing and assigns each ONU an equalization delay so its upstream bursts arrive in the expected windows. This is distinct from an optical power target or the application's round-trip latency.",
    arabic:
        "يقيس طرف الخط التوقيت ويعيّن لكل وحدة طرفية تأخير معادلة لكي تصل دفعاتها الصاعدة في نوافذها المنتظرة. يختلف ذلك عن هدف القدرة الضوئية أو زمن الاستجابة ذهابًا وإيابًا للتطبيق.",
    sourceLabel: "ITU-T G.984.3 — ONU ranging and equalization",
  ),
  NetworkStudyEntry(
    id: "special-evidence-evpn-df",
    title: "What the EVPN designated forwarder handles in each mode",
    titleAr: "مهام الممرر المعين في كل نمط من EVPN",
    aliases: [
      "How should an EVPN multihoming designated forwarder handle a single-active attachment during a maintenance handoff?",
      "Compare EVPN DF roles in single-active and all-active maintenance",
      "ما الفرق بين دور الممرر المعين في نمطي EVPN أثناء الصيانة؟",
      "What the EVPN designated forwarder handles in each mode lab evidence",
      "مهام الممرر المعين في كل نمط من EVPN في المختبر",
    ],
    english:
        "In an all-active Ethernet segment, DF controls overlay-to-segment BUM delivery; known unicast can use eligible active paths. In single-active mode, the active DF also handles unicast forwarding toward the segment. Compare known unicast and BUM as separate maintenance evidence.",
    arabic:
        "في المقطع ذي النشاط المتعدد يضبط الممرر المعيّن وصول البث العام والمتعدد والأحادي مجهول الوجهة من الشبكة التراكبية. يمكن للأحادي معلوم الوجهة استخدام المسارات النشطة المؤهلة. في النشاط المفرد يتولى الممرر النشط أيضًا تمرير الأحادي نحو المقطع. قارن النوعين منفصلين في أدلة الصيانة.",
    sourceLabel: "RFC 7432, RFC 8584, RFC 9785 — EVPN DF roles and preference",
  ),
  NetworkStudyEntry(
    id: "special-evidence-evpn-maintenance",
    title: "EVPN maintenance evidence per segment and service",
    titleAr: "أدلة صيانة EVPN لكل مقطع وخدمة",
    aliases: [
      "What evidence confirms a planned EVPN designated forwarder handover?",
      "ما الدليل على تسليم دور الممرر المعيّن أثناء صيانة EVPN؟",
      "EVPN maintenance evidence per segment and service lab evidence",
      "أدلة صيانة EVPN لكل مقطع وخدمة في المختبر",
    ],
    english:
        "In a lab, match Ethernet Segment Identifier, service, redundancy mode and operational DF before and after the planned change. A preference configuration is not an observed election result; record convergence and the expected delivery separately.",
    arabic:
        "طابق في المختبر معرّف مقطع إيثرنت والخدمة ونمط التكرار والممرر العامل قبل التغيير المخطط وبعده. إعداد الأفضلية ليس نتيجة انتخاب مرصودة؛ سجّل التقارب ووصول الحركة المتوقع كلًا على حدة.",
    sourceLabel: "RFC 9785 — Preference-Based EVPN DF Election",
  ),
  NetworkStudyEntry(
    id: "special-evidence-ptp-boundary",
    title: "Boundary clock has separate upstream and downstream timing roles",
    titleAr: "للساعة الحدّية أدوار توقيت مستقلة صعودًا ونزولًا",
    aliases: [
      "How to prove PTP boundary clock operation instead of transparent forwarding?",
      "كيف أثبت أن ساعة PTP حدية وليست مجرد تمرير شفاف؟",
      "Boundary clock has separate upstream and downstream timing roles lab evidence",
      "للساعة الحدّية أدوار توقيت مستقلة صعودًا ونزولًا في المختبر",
    ],
    english:
        "A boundary clock participates in an upstream PTP relationship and serves downstream ports from its synchronized clock. Record PTP domain, upstream parent and port state, then downstream timing role and observed offset; mere packet presence does not establish lock.",
    arabic:
        "تشارك الساعة الحدّية في علاقة توقيت صاعدة وتخدم المنافذ النازلة من ساعتها المتزامنة. سجّل نطاق PTP والمرجع الصاعد وحالة المنفذ ثم الدور النازل والانحراف المرصود؛ وجود الحزم وحده لا يثبت التزامن.",
    sourceLabel:
        "IEEE 1588; Cisco Catalyst IE3100 Precision Time Protocol guide",
  ),
  NetworkStudyEntry(
    id: "special-evidence-ptp-transparent",
    title: "PTP transparent clock correction versus endpoint offset",
    titleAr: "تصحيح الساعة الشفافة مقابل انحراف الطرف في PTP",
    aliases: [
      "What is the evidence that a PTP transparent clock increments correctionField rather than becoming a new timing master?",
      "Does transparent clock correction field show the destination's clock offset?",
      "هل يظهر حقل تصحيح الساعة الشفافة انحراف ساعة الوجهة؟",
      "PTP transparent clock correction versus endpoint offset lab evidence",
      "تصحيح الساعة الشفافة مقابل انحراف الطرف في PTP في المختبر",
    ],
    english:
        "A transparent clock adds applicable timing correction, including its residence time, to PTP forwarding. Compare matched packets on both sides in the same profile and domain; correction evidence is not a measurement of final receiver offset.",
    arabic:
        "تضيف الساعة الشفافة التصحيح الزمني المنطبق، بما فيه زمن بقاء الرسالة داخلها، أثناء تمرير PTP. قارن الحزم المطابقة عند الجانبين ضمن الإعداد والنطاق نفسيهما؛ دليل التصحيح لا يقيس الانحراف النهائي لساعة المستقبل.",
    sourceLabel: "IEEE 1588; Cisco Nexus 9000 Clock Management",
  ),
  NetworkStudyEntry(
    id: "special-evidence-srv6-dt46",
    title: "SRv6 End.DT46 chooses a FIB by inner address family",
    titleAr: "يختار SRv6 End.DT46 جدول التمرير حسب عائلة الحزمة الداخلية",
    aliases: [
      "Explain SRv6 End.DT46 decapsulation and which routing table is used next.",
      "اشرح إزالة التغليف في SRv6 End.DT46 واختيار جدول التوجيه التالي",
      "SRv6 End.DT46 chooses a FIB by inner address family lab evidence",
      "يختار SRv6 End.DT46 جدول التمرير حسب عائلة الحزمة الداخلية في المختبر",
    ],
    english:
        "End.DT46 is a final-segment behavior. It removes the outer IPv6 header and extension headers, then looks up the inner IPv4 destination in the SID-associated IPv4 table T4, or the inner IPv6 destination in its associated IPv6 table T6. Do not infer a global table from the outer route.",
    arabic:
        "يعمل End.DT46 كمقطع أخير. يزيل ترويسة IPv6 الخارجية وترويساتها الممتدة، ثم يبحث عن وجهة IPv4 الداخلية في جدول T4 المرتبط بمعرّف المقطع أو وجهة IPv6 الداخلية في جدول T6 المرتبط به. لا تستنتج الجدول العام من المسار الخارجي.",
    sourceLabel: "RFC 8986 §4.9 — SRv6 End.DT46",
  ),
  NetworkStudyEntry(
    id: "special-evidence-fc-slow-shared",
    title: "Fibre Channel credit starvation across shared buffers",
    titleAr: "نفاد أرصدة Fibre Channel عبر مخازن مشتركة",
    aliases: [
      "Describe Fibre Channel slow-drain credit starvation when multiple ports share a buffer pool.",
      "اشرح نفاد أرصدة Fibre Channel عند بطء الاستقبال واشتراك المنافذ في مخزن",
      "Fibre Channel credit starvation across shared buffers lab evidence",
      "نفاد أرصدة Fibre Channel عبر مخازن مشتركة في المختبر",
    ],
    english:
        "A slow receiver returns buffer-to-buffer credits late, so its upstream egress can wait with frames pending. If the platform shares buffers or queues, those frames can contribute to loss of headroom for other flows. Confirm shared resources, direction, and coincident counter deltas; simultaneous waits alone do not establish a common cause.",
    arabic:
        "يعيد المستقبل البطيء أرصدة المخازن بين الطرفين متأخرًا، فينتظر منفذ الخروج الصاعد مع وجود إطارات معلقة. إذا تشاركت المنصة المخازن أو الطوابير فقد تستهلك الإطارات هامش تدفقات أخرى. تحقق من الموارد المشتركة والاتجاه وتزامن فروق العدادات؛ الانتظار المتزامن وحده لا يثبت سببًا مشتركًا.",
    sourceLabel:
        "Cisco MDS Slow-Drain Device Detection and SAN Congestion Prevention",
  ),
  NetworkStudyEntry(
    id: "special-evidence-fc-txwait",
    title: "Fibre Channel TxWait duration versus link error counters",
    titleAr: "مدة TxWait مقابل عدادات أخطاء وصلة Fibre Channel",
    aliases: [
      "Is Fibre Channel TxWait proof of a damaged optical link?",
      "هل يثبت ارتفاع TxWait في Fibre Channel تلف وصلة الألياف؟",
      "Fibre Channel TxWait duration versus link error counters lab evidence",
      "مدة TxWait مقابل عدادات أخطاء وصلة Fibre Channel في المختبر",
    ],
    english:
        "On Cisco MDS, TxWait describes time unable to transmit because transmit credits were unavailable. Compare interval deltas with outstanding traffic and separately inspect physical link errors. Credit waiting does not by itself diagnose damaged optics or identify the original slow peer.",
    arabic:
        "يصف TxWait في Cisco MDS زمن تعذّر الإرسال لغياب أرصدة الإرسال. قارن فروق العدادات خلال الفترة بالحركة المعلقة، وافحص أخطاء الوصلة المادية منفصلة. انتظار الرصيد لا يشخص تلف الألياف ولا يحدد الطرف البطيء الأصلي وحده.",
    sourceLabel:
        "Cisco MDS Slow-Drain Device Detection and SAN Congestion Prevention",
  ),
  NetworkStudyEntry(
    id: "special-evidence-docsis-profile",
    title: "DOCSIS upstream profile versus occupied capacity",
    titleAr: "ملف الإرسال الصاعد مقابل انشغال السعة في DOCSIS",
    aliases: [
      "How should a CableLabs DOCSIS upstream profile change show up in corrected codewords versus channel utilization?",
      "Does a DOCSIS upstream OFDMA profile change prove congestion?",
      "هل يثبت تغير ملف OFDMA الصاعد في DOCSIS حدوث ازدحام؟",
      "DOCSIS upstream profile versus occupied capacity lab evidence",
      "ملف الإرسال الصاعد مقابل انشغال السعة في DOCSIS في المختبر",
    ],
    english:
        "An upstream DOCSIS OFDMA profile defines transmission characteristics such as modulation over minislots. Utilization describes occupancy across a measured interval. Compare profile, quality counters and scheduler occupancy in aligned samples; a profile fallback alone does not prove peak demand.",
    arabic:
        "يحدد ملف OFDMA الصاعد خصائص الإرسال مثل التضمين في الفتحات الصغيرة. يصف الاستغلال الإشغال خلال فترة قياس. طابق الملف وعدادات الجودة وإشغال المجدول ضمن عينات متزامنة؛ التراجع إلى ملف آخر لا يثبت ذروة الطلب وحده.",
    sourceLabel:
        "CableLabs DOCSIS 3.1 Profile Management Application Technical Report",
  ),
  NetworkStudyEntry(
    id: "special-evidence-pd-renew",
    title:
        "DHCPv6 delegated prefix renewal is separate from link-local reachability",
    titleAr: "تجديد البادئة المفوضة في DHCPv6 مستقل عن عنونة الوصلة المحلية",
    aliases: [
      "Why does an IPv6 delegated prefix rotate when my router restarts but the WAN link-local address stays the same?",
      "Why does DHCPv6 prefix renewal fail while link-local still works?",
      "لماذا يفشل تجديد بادئة DHCPv6 مع بقاء الاتصال المحلي؟",
      "DHCPv6 delegated prefix renewal is separate from link-local reachability lab evidence",
      "تجديد البادئة المفوضة في DHCPv6 مستقل عن عنونة الوصلة المحلية في المختبر",
    ],
    english:
        "Link-local reachability does not prove that the server renewed the IA_PD. Check the delegated prefix and lifetimes in the Renew/Reply exchange, then distinguish a missing reply at T1 from later Rebind and prefix expiry. T1 is not itself the expiry timer.",
    arabic:
        "لا يثبت الوصول المحلي أن الخادم جدّد IA_PD. افحص البادئة المفوضة وأعمارها في تبادل التجديد والرد، ثم ميّز غياب الرد عند T1 عن إعادة الربط اللاحقة وانتهاء البادئة. لا يمثل T1 مؤقت الانتهاء نفسه.",
    sourceLabel: "RFC 9915 — DHCPv6 Prefix Delegation and Renew/Rebind",
  ),
  NetworkStudyEntry(
    id: "special-evidence-nbiot-dlms",
    title: "NB-IoT paging evidence is separate from DLMS meter transactions",
    titleAr: "دليل النداء في NB-IoT مستقل عن معاملات عداد DLMS",
    aliases: [
      "Why do DLMS smart meter traffic counters rise after changing the NB-IoT paging cycle?",
      "Can NB-IoT paging counters explain failed DLMS smart meter reads?",
      "هل تفسر عدادات نداء NB-IoT فشل قراءة عدادات DLMS الذكية؟",
      "NB-IoT paging evidence is separate from DLMS meter transactions lab evidence",
      "دليل النداء في NB-IoT مستقل عن معاملات عداد DLMS في المختبر",
    ],
    english:
        "Paging is cellular reachability signaling and may depend on the device's paging schedule. A DLMS/COSEM meter read is an application transaction. Match device identity and times across paging, connectivity and meter association or response evidence before assigning cause; aggregate counters alone cannot do so.",
    arabic:
        "النداء إشارات وصول خلوية وقد يعتمد على جدول نداء الجهاز. قراءة عداد DLMS/COSEM معاملة تطبيقية. طابق هوية الجهاز والأزمنة عبر النداء والاتصال ودليل ارتباط العداد أو رده قبل تحديد السبب؛ لا تكفي العدادات المجمعة لذلك.",
    sourceLabel: "3GPP TS 36.304 §7.1; IEC 62056 DLMS/COSEM suite",
  ),
];
