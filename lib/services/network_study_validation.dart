import 'network_study_entry.dart';

/// Isolated, reproducible validation of modeled and laboratory network designs.
const List<NetworkStudyEntry> networkStudyValidation = [
  NetworkStudyEntry(
    id: "validation-identity",
    title: "Exact test flow identity",
    titleAr: "هوية تدفق الاختبار بدقة",
    aliases: ["test flow identity for acceptance", "حقول تدفق اختبار القبول"],
    english:
        "Record source, destination, direction, address family, protocol, and service port before interpreting an isolated test. A shared destination does not make two test flows equivalent.",
    arabic:
        "دوّن المصدر والوجهة والاتجاه وعائلة العناوين والبروتوكول ومنفذ الخدمة قبل تفسير اختبار معزول. تشابه الوجهة وحده لا يجعل التدفقين متطابقين.",
    sourceLabel: "RFC 2330 — Framework for IP Performance Metrics",
  ),
  NetworkStudyEntry(
    id: "validation-source",
    title: "Explicit source placement in lab",
    titleAr: "تحديد موقع مصدر الاختبار",
    aliases: [
      "Explicit source placement in lab in an isolated lab",
      "تحديد موقع مصدر الاختبار في المختبر المعزول",
    ],
    english:
        "Run the approved lab fixture from its stated subnet and routing context. A test from the router itself can bypass access behavior exercised by a client.",
    arabic:
        "نفّذ سيناريو المختبر من الشبكة الفرعية وسياق التوجيه المحددين. قد يتجاوز اختبار ينطلق من الموجّه نفسه سلوك الوصول الذي يختبره العميل.",
    sourceLabel: "RFC 2330 — Framework for IP Performance Metrics",
  ),
  NetworkStudyEntry(
    id: "validation-destination",
    title: "Named destination and resolved address",
    titleAr: "الوجهة المسماة وعنوانها المحلول",
    aliases: [
      "Named destination and resolved address in an isolated lab",
      "الوجهة المسماة وعنوانها المحلول في المختبر المعزول",
    ],
    english:
        "Record the requested name and the destination address actually selected. A successful connection to an older address does not validate migration to the intended new endpoint.",
    arabic:
        "دوّن الاسم المطلوب والعنوان الذي اختير فعلًا. نجاح الاتصال بعنوان قديم لا يثبت نجاح الانتقال إلى نقطة النهاية الجديدة المقصودة.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-direction",
    title: "Independent reverse flow test",
    titleAr: "اختبار مستقل للاتجاه المعاكس",
    aliases: [
      "test forward and reverse initiation separately",
      "اختبار بدء الاتصال في الاتجاهين",
    ],
    english:
        "A reply to an initiated request is not a separately initiated reverse flow. In the isolated lab, list forward and reverse initiation as different cases with separate expected outcomes.",
    arabic:
        "الرد على طلب بدأه طرف ليس تدفقًا جديدًا يبدأه الطرف الآخر. وثّق بدايات الاتصال في الاتجاهين كحالتين منفصلتين بتوقعات مستقلة في المختبر المعزول.",
    sourceLabel: "RFC 2330 — Framework for IP Performance Metrics",
  ),
  NetworkStudyEntry(
    id: "validation-matched-negative",
    title: "Matched negative control for network policy",
    titleAr: "حالة سلبية ضابطة لسياسة الشبكة",
    aliases: [
      "when both policy test controls fail",
      "عندما تفشل الحالتان الضابطتان",
    ],
    english:
        "Pair a known-allowed fixture with a known-disallowed sibling that changes one intended variable. When both fail, first examine the shared path or lab harness rather than accepting the control.",
    arabic:
        "قارن حالة مسموحة مع حالة محظورة معروفة تختلف في متغير مقصود واحد. إذا فشلتا معًا فافحص المسار المشترك أو أداة الاختبار قبل اعتماد الضابط.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-bad-known",
    title: "Prove the lab detector can see a failure",
    titleAr: "إثبات قدرة أداة المختبر على رصد الفشل",
    aliases: [
      "Prove the lab detector can see a failure in an isolated lab",
      "إثبات قدرة أداة المختبر على رصد الفشل في المختبر المعزول",
    ],
    english:
        "Use a disposable fixture with one deliberately disconnected virtual link and confirm that the evidence changes. Restore the fixture before collecting acceptance results.",
    arabic:
        "استخدم نسخة مختبر قابلة للاستبدال مع فصل وصلة افتراضية واحدة وتأكد من تغيّر الدليل. أعد النسخة لحالتها قبل جمع نتائج القبول.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-good-known",
    title: "Known-good reference flow during troubleshooting",
    titleAr: "تدفق مرجعي معروف النجاح أثناء التشخيص",
    aliases: [
      "Known-good reference flow during troubleshooting in an isolated lab",
      "تدفق مرجعي معروف النجاح أثناء التشخيص في المختبر المعزول",
    ],
    english:
        "Keep a small unchanged lab path as a control. If it also fails after a configuration import, do not attribute the result to the changed path until the harness is checked.",
    arabic:
        "احتفظ بمسار مختبري صغير لم يتغير كحالة ضابطة. إذا فشل هو الآخر بعد استيراد الإعدادات فلا تنسب النتيجة للمسار المعدّل قبل فحص بيئة الاختبار.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-flow-family",
    title: "Paired IPv4 and IPv6 acceptance cases",
    titleAr: "حالتا قبول مستقلتان لبروتوكولي IPv4 وIPv6",
    aliases: [
      "Paired IPv4 and IPv6 acceptance cases in an isolated lab",
      "حالتا قبول مستقلتان لبروتوكولي IPv4 وIPv6 في المختبر المعزول",
    ],
    english:
        "Use separate results for IPv4 and IPv6 even when both lead to the same application. A client fallback may hide a broken address family behind an apparently successful user session.",
    arabic:
        "سجّل نتيجتين منفصلتين لعائلتي العناوين حتى إن وصلتا للتطبيق نفسه. قد يخفي الرجوع التلقائي لعائلة أخرى عطلًا رغم نجاح جلسة المستخدم ظاهريًا.",
    sourceLabel: "RFC 8305 — Happy Eyeballs Version 2",
  ),
  NetworkStudyEntry(
    id: "validation-multi-origin",
    title: "Evidence from multiple approved lab subnets",
    titleAr: "الأدلة من عدة شبكات فرعية مختبرية",
    aliases: [
      "Evidence from multiple approved lab subnets in an isolated lab",
      "الأدلة من عدة شبكات فرعية مختبرية في المختبر المعزول",
    ],
    english:
        "Select representative lab sources per role or subnet and show the row that passed. A single management-subnet result does not represent a client subnet with different policy or gateways.",
    arabic:
        "اختر مصادر مختبرية تمثل الأدوار أو الشبكات الفرعية وحدد الصف الذي نجح. نتيجة شبكة الإدارة وحدها لا تمثل شبكة عملاء بسياسة أو بوابة مختلفة.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-ambiguity",
    title: "More than one matching source label",
    titleAr: "أكثر من مصدر يحمل التسمية نفسها",
    aliases: [
      "More than one matching source label in an isolated lab",
      "أكثر من مصدر يحمل التسمية نفسها في المختبر المعزول",
    ],
    english:
        "If two virtual nodes share a display label, bind the run to endpoint identity, interface, and address. Do not silently select the first matching name when repeating an acceptance run.",
    arabic:
        "إذا تشابه الاسم الظاهر لعقدتين افتراضيتين فاربط الجولة بمعرّف الطرف وواجهته وعنوانه. لا تختر أول اسم مطابق بصمت عند إعادة التحقق.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-freshness",
    title: "Reject stale acceptance evidence",
    titleAr: "رفض أدلة القبول القديمة",
    aliases: [
      "Reject stale acceptance evidence in an isolated lab",
      "رفض أدلة القبول القديمة في المختبر المعزول",
    ],
    english:
        "A result from a different revision or fixture does not prove the candidate works. Record the topology revision and the timestamp next to each accepted test outcome.",
    arabic:
        "نتيجة مأخوذة من مراجعة أو سيناريو مختلف لا تثبت أن النسخة المرشحة تعمل. اربط كل نتيجة قبول بمعرّف مراجعة المخطط ووقت الاختبار.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-topology-state",
    title: "Recreate the topology and operational state",
    titleAr: "إعادة إنشاء المخطط وحالته التشغيلية",
    aliases: [
      "Recreate the topology and operational state in an isolated lab",
      "إعادة إنشاء المخطط وحالته التشغيلية في المختبر المعزول",
    ],
    english:
        "Save the isolated interface/link state and lab image identifiers as well as the diagram. Identical diagrams can start with different link conditions or protocol tables.",
    arabic:
        "احفظ حالة الواجهات والوصلات في المختبر ومعرّفات صور الأجهزة، لا الرسم فقط. قد يبدأ مخططان متطابقان بحالات وصلات أو جداول بروتوكول مختلفة.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-warm-cold",
    title: "Cold versus warmed lab acceptance",
    titleAr: "القبول في بدء بارد وبعد التهيئة",
    aliases: [
      "Cold versus warmed lab acceptance in an isolated lab",
      "القبول في بدء بارد وبعد التهيئة في المختبر المعزول",
    ],
    english:
        "Report cold-start and stabilized repetitions separately. Neighbor discovery and learned state can change the first observation without changing the intended forwarding design.",
    arabic:
        "اعرض نتائج البدء البارد وما بعد الاستقرار كلًا على حدة. قد يغيّر اكتشاف الجيران والحالة المتعلّمة الملاحظة الأولى دون تغيير تصميم التمرير.",
    sourceLabel: "RFC 2330 — Framework for IP Performance Metrics",
  ),
  NetworkStudyEntry(
    id: "validation-seed",
    title: "Repeatable synthetic traffic fixtures",
    titleAr: "سيناريوهات حركة اصطناعية قابلة للتكرار",
    aliases: [
      "Repeatable synthetic traffic fixtures in an isolated lab",
      "سيناريوهات حركة اصطناعية قابلة للتكرار في المختبر المعزول",
    ],
    english:
        "Keep a named test input and record the generator version and seed when ordering is randomized. Equivalent inputs should be replayable without downloading data or contacting live systems.",
    arabic:
        "احتفظ باسم مدخل الاختبار وسجّل إصدار المولّد وبذرة العشوائية إذا كان الترتيب عشوائيًا. يجب تكرار المدخلات المكافئة دون تنزيل بيانات أو الاتصال بأنظمة حية.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-harness-baseline",
    title: "Measure the isolated harness ceiling first",
    titleAr: "قياس سقف منصة المختبر أولًا",
    aliases: [
      "Measure the isolated harness ceiling first in an isolated lab",
      "قياس سقف منصة المختبر أولًا في المختبر المعزول",
    ],
    english:
        "Characterize the synthetic sender and receiver without the candidate path. If the harness tops out at 600 Mbit/s, it cannot establish a 900 Mbit/s acceptance result.",
    arabic:
        "قِس أداء المرسل والمستقبل الاصطناعيين دون المسار المرشح. إذا توقفت منصة الاختبار عند ٦٠٠ ميغابت في الثانية فلا تستطيع إثبات قبول ٩٠٠ ميغابت في الثانية.",
    sourceLabel: "RFC 6349 — Framework for TCP Throughput Testing",
  ),
  NetworkStudyEntry(
    id: "validation-accept-stop",
    title: "Pass, fail, blocked, and not run",
    titleAr: "نجح وفشل ومتعذر ولم ينفذ",
    aliases: [
      "Pass, fail, blocked, and not run in an isolated lab",
      "نجح وفشل ومتعذر ولم ينفذ في المختبر المعزول",
    ],
    english:
        "Use explicit verdicts. A missing receiver or an unrecorded path blocks measurement; it does not establish a network failure or an acceptance pass.",
    arabic:
        "استخدم حالات واضحة. غياب المستقبل أو عدم توثيق المسار يجعل القياس متعذرًا؛ لا يثبت فشل الشبكة ولا نجاح القبول.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-noise",
    title: "Repeat runs to expose measurement noise",
    titleAr: "تكرار الجولات لإظهار تذبذب القياس",
    aliases: [
      "Repeat runs to expose measurement noise in an isolated lab",
      "تكرار الجولات لإظهار تذبذب القياس في المختبر المعزول",
    ],
    english:
        "Keep the test shape fixed and report repetition count and spread. If the release threshold lies inside ordinary variation, flag the result as inconclusive rather than choosing the best run.",
    arabic:
        "ثبّت شكل الاختبار واعرض عدد الجولات وتشتت النتائج. إذا وقع حد القبول ضمن التذبذب المعتاد فاعتبر القياس غير حاسم بدل انتقاء أفضل جولة.",
    sourceLabel: "RFC 2330 — Framework for IP Performance Metrics",
  ),
  NetworkStudyEntry(
    id: "validation-counter-window",
    title: "Align counter deltas to the measured window",
    titleAr: "محاذاة فروق العدادات مع نافذة القياس",
    aliases: [
      "Align counter deltas to the measured window in an isolated lab",
      "محاذاة فروق العدادات مع نافذة القياس في المختبر المعزول",
    ],
    english:
        "Use snapshots from the same test interval and state the sample duration. A lifetime total cannot establish how many errors occurred during the trial.",
    arabic:
        "استخدم لقطتي عدادات تحددان فترة الاختبار نفسها واذكر مدتها. مجموع الأخطاء منذ التشغيل لا يبيّن عدد ما حدث خلال الجولة.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "validation-counter-reset",
    title: "When counter delta becomes invalid",
    titleAr: "متى يصبح فرق العداد غير صالح",
    aliases: [
      "interface counter decreased between samples",
      "انخفض عداد الواجهة بين القياسين",
    ],
    english:
        "Check for device reset, discontinuity, and counter width before treating a lower second sample as improvement. Mark an ambiguous interval invalid and remeasure from clean readings.",
    arabic:
        "تحقق من إعادة التشغيل وانقطاع سلسلة القياس وعرض العداد قبل اعتبار القراءة اللاحقة الأصغر تحسنًا. استبعد الفترة الملتبسة وأعد القياس من قراءات واضحة.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "validation-counter-units",
    title: "Bytes, bits and measurement layer",
    titleAr: "البايت والبت وطبقة القياس",
    aliases: [
      "Bytes, bits and measurement layer in an isolated lab",
      "البايت والبت وطبقة القياس في المختبر المعزول",
    ],
    english:
        "State which octets are counted and convert bytes per second to bits per second explicitly. Rates from different layers need not match even for the same traffic interval.",
    arabic:
        "حدّد أي بايتات تُحتسب وحوّل البايت في الثانية إلى بت في الثانية بوضوح. ليس لازمًا أن تتطابق معدلات الطبقات المختلفة في فترة الحركة نفسها.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "validation-line-goodput",
    title: "Advertised link rate versus delivered data",
    titleAr: "سرعة الوصلة المعلنة مقابل البيانات المسلمة",
    aliases: [
      "Advertised link rate versus delivered data in an isolated lab",
      "سرعة الوصلة المعلنة مقابل البيانات المسلمة في المختبر المعزول",
    ],
    english:
        "Treat nominal speed, forwarded rate, and useful application goodput as different quantities. Header overhead, retries, and bottlenecks can separate all three.",
    arabic:
        "افصل بين السرعة الاسمية ومعدل التمرير والبيانات المفيدة الواصلة للتطبيق. قد يختلف الثلاثة بسبب الترويسات وإعادة الإرسال ونقاط الاختناق.",
    sourceLabel: "RFC 6349 — Framework for TCP Throughput Testing",
  ),
  NetworkStudyEntry(
    id: "validation-frame-size",
    title: "Frame-size sample grid in a test lab",
    titleAr: "مصفوفة أحجام الإطارات في المختبر",
    aliases: [
      "Frame-size sample grid in a test lab in an isolated lab",
      "مصفوفة أحجام الإطارات في المختبر في المختبر المعزول",
    ],
    english:
        "Run small and large frame cases separately, recording packet and bit rates. Identical bit rates can impose very different packet-processing loads.",
    arabic:
        "اختبر الإطارات الصغيرة والكبيرة على نحو منفصل مع تسجيل معدل الحزم ومعدل البتات. قد يولد معدل البت نفسه حمل معالجة مختلفًا جدًا.",
    sourceLabel:
        "RFC 2544 — Benchmarking Methodology for Network Interconnect Devices; RFC 6815 — lab only",
  ),
  NetworkStudyEntry(
    id: "validation-packet-mix",
    title: "Declared mixed packet-size profile",
    titleAr: "تحديد مزيج أحجام الحزم",
    aliases: [
      "Declared mixed packet-size profile in an isolated lab",
      "تحديد مزيج أحجام الحزم في المختبر المعزول",
    ],
    english:
        "Publish the size distribution and proportions for a mixed-size isolated benchmark. Two averages can conceal different mixes and different pressure on per-packet processing.",
    arabic:
        "اذكر توزيع الأحجام ونسبها في المعيار المعزول المختلط. قد يخفي متوسطان متماثلان مزيجين مختلفين وحملين مختلفين على معالجة الحزم.",
    sourceLabel:
        "RFC 6985 — IMIX Genome: Specification of Variable Packet Sizes",
  ),
  NetworkStudyEntry(
    id: "validation-throughput-threshold",
    title: "Zero-loss benchmark versus acceptable service target",
    titleAr: "معيار انعدام الفقد مقابل هدف قبول الخدمة",
    aliases: [
      "Zero-loss benchmark versus acceptable service target in an isolated lab",
      "معيار انعدام الفقد مقابل هدف قبول الخدمة في المختبر المعزول",
    ],
    english:
        "A laboratory throughput benchmark under a zero-loss definition is not automatically the service acceptance target. Document whether your threshold allows loss and give the exact metric and interval.",
    arabic:
        "حد المختبر المعرّف بانعدام الفقد ليس تلقائيًا هدف قبول الخدمة. وثّق هل يسمح حد القبول بالفقد واذكر طريقة القياس والفترة بدقة.",
    sourceLabel:
        "RFC 2544 — Benchmarking Methodology for Network Interconnect Devices; RFC 6815 — lab only",
  ),
  NetworkStudyEntry(
    id: "validation-trial-drain",
    title: "Distinguish counting window from draining time",
    titleAr: "تمييز نافذة العد عن مهلة التفريغ",
    aliases: [
      "Distinguish counting window from draining time in an isolated lab",
      "تمييز نافذة العد عن مهلة التفريغ في المختبر المعزول",
    ],
    english:
        "Decide in advance whether late arrivals count within the trial, after it, or as lost. Keep the waiting rule unchanged across candidates so buffered late traffic cannot bias the comparison.",
    arabic:
        "حدّد مسبقًا هل تُحسب الحزم المتأخرة ضمن الجولة أم بعدها أم تُصنف مفقودة. ثبّت المهلة بين النسخ حتى لا تتسبب الحزم المؤجلة في انحياز المقارنة.",
    sourceLabel: "RFC 7680 — A One-Way Loss Metric for IPPM",
  ),
  NetworkStudyEntry(
    id: "validation-representative-rate",
    title: "Offered load is not achieved rate",
    titleAr: "الحمل المعروض ليس المعدل المحقق",
    aliases: [
      "Offered load is not achieved rate in an isolated lab",
      "الحمل المعروض ليس المعدل المحقق في المختبر المعزول",
    ],
    english:
        "Record the nominal target, what the sender actually emitted, and what the receiver actually accepted. A test configured for 200 Mbit/s that sends 120 cannot pass a 200 Mbit/s requirement.",
    arabic:
        "سجّل الهدف المحدد وما أرسله المولد فعلًا وما استقبله الطرف الآخر. اختبار مضبوط على ٢٠٠ ميغابت في الثانية لكنه يرسل ١٢٠ لا يثبت بلوغ ٢٠٠.",
    sourceLabel:
        "RFC 2544 — Benchmarking Methodology for Network Interconnect Devices; RFC 6815 — lab only",
  ),
  NetworkStudyEntry(
    id: "validation-busy-pair",
    title: "Simultaneous opposite-direction load case",
    titleAr: "حالة حمل متزامن في الاتجاهين",
    aliases: [
      "Simultaneous opposite-direction load case in an isolated lab",
      "حالة حمل متزامن في الاتجاهين في المختبر المعزول",
    ],
    english:
        "Specify a separate test for simultaneous load in both directions. Adding the best results from two independent one-way runs does not produce a measured bidirectional capacity.",
    arabic:
        "خصص اختبارًا مستقلًا عندما يتزامن الحمل في الاتجاهين. جمع أفضل نتيجتين من اختبارين أحاديي الاتجاه لا يعطي سعة مقاسة للاتجاهين معًا.",
    sourceLabel: "RFC 2889 — LAN Switch Benchmarking Methodology",
  ),
  NetworkStudyEntry(
    id: "validation-parallel-single",
    title: "Multiple flows compared with a single flow",
    titleAr: "مقارنة عدة تدفقات بتدفق واحد",
    aliases: [
      "Multiple flows compared with a single flow in an isolated lab",
      "مقارنة عدة تدفقات بتدفق واحد في المختبر المعزول",
    ],
    english:
        "Report one-flow behavior separately from multi-flow totals. Additional flows may expose unused paths or processing capacity without proving that a single transfer becomes faster.",
    arabic:
        "اعرض أداء تدفق واحد منفصلًا عن المجموع لعدة تدفقات. قد تكشف التدفقات الإضافية مسارات أو سعة معالجة غير مستخدمة دون أن يزداد أداء النقل الواحد.",
    sourceLabel: "RFC 6349 — Framework for TCP Throughput Testing",
  ),
  NetworkStudyEntry(
    id: "validation-one-way-clock",
    title: "One-way delay and clock error",
    titleAr: "التأخير أحادي الاتجاه وخطأ الساعات",
    aliases: [
      "One-way delay and clock error in an isolated lab",
      "التأخير أحادي الاتجاه وخطأ الساعات في المختبر المعزول",
    ],
    english:
        "One-way timestamps from different hosts require a known clock relationship and uncertainty. A two-millisecond result is not defensible if the clock error could be five milliseconds.",
    arabic:
        "تحتاج الطوابع الزمنية من مضيفين إلى معرفة العلاقة بين ساعتيهما وعدم اليقين فيها. لا يمكن الدفاع عن نتيجة ميلي ثانيتين إذا احتمل خطأ قدره خمس ميلي ثوانٍ.",
    sourceLabel: "RFC 7679 — A One-Way Delay Metric for IPPM",
  ),
  NetworkStudyEntry(
    id: "validation-rtt-no-halving",
    title: "Why half the round trip is not one-way delay",
    titleAr: "لماذا نصف زمن الذهاب والعودة ليس تأخير اتجاه واحد",
    aliases: ["can i divide rtt by two", "هل أقسم زمن الرحلة على اثنين"],
    english:
        "Forward and return paths can have different delays, and the responder can add time. Report the measured round trip unless independent evidence supports a one-way claim.",
    arabic:
        "قد يختلف تأخير مسار الذهاب عن العودة وقد يضيف المجيب وقتًا. اعرض الزمن المقاس للرحلة الكاملة ما لم يتوفر دليل مستقل لأحد الاتجاهين.",
    sourceLabel: "RFC 2681 — A Round-trip Delay Metric for IPPM",
  ),
  NetworkStudyEntry(
    id: "validation-percentile",
    title: "Latency percentile with sample count",
    titleAr: "المئين الزمني مع عدد العينات",
    aliases: [
      "Latency percentile with sample count in an isolated lab",
      "المئين الزمني مع عدد العينات في المختبر المعزول",
    ],
    english:
        "Publish the measurement method and sample count with the percentile. A slow tail may be important even if the mean is low, and very small samples cannot describe rare behavior reliably.",
    arabic:
        "انشر طريقة القياس وعدد العينات بجوار قيمة المئين. قد يكون الذيل البطيء مهمًا رغم انخفاض المتوسط ولا تصف عينة صغيرة الظواهر النادرة بدقة.",
    sourceLabel: "RFC 7679 — A One-Way Delay Metric for IPPM",
  ),
  NetworkStudyEntry(
    id: "validation-timeout",
    title: "Loss and timeout remain labeled in totals",
    titleAr: "إظهار الفقد وانتهاء المهلة في الإجماليات",
    aliases: [
      "Loss and timeout remain labeled in totals in an isolated lab",
      "إظهار الفقد وانتهاء المهلة في الإجماليات في المختبر المعزول",
    ],
    english:
        "Do not quietly drop timeouts before reporting latency results. Count loss or missing observations separately, apply the stated waiting rule and explain how the delay summary handles those cases.",
    arabic:
        "لا تحذف المهلات المنتهية بصمت قبل عرض أزمنة الوصول. احسب المفقود والغائب على حدة وطبّق قاعدة الانتظار المعلنة واشرح معالجة تلك الحالات في الملخص.",
    sourceLabel: "RFC 7680 — A One-Way Loss Metric for IPPM",
  ),
  NetworkStudyEntry(
    id: "validation-delay-variation",
    title: "Name the delay variation metric",
    titleAr: "تسمية مقياس تفاوت التأخير",
    aliases: [
      "Name the delay variation metric in an isolated lab",
      "تسمية مقياس تفاوت التأخير في المختبر المعزول",
    ],
    english:
        "The word jitter can refer to different calculations. Name whether you use differences between successive arrivals or delay relative to a reference, and avoid comparing unlike values.",
    arabic:
        "قد تعني كلمة تذبذب أكثر من حساب. وضّح هل تقيس الفروق بين الحزم المتعاقبة أم التأخير مقارنة بمرجع، ولا تقارن قيمًا مبنية على تعريفات مختلفة.",
    sourceLabel: "RFC 5481 — Packet Delay Variation Applicability Statement",
  ),
  NetworkStudyEntry(
    id: "validation-out-of-order",
    title: "Separate reorder, duplicate and loss",
    titleAr: "فصل إعادة الترتيب والتكرار والفقد",
    aliases: [
      "Separate reorder, duplicate and loss in an isolated lab",
      "فصل إعادة الترتيب والتكرار والفقد في المختبر المعزول",
    ],
    english:
        "Use sequence evidence to distinguish a late out-of-order item, a duplicate, and a missing item. Do not count a duplicate as replacement of a different missing item.",
    arabic:
        "استعمل ترتيب الأرقام لتمييز عنصر متأخر خارج الترتيب وعينة مكررة وعينة مفقودة. لا تحتسب النسخة المكررة تعويضًا لعنصر مختلف لم يصل.",
    sourceLabel: "RFC 4737 — Packet Reordering Metrics",
  ),
  NetworkStudyEntry(
    id: "validation-recovery-cut",
    title: "Define when recovery is complete in a virtual link drill",
    titleAr: "تعريف اكتمال التعافي في تمرين وصلة افتراضية",
    aliases: [
      "Define when recovery is complete in a virtual link drill in an isolated lab",
      "تعريف اكتمال التعافي في تمرين وصلة افتراضية في المختبر المعزول",
    ],
    english:
        "Start the clock from a recorded lab event and define recovery as sustained successful reception, not merely the first packet seen after interruption.",
    arabic:
        "ابدأ حساب الوقت من حدث مختبري مسجّل وعرّف التعافي بأنه استمرار استقبال ناجح، لا مجرد ظهور أول حزمة بعد الانقطاع.",
    sourceLabel:
        "RFC 6412 — Terminology for Benchmarking Link-State IGP Data-Plane Route Convergence",
  ),
  NetworkStudyEntry(
    id: "validation-admin-view",
    title: "Control-plane success versus delivered packet",
    titleAr: "نجاح مستوى التحكم مقابل وصول الحزمة",
    aliases: [
      "Control-plane success versus delivered packet in an isolated lab",
      "نجاح مستوى التحكم مقابل وصول الحزمة في المختبر المعزول",
    ],
    english:
        "A settled routing adjacency is a readiness signal, not proof that a test flow arrived. Keep separate evidence for the control plane and the expected forwarding behavior.",
    arabic:
        "استقرار علاقة الجوار في التوجيه إشارة جاهزية لا دليل وصول تدفق الاختبار. احتفظ بأدلة مستقلة لمستوى التحكم وسلوك التمرير المتوقع.",
    sourceLabel: "RFC 2330 — Framework for IP Performance Metrics",
  ),
  NetworkStudyEntry(
    id: "validation-sampling-gap",
    title: "Link polling missed a short episode",
    titleAr: "استطلاع الوصلة لم يرصد حادثة قصيرة",
    aliases: [
      "Link polling missed a short episode in an isolated lab",
      "استطلاع الوصلة لم يرصد حادثة قصيرة في المختبر المعزول",
    ],
    english:
        "Compare the polling interval with the observed event duration. A short interruption can occur entirely between polls, so a green periodic chart does not contradict the event by itself.",
    arabic:
        "قارن فترة الاستطلاع بمدة الحادثة المرصودة. قد يقع انقطاع قصير بين قياسين، لذلك لا ينفيه الرسم الدوري الأخضر وحده.",
    sourceLabel: "RFC 2330 — Framework for IP Performance Metrics",
  ),
  NetworkStudyEntry(
    id: "validation-probe-class",
    title: "Trace response is not application response",
    titleAr: "رد تتبع المسار ليس رد التطبيق",
    aliases: [
      "Trace response is not application response in an isolated lab",
      "رد تتبع المسار ليس رد التطبيق في المختبر المعزول",
    ],
    english:
        "A trace and an application flow can differ in protocol, ports, or packet treatment. Compare like fields before using a missing trace response as evidence of application loss.",
    arabic:
        "قد يختلف تتبع المسار عن تدفق التطبيق في البروتوكول أو المنافذ أو معاملة الحزم. قارن الحقول المتماثلة قبل اتخاذ غياب رد التتبع دليلًا لفقد التطبيق.",
    sourceLabel: "RFC 2330 — Framework for IP Performance Metrics",
  ),
  NetworkStudyEntry(
    id: "validation-hop-silence",
    title: "No reply at one hop but destination received",
    titleAr: "غياب رد قفزة مع وصول الحزمة إلى الوجهة",
    aliases: [
      "trace missing a middle reply but destination reachable",
      "قفزة صامتة في التتبع مع وصول الوجهة",
    ],
    english:
        "A silent intermediate hop or timeout can still forward traffic without producing a visible trace reply. Delivered destination evidence is stronger for that test flow than silence at an intermediate position.",
    arabic:
        "قد يمرر جهاز وسيط الحركة دون أن يظهر رد منه في التتبع. ثبوت وصول التدفق إلى الوجهة أقوى من غياب رد من عقدة وسيطة لهذا الاختبار.",
    sourceLabel:
        "RFC 1812 — Requirements for IP Version 4 Routers (ICMP guidance)",
  ),
  NetworkStudyEntry(
    id: "validation-flow-hashing",
    title: "Path differences across flow identifiers",
    titleAr: "اختلاف المسار باختلاف معرّف التدفق",
    aliases: [
      "Path differences across flow identifiers in an isolated lab",
      "اختلاف المسار باختلاف معرّف التدفق في المختبر المعزول",
    ],
    english:
        "Parallel routes can be selected from different flow fields. Reuse the declared lab flow identity when comparing routes; different paths alone do not show that routing failed.",
    arabic:
        "يمكن اختيار مسارات متوازية اعتمادًا على حقول التدفق. ثبّت هوية التدفق المعلنة في المختبر عند المقارنة؛ اختلاف المسار وحده لا يثبت فشل التوجيه.",
    sourceLabel: "RFC 2992 — Analysis of an Equal-Cost Multi-Path Algorithm",
  ),
  NetworkStudyEntry(
    id: "validation-asymmetry",
    title: "Destination reception and asymmetric return path",
    titleAr: "استقبال الوجهة والمسار العكسي غير المتماثل",
    aliases: [
      "Destination reception and asymmetric return path in an isolated lab",
      "استقبال الوجهة والمسار العكسي غير المتماثل في المختبر المعزول",
    ],
    english:
        "A source may time out even when the destination saw the request. Compare the receiver's evidence with the sender's result and treat return forwarding as its own question.",
    arabic:
        "قد تنتهي مهلة المصدر رغم أن الوجهة رصدت الطلب. قارن دليل المستقبل بنتيجة المرسل وافحص التمرير في الاتجاه المعاكس كمسألة مستقلة.",
    sourceLabel: "RFC 2681 — A Round-trip Delay Metric for IPPM",
  ),
  NetworkStudyEntry(
    id: "validation-telemetry-scope",
    title: "Device aggregate versus one selected flow",
    titleAr: "إجمالي الجهاز مقابل تدفق مختار",
    aliases: [
      "Device aggregate versus one selected flow in an isolated lab",
      "إجمالي الجهاز مقابل تدفق مختار في المختبر المعزول",
    ],
    english:
        "An interface chart can include unrelated lab traffic while a trace describes a single test case. Correlate the flow identity and interval before explaining one from the other.",
    arabic:
        "قد يتضمن رسم الواجهة حركة مختبرية غير مرتبطة بينما يخص التتبع حالة واحدة. طابق هوية التدفق والنافذة الزمنية قبل تفسير أحد الدليلين بالآخر.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "validation-observed-model",
    title: "Model prediction versus observed path evidence",
    titleAr: "توقع النموذج مقابل دليل المسار المرصود",
    aliases: [
      "Model prediction versus observed path evidence in an isolated lab",
      "توقع النموذج مقابل دليل المسار المرصود في المختبر المعزول",
    ],
    english:
        "Classify assertions as planned, model-inferred, or observed. If they disagree, keep both results and document the first differing fact instead of silently treating the simulator as a live measure.",
    arabic:
        "صنّف العبارات إلى مخططة أو مستنتجة من النموذج أو مرصودة. عند الاختلاف احتفظ بالدليلين ودوّن أول حقيقة مختلفة بدل اعتبار المحاكي قياسًا حيًا.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-capture-missing",
    title: "Receiver evidence missing due to capture scope",
    titleAr: "غياب دليل المستقبل بسبب نطاق الالتقاط",
    aliases: [
      "Receiver evidence missing due to capture scope in an isolated lab",
      "غياب دليل المستقبل بسبب نطاق الالتقاط في المختبر المعزول",
    ],
    english:
        "Inspect the evidence source and capture boundaries in the owned lab. Missing observation from a limited capture is not proof of packet loss without a known observation point and matching filter.",
    arabic:
        "افحص مصدر الدليل وحدود الالتقاط في المختبر المملوك. غياب الملاحظة من التقاط محدود لا يثبت الفقد دون نقطة رصد معروفة ومرشح مطابق.",
    sourceLabel: "RFC 2330 — Framework for IP Performance Metrics",
  ),
  NetworkStudyEntry(
    id: "validation-load-vs-idle",
    title: "Measure delay with and without synthetic load",
    titleAr: "قياس التأخير تحت حمل اصطناعي ودونه",
    aliases: [
      "Measure delay with and without synthetic load in an isolated lab",
      "قياس التأخير تحت حمل اصطناعي ودونه في المختبر المعزول",
    ],
    english:
        "Compare the same lab RTT case at idle and during a documented isolated load. An increase shows load-sensitive delay for that case but does not locate the queue by itself.",
    arabic:
        "قارن حالة زمن الرحلة نفسها في الخمول وأثناء حمل مختبري معزول موثّق. الزيادة تثبت تأثر هذه الحالة بالحمل لكنها لا تحدد موضع طابور الانتظار وحدها.",
    sourceLabel: "RFC 6349 — Framework for TCP Throughput Testing",
  ),
  NetworkStudyEntry(
    id: "validation-csv-accept",
    title: "Minimal acceptance evidence table",
    titleAr: "الحد الأدنى لجدول أدلة القبول",
    aliases: [
      "Minimal acceptance evidence table in an isolated lab",
      "الحد الأدنى لجدول أدلة القبول في المختبر المعزول",
    ],
    english:
        "Use case ID, lab revision, expected result, observed result, timestamp, and evidence location. Reviewers should be able to reproduce an individual row without inferring unrecorded steps.",
    arabic:
        "أدرج معرّف الحالة ومراجعة المختبر والتوقع والنتيجة المرصودة ووقتها ومكان الدليل. يجب أن يستطيع المراجع إعادة صف بعينه دون تخمين خطوات مفقودة.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-before-after",
    title: "Matched pre-migration and post-migration test",
    titleAr: "اختبار مطابق قبل الترحيل وبعده",
    aliases: [
      "Matched pre-migration and post-migration test in an isolated lab",
      "اختبار مطابق قبل الترحيل وبعده في المختبر المعزول",
    ],
    english:
        "Keep the lab pair, direction, packet profile and test duration fixed unless the changed item is the migration variable. Note unavoidable differences as limits, not improvements.",
    arabic:
        "ثبّت طرفي المختبر والاتجاه ونمط الحزم ومدة الاختبار إلا إذا كان التغيير جزءًا مقصودًا من الترحيل. اذكر الفروق التي لا يمكن تجنبها كحدود للمقارنة لا كتحسينات.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-rollback-proof",
    title: "Rehearse rollback in an isolated replica",
    titleAr: "التدرب على التراجع في نسخة معزولة",
    aliases: [
      "Rehearse rollback in an isolated replica in an isolated lab",
      "التدرب على التراجع في نسخة معزولة في المختبر المعزول",
    ],
    english:
        "Restore the last known lab revision and rerun its reference cases. Loading the file successfully is insufficient if the prior behavior does not return.",
    arabic:
        "استعد مراجعة المختبر السابقة المعروفة وأعد الحالات المرجعية. فتح الملف بنجاح غير كافٍ إذا لم يعد السلوك السابق.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-migration-baseline-unhealthy",
    title: "The pre-migration reference already fails",
    titleAr: "المرجع قبل الترحيل فاشل أصلًا",
    aliases: [
      "The pre-migration reference already fails in an isolated lab",
      "المرجع قبل الترحيل فاشل أصلًا في المختبر المعزول",
    ],
    english:
        "Record the pre-existing failure and mark that case as unable to judge a regression unless an independent expected result is available. Do not let a second failure count as improvement.",
    arabic:
        "وثّق الفشل السابق وبيّن أن الحالة لا تصلح للحكم على التراجع دون توقع مستقل. لا تعتبر تكرار الفشل تحسنًا.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-partial-accept",
    title: "Different acceptance verdicts by traffic class",
    titleAr: "أحكام قبول مختلفة بحسب فئة الحركة",
    aliases: [
      "Different acceptance verdicts by traffic class in an isolated lab",
      "أحكام قبول مختلفة بحسب فئة الحركة في المختبر المعزول",
    ],
    english:
        "Report passing, failing, and untested service profiles individually. A successful best-effort case does not waive an explicit latency target for a separate traffic class.",
    arabic:
        "اعرض نتائج فئات الخدمة الناجحة والفاشلة وغير المختبرة على حدة. نجاح حركة أفضل جهد لا يلغي حد التأخير المطلوب لفئة أخرى.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-map-drift",
    title: "Detect unexpected changes outside migration scope",
    titleAr: "كشف التغييرات غير المتوقعة خارج نطاق الترحيل",
    aliases: [
      "Detect unexpected changes outside migration scope in an isolated lab",
      "كشف التغييرات غير المتوقعة خارج نطاق الترحيل في المختبر المعزول",
    ],
    english:
        "Compare declared devices, links, and addresses with the isolated candidate before measuring. Unexpected structural drift invalidates a claimed one-variable comparison until explained.",
    arabic:
        "طابق الأجهزة والوصلات والعناوين المعلنة مع النسخة المعزولة قبل القياس. أي انحراف هيكلي غير متوقع يبطل ادعاء تغيير متغير واحد حتى يفسر.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-migration-cold-reopen",
    title: "Acceptance after cold lab reopening",
    titleAr: "القبول بعد إعادة فتح المختبر من حالة باردة",
    aliases: [
      "reopen saved network and rerun acceptance",
      "إعادة فتح الشبكة المحفوظة وإعادة القبول",
    ],
    english:
        "Close the disposable lab, reopen the saved candidate, and re-run a small critical path matrix. That can expose missing persistent settings that an uninterrupted run would not show.",
    arabic:
        "أغلق المختبر القابل للاستبدال وافتح النسخة المحفوظة من جديد ثم أعد مصفوفة صغيرة للمسارات الحرجة. قد يكشف ذلك إعدادات غير محفوظة لا تظهر عند استمرار التشغيل.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-gate-before",
    title: "Set cutover thresholds before measurements",
    titleAr: "تحديد حدود قبول الترحيل قبل القياسات",
    aliases: [
      "Set cutover thresholds before measurements in an isolated lab",
      "تحديد حدود قبول الترحيل قبل القياسات في المختبر المعزول",
    ],
    english:
        "Agree on metric units, repeated-run policy and blocking cases before evaluating the candidate. Otherwise a threshold chosen after seeing the numbers can hide a failure.",
    arabic:
        "اتفق على وحدات القياس وسياسة التكرار والحالات المانعة قبل تقييم النسخة المرشحة. اختيار حد بعد رؤية الأرقام قد يخفي فشلًا.",
    sourceLabel:
        "Isolated lab acceptance guidance (not a standards requirement)",
  ),
  NetworkStudyEntry(
    id: "validation-lab-budget",
    title: "Limit benchmarking to a dedicated virtual test network",
    titleAr: "قصر قياس الأداء على شبكة اختبار افتراضية مخصصة",
    aliases: [
      "rfc 2544 benchmark network isolation",
      "عزل شبكة اختبار قياس الأداء",
    ],
    english:
        "A loss-bound stress benchmark belongs in a dedicated lab without production forwarding. A representative topology is useful, but connecting the exercise to live traffic invalidates that isolation.",
    arabic:
        "اختبار الإجهاد الذي يبحث عن حد الفقد مكانه مختبر مستقل عن تمرير الإنتاج. يفيد تمثيل المخطط، لكن ربط التمرين بحركة حية يلغي العزل.",
    sourceLabel: "RFC 6815 — Use on Production Networks Considered Harmful",
  ),
  NetworkStudyEntry(
    id: "validation-simulation-ceiling",
    title: "Virtual simulation is not hardware throughput certification",
    titleAr: "المحاكاة الافتراضية ليست شهادة سعة للأجهزة",
    aliases: [
      "Virtual simulation is not hardware throughput certification in an isolated lab",
      "المحاكاة الافتراضية ليست شهادة سعة للأجهزة في المختبر المعزول",
    ],
    english:
        "A simulator establishes behavior under its model and resource limits. Do not certify physical forwarding performance from virtual test rates on a shared host.",
    arabic:
        "يثبت المحاكي السلوك ضمن نموذجه وحدود موارده. لا تصادق على سعة التمرير في الأجهزة المادية اعتمادًا على معدلات اختبار افتراضي يعمل على مضيف مشترك.",
    sourceLabel:
        "RFC 2544 — Benchmarking Methodology for Network Interconnect Devices; RFC 6815 — lab only",
  ),
  NetworkStudyEntry(
    id: "validation-next-evidence",
    title: "Localize a discrepancy to one evidence boundary",
    titleAr: "حصر التناقض عند حد رصد واحد",
    aliases: [
      "Localize a discrepancy to one evidence boundary in an isolated lab",
      "حصر التناقض عند حد رصد واحد في المختبر المعزول",
    ],
    english:
        "Identify the last known-good observation and the first missing one for the exact same lab flow. Inspect the interval between those viewpoints instead of guessing from an uncorrelated summary.",
    arabic:
        "حدد آخر ملاحظة سليمة وأول ملاحظة غائبة للتدفق المختبري نفسه. افحص المنطقة بين نقطتي الرصد بدل التخمين من ملخص لا يرتبط بالتدفق.",
    sourceLabel: "RFC 2330 — Framework for IP Performance Metrics",
  ),
];
