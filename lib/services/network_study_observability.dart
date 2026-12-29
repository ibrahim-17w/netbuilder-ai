import 'network_study_entry.dart';

/// Bilingual network inventory, telemetry and change-evidence practice.
const List<NetworkStudyEntry> networkStudyObservability = [
  NetworkStudyEntry(
    id: "observability-asset-role",
    title: "Asset ID vs role vs display name",
    titleAr: "معرّف الأصل والدور والاسم الظاهر",
    aliases: [
      "Which inventory key belongs in change history?",
      "ما المعرّف المناسب لسجل التغيير؟",
    ],
    english:
        "Use a persistent asset key; keep role and human-readable name as changeable fields. A newly reused name is not automatically the old asset.",
    arabic:
        "استخدم معرّف أصل ثابتًا واجعل الدور والاسم الظاهر قابلين للتغيير. إعادة استخدام الاسم لا تعني أن الأصل هو نفسه.",
    sourceLabel: "RFC 6933 ENTITY-MIB",
  ),
  NetworkStudyEntry(
    id: "observability-asset-members",
    title: "Stack inventory counts chassis and members separately",
    titleAr: "جرد المكدس يفصل الهيكل عن أعضائه",
    aliases: [
      "How to count members in a logical switch stack?",
      "كيف نعد الأعضاء داخل محوّل منطقي مكدّس؟",
    ],
    english:
        "Record one logical management endpoint and each physical member separately. This prevents undercounting replaceable units or treating all members as independent management endpoints.",
    arabic:
        "سجّل نقطة إدارة منطقية واحدة وكل عضو مادي على حدة. يمنع ذلك نقص جرد الوحدات القابلة للاستبدال أو اعتبار كل عضو نقطة إدارة مستقلة.",
    sourceLabel: "RFC 6933 ENTITY-MIB",
  ),
  NetworkStudyEntry(
    id: "observability-asset-slot-empty",
    title: "An empty slot is not necessarily an installed module",
    titleAr: "الخانة الفارغة ليست بالضرورة وحدة مركبة",
    aliases: [
      "Why does inventory show a slot without a module?",
      "لماذا يعرض الجرد خانة دون وحدة؟",
    ],
    english:
        "Keep the containment hierarchy separate from installed parts. Reserve cooling, power, and software-support checks for actual candidate modules rather than counting every slot as capacity.",
    arabic:
        "افصل التسلسل المادي للخانات عن الوحدات المركبة. افحص التبريد والطاقة ودعم البرمجيات للوحدات المرشحة بدل اعتبار كل خانة سعة جاهزة.",
    sourceLabel: "RFC 6933 ENTITY-MIB; vendor platform installation manuals",
  ),
  NetworkStudyEntry(
    id: "observability-asset-serial-case",
    title: "Serial numbers should not be inferred from informal labels",
    titleAr: "لا تستنتج الرقم التسلسلي من ملصق غير رسمي",
    aliases: [
      "Room labels match but serial numbers differ",
      "الملصقات متطابقة لكن الأرقام التسلسلية مختلفة",
    ],
    english:
        "Treat a serial value from hardware evidence and a field label as separate fields. Keep both when reconciling conflicting records and record how each identifier was observed.",
    arabic:
        "اعتبر الرقم التسلسلي المأخوذ من الجهاز وملصق الموقع حقلين مختلفين. احتفظ بهما عند تسوية التعارض وسجّل طريقة رصد كل منهما.",
    sourceLabel: "RFC 6933 ENTITY-MIB",
  ),
  NetworkStudyEntry(
    id: "observability-asset-spare-status",
    title: "A spare is not installed or immediately serviceable",
    titleAr: "القطعة الاحتياطية ليست مركبة ولا جاهزة بالضرورة",
    aliases: [
      "Count ready spares versus total storeroom stock",
      "حساب القطع الجاهزة مقابل كامل مخزون المستودع",
    ],
    english:
        "Separate installed, ready spare, held for repair, and incompatible status. Capacity promises should count only stock compatible with the exact platform and software, not the sum of storeroom items.",
    arabic:
        "افصل بين المركب والجاهز احتياطيًا وتحت الإصلاح وغير المتوافق. لا تحتسب في وعود السعة إلا ما يوافق المنصة والبرمجيات المطلوبة.",
    sourceLabel: "NIST SP 800-53 CM-8 System Component Inventory",
  ),
  NetworkStudyEntry(
    id: "observability-asset-patch-panel",
    title: "A patch panel spans two records without being a switch",
    titleAr: "لوحة التوصيل تربط سجلين وليست محوّلًا",
    aliases: [
      "How to document a patch panel in a cable path?",
      "كيف نوثّق لوحة توصيل داخل مسار كابل؟",
    ],
    english:
        "Document each accessible cable end and the passive cross-connect. Do not give the panel a switching role; this preserves both physical route detail and logical connectivity.",
    arabic:
        "وثّق كل طرف متاح للكابل والربط السلبي بينهما. لا تمنح اللوحة دور تبديل الشبكة؛ وبذلك تحتفظ بتفاصيل المسار المادي والمنطقي.",
    sourceLabel: "ANSI/TIA-606 infrastructure administration standard",
  ),
  NetworkStudyEntry(
    id: "observability-asset-cable-lifecycle",
    title: "Mark disconnected cables instead of deleting history",
    titleAr: "سجّل فصل الكابل دون حذف تاريخه",
    aliases: [
      "How to record a decommissioned cable label?",
      "كيف نسجّل كابلًا فُصل من الخدمة؟",
    ],
    english:
        "Retire the circuit record with the removal date and destination status, rather than reusing its identifier immediately. This keeps past incident notes and diagrams interpretable.",
    arabic:
        "أحِل سجل الوصلة إلى التقاعد مع تاريخ الإزالة وحالة الطرفين بدل إعادة معرّفها فورًا. يحافظ ذلك على قابلية فهم المخططات وتقارير الحوادث الماضية.",
    sourceLabel: "ANSI/TIA-606 infrastructure administration standard",
  ),
  NetworkStudyEntry(
    id: "observability-asset-ifindex-rebind",
    title: "An interface index is not a permanent asset identifier",
    titleAr: "فهرس الواجهة ليس معرّف أصل دائمًا",
    aliases: [
      "How should polling rebind after module replacement?",
      "كيف نعيد ربط الرصد بعد تبديل وحدة؟",
    ],
    english:
        "Reconcile the interface with name, role, physical containment and replacement records before merging history. An index from one management session is not permanent proof of the same physical port.",
    arabic:
        "طابق الواجهة بالاسم والدور والموقع داخل الهيكل وسجل الاستبدال قبل دمج التاريخ. فهرس جلسة إدارة واحدة لا يثبت أن المنفذ المادي هو نفسه دائمًا.",
    sourceLabel: "RFC 2863 IF-MIB; RFC 6933 ENTITY-MIB",
  ),
  NetworkStudyEntry(
    id: "observability-asset-observed-intended",
    title:
        "Intended configuration and operational state answer different questions",
    titleAr: "الإعداد المقصود والحالة التشغيلية يجيبان عن سؤالين مختلفين",
    aliases: [
      "Why preserve both intended and operational records?",
      "لماذا نحفظ السجل المقصود والتشغيلي؟",
    ],
    english:
        "Intended configuration records what should be used; operational state shows what actually took effect, including dynamic state. Compare with timestamps and never treat a pending intended value as operating evidence.",
    arabic:
        "يسجل الإعداد المقصود ما ينبغي استخدامه، بينما تظهر الحالة التشغيلية ما طُبّق فعليًا بما فيه الديناميكي. قارن مع أوقات الرصد ولا تعتبر قيمة معلّقة دليل تشغيل.",
    sourceLabel: "RFC 8342 NMDA",
  ),
  NetworkStudyEntry(
    id: "observability-asset-address-range-reserved",
    title: "Document reservations without counting them as occupied",
    titleAr: "وثّق حجز العناوين دون اعتبارها مشغولة",
    aliases: [
      "Why separate reserved and allocated addresses in IPAM?",
      "لماذا نفصل العناوين المحجوزة عن المخصصة؟",
    ],
    english:
        "A planned reservation keeps capacity available for a purpose; an allocation commits it to a consumer. Track both states and report usable free capacity after subtracting ranges intentionally held aside.",
    arabic:
        "يبقي الحجز المخطط السعة متاحة لغرض معين، أما التخصيص فيسندها لمستهلك. سجّل الحالتين واحسب السعة الحرة القابلة للاستخدام بعد استبعاد النطاقات المحجوزة.",
    sourceLabel: "RFC 7020 Internet Numbers Registry System; RFC 2131 DHCP",
  ),
  NetworkStudyEntry(
    id: "observability-asset-prefix-authority",
    title: "Keep an authoritative owner for each delegated prefix",
    titleAr: "عيّن مالكًا مرجعيًا لكل نطاق عناوين مفوَّض",
    aliases: [
      "Who approves an address block carve-out?",
      "من يوافق على اقتطاع جزء من نطاق عناوين؟",
    ],
    english:
        "Identify the parent pool, delegated range, responsible owner and review date. A subnet appearing in a diagram is not evidence that its allocation was approved or registered.",
    arabic:
        "حدد النطاق الأب والجزء المفوّض والجهة المسؤولة وتاريخ المراجعة. ظهور شبكة فرعية في الرسم لا يثبت موافقة تخصيصها أو تسجيلها.",
    sourceLabel: "RFC 7020 Internet Numbers Registry System",
  ),
  NetworkStudyEntry(
    id: "observability-asset-renumber-old-record",
    title: "Keep both address lifecycles visible during renumbering",
    titleAr: "حافظ على ظهور دورتي العنوان القديم والجديد أثناء إعادة الترقيم",
    aliases: [
      "How to document old and new address overlap?",
      "كيف نوثق تداخل استخدام العنوان القديم والجديد؟",
    ],
    english:
        "Give old and new prefixes deliberate activation, deprecation, and withdrawal dates. This distinguishes expected coexistence from stale references and prevents reuse before dependent records expire.",
    arabic:
        "امنح البادئات القديمة والجديدة مواعيد تفعيل وإهمال وسحب واضحة. يميز ذلك التعايش المتوقع عن المراجع القديمة ويمنع إعادة الاستخدام قبل انتهاء السجلات التابعة.",
    sourceLabel:
        "RFC 4192 Procedures for Renumbering an IPv6 Network without a Flag Day",
  ),
  NetworkStudyEntry(
    id: "observability-asset-dns-dependency",
    title: "An address change has a DNS dependency window",
    titleAr: "تغيير العنوان له فترة تبعية في DNS",
    aliases: [
      "Why can a client still cache the old address after a change?",
      "لماذا يحتفظ العميل بالعنوان القديم بعد تغييره؟",
    ],
    english:
        "A record update does not instantly invalidate earlier cached responses. Note the old TTL, update time and verification vantage point; authoritative results and independent client cache results may differ temporarily.",
    arabic:
        "تحديث السجل لا يبطل فورًا الاستجابات المخزنة سابقًا. سجّل مهلة TTL القديمة ووقت التحديث ونقطة التحقق؛ قد تختلف الإجابة المرجعية عن ذاكرة عميل مستقل مؤقتًا.",
    sourceLabel: "RFC 1034 DNS Concepts and Facilities",
  ),
  NetworkStudyEntry(
    id: "observability-asset-dhcp-inventory-gap",
    title: "Lease counts do not reveal all static devices",
    titleAr: "عدادات التأجير لا تكشف كل الأجهزة الثابتة",
    aliases: [
      "Can DHCP leases stand in for IP inventory?",
      "هل تغني تأجيرات DHCP عن جرد العناوين؟",
    ],
    english:
        "A lease database records address assignments made through that service. Static endpoints and addresses from other authorities can be absent. Keep lease evidence and approved static allocations as separate records.",
    arabic:
        "تسجل قاعدة التأجير العناوين التي خصصتها تلك الخدمة. قد تغيب الأجهزة الثابتة والعناوين التابعة لجهات أخرى. افصل دليل التأجير عن سجلات التخصيص الثابت المعتمد.",
    sourceLabel: "RFC 2131 DHCP",
  ),
  NetworkStudyEntry(
    id: "observability-asset-lease-grace",
    title: "A lease temporarily overlaps a capacity concern before it expires",
    titleAr: "مدة التأجير تؤخر عودة العنوان إلى السعة الحرة",
    aliases: [
      "Why cannot an apparently offline leased address be reused immediately?",
      "لماذا لا يعاد استخدام عنوان مؤجر لجهاز غير ظاهر فورًا؟",
    ],
    english:
        "A device can retain a valid lease while offline, then resume use before expiry. Do not equate silence with free capacity. Check lease state and manage recycling through the responsible DHCP service.",
    arabic:
        "قد يحتفظ الجهاز بتأجير ساري وهو غير متصل ثم يعود قبل انتهائه. لا تعتبر غياب الحركة سعة حرة. تحقق من حالة التأجير وأعد التخصيص عبر خدمة DHCP المسؤولة.",
    sourceLabel: "RFC 2131 DHCP",
  ),
  NetworkStudyEntry(
    id: "observability-asset-link-directory",
    title: "Distinguish physical circuit IDs from service identifiers",
    titleAr: "ميّز معرّف الدائرة الفيزيائية من معرّف الخدمة",
    aliases: [
      "What reference belongs in a carrier incident record?",
      "أي مرجع يخص بلاغ خدمة الناقل؟",
    ],
    english:
        "Keep the physical handoff identifier, affected logical service identifier and customer-side interface. Multiple logical services can use one handoff, so a single customer port name may be insufficient.",
    arabic:
        "احتفظ بمعرّف منفذ التسليم الفيزيائي ومعرّف الخدمة المتأثرة وواجهة العميل. قد تشترك خدمات منطقية عدة في التسليم نفسه، فلا يكفي دائمًا اسم منفذ العميل.",
    sourceLabel: "MEF 10.4 Subscriber Ethernet Service Attributes",
  ),
  NetworkStudyEntry(
    id: "observability-log-timezone",
    title: "Normalize event timestamps to a common timeline",
    titleAr: "وحّد الطوابع الزمنية على خط زمني مشترك",
    aliases: [
      "Two switch logs disagree on local timezones",
      "سجلان لمحوّلين بتوقيتين محليين مختلفين",
    ],
    english:
        "Preserve original timestamps and display a normalized timeline with explicit UTC offset. If a timezone is absent, label uncertainty instead of silently assuming the collector timezone.",
    arabic:
        "احتفظ بالأوقات الأصلية واعرض خطًا زمنيًا موحدًا مع فرق UTC صريح. إذا غابت المنطقة الزمنية، اذكر عدم اليقين ولا تفترض منطقة نظام التجميع.",
    sourceLabel: "RFC 5424 Syslog Protocol",
  ),
  NetworkStudyEntry(
    id: "observability-log-device-vs-received",
    title: "Event time and reception time are different clocks",
    titleAr: "زمن وقوع الحدث وزمن استقباله مختلفان",
    aliases: [
      "Why do syslog events arrive out of order?",
      "لماذا تصل أحداث syslog بترتيب مختلف؟",
    ],
    english:
        "Collectors may record delivery later than the timestamp emitted by the device. Queuing and buffering can reorder received events. Show both timestamps when deciding whether events truly precede one another.",
    arabic:
        "قد يسجل النظام وقت الاستلام بعد الوقت المنشور من الجهاز. يمكن للتخزين والانتظار تغيير ترتيب الوصول. اعرض الزمنين قبل استنتاج أن حدثًا سبق الآخر فعليًا.",
    sourceLabel: "RFC 5424 Syslog Protocol",
  ),
  NetworkStudyEntry(
    id: "observability-log-severity",
    title: "Severity is assigned by the sender, not measured impact",
    titleAr: "درجة الخطورة يحددها المرسل ولا تقيس الأثر",
    aliases: [
      "Do syslog severity numbers measure user impact?",
      "هل تقيس أرقام خطورة syslog أثر المشكلة على المستخدم؟",
    ],
    english:
        "Syslog severity expresses the sender’s classification; lower numbers are more severe. Use impact and corroborating evidence to triage. A high-severity message with no service symptoms and a modest alert with widespread impact need different treatment.",
    arabic:
        "تعبر درجة syslog عن تصنيف المرسل؛ الرقم الأصغر أشد. رتّب المعالجة بحسب الأثر والأدلة. لا تساوِ بين إنذار شديد دون أعراض وإنذار أقل أصاب خدمة واسعة.",
    sourceLabel: "RFC 5424 Syslog Protocol",
  ),
  NetworkStudyEntry(
    id: "observability-log-facility",
    title:
        "Facility identifies the log source family, not the failing interface",
    titleAr: "منشأة syslog تحدد عائلة المصدر لا الواجهة المتعطلة",
    aliases: [
      "What does the facility field tell me?",
      "ماذا يخبرني حقل Facility؟",
    ],
    english:
        "Facility categorizes the message origin; it is not a device port or severity. Use application identifiers and structured elements to locate the affected interface or process.",
    arabic:
        "يصنف Facility منشأ الرسالة؛ ليس منفذًا ولا درجة خطورة. استخدم معرّفات التطبيق والحقول المنظمة لتحديد الواجهة أو العملية المتأثرة.",
    sourceLabel: "RFC 5424 Syslog Protocol",
  ),
  NetworkStudyEntry(
    id: "observability-log-repeat-burst",
    title: "Deduplicate repeated alerts without erasing frequency",
    titleAr: "أزل تكرار الإنذارات دون فقدان تواترها",
    aliases: [
      "How to collapse duplicate network events safely?",
      "كيف ندمج أحداث الشبكة المكررة دون فقد الأدلة؟",
    ],
    english:
        "Group by known source, stable event identity and time window. Keep first/last timestamps and count. Events from distinct routers or interfaces should not merge simply because the message text matches.",
    arabic:
        "جمّع وفق المصدر ومعرّف الحدث ونافذة الزمن، واحتفظ بأول وقت وآخر وقت والعدد. لا تدمج أحداث واجهات أو موجّهات مختلفة لمجرد تطابق النص.",
    sourceLabel: "RFC 5424 APP-NAME, MSGID and structured data",
  ),
  NetworkStudyEntry(
    id: "observability-log-silent-alert-sink",
    title: "A quiet collector can be disconnected rather than healthy",
    titleAr: "هدوء مجمّع السجلات قد يكون انقطاعًا لا سلامة",
    aliases: [
      "What does total syslog silence mean?",
      "ماذا يعني توقف وصول سجلات syslog كليًا؟",
    ],
    english:
        "Check whether recent known-good notice traffic or a separately expected heartbeat reached the collector. A quiet feed does not prove a healthy network, nor does it prove the device stopped generating events.",
    arabic:
        "تحقق هل وصل إشعار معروف السلامة أو إشارة نبض متوقعة بشكل مستقل. هدوء التغذية لا يثبت سلامة الشبكة ولا يثبت توقف الجهاز عن توليد الأحداث.",
    sourceLabel: "RFC 5424 and RFC 5426 Syslog transport",
  ),
  NetworkStudyEntry(
    id: "observability-log-loss-udp",
    title: "UDP syslog delivery does not confirm receipt",
    titleAr: "إرسال syslog عبر UDP لا يؤكد الاستلام",
    aliases: [
      "Can a missing UDP syslog line rule out an event?",
      "هل غياب سجل UDP ينفي وقوع الحدث؟",
    ],
    english:
        "UDP syslog does not provide a delivery acknowledgment. If an event is absent from that collector, compare the origin’s local log and transport observations before ruling it out.",
    arabic:
        "لا يتيح syslog عبر UDP تأكيد التسليم. إذا غاب حدث عن المجمّع، قارن سجل المصدر المحلي وأدلة النقل قبل نفي وقوعه.",
    sourceLabel: "RFC 5426 Transmission of Syslog Messages over UDP",
  ),
  NetworkStudyEntry(
    id: "observability-log-time-quality",
    title: "An uncertain clock weakens causal ordering",
    titleAr: "عدم موثوقية الساعة يضعف ترتيب الأسباب",
    aliases: [
      "Can unsynchronized logs prove which fault happened first?",
      "هل تحسم السجلات غير المتزامنة أي عطل وقع أولًا؟",
    ],
    english:
        "Do not rank near-simultaneous events solely by timestamps if clock quality is unknown. Correlate independent sequence evidence, and label ranges or ties when precision cannot support an exact ordering.",
    arabic:
        "لا ترتب أحداثًا شبه متزامنة بالوقت وحده إذا لم تعرف جودة الساعات. قارن أدلة تسلسل مستقلة واذكر النطاق أو التعادل عندما لا تسمح الدقة بترتيب حاسم.",
    sourceLabel: "RFC 5424 timeQuality structured data; RFC 5905 NTPv4",
  ),
  NetworkStudyEntry(
    id: "observability-log-sysuptime-vs-boottime",
    title: "Management-agent uptime is not always chassis uptime",
    titleAr: "زمن عمل وكيل الإدارة ليس دائمًا زمن عمل الهيكل",
    aliases: [
      "Did the router reboot because sysUpTime restarted?",
      "هل أعيد تشغيل الموجه لأن sysUpTime بدأ من جديد؟",
    ],
    english:
        "SNMP sysUpTime measures time since the management portion was initialized. A restart of that subsystem can reset it without a full chassis power cycle. Compare platform boot records and interface transitions independently.",
    arabic:
        "يقيس sysUpTime زمن تهيئة جزء الإدارة. قد تعيد تهيئة هذا الجزء العداد دون فصل طاقة الهيكل كاملًا. قارن سجل إقلاع المنصة وتغيرات الواجهات بشكل مستقل.",
    sourceLabel: "RFC 3418 SNMP MIB sysUpTime",
  ),
  NetworkStudyEntry(
    id: "observability-log-change-not-causation",
    title: "An event close to maintenance is a hypothesis, not proof",
    titleAr: "قرب حدث من الصيانة فرضية وليس دليلًا",
    aliases: [
      "Did this change cause the network alarm?",
      "هل تسبب هذا التغيير بإنذار الشبكة؟",
    ],
    english:
        "Use the change time, affected scope, and first failed invariant as evidence. Compare unaffected paths or pre/post behavior. Identify unrelated clocks and dependencies before deciding the change was causal.",
    arabic:
        "استخدم وقت التغيير ونطاقه وأول شرط فشل كأدلة. قارن المسارات غير المتأثرة أو السلوك قبل التغيير وبعده. تحقق من اختلاف الساعات والتبعيات قبل نسبة السبب إليه.",
    sourceLabel: "NIST SP 800-128 Configuration Management",
  ),
  NetworkStudyEntry(
    id: "observability-metric-missing-vs-zero",
    title: "Missing telemetry is not zero activity",
    titleAr: "غياب بيانات الرصد لا يعني نشاطًا صفريًا",
    aliases: [
      "Monitoring chart blank versus exactly zero",
      "الفرق بين فراغ رسم الرصد والقيمة الصفرية",
    ],
    english:
        "A missing sample can reflect collection or freshness failure. Zero is an observed value. Keep gaps visible or explicitly marked and do not replace them with zero when calculating a service trend.",
    arabic:
        "قد تعني العينة المفقودة فشل الجمع أو انتهاء صلاحية الرصد. الصفر قيمة مقاسة. اترك الفجوات ظاهرة أو ميّزها صراحة ولا تستبدلها بصفر عند حساب الاتجاه.",
    sourceLabel: "Prometheus Querying Basics: staleness",
  ),
  NetworkStudyEntry(
    id: "observability-metric-counter-gauge",
    title: "A counter and a gauge need different queries",
    titleAr: "العداد التراكمي والمقياس اللحظي يحتاجان حسابين مختلفين",
    aliases: [
      "Difference between counter and gauge in telemetry",
      "الفرق بين العداد التراكمي والمقياس اللحظي",
    ],
    english:
        "A counter accumulates events; use interval change or rate with resets handled. A gauge represents a current value and can rise or fall. Queue depth is a gauge; counting queue drops is a counter.",
    arabic:
        "يجمع العداد الأحداث؛ استخدم الفرق أو المعدل مع معالجة إعادة التصفير. تعرض القراءة اللحظية قيمة حالية قد ترتفع أو تنخفض. عمق الطابور لحظي وإسقاطاته التراكمية عداد.",
    sourceLabel: "Prometheus Metric Types",
  ),
  NetworkStudyEntry(
    id: "observability-metric-rate-window",
    title: "Rate changes as the calculation window changes",
    titleAr: "يتغير المعدل مع نافذة الحساب",
    aliases: [
      "Why five-minute traffic rate differs from one-minute rate?",
      "لماذا يختلف معدل خمس دقائق عن دقيقة واحدة؟",
    ],
    english:
        "Short windows preserve bursts but fluctuate and need enough samples. Longer windows average away transients. State the window, match it to the decision, and use the same basis when comparing graphs.",
    arabic:
        "تحفظ النوافذ القصيرة الدفقات لكنها أكثر تقلبًا وتحتاج عينات كافية. تخفف الطويلة الحالات العابرة. اذكر النافذة وناسبها مع القرار ووحّدها عند المقارنة.",
    sourceLabel: "Prometheus Querying Functions rate()",
  ),
  NetworkStudyEntry(
    id: "observability-metric-scrape-interval",
    title: "Polling cannot resolve events shorter than its sample spacing",
    titleAr: "لا يحل الرصد أحداثًا أقصر من المسافة بين العينات",
    aliases: [
      "Can a minute polling interval show subsecond spikes?",
      "هل يكشف رصد كل دقيقة دفقة دون الثانية؟",
    ],
    english:
        "Point samples can miss brief events between readings. Use suitably exposed cumulative or high-water metrics, or a shorter collection interval when justified. Avoid interpreting a smooth graph as absence of spikes.",
    arabic:
        "قد تفوت عينات اللحظة أحداثًا قصيرة بين القراءات. استخدم عدادات مجمعة أو قيمًا قصوى مناسبة أو خفف فاصل الجمع عند الحاجة. منحنى ناعم لا يثبت غياب الدفقات.",
    sourceLabel: "Prometheus scrape configuration; RFC 2863 IF-MIB",
  ),
  NetworkStudyEntry(
    id: "observability-metric-cardinality-identity",
    title: "Volatile labels fragment interface history",
    titleAr: "الوسوم المتغيرة تفتّت تاريخ الواجهات",
    aliases: [
      "Why renaming interfaces creates extra time series?",
      "لماذا ينشئ تغيير أسماء الواجهات سلاسل زمنية إضافية؟",
    ],
    english:
        "A time series is identified by its metric and labels. Including frequently changing descriptors creates new series on each change. Use stable identities for grouping and resolve display text separately.",
    arabic:
        "تُعرّف السلسلة الزمنية باسم المقياس ووسومه. الأوصاف كثيرة التغير تنشئ سلسلة جديدة كل مرة. استخدم هويات ثابتة للتجميع واعرض النص الموصوف بشكل منفصل.",
    sourceLabel: "Prometheus Data Model",
  ),
  NetworkStudyEntry(
    id: "observability-metric-percentile-not-average",
    title: "Do not average each device’s p95 into a fleet p95",
    titleAr: "لا تحسب p95 للأسطول بمتوسط p95 لكل جهاز",
    aliases: [
      "Why averaging device p95 produces a misleading fleet percentile?",
      "لماذا يعطي متوسط p95 للأجهزة نسبة مضللة للأسطول؟",
    ],
    english:
        "Percentiles depend on the full distribution. Aggregate compatible histogram counts or raw observations before calculating a fleet quantile. A mean of per-device percentiles is a different statistic.",
    arabic:
        "تعتمد النسب المئوية على التوزيع الكامل. اجمع عدادات المدرجات المتوافقة أو القراءات الأصلية قبل استخراج النسبة العامة. متوسط نسب الأجهزة إحصاء مختلف.",
    sourceLabel: "Prometheus Histograms and Summaries",
  ),
  NetworkStudyEntry(
    id: "observability-metric-buckets-resolution",
    title: "Histogram bucket placement limits quantile precision",
    titleAr: "مواضع حدود المدرج تحد دقة النسبة المئوية",
    aliases: [
      "Why histogram latency quantile is approximate?",
      "لماذا تكون نسبة التأخير من المدرج تقريبية؟",
    ],
    english:
        "Histogram quantiles estimate where observations fall within a bucket. If the threshold of interest lies in a broad bucket, precision is limited. Pick boundaries that answer the service question rather than the display default.",
    arabic:
        "تقدّر النسب من المدرج موضع المشاهدات داخل الفئة. إذا وقع الحد المطلوب داخل فئة عريضة تقل الدقة. اختر حدودًا تناسب سؤال الخدمة لا مجرد إعداد العرض الافتراضي.",
    sourceLabel: "Prometheus Histograms and Summaries",
  ),
  NetworkStudyEntry(
    id: "observability-metric-ratio-aggregate",
    title: "A site loss average should be weighted by sample counts",
    titleAr: "ينبغي وزن نسبة الفقد في المواقع بأعداد الحزم",
    aliases: [
      "Averages of site packet loss percentages conflict with totals",
      "متوسط نسب فقد المواقع يخالف الإجمالي",
    ],
    english:
        "For a combined loss rate, divide total lost observations by total valid observations. Averaging per-site percentages gives equal weight to a lightly tested site and a heavily tested one.",
    arabic:
        "للنسبة الإجمالية اقسم عدد حالات الفقد الكلي على مجموع الحالات الصالحة. متوسط نسب المواقع يعطي نفس الوزن لموقع قليل الاختبار وآخر كثيف الاختبار.",
    sourceLabel: "RFC 7680 One-Way Loss Metric; standard weighted statistics",
  ),
  NetworkStudyEntry(
    id: "observability-metric-flow-sampling",
    title: "Sampled flow data is not a full packet capture",
    titleAr: "بيانات التدفق المأخوذة بالعينات ليست التقاطًا كاملًا للحزم",
    aliases: [
      "Can sampled IPFIX find every short client flow?",
      "هل يكشف IPFIX بالعينات كل تدفق قصير للعميل؟",
    ],
    english:
        "Sampling or selection can omit short flows. Verify the observation and selection method before using counts as totals. Presence can support a finding, while absence in sampled data is weaker evidence.",
    arabic:
        "قد يغيب التدفق القصير بسبب أخذ العينات أو الانتقاء. تحقق من طريقة الرصد والانتقاء قبل اعتبار العدد إجماليًا. الظهور قد يدعم النتيجة، لكن الغياب في العينة أضعف كدليل.",
    sourceLabel: "RFC 7011 IPFIX; RFC 5476 PSAMP",
  ),
  NetworkStudyEntry(
    id: "observability-metric-flow-template",
    title: "An IPFIX template tells the collector what records mean",
    titleAr: "قالب IPFIX يحدد معنى الحقول للمجمّع",
    aliases: [
      "Why IPFIX data records show unknown fields?",
      "لماذا تظهر حقول سجلات IPFIX مجهولة؟",
    ],
    english:
        "Data sets are decoded against templates in the matching observation domain and transport context. If a required template is missing or outdated, a collector cannot reliably interpret field positions even when packets arrive.",
    arabic:
        "تُفك سجلات البيانات وفق القوالب في مجال الرصد وسياق النقل المطابقين. إذا غاب القالب المناسب أو تقادم لا يمكن تفسير مواقع الحقول بثقة رغم وصول الحزم.",
    sourceLabel: "RFC 7011 IPFIX Protocol",
  ),
  NetworkStudyEntry(
    id: "observability-metric-flow-vantage",
    title: "Direction in a flow report is relative to its observation point",
    titleAr: "الاتجاه في تقرير التدفق يعتمد على نقطة الرصد",
    aliases: [
      "Why does ingress in one report look like egress in another?",
      "لماذا يظهر الدخول في تقرير كخروج في تقرير آخر؟",
    ],
    english:
        "Traffic direction describes an observation point and role, not an absolute property of a session. Label exporter, interface and observation domain before aggregating both ends or you may double count the same traffic.",
    arabic:
        "يصف الاتجاه نقطة الرصد ودورها وليس خاصية مطلقة للجلسة. دوّن المصدر والواجهة ومجال الرصد قبل جمع القراءات عند الطرفين حتى لا تعد الحركة نفسها مرتين.",
    sourceLabel: "RFC 7011 IPFIX Observation Domain",
  ),
  NetworkStudyEntry(
    id: "observability-metric-flow-timeouts",
    title: "One conversation can create multiple flow records",
    titleAr: "محادثة واحدة قد تنتج سجلات تدفق متعددة",
    aliases: [
      "Why are there several flow records for one connection?",
      "لماذا توجد سجلات تدفق متعددة لاتصال واحد؟",
    ],
    english:
        "An exporter can divide a long conversation at an active timeout or split flows on idle periods. Compare time bounds and observation key before treating each record as a unique user session.",
    arabic:
        "قد يقسم المصدر المحادثة الطويلة عند انتهاء مهلة النشاط أو أثناء فترات الخمول. قارن الأزمنة ومفتاح الرصد قبل اعتبار كل سجل جلسة مستقلة.",
    sourceLabel: "RFC 7011 IPFIX and RFC 7012 Information Model",
  ),
  NetworkStudyEntry(
    id: "observability-metric-availability-vs-success",
    title:
        "Time uptime and request success are different availability measures",
    titleAr: "نسبة زمن العمل تختلف عن نجاح الطلبات",
    aliases: [
      "Why is uptime higher than transaction success?",
      "لماذا تكون نسبة زمن العمل أعلى من نجاح المعاملات؟",
    ],
    english:
        "A device-based uptime measure and transaction-based success rate have different denominators. Define the user-visible operation, time window and missing observations; do not compare the percentages as if they were the same.",
    arabic:
        "لمقياس زمن عمل الجهاز ومعدل نجاح المعاملات مقامان مختلفان. عرّف العملية التي يراها المستخدم والنافذة وحالات الرصد المفقودة، ولا تقارن النسب كأنها قياس واحد.",
    sourceLabel: "Google SRE Workbook: Implementing SLOs",
  ),
  NetworkStudyEntry(
    id: "observability-metric-burn-rate",
    title: "A steady error rate can consume a budget at different speeds",
    titleAr: "معدل أخطاء ثابت قد يستهلك الميزانية بسرعات مختلفة",
    aliases: [
      "What does network SLO burn rate actually compare?",
      "ماذا يقارن معدل استهلاك ميزانية الخطأ؟",
    ],
    english:
        "Burn rate divides the observed bad fraction by the fraction an objective permits. A 1% failure rate against a 0.1% allowance is ten times budget-normal. State the interval and do not infer future reliability from one period.",
    arabic:
        "يقسم معدل الاستهلاك نسبة الإخفاق المرصودة على النسبة التي يسمح بها الهدف. إخفاق 1% أمام سماح 0.1% يعني عشرة أضعاف المعدل المسموح. اذكر الفترة ولا تستنتج المستقبل منها وحدها.",
    sourceLabel: "Google SRE Workbook: Alerting on SLOs",
  ),
  NetworkStudyEntry(
    id: "observability-capacity-percentile-not-peak",
    title: "A capacity percentile smooths peaks rather than disproving them",
    titleAr: "نسبة استغلال مئوية تخفف الذرى ولا تنفيها",
    aliases: [
      "Why plan capacity with peak and p95 together?",
      "لماذا نخطط للسعة باستخدام الذروة وp95 معًا؟",
    ],
    english:
        "A percentile describes the distribution over chosen samples; a peak describes its largest observed value. Review peak duration and recurrence as well as the percentile before deciding whether the headroom is adequate.",
    arabic:
        "تصف النسبة المئوية توزيع العينات، بينما تصف الذروة أعلى قيمة مرصودة. افحص مدة القمم وتكرارها بالإضافة إلى النسبة قبل الحكم على الهامش الاحتياطي.",
    sourceLabel:
        "Prometheus Histograms and Summaries; Google SRE Book Capacity Planning",
  ),
  NetworkStudyEntry(
    id: "observability-capacity-installable-port",
    title: "Spare ports need the right medium, speed and module",
    titleAr: "تحتاج المنافذ الاحتياطية الوسيط والسرعة والوحدة المناسبة",
    aliases: [
      "Why are free switch ports not usable expansion capacity?",
      "لماذا لا تعد المنافذ الفارغة سعة توسع جاهزة؟",
    ],
    english:
        "Count ports by practical eligibility, not only by vacancy. Confirm the required medium, cable run, uplink rate, license and installed hardware; reserve already committed ports in a separate column.",
    arabic:
        "احسب المنافذ حسب صلاحيتها العملية لا فراغها فقط. تحقق من الوسيط ومسار الكابل وسرعة الرفع والترخيص والعتاد المركب، وافصل المنافذ الموعودة في عمود آخر.",
    sourceLabel: "Cisco hardware platform specifications; RFC 6933 ENTITY-MIB",
  ),
  NetworkStudyEntry(
    id: "observability-capacity-failure-headroom",
    title: "Measure headroom again after one element fails",
    titleAr: "أعد قياس هامش السعة عند فقد عنصر واحد",
    aliases: [
      "Why N minus one capacity can be insufficient at peak?",
      "لماذا قد لا تكفي سعة N−1 في الذروة؟",
    ],
    english:
        "Normal aggregate spare capacity can disappear when traffic shifts to fewer surviving elements. Calculate the post-failure bottleneck using plausible demand placement, not just the sum of nameplate rates.",
    arabic:
        "قد تختفي السعة الفائضة العادية عند انتقال الحركة إلى عدد أقل من العناصر السليمة. احسب موضع الاختناق بعد العطل بتوزيع طلب واقعي بدل جمع السرعات الاسمية فقط.",
    sourceLabel:
        "Google SRE Book Capacity Planning; NIST SP 800-34 Contingency Planning",
  ),
  NetworkStudyEntry(
    id: "observability-capacity-growth-slope",
    title: "Include lead time in a capacity projection",
    titleAr: "أضف زمن التوريد إلى توقع السعة",
    aliases: [
      "When should I trigger hardware capacity procurement?",
      "متى نقرر شراء سعة عتاد إضافية؟",
    ],
    english:
        "Estimate growth from comparable periods, and mark when the safe operating threshold is crossed. Work backward from that point using delivery, installation and validation time; record uncertainty rather than guessing an exact date.",
    arabic:
        "قدّر النمو من فترات قابلة للمقارنة وحدد تجاوز الحد التشغيلي الآمن. ارجع من ذلك التاريخ بزمن التوريد والتركيب والتحقق. سجّل عدم اليقين بدل الجزم بتاريخ محدد.",
    sourceLabel: "Google SRE Book Capacity Planning",
  ),
  NetworkStudyEntry(
    id: "observability-capacity-address-headroom",
    title: "An address pool can look large while assignable space is scarce",
    titleAr: "قد يبدو نطاق العناوين كبيرًا رغم ندرة المساحة القابلة للتخصيص",
    aliases: [
      "Why free address totals hide fragmented blocks?",
      "لماذا يخفي إجمالي العناوين الحرة تجزؤ النطاقات؟",
    ],
    english:
        "Count both individual assignable addresses and the largest available contiguous blocks at required prefix lengths. A fragmented pool can fit many hosts but not a new subnet with a defined prefix.",
    arabic:
        "احسب العناوين القابلة للتخصيص منفردة وأكبر كتل متجاورة بالأطوال المطلوبة. قد يكفي النطاق المجزأ لمضيفين كثيرين لكنه لا يسع شبكة جديدة بطول محدد.",
    sourceLabel: "RFC 4632 Classless Inter-domain Routing",
  ),
  NetworkStudyEntry(
    id: "observability-record-precheck-rollback",
    title: "Define rollback triggers before performing the change",
    titleAr: "حدد شروط التراجع قبل تنفيذ التغيير",
    aliases: [
      "What makes a rollback trigger measurable?",
      "ما الذي يجعل شرط التراجع قابلًا للقياس؟",
    ],
    english:
        "Write the critical invariants, observation window and latest acceptable recovery time beforehand. Use concrete evidence such as a failed lab assertion count, not a vague instruction to roll back if it feels wrong.",
    arabic:
        "اكتب الشروط الحرجة التي يجب أن تبقى صحيحة ونافذة الرصد وآخر زمن مقبول للتعافي مسبقًا. اعتمد أدلة محددة مثل عدد اختبارات المختبر الفاشلة بدل عبارة مبهمة.",
    sourceLabel: "NIST SP 800-128 Configuration Change Control",
  ),
  NetworkStudyEntry(
    id: "observability-record-revision-scope",
    title: "Record the exact artifact verified, not only the project name",
    titleAr: "سجّل الأثر الذي فُحص بدقة لا اسم المشروع فقط",
    aliases: [
      "Why include design revision in a change record?",
      "لماذا نذكر نسخة التصميم في سجل التغيير؟",
    ],
    english:
        "Name the artifact and revision, expected changes, exclusions, and observed result. A passing result belongs to the checked revision; a later edit needs fresh evidence rather than inheriting the earlier pass.",
    arabic:
        "اذكر الأثر ونسخته والتغييرات المتوقعة وما يستثنى والنتيجة المرصودة. النجاح يخص النسخة المفحوصة؛ يحتاج التعديل اللاحق دليلًا جديدًا بدل توريث النجاح القديم.",
    sourceLabel: "NIST SP 800-128 Configuration Change Control",
  ),
  NetworkStudyEntry(
    id: "observability-record-intent-vs-outcome",
    title: "An approved plan is not evidence it ran successfully",
    titleAr: "الموافقة على الخطة ليست دليل نجاح التنفيذ",
    aliases: [
      "Can an approved change ticket prove work completed?",
      "هل تثبت الموافقة على التذكرة اكتمال العمل؟",
    ],
    english:
        "Keep approval, execution, verification and final disposition as separate fields. If evidence was not collected, say that explicitly instead of treating approval or a scheduled window as proof of completion.",
    arabic:
        "افصل الموافقة والتنفيذ والتحقق والحالة النهائية. إذا لم يُجمع الدليل فاذكر ذلك صراحة ولا تعتبر الموافقة أو وقت التنفيذ المحدد إثباتًا للاكتمال.",
    sourceLabel: "NIST SP 800-128 Configuration Change Control",
  ),
  NetworkStudyEntry(
    id: "observability-record-scope-affected-vs-changed",
    title: "Affected components may not be edited components",
    titleAr: "المكونات المتأثرة قد لا تكون هي المكونات المعدّلة",
    aliases: [
      "How to separate changed ports from affected service paths?",
      "كيف نفصل المنافذ المعدلة عن مسارات الخدمات المتأثرة؟",
    ],
    english:
        "List edited objects and downstream dependency paths separately. An unchanged gateway or service may still be affected by new forwarding. Select verification for the affected scope, not just the edited text.",
    arabic:
        "اكتب العناصر المعدلة ومسارات التبعية اللاحقة بشكل منفصل. قد تتأثر بوابة غير معدلة عند تغيّر التمرير. اختر التحقق وفق نطاق الأثر لا النص الذي عُدل فقط.",
    sourceLabel: "NIST SP 800-128 Configuration Change Control",
  ),
  NetworkStudyEntry(
    id: "observability-record-freeze-exception",
    title: "An emergency exception still needs scope and review",
    titleAr: "حتى الاستثناء الطارئ يحتاج نطاقًا ومراجعة",
    aliases: [
      "What to log when a planned freeze needs an exception?",
      "ماذا نسجّل عند الحاجة لاستثناء من تجميد التغييرات؟",
    ],
    english:
        "Document the reason, allowed scope, authorized owner and retrospective verification. A narrow exception does not reopen unrelated work; update the record once evidence and outcomes are known.",
    arabic:
        "وثّق السبب والنطاق المسموح والمالك المخوّل والتحقق اللاحق. لا يفتح الاستثناء الضيق أعمالًا غير مرتبطة؛ حدّث السجل بعد معرفة الأدلة والنتائج.",
    sourceLabel: "NIST SP 800-128 Configuration Change Control",
  ),
  NetworkStudyEntry(
    id: "observability-record-evidence-redaction",
    title: "Sanitize operational evidence without deleting the useful context",
    titleAr: "نقّح أدلة التشغيل دون فقد السياق المفيد",
    aliases: [
      "How to redact a network troubleshooting handoff?",
      "كيف ننقح مرفقات تسليم تشخيص الشبكة؟",
    ],
    english:
        "Remove private identifiers and secrets not needed for the analysis, and retain timestamps, scope, roles and relative relationships. State what was removed so reviewers do not mistake redaction for missing configuration.",
    arabic:
        "احذف المعرّفات الخاصة والأسرار غير اللازمة للتحليل واحتفظ بالتوقيت والنطاق والأدوار والعلاقات. اذكر ما نُقح كي لا يفسر المراجعون التنقيح على أنه إعداد مفقود.",
    sourceLabel: "NIST SP 800-92 Guide to Computer Security Log Management",
  ),
  NetworkStudyEntry(
    id: "observability-gui-data-plane-separate",
    title: "An unavailable management GUI does not prove forwarding failed",
    titleAr: "غياب واجهة الإدارة الرسومية لا يثبت توقف التمرير",
    aliases: [
      "Switch web manager unavailable but service still passes",
      "واجهة إدارة المحوّل متوقفة لكن الخدمة تعمل",
    ],
    english:
        "Separate application UI, management reachability and modeled forwarding. Confirm what was previously supported by now-current evidence. Use an already authorized read-only status or exported record; avoid opening new management surfaces as a diagnosis.",
    arabic:
        "افصل واجهة التطبيق ومسار الإدارة والتمرير. تحقق من الأدلة الحالية بشأن ما كان يعمل. استخدم تقرير حالة للقراءة فقط أو سجلًا مصدّرًا ومخوّلًا مسبقًا دون فتح منافذ إدارة جديدة للتشخيص.",
    sourceLabel: "NIST SP 800-128 Configuration Management; RFC 8342 NMDA",
  ),
  NetworkStudyEntry(
    id: "observability-gui-accessible-text-fallback",
    title: "Use an equivalent textual status when a dashboard is inaccessible",
    titleAr: "استخدم حالة نصية مكافئة عندما يتعذر الوصول للوحة",
    aliases: [
      "What to do if a network topology GUI is inaccessible?",
      "ماذا نفعل عندما يتعذر استخدام واجهة مخطط الشبكة؟",
    ],
    english:
        "Use an accessible outline or verified text report that preserves the exact objects, port names and status. Keep the graphical view as one presentation rather than the only way to read or confirm a plan.",
    arabic:
        "استخدم مخططًا نصيًا يسهل الوصول إليه أو تقريرًا متحققًا منه يحفظ العناصر والمنافذ والحالة بدقة. اعتبر العرض الرسومي شكلًا للعرض لا الطريقة الوحيدة للقراءة أو التأكيد.",
    sourceLabel: "W3C WCAG 2.2 Success Criterion 1.1.1 Non-text Content",
  ),
  NetworkStudyEntry(
    id: "observability-gui-status-vs-cache",
    title: "A cached dashboard is not a current status check",
    titleAr: "لوحة مخزنة مؤقتًا لا تمثل فحص حالة حاليًا",
    aliases: [
      "Can stale dashboard values verify recovery?",
      "هل تثبت قيم لوحة قديمة التعافي؟",
    ],
    english:
        "Look for last successful collection time and unknown or disconnected indicators on each affected panel. Point to a fresh observation before calling recovery; cached green only describes an earlier observation.",
    arabic:
        "ابحث عن وقت آخر جمع ناجح وإشارات الحالة المجهولة أو المنقطعة في كل لوحة متأثرة. استند إلى رصد حديث قبل إعلان التعافي؛ اللون الأخضر المخزن يصف رصدًا سابقًا فقط.",
    sourceLabel: "Prometheus Querying Basics: staleness",
  ),
  NetworkStudyEntry(
    id: "observability-gui-replay-safe-record",
    title:
        "Reconstruct inaccessible GUI state from a read-only exported snapshot",
    titleAr: "أعد تصور حالة الواجهة غير المتاحة من لقطة مصدرة للقراءة فقط",
    aliases: [
      "Network simulator GUI won't open but project metadata is available",
      "واجهة المحاكي لا تفتح لكن بيانات المشروع موجودة",
    ],
    english:
        "Use the supported exported snapshot or an accessible view of the saved design, and label its timestamp, revision and unsupported fields. A file can describe topology without proving what an emulator was running.",
    arabic:
        "استخدم اللقطة المصدّرة المدعومة أو عرضًا ميسّرًا للتصميم المحفوظ مع توضيح الوقت والنسخة والحقول غير المدعومة. قد يصف الملف المخطط دون إثبات ما كان ينفذه المحاكي.",
    sourceLabel: "GNS3 Documentation: Project Files; RFC 8342 NMDA",
  ),
  NetworkStudyEntry(
    id: "observability-gui-affordance-disabled",
    title: "A disabled control can mean a deliberate simulator boundary",
    titleAr: "زر معطّل قد يعني حدًا مقصودًا في المحاكي",
    aliases: [
      "Why a simulator design action is disabled for one device?",
      "لماذا يعطل المحاكي إجراء تصميم لجهاز واحد؟",
    ],
    english:
        "Check required model, mode and evidence support separately. Use the documented alternative within the simulator if available. If the state or error counter is unavailable, label it unknown rather than reading a missing counter as zero or claiming real hardware failure.",
    arabic:
        "تحقق من الطراز والوضع ومتطلبات الأدلة كلًا على حدة. استخدم بديل المحاكي الموثق إذا وجد. إذا كانت الحالة غير مدعومة فصنفها غير معروفة بدل فرض الإجراء أو ادعاء فشله على عتاد فعلي.",
    sourceLabel: "GNS3 Documentation: Emulation and Simulation",
  ),
  NetworkStudyEntry(
    id: "observability-audit-known-unknown",
    title:
        "An incomplete inventory audit should show what it could not establish",
    titleAr: "يجب أن يوضح الجرد الناقص ما لم يثبته",
    aliases: [
      "How to report unknowns in network inventory audit?",
      "كيف نبلّغ عن المجهول في تدقيق الجرد؟",
    ],
    english:
        "Record confirmed, conflicting and unobserved items separately, with capture date and source. An inaccessible building or unsupported device does not become compliant merely because nothing was observed.",
    arabic:
        "سجّل العناصر المؤكدة والمتعارضة وغير المرصودة بشكل مستقل مع تاريخ الرصد ومصدره. عدم إمكانية دخول مبنى أو عدم دعم جهاز لا يعني مطابقته لمجرد عدم رصد مخالفات.",
    sourceLabel: "NIST SP 800-53 CM-8 Asset Inventory",
  ),
  NetworkStudyEntry(
    id: "observability-audit-change-baseline-drift",
    title: "A baseline difference is not automatically unauthorized drift",
    titleAr: "الاختلاف عن الخط الأساس ليس بالضرورة انحرافًا غير مخوّل",
    aliases: [
      "How to distinguish approved maintenance from configuration drift?",
      "كيف نميّز صيانة معتمدة من انحراف الإعداد؟",
    ],
    english:
        "Compare the observed change with the authorized revision and effective window. A retired baseline, approved change awaiting rebaseline, and unexplained edit are different outcomes. Preserve evidence for each before changing the baseline.",
    arabic:
        "قارن التغيير المرصود بالنسخة المعتمدة والنافذة الزمنية. الخط المتقاعد والتعديل الموافق عليه دون تحديث الخط الأساس والتعديل غير المفسر حالات مختلفة. احتفظ بالأدلة قبل تحديث المرجع.",
    sourceLabel: "NIST SP 800-128 Configuration Management",
  ),
  NetworkStudyEntry(
    id: "observability-audit-inventory-aging",
    title: "A last-seen date expresses freshness, not inventory ownership",
    titleAr: "تاريخ آخر مشاهدة يعبر عن الحداثة لا ملكية الأصل",
    aliases: [
      "Can I delete assets that have not appeared recently?",
      "هل أحذف الأصول التي لم تظهر مؤخرًا؟",
    ],
    english:
        "Use aged observations to request review, not as automatic proof of retirement. Compare ownership and decommission records, and keep devices such as powered-off spares in a deliberate non-active state.",
    arabic:
        "استخدم تقادم المشاهدة لطلب المراجعة لا كدليل آلي على التقاعد. قارن سجلات الملكية والإخراج من الخدمة واحتفظ بالقطع الاحتياطية المطفأة في حالة غير نشطة مقصودة.",
    sourceLabel: "NIST SP 800-53 CM-8 Asset Inventory",
  ),
  NetworkStudyEntry(
    id: "observability-audit-merge-conflicts",
    title:
        "Keep conflicting sources visible instead of choosing the newest silently",
    titleAr: "أظهر الأدلة المتعارضة بدل اختيار الأحدث بصمت",
    aliases: [
      "Inventory export and site notes disagree on a port mapping",
      "تصدير الجرد وملاحظات الموقع تختلفان في ربط منفذ",
    ],
    english:
        "Display both observations with dates and methods. A newer record can still be less authoritative for the field in question. Require a confirmed mapping before replacing the owner’s inventory value.",
    arabic:
        "اعرض الرصدين مع التاريخ والطريقة. قد يكون الأحدث أقل مرجعية للحقل المقصود. اطلب تثبيت الربط قبل استبدال قيمة الجرد المعتمدة.",
    sourceLabel: "NIST SP 800-53 CM-8 Asset Inventory",
  ),
  NetworkStudyEntry(
    id: "observability-counter-interval-continuity",
    title: "Compare interface counter snapshots across one verified interval",
    titleAr: "مقارنة لقطتي عدادات الواجهة ضمن فترة واحدة موثقة",
    aliases: [
      "How do I compare interface counter snapshots without mistaking a reset for errors?",
      "كيف أقارن لقطتي عدادات واجهة بدون الخلط بين التصفير والأخطاء؟",
    ],
    english:
        "Use the same stable device, interface identity, counter type and verified continuity interval. High lifetime CRC alone says nothing about current growth. A discontinuity or an unexplained drop invalidates a simple delta. In chat, start with Interface counter trend: then Elapsed seconds: and rows like Core01/Gi1/2 crc 12 18 epoch1 epoch1. Use a new epoch when counters are cleared or the interface changes; write unknown when continuity is not verified.",
    arabic:
        "استخدم معرّف الجهاز والواجهة ونوع العداد نفسه وفترة متصلة موثقة. ارتفاع إجمالي CRC التاريخي لا يثبت تزايد الأخطاء حالياً. التصفير أو الانخفاض غير المفسر يمنع حساب الفرق. في المحادثة ابدأ بـ Interface counter trend: ثم Elapsed seconds: ثم سطراً مثل Core01/Gi1/2 crc 12 18 epoch1 epoch1. غيّر رمز الفترة عند التصفير أو تغير الواجهة واكتب unknown إذا لم تتحقق من الاستمرارية.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc2863.html#section-3.1.6",
  ),
  NetworkStudyEntry(
    id: "observability-dhcp-next-discriminating-observation",
    title: "Choose the next DHCP observation after VLAN and capacity checks",
    titleAr: "اختيار فحص DHCP التالي بعد التحقق من VLAN والسعة",
    aliases: [
      "Which DHCP evidence should I collect next after confirming a forwarding trunk and available leases?",
      "ما فحص DHCP التالي بعد التأكد من تمرير الوصلة وتوفر العناوين؟",
    ],
    english:
        "Choose the next observation by the latest matching message, not by repeating checks already verified. If the server saw the matching DISCOVER, look for the server decision; if it sent an OFFER, look for that OFFER at the client or relay. In chat use DHCP next evidence: followed by Transaction:, Evidence transaction:, Trunk: forwarding/blocked/unknown, Selected pool: has-room/exhausted/unknown, and Server view: unknown/no-matching-discover/matched-discover/matched-offer. Match both the client and transaction before using an observation.",
    arabic:
        "اختر الفحص التالي بحسب آخر رسالة مطابقة بدلاً من تكرار الاختبارات المحسومة. إذا شاهد الخادم DISCOVER المطابق، فابحث عن قراره؛ وإذا أرسل OFFER، فابحث عن وصوله إلى المرحّل أو العميل. في المحادثة ابدأ بـ DHCP next evidence: ثم Transaction: وEvidence transaction: وTrunk: وSelected pool: وServer view:. طابق العميل ومعرّف المعاملة قبل استخدام الأدلة.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc2131.html#section-3.1",
  ),
  NetworkStudyEntry(
    id: "observability-lane-optics-with-error-interval",
    title: "Match optical receive lanes and error counters at both ends",
    titleAr: "مطابقة قنوات الاستقبال الضوئية وعدّادات الأخطاء عند الطرفين",
    aliases: [
      "How do I compare per-lane optical levels with fresh FEC counters?",
      "كيف أقارن القدرة الضوئية لكل قناة مع عدادات FEC الحديثة؟",
    ],
    english:
        "Map the receive lanes explicitly; matching lane numbers are not enough. Use each installed module’s comparable low and high Rx thresholds, and pair two error counter readings from the same mapped receive lane and counter generation. In NetBuilder chat start with Optic lanes: West Eth1/17 lane=2 <-> East Eth2/14 lane=4 and As of: in UTC. Add Rx: for each endpoint with module, power, low, high, dBm, and at. Add two Counter: rows for a lane with module, kind, unit, generation, count, and at. An out-of-range sample and corrected FEC growth can coexist without proving loss or that one caused the other.",
    arabic:
        "حدّد تطابق قنوات الاستقبال صراحةً؛ تشابه الأرقام غير كافٍ. استخدم عتبات القدرة الدنيا والعليا للوحدة المركّبة وقراءتين لعداد الأخطاء من قناة الاستقبال نفسها ومن فترة عدّ متصلة. في محادثة NetBuilder ابدأ بـ Optic lanes: ثم رابط الطرفين والقناتين وAs of: بتوقيت UTC. أضف سطر Rx: لكل طرف وسطرين Counter: للقناة المراد تحليلها. تزامن قراءة خارج النطاق وزيادة تصحيحات FEC لا يثبت فقد الحزم أو علاقة سببية.",
    sourceLabel:
        "https://www.juniper.net/documentation/us/en/software/junos/cli-reference/topics/ref/command/show-interfaces-diagnostics-optics-ex-series.html",
  ),
  NetworkStudyEntry(
    id: "observability-raw-ios-interface-two-captures",
    title: "Read two Cisco IOS interface counter captures offline",
    titleAr: "قراءة لقطتي عدادات واجهة Cisco دون اتصال",
    aliases: [
      "Read two Cisco IOS interface counter captures offline",
      "قراءة لقطتي عدادات واجهة Cisco دون اتصال",
    ],
    english:
        "Paste two named show interfaces captures under Raw interface counters:, with Elapsed seconds:, Before epoch:, and After epoch:. Use the same verified counter generation only if the device and port stayed the same and its counters were not cleared. The comparison names the exact rows used and refuses ambiguous continuity.",
    arabic:
        "الصق لقطتين لأمر show interfaces مع اسم الجهاز تحت Raw interface counters:، ثم مدة القياس ومعرّف جيل العدّاد قبل وبعد. لا تستخدم المعرّف نفسه إذا تغيرت الواجهة أو صُفّر العدّاد. تُعرض أسطر الأدلة المستخدمة.",
    sourceLabel:
        "https://www.cisco.com/c/en/us/td/docs/ios/vswitch/command/reference/vs_book.pdf#page=69",
  ),
  NetworkStudyEntry(
    id: "observability-dhcp-incident-conversation",
    title: "Keep scoped DHCP evidence across chat turns",
    titleAr: "حفظ سياق أدلة DHCP عبر رسائل المحادثة",
    aliases: [
      "Keep scoped DHCP evidence across chat turns",
      "حفظ سياق أدلة DHCP عبر رسائل المحادثة",
    ],
    english:
        "Use a heading like DHCP incident: outage1 transaction=clientA-xidB path=sw1/Gi1/VLAN40 at=2026-12-29T19:15:00Z with one or more Trunk:, Selected pool:, or Server view: rows. Copy the identifiers only for the same event and supply a timestamp for the new observation. The helper does not reuse model replies, different paths, or evidence separated by ten minutes or more.",
    arabic:
        "أدخل معرّف الحادثة ومعاملة العميل ومسارها ووقت الالتقاط في عنوان DHCP incident:. استخدم المفاتيح نفسها فقط للمشاهدات المطابقة، وحدد وقت كل دليل. لا يدمج المساعد ردوده السابقة أو المسارات المختلفة أو الأدلة المتباعدة عشر دقائق فأكثر.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc2131.html#section-3.1",
  ),
  NetworkStudyEntry(
    id: "observability-dhcp-ack-client-vantage",
    title: "Trace the final stages of a DHCP exchange",
    titleAr: "تتبّع المراحل الأخيرة من معاملة DHCP",
    aliases: [
      "Trace the final stages of a DHCP exchange",
      "تتبّع المراحل الأخيرة من معاملة DHCP",
    ],
    english:
        "Use DHCP lease trace: with the exchange xid and client hardware address. Keep the server identifiers and requested addresses attached to each observation. A matching server-side ACK means the server sent acceptance, not that the client received or configured it; only client-side evidence can demonstrate receipt.",
    arabic:
        "استخدم DHCP lease trace: مع معرّف المعاملة وعنوان جهاز العميل. اربط معرّف الخادم والعنوان المطلوب بكل مشاهدة. إثبات إرسال ACK لا يثبت وصوله إلى العميل أو ضبط العنوان عنده.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc2131.html#section-3.1",
  ),
  NetworkStudyEntry(
    id: "observability-dns-alias-two-views",
    title: "Trace a DNS alias chain with matching resolver context",
    titleAr: "تتبّع سلسلة أسماء DNS ضمن سياق محلّل واحد",
    aliases: [
      "Trace a DNS alias chain with matching resolver context",
      "تتبّع سلسلة أسماء DNS ضمن سياق محلّل واحد",
    ],
    english:
        "Use DNS alias trace: and paste the two dig captures with their View: and UTC At: labels. The helper follows CNAME to A or AAAA evidence within compatible captures and identifies missing targets or loops. Do not combine differing views to claim a single DNS chain.",
    arabic:
        "استخدم DNS alias trace: ثم الصق ناتجي dig مع View: وAt: بتوقيت UTC. يتتبع المساعد CNAME حتى سجل A أو AAAA داخل اللقطات المتوافقة، ويحدد انقطاع السلسلة أو وجود حلقة.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc1034.html#section-3.6.2",
  ),
  NetworkStudyEntry(
    id: "observability-ospf-reciprocal-adjacency",
    title: "Check a stuck OSPF adjacency from both sides",
    titleAr: "فحص تجاور OSPF المتعثر من الطرفين",
    aliases: [
      "Check a stuck OSPF adjacency from both sides",
      "فحص تجاور OSPF المتعثر من الطرفين",
    ],
    english:
        "Start chat with OSPF adjacency pair to see its evidence format. Match the link and capture window and paste each router's own local process context. Compare reciprocal neighbor and interface observations before naming a cause. A multiaccess 2-WAY relationship may be expected depending on router roles.",
    arabic:
        "ابدأ بـ OSPF adjacency pair لعرض نموذج الأدلة. طابق الوصلة وفترة الالتقاط واشرح سياق كل موجّه المحلي. قارن أدلة الجار والواجهة على الطرفين؛ قد تكون حالة 2-WAY متوقعة حسب أدوار الموجّهات.",
    sourceLabel: "https://www.rfc-editor.org/rfc/rfc2328.html#section-10.4",
  ),
  NetworkStudyEntry(
    id: "observability-platform-command-reference",
    title: "Check exact simulator command syntax against a recorded profile",
    titleAr: "التحقق من صياغة أمر المحاكي بحسب ملفه المرجعي",
    aliases: [
      "Check exact simulator command syntax against a recorded profile",
      "التحقق من صياغة أمر المحاكي بحسب ملفه المرجعي",
    ],
    english:
        "Use Platform command check: then Platform:, Version:, Model:, and one read-only Command: line. This initial offline reference covers recorded Packet Tracer 9.0.0 help for the 2811 and 2960-24TT snapshots. A matching help entry is evidence of syntax only, not a live command run or a claim about physical hardware.",
    arabic:
        "استخدم Platform command check: ثم حقول المنصة والإصدار والطراز وأمر قراءة واحد. المرجع الأول يدعم لقطات مساعدة Packet Tracer 9.0.0 للطرازين 2811 و2960-24TT فقط؛ إثبات الصياغة لا يثبت التنفيذ أو دعم الأجهزة الفعلية.",
    sourceLabel: "NetBuilder Packet Tracer 9.0.0 recorded CLI reference",
  ),
  NetworkStudyEntry(
    id: "observability-incident-clock-interval-order",
    title: "Order incident events only when clock windows do not overlap",
    titleAr: "ترتيب أحداث الحادثة عند عدم تداخل نوافذ التوقيت",
    aliases: [
      "How can I order network incident logs when clocks disagree?",
      "كيف أرتب سجلات الحوادث عندما تختلف ساعات الأجهزة؟",
    ],
    english:
        "Start with Incident timeline: and add rows like event A R1 2026-12-29T10:00:00Z link-down offset=+3s uncertainty=1s. Offset means device clock minus the UTC reference. Mark unknown calibration as unknown; overlapping windows do not prove order. Even proven order does not prove causation.",
    arabic:
        "ابدأ بـ Incident timeline: وأضف سطر حدث لكل جهاز مع وقت UTC والانحراف وعدم اليقين. الانحراف هو قراءة الجهاز ناقص زمن المرجع. اكتب unknown عند عدم المعايرة. تداخل النوافذ لا يثبت ترتيب الأحداث، والترتيب وحده لا يثبت السبب.",
    sourceLabel: "NetBuilder offline incident evidence methodology",
  ),
  NetworkStudyEntry(
    id: "observability-discovery-actual-versus-planned-link",
    title: "Compare paired discovery advertisements with the saved lab link",
    titleAr: "مقارنة إعلانات اكتشاف الجيران بالوصلة المحفوظة",
    aliases: [
      "How can I compare a planned link to CDP and LLDP advertisements?",
      "كيف أقارن الوصلة المخططة بإعلانات CDP وLLDP؟",
    ],
    english:
        "Open the saved plan and start chat with Compare planned link:. Paste one device-labeled discovery capture from each expected endpoint. If parallel links exist, name the pair and port explicitly. A matching reciprocal advertisement supports the cabling claim, but one missing advertisement does not prove a physical disconnect.",
    arabic:
        "افتح المخطط المحفوظ وابدأ بـ Compare planned link:، ثم الصق نتيجة اكتشاف مع اسم كل جهاز متوقع. عند وجود وصلات متوازية حدد الطرفين والمنفذين. الإعلانات المتبادلة تدعم مطابقة الوصلة، وغياب إعلان لا يثبت فصل الكبل.",
    sourceLabel:
        "NetBuilder saved-plan comparison and IOS CDP/LLDP capture parser",
  ),
  NetworkStudyEntry(
    id: "observability-junos-raw-optic-lane-output",
    title: "Read raw Junos optics lane output without guessing thresholds",
    titleAr: "قراءة مخرجات بصريات Junos دون تخمين العتبات",
    aliases: [
      "How do I paste Junos optics lane readings into NetBuilder?",
      "كيف ألصق قراءات قنوات بصريات Junos في NetBuilder؟",
    ],
    english:
        "Start with Read Junos optics: and paste one supported show interfaces diagnostics optics output. Keep the Physical interface, Lane, Laser receiver power, dBm values and any explicit module receiver thresholds together. When a lane measurement is absent or thresholds are missing, the output is incomplete; do not substitute a generic module limit.",
    arabic:
        "ابدأ بـ Read Junos optics: والصق نتيجة واحدة مدعومة لأمر show interfaces diagnostics optics. احتفظ باسم الواجهة ومعرّف القناة وقدرة الاستقبال بوحدة dBm وعتبات الوحدة الظاهرة. غياب القراءة أو العتبات دليل ناقص ولا يُستعاض عنه بحد افتراضي.",
    sourceLabel:
        "https://www.juniper.net/documentation/us/en/software/junos/cli-reference/topics/ref/command/show-interfaces-diagnostics-optics-ex-series.html",
  ),
];
