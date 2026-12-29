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
        "Match the DHCPv4 transaction ID (xid), client hardware address or client identifier where present, and time window, not just the offered IP. In a relayed exchange, the server-facing request can have a nonzero giaddr even though the original client's request had zero. An OFFER leaving the server toward the relay is not an OFFER seen by the client. Compare the client-facing capture for that transaction. A different client or xid is a separate lead, not proof of where this offer disappeared.",
    arabic:
        "طابق معرّف معاملة DHCPv4 ‏(xid) وعنوان عتاد العميل أو معرّفه حيث يتوفر، ضمن الفترة الزمنية نفسها، لا بعنوان IP المعروض وحده. قد يضع المرحّل عنواناً غير صفري في giaddr في النسخة المتجهة للخادم بينما كان صفراً في طلب العميل الأصلي. رؤية OFFER يغادر الخادم نحو المرحّل لا تعني وصوله إلى العميل. طابق المعاملة نفسها في الالتقاط على جهة العميل. اختلاف العميل أو xid لا يحدد أين اختفى هذا العرض.",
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
