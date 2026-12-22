import 'network_study_entry.dart';

/// Offline WAN evidence, path diversity, and provider transition reasoning.
const List<NetworkStudyEntry> networkStudyWanResilience = [
  NetworkStudyEntry(
    id: "wan-link-vs-internet",
    title: "Why is a branch WAN port up when the ISP cannot carry traffic?",
    titleAr: "لماذا يظهر منفذ الفرع في حالة عمل رغم توقف الاتصال عبر المزود؟",
    aliases: [
      "Why is a branch WAN port up when the ISP cannot carry traffic",
      "لماذا يظهر منفذ الفرع في حالة عمل رغم توقف الاتصال عبر المزود",
    ],
    english:
        "Ethernet carrier may only prove the handoff device is powered. Compare handoff status with a path-specific remote check; do not equate the two.",
    arabic:
        "قد يثبت رابط إيثرنت تشغيل جهاز التسليم فقط. قارن حالة التسليم بفحص بعيد خاص بالمسار ولا تساوِ بينهما.",
    sourceLabel: "RFC 5880, Bidirectional Forwarding Detection (BFD)",
  ),
  NetworkStudyEntry(
    id: "wan-bfd-one-path",
    title: "A BFD session is up. Does that prove both uplinks work?",
    titleAr: "هل نجاح جلسة كشف الانقطاع السريع يثبت عمل الوصلتين؟",
    aliases: [
      "A BFD session is up. Does that prove both uplinks work",
      "هل نجاح جلسة كشف الانقطاع السريع يثبت عمل الوصلتين",
    ],
    english:
        "No. It shows continuity for the monitored forwarding path between its endpoints. Review each uplink and the relevant application path separately.",
    arabic:
        "لا. تثبت الجلسة استمرارية مسارها بين نقطتي القياس. راجع كل وصلة ومسار التطبيق المعني على حدة.",
    sourceLabel: "RFC 5880, Bidirectional Forwarding Detection (BFD)",
  ),
  NetworkStudyEntry(
    id: "wan-bfd-timers",
    title:
        "Why can aggressive failure detection make an unstable branch worse?",
    titleAr: "لماذا قد يزيد الكشف السريع جداً عن الانقطاع اضطراب الفرع؟",
    aliases: [
      "Why can aggressive failure detection make an unstable branch worse",
      "لماذا قد يزيد الكشف السريع جداً عن الانقطاع اضطراب الفرع",
    ],
    english:
        "Short intervals and a small detection multiplier lower tolerance for delay or missed control packets. Assess false trips and failover delay together instead of racing for the shortest timer.",
    arabic:
        "تخفض الفواصل القصيرة ومعامل الكشف الصغير تحمل التأخير أو فقد رسائل التحكم. قيّم الانتقالات الكاذبة وزمن التحويل معاً بدلاً من اختيار أقصر مؤقت.",
    sourceLabel: "RFC 5880, Bidirectional Forwarding Detection (BFD)",
  ),
  NetworkStudyEntry(
    id: "wan-probe-follow-wrong",
    title:
        "Why did a primary WAN health check stay green after backup took over?",
    titleAr:
        "لماذا بقي فحص الوصلة الأساسية ناجحاً بعد انتقال المرور إلى الاحتياطية؟",
    aliases: [
      "Why did a primary WAN health check stay green after backup took over",
      "لماذا بقي فحص الوصلة الأساسية ناجحاً بعد انتقال المرور إلى الاحتياطية",
    ],
    english:
        "The check may have followed the new default route, reaching its target over backup. Confirm observed source, path and remote target before judging primary recovery.",
    arabic:
        "ربما اتبع الفحص المسار الافتراضي الجديد ووصل إلى الهدف عبر الاحتياطية. تحقق من المصدر والمسار والهدف قبل الحكم على تعافي الأساسية.",
    sourceLabel:
        "Cisco IOS XE IP SLAs Configuration Guide; Cisco IP SLAs Object Tracking Configuration",
  ),
  NetworkStudyEntry(
    id: "wan-upstream-target-dependency",
    title: "What if the health-check target itself failed?",
    titleAr: "ماذا لو تعطّل هدف فحص الصحة نفسه؟",
    aliases: [
      "What if the health-check target itself failed",
      "ماذا لو تعطّل هدف فحص الصحة نفسه",
    ],
    english:
        "One failed target does not identify the branch circuit as the cause. Compare independent destinations and check whether healthy branches see the same target failure.",
    arabic:
        "تعطل هدف واحد لا يثبت أن دارة الفرع هي السبب. قارن أهدافاً مستقلة وتحقق مما إذا كانت فروع سليمة ترى العطل نفسه.",
    sourceLabel:
        "Cisco IOS XE IP SLAs Configuration Guide; Cisco IP SLAs Object Tracking Configuration",
  ),
  NetworkStudyEntry(
    id: "wan-all-vs-any-target",
    title: "How do all-target and any-target success rules change failover?",
    titleAr: "كيف تغير قواعد نجاح كل الأهداف أو أي هدف قرار التحويل؟",
    aliases: [
      "How do all-target and any-target success rules change failover",
      "كيف تغير قواعد نجاح كل الأهداف أو أي هدف قرار التحويل",
    ],
    english:
        "Any-target success tolerates a single observer failure but can miss partial outages. All-target success notices partial reachability but may fail over unnecessarily. Choose based on service intent.",
    arabic:
        "يتحمل شرط نجاح أي هدف تعطل مراقب واحد لكنه قد يفوّت عطلاً جزئياً. يلاحظ شرط نجاح الجميع الأعطال الجزئية لكنه قد يحوّل الوصلة دون حاجة. اختر وفق متطلبات الخدمة.",
    sourceLabel:
        "Cisco IOS XE IP SLAs Configuration Guide; Cisco IP SLAs Object Tracking Configuration",
  ),
  NetworkStudyEntry(
    id: "wan-up-down-hysteresis",
    title: "Why require longer evidence for recovery than for failure?",
    titleAr: "لماذا نحتاج إلى دليل أطول للتعافي مقارنة بالفشل؟",
    aliases: [
      "Why require longer evidence for recovery than for failure",
      "لماذا نحتاج إلى دليل أطول للتعافي مقارنة بالفشل",
    ],
    english:
        "Different failure and recovery thresholds reduce oscillation while the circuit is marginal. Document how long a recovered path must stay healthy and what happens to current sessions.",
    arabic:
        "تقلل حدود الفشل والتعافي المختلفة التذبذب عندما تكون الوصلة غير مستقرة. وثّق مدة الصحة المطلوبة قبل العودة ومصير الجلسات الحالية.",
    sourceLabel:
        "Cisco IOS XE IP SLAs Configuration Guide; Cisco IP SLAs Object Tracking Configuration",
  ),
  NetworkStudyEntry(
    id: "wan-failback-manual",
    title: "When is planned failback preferable to immediate failback?",
    titleAr:
        "متى نفضّل العودة المجدولة بدلاً من العودة الفورية للوصلة الأساسية؟",
    aliases: [
      "When is planned failback preferable to immediate failback",
      "متى نفضّل العودة المجدولة بدلاً من العودة الفورية للوصلة الأساسية",
    ],
    english:
        "After a shaky recovery, waiting can avoid another cutover during critical activity. Compare the backup's remaining headroom and risk with the sensitivity of current sessions.",
    arabic:
        "بعد تعافٍ متردد قد يمنع الانتظار انتقالاً آخر أثناء نشاط مهم. قارن السعة المتبقية ومخاطر الوصلة الاحتياطية بحساسية الجلسات الحالية.",
    sourceLabel:
        "Cisco IOS XE IP SLAs Configuration Guide; Cisco IP SLAs Object Tracking Configuration",
  ),
  NetworkStudyEntry(
    id: "wan-backup-prod-fit",
    title: "What evidence should define the backup WAN's supported load?",
    titleAr: "ما الدليل الذي يحدد حمل الوصلة الاحتياطية المدعوم؟",
    aliases: [
      "What evidence should define the backup WAN's supported load",
      "ما الدليل الذي يحدد حمل الوصلة الاحتياطية المدعوم",
    ],
    english:
        "Use a success definition per critical service and the tested backup capacity, not the primary circuit's rate. Identify which bulk jobs must wait during an outage.",
    arabic:
        "حدد النجاح لكل خدمة أساسية والسعة المختبرة للاحتياطية لا سرعة الأساسية. بيّن الأعمال كبيرة الحجم التي تنتظر أثناء الانقطاع.",
    sourceLabel:
        "Cisco IOS XE IP SLAs Configuration Guide; Cisco IP SLAs Object Tracking Configuration",
  ),
  NetworkStudyEntry(
    id: "wan-loadsharing-standby",
    title: "Does active-passive WAN add both ISP bandwidths in ordinary use?",
    titleAr:
        "هل يجمع الاتصال الأساسي والاحتياطي سرعتي المزودين في الاستخدام العادي؟",
    aliases: [
      "Does active-passive WAN add both ISP bandwidths in ordinary use",
      "هل يجمع الاتصال الأساسي والاحتياطي سرعتي المزودين في الاستخدام العادي",
    ],
    english:
        "No. The standby normally contributes resilience, not additive throughput. Steady-state sharing is a separate design with per-flow placement and return-path considerations.",
    arabic:
        "لا. الاحتياطي مخصص عادة للاستمرارية لا لزيادة السرعة الإجمالية. تقاسم الحمل تصميم منفصل يراعي توزيع التدفقات ومسار العودة.",
    sourceLabel:
        "Cisco IOS XE IP SLAs Configuration Guide; Cisco IP SLAs Object Tracking Configuration",
  ),
  NetworkStudyEntry(
    id: "wan-sla-per-class",
    title:
        "Can an SD-WAN path be healthy for backup files but unsuitable for voice?",
    titleAr:
        "هل قد يكون مسار الشبكة المعرفة بالبرمجيات مناسباً للنسخ الاحتياطي لا للصوت؟",
    aliases: [
      "Can an SD-WAN path be healthy for backup files but unsuitable for voice",
      "هل قد يكون مسار الشبكة المعرفة بالبرمجيات مناسباً للنسخ الاحتياطي لا للصوت",
    ],
    english:
        "Yes. Different classes can have distinct loss, delay and jitter objectives. A tunnel remaining up does not imply that every traffic class meets its SLA.",
    arabic:
        "نعم. قد تختلف أهداف الفقد والتأخير وتذبذبه بين الفئات. استمرار النفق لا يعني استيفاء هدف الأداء لكل فئة.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-no-path-meets",
    title: "What happens if no SD-WAN path meets an application's SLA?",
    titleAr: "ماذا يحدث عندما لا يحقق أي مسار هدف أداء التطبيق؟",
    aliases: [
      "What happens if no SD-WAN path meets an application's SLA",
      "ماذا يحدث عندما لا يحقق أي مسار هدف أداء التطبيق",
    ],
    english:
        "It depends on configured fallback. Some policies choose an eligible best effort path; others restrict forwarding. Verify the actual rule rather than assuming either continuity or a drop.",
    arabic:
        "يتوقف ذلك على سياسة التراجع المضبوطة. قد تختار إحداها أفضل مسار متاح وقد تقيّد أخرى الإرسال. تحقق من القاعدة الفعلية ولا تفترض الاستمرار أو الإسقاط.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-preferred-reachable",
    title: "Is an application's preferred WAN tunnel a reachability guarantee?",
    titleAr: "هل تفضيل نفق للتطبيق يضمن قابلية الوصول؟",
    aliases: [
      "Is an application's preferred WAN tunnel a reachability guarantee",
      "هل تفضيل نفق للتطبيق يضمن قابلية الوصول",
    ],
    english:
        "No. Preference ranks eligible paths; destination routing, matching policy and return forwarding must still work. Review observed per-flow decisions independently of the configured intent.",
    arabic:
        "لا. يرتب التفضيل المسارات المؤهلة؛ يجب أن يعمل توجيه الوجهة ومطابقة السياسة ومسار العودة أيضاً. راجع قرار التدفق المرصود بعيداً عن التفضيل المعلن.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-sla-window-smoothing",
    title:
        "Why may an SD-WAN dashboard pass the current SLA despite a recent voice glitch?",
    titleAr:
        "لماذا قد تظهر لوحة مراقبة أداء النفق ناجحة رغم تقطع الصوت قبل قليل؟",
    aliases: [
      "Why may an SD-WAN dashboard pass the current SLA despite a recent voice glitch",
      "لماذا قد تظهر لوحة مراقبة أداء النفق ناجحة رغم تقطع الصوت قبل قليل",
    ],
    english:
        "A rolling window can average across a burst or hide it after rollover. Compare exact timestamps and shorter evidence with the affected call and the policy calculation window.",
    arabic:
        "قد تخفي النافذة المتحركة طفرة قصيرة بالمتوسط أو تتجاوز زمنها. قارن التوقيت وقياسات أقصر بالمكالمة ونافذة حساب السياسة.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-missing-probe-samples",
    title: "What does an empty SD-WAN latency chart prove?",
    titleAr: "ماذا يثبت مخطط تأخير نفق فارغ؟",
    aliases: [
      "What does an empty SD-WAN latency chart prove",
      "ماذا يثبت مخطط تأخير نفق فارغ",
    ],
    english:
        "Nothing about performance unless the platform explicitly defines its gaps. Distinguish missing telemetry, no eligible tunnel, and measured zero before drawing conclusions.",
    arabic:
        "لا يثبت شيئاً عن الأداء ما لم تعرّف المنصة الفراغ صراحة. ميّز غياب البيانات عن عدم وجود نفق مؤهل أو قيمة صفر مقاسة.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-probe-app-decoupled",
    title: "Why can an SD-WAN tunnel meet SLA while one SaaS service is slow?",
    titleAr: "لماذا قد يحقق النفق هدف الأداء بينما تبطؤ خدمة سحابية واحدة؟",
    aliases: [
      "Why can an SD-WAN tunnel meet SLA while one SaaS service is slow",
      "لماذا قد يحقق النفق هدف الأداء بينما تبطؤ خدمة سحابية واحدة",
    ],
    english:
        "Tunnel probes observe their endpoints and traffic characteristics, not every Internet or SaaS segment. Check service-facing evidence separately before moving unrelated applications.",
    arabic:
        "تراقب مجسات النفق طرفيه وخصائص مرورها لا جميع مقاطع الإنترنت أو الخدمة. افحص أدلة الخدمة نفسها قبل نقل تطبيقات غير متأثرة.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-brownout-vs-down",
    title: "What distinguishes a WAN brownout from a hard outage?",
    titleAr: "ما الفرق بين تدهور أداء اتصال الفرع والانقطاع الكامل؟",
    aliases: [
      "What distinguishes a WAN brownout from a hard outage",
      "ما الفرق بين تدهور أداء اتصال الفرع والانقطاع الكامل",
    ],
    english:
        "A brownout still forwards some traffic but shows degraded loss, delay or consistency. An outage stops the monitored forwarding. Track both because link-up evidence misses brownouts.",
    arabic:
        "يبقي التدهور بعض المرور مع ضعف في الفقد أو التأخير أو الثبات. يوقف الانقطاع الإرسال الخاضع للرصد. سجل الحالتين لأن مؤشر الرابط لا يرصد كل تدهور.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-sla-one-direction",
    title: "Can two branches disagree on the same tunnel's quality?",
    titleAr: "هل يمكن أن يختلف فرعان في تقييم جودة النفق نفسه؟",
    aliases: [
      "Can two branches disagree on the same tunnel's quality",
      "هل يمكن أن يختلف فرعان في تقييم جودة النفق نفسه",
    ],
    english:
        "Yes. Direction-dependent congestion, measurement windows and reporting can differ. Align direction, time and metric definitions before calling one result incorrect.",
    arabic:
        "نعم. قد يختلف الازدحام حسب الاتجاه وكذلك نوافذ القياس والتقارير. طابق الاتجاه والوقت وتعريف المقياس قبل اعتبار إحدى القراءتين خاطئة.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-edge-overlay-underlay",
    title: "Why can the ISP connection work while all overlay tunnels fail?",
    titleAr: "لماذا قد يعمل اتصال المزود بينما تتعطل كل الأنفاق فوقه؟",
    aliases: [
      "Why can the ISP connection work while all overlay tunnels fail",
      "لماذا قد يعمل اتصال المزود بينما تتعطل كل الأنفاق فوقه",
    ],
    english:
        "Underlay connectivity and overlay forwarding have separate dependencies. Check whether the problem affects remote tunnel paths or overlay routing and whether local Internet traffic actually works.",
    arabic:
        "لاتصال الطبقة التحتية والتوجيه عبر الأنفاق تبعيات مستقلة. تحقق من مسارات أطراف الأنفاق وتوجيهها ومن عمل مرور الإنترنت المحلي فعلياً.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-healthy-control-no-user",
    title: "Does reachable SD-WAN management mean user traffic is restored?",
    titleAr:
        "هل الوصول إلى إدارة الشبكة المعرفة بالبرمجيات يعني عودة مرور المستخدم؟",
    aliases: [
      "Does reachable SD-WAN management mean user traffic is restored",
      "هل الوصول إلى إدارة الشبكة المعرفة بالبرمجيات يعني عودة مرور المستخدم",
    ],
    english:
        "No. Controller or dashboard access observes a management path. Verify application or data-plane results independently, especially on the selected backup transport.",
    arabic:
        "لا. الوصول إلى لوحة الإدارة يرصد مسار الإدارة. تحقق مستقلاً من التطبيقات أو مسار البيانات، خصوصاً على وسيلة النقل الاحتياطية المختارة.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-class-sla-evidence",
    title: "What should an SD-WAN steering incident record per application?",
    titleAr: "ماذا يوثّق سجل توجيه المرور لكل تطبيق عند حدوث مشكلة؟",
    aliases: [
      "What should an SD-WAN steering incident record per application",
      "ماذا يوثّق سجل توجيه المرور لكل تطبيق عند حدوث مشكلة",
    ],
    english:
        "Record traffic class, objective, qualifying paths, selected path, interval and actual symptom. Policy expectation alone does not tell which path a flow used.",
    arabic:
        "سجّل فئة المرور والهدف والمسارات المؤهلة والمسار المختار والفترة والعرض الفعلي. التوقع من السياسة وحده لا يحدد مسار التدفق.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-overlay-fallback-policy",
    title:
        "Can one app stay local while another goes through a hub after failover?",
    titleAr: "هل قد يخرج تطبيق محلياً ويعبر تطبيق آخر المركز بعد التحويل؟",
    aliases: [
      "Can one app stay local while another goes through a hub after failover",
      "هل قد يخرج تطبيق محلياً ويعبر تطبيق آخر المركز بعد التحويل",
    ],
    english:
        "Yes, if their classes, route eligibility or site access policies differ. Compare intended egress and observed path per application rather than labeling the whole site failed.",
    arabic:
        "نعم إذا اختلفت الفئات أو أهلية المسارات أو سياسة الموقع. قارن الخروج المقصود والمسار المرصود لكل تطبيق بدلاً من وصف الموقع كله بأنه متعطل.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-nat-state",
    title:
        "Why do new sessions work after failover while active sessions disconnect?",
    titleAr: "لماذا تعمل الجلسات الجديدة بعد التحويل وتنقطع الجلسات القائمة؟",
    aliases: [
      "Why do new sessions work after failover while active sessions disconnect",
      "لماذا تعمل الجلسات الجديدة بعد التحويل وتنقطع الجلسات القائمة",
    ],
    english:
        "The new egress may use different translation state or public addresses. New connections can establish fresh state; old sessions do not automatically migrate.",
    arabic:
        "قد يستخدم مسار الخروج الجديد حالة ترجمة أو عناوين عامة مختلفة. تستطيع الاتصالات الجديدة إنشاء حالة جديدة ولا تنتقل الجلسات القديمة تلقائياً.",
    sourceLabel:
        "RFC 3022, Traditional IP Network Address Translator (Traditional NAT)",
  ),
  NetworkStudyEntry(
    id: "wan-public-source-allow",
    title:
        "Why can only certain partners fail when the branch uses its backup ISP?",
    titleAr: "لماذا يفشل الاتصال مع شركاء محددين فقط عبر المزود الاحتياطي؟",
    aliases: [
      "Why can only certain partners fail when the branch uses its backup ISP",
      "لماذا يفشل الاتصال مع شركاء محددين فقط عبر المزود الاحتياطي",
    ],
    english:
        "Some partners may expect traffic from the primary public source address. Compare authorized partner requirements and the backup's known egress identity before attributing failure to routing.",
    arabic:
        "قد يتوقع بعض الشركاء عنوان المصدر العام الأساسي. قارن متطلباتهم المصرح بها بهوية الخروج المعروفة للوصلة الاحتياطية قبل نسبة المشكلة للتوجيه.",
    sourceLabel:
        "RFC 3022, Traditional IP Network Address Translator (Traditional NAT)",
  ),
  NetworkStudyEntry(
    id: "wan-egress-inbound-duality",
    title:
        "Does outbound backup also keep branch-hosted inbound services reachable?",
    titleAr:
        "هل يبقي احتياط الخروج الخدمات المستضافة في الفرع قابلة للوصول من الخارج؟",
    aliases: [
      "Does outbound backup also keep branch-hosted inbound services reachable",
      "هل يبقي احتياط الخروج الخدمات المستضافة في الفرع قابلة للوصول من الخارج",
    ],
    english:
        "Not automatically. Inbound service needs its own reachable address, return path and service continuity plan. Test the two directions as separate acceptance items.",
    arabic:
        "ليس تلقائياً. تحتاج الخدمة الواردة إلى عنوان قابل للوصول ومسار عودة وخطة استمرارية مستقلة. قيّم الاتجاهين كبندين منفصلين.",
    sourceLabel:
        "RFC 3022, Traditional IP Network Address Translator (Traditional NAT)",
  ),
  NetworkStudyEntry(
    id: "wan-asymmetry-evidence",
    title:
        "How can an asymmetric return path break a service when both circuits are up?",
    titleAr: "كيف يعطل مسار عودة غير متماثل خدمة رغم عمل الدارتين؟",
    aliases: [
      "How can an asymmetric return path break a service when both circuits are up",
      "كيف يعطل مسار عودة غير متماثل خدمة رغم عمل الدارتين",
    ],
    english:
        "A stateful path or source-validation policy may expect conditions not satisfied on the return circuit. Compare approved observations for both directions before labeling the forward path faulty.",
    arabic:
        "قد يتوقع المسار المتتبع للحالة أو تحقق المصدر شروطاً لا يحققها مسار العودة. قارن المشاهدات المعتمدة للاتجاهين قبل اتهام مسار الذهاب.",
    sourceLabel: "RFC 3704, Ingress Filtering for Multihomed Networks",
  ),
  NetworkStudyEntry(
    id: "wan-asymmetry-not-defect",
    title: "Does unequal forward and return routing always indicate a fault?",
    titleAr: "هل اختلاف مساري الذهاب والعودة دليل عطل دائماً؟",
    aliases: [
      "Does unequal forward and return routing always indicate a fault",
      "هل اختلاف مساري الذهاب والعودة دليل عطل دائماً",
    ],
    english:
        "No. Asymmetry is possible by design. It matters when it conflicts with supported forwarding, stateful inspection, validation or service objectives.",
    arabic:
        "لا. قد يكون الاختلاف جزءاً من التصميم. يصبح مشكلة عندما يتعارض مع التوجيه المدعوم أو التحقق أو المعالجة المتتبعة للحالة أو أهداف الخدمة.",
    sourceLabel: "RFC 3704, Ingress Filtering for Multihomed Networks",
  ),
  NetworkStudyEntry(
    id: "wan-provider-filter-evidence",
    title:
        "What evidence is needed before blaming backup-provider source validation?",
    titleAr: "ما الدليل اللازم قبل اتهام تحقق المصدر لدى المزود الاحتياطي؟",
    aliases: [
      "What evidence is needed before blaming backup-provider source validation",
      "ما الدليل اللازم قبل اتهام تحقق المصدر لدى المزود الاحتياطي",
    ],
    english:
        "Compare the approved source-address plan with the documented provider policy and obtain authorized directional evidence. A one-way symptom alone is not proof of filtering.",
    arabic:
        "قارن خطة عناوين المصدر المعتمدة بسياسة المزود الموثقة واحصل على دليل مرخص لكل اتجاه. العرض أحادي الاتجاه لا يثبت التصفية وحده.",
    sourceLabel: "RFC 3704, Ingress Filtering for Multihomed Networks",
  ),
  NetworkStudyEntry(
    id: "wan-inout-policy",
    title:
        "Will preferring one ISP locally make outside networks choose it too?",
    titleAr: "هل يدفع تفضيل مزود محلياً الشبكات الخارجية لاختياره أيضاً؟",
    aliases: [
      "Will preferring one ISP locally make outside networks choose it too",
      "هل يدفع تفضيل مزود محلياً الشبكات الخارجية لاختياره أيضاً",
    ],
    english:
        "No. Local preference concerns local route selection; other networks apply their own import and selection policies. Treat inbound and outbound intent independently.",
    arabic:
        "لا. يخص التفضيل المحلي اختيار المسار لديك؛ تطبق الشبكات الأخرى سياسات الاستيراد والاختيار الخاصة بها. خطط لكل اتجاه بصورة مستقلة.",
    sourceLabel:
        "RFC 4271, A Border Gateway Protocol 4 (BGP-4); RFC 1812, Requirements for IP Version 4 Routers",
  ),
  NetworkStudyEntry(
    id: "wan-dns-ttl-remaining",
    title:
        "Why do users continue following the previous WAN service address after DNS changes?",
    titleAr:
        "لماذا يستمر بعض المستخدمين في استخدام عنوان الخدمة السابق بعد تعديل نظام الأسماء؟",
    aliases: [
      "Why do users continue following the previous WAN service address after DNS changes",
      "لماذا يستمر بعض المستخدمين في استخدام عنوان الخدمة السابق بعد تعديل نظام الأسماء",
    ],
    english:
        "Resolvers and clients may still use cached answers until their retention rules allow refresh. Validate authoritative answers and the observed resolver behavior separately.",
    arabic:
        "قد يستمر المحللون والعملاء باستخدام الإجابات المخزنة حتى تسمح قواعد الاحتفاظ بالتجديد. تحقق من الإجابة الرسمية وسلوك المحلل المرصود بصورة منفصلة.",
    sourceLabel:
        "RFC 1034, Domain Names—Concepts and Facilities; RFC 2308, Negative Caching of DNS Queries",
  ),
  NetworkStudyEntry(
    id: "wan-dns-lowering-late",
    title:
        "Does lowering a DNS TTL during failure shorten records already cached?",
    titleAr:
        "هل يختصر خفض مدة صلاحية سجل الأسماء أثناء العطل عمر الإجابات المخزنة سابقاً؟",
    aliases: [
      "Does lowering a DNS TTL during failure shorten records already cached",
      "هل يختصر خفض مدة صلاحية سجل الأسماء أثناء العطل عمر الإجابات المخزنة سابقاً",
    ],
    english:
        "Not retroactively. Existing caches can retain the older answer according to its previous TTL. Lowering ahead of a planned move can help after earlier cached values age out.",
    arabic:
        "لا يطبق بأثر رجعي. قد تحتفظ الذاكرة بالإجابة وفق المدة السابقة. يفيد الخفض قبل التغيير المخطط بعد انتهاء صلاحية القيم القديمة.",
    sourceLabel:
        "RFC 1034, Domain Names—Concepts and Facilities; RFC 2308, Negative Caching of DNS Queries",
  ),
  NetworkStudyEntry(
    id: "wan-dns-negative-cutover",
    title:
        "Why can a newly published backup name remain unresolved for some clients?",
    titleAr:
        "لماذا قد يبقى اسم الخدمة الاحتياطية المنشور حديثاً غير قابل للحل عند بعض العملاء؟",
    aliases: [
      "Why can a newly published backup name remain unresolved for some clients",
      "لماذا قد يبقى اسم الخدمة الاحتياطية المنشور حديثاً غير قابل للحل عند بعض العملاء",
    ],
    english:
        "A resolver may cache a previous negative answer. Check current authoritative data and the previous negative cache window separately from positive record TTLs.",
    arabic:
        "قد يحفظ المحلل إجابة سلبية سابقة. افحص البيانات الرسمية الحالية ومدة تخزين الإجابة السلبية بمعزل عن صلاحية السجلات الإيجابية.",
    sourceLabel:
        "RFC 1034, Domain Names—Concepts and Facilities; RFC 2308, Negative Caching of DNS Queries",
  ),
  NetworkStudyEntry(
    id: "wan-dns-vs-sessions",
    title: "Can DNS failover move a connection that is already in progress?",
    titleAr: "هل ينقل التحويل عبر نظام الأسماء اتصالاً قائماً؟",
    aliases: [
      "Can DNS failover move a connection that is already in progress",
      "هل ينقل التحويل عبر نظام الأسماء اتصالاً قائماً",
    ],
    english:
        "No. DNS helps select an endpoint for a new lookup; it does not migrate existing TCP or application state. Measure fresh and existing sessions separately.",
    arabic:
        "لا. يساعد نظام الأسماء في اختيار وجهة لاستعلام جديد ولا ينقل حالة الاتصال القائمة. قِس الجلسات الجديدة والقائمة بشكل مستقل.",
    sourceLabel:
        "RFC 1034, Domain Names—Concepts and Facilities; RFC 2308, Negative Caching of DNS Queries",
  ),
  NetworkStudyEntry(
    id: "wan-dns-resolver-option",
    title:
        "Why can IP connectivity succeed on backup while names stop resolving?",
    titleAr: "لماذا تنجح اتصالات العناوين عبر الاحتياط بينما تتوقف الأسماء؟",
    aliases: [
      "Why can IP connectivity succeed on backup while names stop resolving",
      "لماذا تنجح اتصالات العناوين عبر الاحتياط بينما تتوقف الأسماء",
    ],
    english:
        "The configured resolver may only be reachable from primary or through a private hub. Check the expected resolver and return route, not just a public IP destination.",
    arabic:
        "قد يكون المحلل المضبوط متاحاً عبر الأساسية فقط أو عبر مركز خاص. تحقق من المحلل المتوقع ومسار العودة لا من الوصول لعنوان عام فقط.",
    sourceLabel:
        "RFC 1034, Domain Names—Concepts and Facilities; RFC 2308, Negative Caching of DNS Queries",
  ),
  NetworkStudyEntry(
    id: "wan-split-dns-backup",
    title: "Could switching to a public resolver break internal service names?",
    titleAr: "هل قد يتسبب التحول إلى محلل عام بتعطل أسماء الخدمات الداخلية؟",
    aliases: [
      "Could switching to a public resolver break internal service names",
      "هل قد يتسبب التحول إلى محلل عام بتعطل أسماء الخدمات الداخلية",
    ],
    english:
        "Yes. Private and public DNS views can differ. Validate the approved resolution path for private and public names instead of assuming one resolver replaces the other.",
    arabic:
        "نعم. قد تختلف البيانات بين العرضين الداخلي والعام. تحقق من مسار الحل المعتمد لكل نوع بدلاً من افتراض أن محللاً يحل محل الآخر.",
    sourceLabel:
        "RFC 1034, Domain Names—Concepts and Facilities; RFC 2308, Negative Caching of DNS Queries",
  ),
  NetworkStudyEntry(
    id: "wan-pppoe-session-vs-sync",
    title:
        "What is the difference between DSL handoff sync and PPPoE session success?",
    titleAr: "ما الفرق بين تزامن تسليم خط المشترك ونجاح جلسة بروتوكول الاتصال؟",
    aliases: [
      "What is the difference between DSL handoff sync and PPPoE session success",
      "ما الفرق بين تزامن تسليم خط المشترك ونجاح جلسة بروتوكول الاتصال",
    ],
    english:
        "Physical synchronization and a PPPoE session are separate layers. A synced link can lack a usable session; record status at each layer and refer to the provider demarcation notes.",
    arabic:
        "التزامن المادي وجلسة بروتوكول الاتصال عبر إيثرنت طبقتان منفصلتان. قد يتزامن الخط دون جلسة صالحة؛ وثّق حالة كل طبقة وارجع لملاحظات التسليم.",
    sourceLabel:
        "RFC 2516, A Method for Transmitting PPP Over Ethernet; RFC 4638, Accommodating an MTU/MRU Greater Than 1492 in PPPoE",
  ),
  NetworkStudyEntry(
    id: "wan-pppoe-small-vs-large",
    title:
        "Why might small reachability checks pass on backup while larger transfers stall?",
    titleAr:
        "لماذا قد تنجح فحوص الاتصال الصغيرة عبر الاحتياط بينما تتعطل عمليات النقل الأكبر؟",
    aliases: [
      "Why might small reachability checks pass on backup while larger transfers stall",
      "لماذا قد تنجح فحوص الاتصال الصغيرة عبر الاحتياط بينما تتعطل عمليات النقل الأكبر",
    ],
    english:
        "Encapsulation and path MTU are candidates, not a diagnosis. A PPPoE handoff can have different effective packet limits. Compare documented limits and approved application evidence across paths.",
    arabic:
        "تمثل التغليفات والحد الأقصى لوحدة النقل احتمالاً لا تشخيصاً. قد تختلف حدود حجم الحزم عبر جلسة هذا البروتوكول. قارن الحدود الموثقة ودليل التطبيق المعتمد للمسارين.",
    sourceLabel:
        "RFC 2516, A Method for Transmitting PPP Over Ethernet; RFC 4638, Accommodating an MTU/MRU Greater Than 1492 in PPPoE",
  ),
  NetworkStudyEntry(
    id: "wan-pppoe-mtu-not-fixed",
    title: "Is 1492 bytes guaranteed on every PPPoE backup handoff?",
    titleAr:
        "هل يضمن بروتوكول الاتصال عبر إيثرنت حد ١٤٩٢ بايت لكل وصلة احتياطية؟",
    aliases: [
      "Is 1492 bytes guaranteed on every PPPoE backup handoff",
      "هل يضمن بروتوكول الاتصال عبر إيثرنت حد ١٤٩٢ بايت لكل وصلة احتياطية",
    ],
    english:
        "No. That is the customary maximum payload with a 1500-byte Ethernet payload and the usual overhead; larger negotiated payloads require end-to-end support. Record the actual provider service limits.",
    arabic:
        "لا. هذا الحد المعتاد مع حمولة إيثرنت مقدارها ١٥٠٠ بايت وحمولة التغليف المعتادة. تتطلب القيمة الأكبر دعماً متفاوضاً عليه من طرف لآخر. وثّق حدود خدمة المزود الفعلية.",
    sourceLabel:
        "RFC 2516, A Method for Transmitting PPP Over Ethernet; RFC 4638, Accommodating an MTU/MRU Greater Than 1492 in PPPoE",
  ),
  NetworkStudyEntry(
    id: "wan-demarc-evidence",
    title: "What evidence separates the branch edge from the provider handoff?",
    titleAr: "ما الدليل الذي يميز جانب الفرع عن نقطة تسليم المزود؟",
    aliases: [
      "What evidence separates the branch edge from the provider handoff",
      "ما الدليل الذي يميز جانب الفرع عن نقطة تسليم المزود",
    ],
    english:
        "Record the identified demarcation, its status indicators, the edge interface status and a provider-side health reference if available. Label unknown scope instead of assigning blame from one observation.",
    arabic:
        "سجّل نقطة التسليم ومؤشرات حالتها وحالة منفذ الفرع ودليلاً من المزود إن أمكن. اذكر أن النطاق مجهول بدلاً من توزيع المسؤولية من رصد واحد.",
    sourceLabel:
        "RFC 2516, A Method for Transmitting PPP Over Ethernet; RFC 4638, Accommodating an MTU/MRU Greater Than 1492 in PPPoE",
  ),
  NetworkStudyEntry(
    id: "wan-separate-last-mile",
    title: "Do two ISP contracts guarantee physically diverse access?",
    titleAr: "هل يضمن عقدان مع مزودين مختلفين تنوع المسار المادي؟",
    aliases: [
      "Do two ISP contracts guarantee physically diverse access",
      "هل يضمن عقدان مع مزودين مختلفين تنوع المسار المادي",
    ],
    english:
        "No. Circuits can share the same building entry, conduit, last-mile wholesaler or cabinet. Obtain documented diversity and list unavoidable common dependencies.",
    arabic:
        "لا. قد تشترك الدارتان في مدخل المبنى أو المجرى أو مزود الميل الأخير أو الخزانة. احصل على وثائق التنوع وسجل التبعيات المشتركة التي لا مفر منها.",
    sourceLabel:
        "NIST SP 800-128, Guide for Security-Focused Configuration Management of Information Systems; IETF RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-shared-edge",
    title: "Why can both ISPs fail during a local power event?",
    titleAr: "لماذا قد ينقطع المزودان عند حدوث مشكلة كهرباء محلية؟",
    aliases: [
      "Why can both ISPs fail during a local power event",
      "لماذا قد ينقطع المزودان عند حدوث مشكلة كهرباء محلية",
    ],
    english:
        "Both may depend on one edge router, distribution switch or power circuit. Evaluate local edge and power diversity instead of labeling independent service names as independent delivery.",
    arabic:
        "قد يعتمد المزودان على موجّه واحد أو محول توزيع أو دارة كهربائية مشتركة. قيّم تنوع أجهزة الفرع والطاقة بدلاً من اعتبار أسماء الخدمات المختلفة ضماناً للاستقلال.",
    sourceLabel:
        "NIST SP 800-128, Guide for Security-Focused Configuration Management of Information Systems; IETF RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-overlap-window",
    title: "Why overlap old and new provider service periods during migration?",
    titleAr: "لماذا نترك فترة تداخل بين المزود القديم والجديد أثناء الانتقال؟",
    aliases: [
      "Why overlap old and new provider service periods during migration",
      "لماذا نترك فترة تداخل بين المزود القديم والجديد أثناء الانتقال",
    ],
    english:
        "Overlap allows an approved fallback while validating critical uses on the new service. Agree on retirement criteria rather than canceling the old path on first link-up.",
    arabic:
        "يتيح التداخل مسار تراجع معتمداً أثناء التحقق من الاستخدامات الأساسية عبر الخدمة الجديدة. اتفق على شروط الإيقاف ولا تلغ المسار القديم عند أول ظهور للرابط.",
    sourceLabel:
        "NIST SP 800-128, Guide for Security-Focused Configuration Management of Information Systems; IETF RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-renumber-dependencies",
    title:
        "What must a provider change inventory include beyond the WAN address?",
    titleAr: "ماذا يجب أن يحتوي جرد تغيير المزود إلى جانب عنوان وصلة الفرع؟",
    aliases: [
      "What must a provider change inventory include beyond the WAN address",
      "ماذا يجب أن يحتوي جرد تغيير المزود إلى جانب عنوان وصلة الفرع",
    ],
    english:
        "Include names, outbound allowlists, inbound service dependencies and fixed endpoints that reference the outgoing public identity. Assign an owner and verification criterion to each dependency.",
    arabic:
        "أدرج الأسماء وقوائم السماح الصادرة وتبعيات الخدمات الواردة والنقاط الثابتة التي تستخدم الهوية العامة القديمة. عيّن مسؤولاً ومعيار تحقق لكل تبعية.",
    sourceLabel:
        "NIST SP 800-128, Guide for Security-Focused Configuration Management of Information Systems; IETF RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-pilot-per-traffic",
    title: "Why validate migrations by traffic class and not just by site?",
    titleAr: "لماذا نتحقق من انتقال المزود حسب فئة المرور لا حسب الموقع فقط؟",
    aliases: [
      "Why validate migrations by traffic class and not just by site",
      "لماذا نتحقق من انتقال المزود حسب فئة المرور لا حسب الموقع فقط",
    ],
    english:
        "A general reachability pass can hide failures of voice, internal resolution or inbound service. Compare the critical flows before and after under a limited pilot scope.",
    arabic:
        "قد يخفي نجاح الاتصال العام أعطال الصوت أو حل الأسماء الداخلي أو الخدمة الواردة. قارن التدفقات الحرجة قبل وبعد ضمن اختبار تجريبي محدود.",
    sourceLabel:
        "NIST SP 800-128, Guide for Security-Focused Configuration Management of Information Systems; IETF RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-rollback-threshold",
    title: "What makes a defensible WAN maintenance rollback decision?",
    titleAr: "ما الذي يجعل قرار التراجع أثناء صيانة اتصال الفرع واضحاً؟",
    aliases: [
      "What makes a defensible WAN maintenance rollback decision",
      "ما الذي يجعل قرار التراجع أثناء صيانة اتصال الفرع واضحاً",
    ],
    english:
        "Write measurable stop conditions for critical flows, time and instability, plus ownership and a supported fallback state. Do not wait for a broad claim that everything is broken.",
    arabic:
        "دوّن شروط توقف قابلة للقياس للتدفقات المهمة والوقت وعدم الاستقرار مع المسؤول وحالة التراجع المدعومة. لا تنتظر حكماً عاماً بأن كل شيء معطل.",
    sourceLabel:
        "NIST SP 800-128, Guide for Security-Focused Configuration Management of Information Systems; IETF RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-migration-capacity",
    title: "Why verify spare path capacity before draining the old circuit?",
    titleAr: "لماذا نتحقق من سعة المسار البديل قبل تفريغ الدارة القديمة؟",
    aliases: [
      "Why verify spare path capacity before draining the old circuit",
      "لماذا نتحقق من سعة المسار البديل قبل تفريغ الدارة القديمة",
    ],
    english:
        "A healthy backup may still be too small for the migration load. Compare projected flows against its available capacity and agreed critical-service floor before moving them.",
    arabic:
        "قد تكون الاحتياطية سليمة لكنها صغيرة بالنسبة لحمل الانتقال. قارن التدفقات المتوقعة بسعتها المتاحة والحد المتفق عليه للخدمات الحرجة قبل نقلها.",
    sourceLabel:
        "NIST SP 800-128, Guide for Security-Focused Configuration Management of Information Systems; IETF RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-rib-vs-forwarding",
    title:
        "What if a new backup route is visible but the branch still uses primary?",
    titleAr:
        "لماذا يظهر المسار الاحتياطي في جدول التوجيه رغم استمرار الفرع على الأساسية؟",
    aliases: [
      "What if a new backup route is visible but the branch still uses primary",
      "لماذا يظهر المسار الاحتياطي في جدول التوجيه رغم استمرار الفرع على الأساسية",
    ],
    english:
        "Visibility proves a route was observed, not installed or used for that flow. Compare selection, next-hop resolution and forwarding evidence for the matching prefix.",
    arabic:
        "ظهور المسار يثبت رصده لا تثبيته أو استخدامه لهذا التدفق. قارن الاختيار وإمكان الوصول إلى القفزة التالية ودليل الإرسال للبادئة المطابقة.",
    sourceLabel:
        "RFC 4271, A Border Gateway Protocol 4 (BGP-4); RFC 1812, Requirements for IP Version 4 Routers",
  ),
  NetworkStudyEntry(
    id: "wan-route-prefix-intent",
    title:
        "Can a narrow route keep using the old ISP after the default switches?",
    titleAr:
        "هل يمكن لمسار أكثر تخصيصاً إبقاء بعض المرور على المزود القديم بعد تغيير المسار الافتراضي؟",
    aliases: [
      "Can a narrow route keep using the old ISP after the default switches",
      "هل يمكن لمسار أكثر تخصيصاً إبقاء بعض المرور على المزود القديم بعد تغيير المسار الافتراضي",
    ],
    english:
        "Yes. A more specific matching route can still govern a subset of destinations. Distinguish default preference from installed destination-specific forwarding.",
    arabic:
        "نعم. قد يظل المسار الأكثر تحديداً حاكماً لمجموعة من الوجهات. ميّز تفضيل المسار الافتراضي عن الإرسال المثبت بحسب الوجهة.",
    sourceLabel:
        "RFC 4271, A Border Gateway Protocol 4 (BGP-4); RFC 1812, Requirements for IP Version 4 Routers",
  ),
  NetworkStudyEntry(
    id: "wan-convergence-stages",
    title: "Why measure more than just the WAN failure detection time?",
    titleAr: "لماذا نقيس ما هو أكثر من زمن كشف عطل الوصلة؟",
    aliases: [
      "Why measure more than just the WAN failure detection time",
      "لماذا نقيس ما هو أكثر من زمن كشف عطل الوصلة",
    ],
    english:
        "Detection is followed by route selection, forwarding updates and possible application recovery. Timestamp each visible transition so remedial work targets the stage that actually delayed service.",
    arabic:
        "يلي الكشف اختيار المسار وتحديث الإرسال وربما تعافي التطبيق. سجّل توقيت كل انتقال ظاهر لتوجيه المعالجة إلى المرحلة التي أخرت الخدمة فعلاً.",
    sourceLabel:
        "RFC 4271, A Border Gateway Protocol 4 (BGP-4); RFC 1812, Requirements for IP Version 4 Routers",
  ),
  NetworkStudyEntry(
    id: "wan-route-oscillation",
    title:
        "Why can route changes continue after the primary handoff comes back?",
    titleAr: "لماذا قد تستمر تغييرات المسارات بعد عودة نقطة التسليم الأساسية؟",
    aliases: [
      "Why can route changes continue after the primary handoff comes back",
      "لماذا قد تستمر تغييرات المسارات بعد عودة نقطة التسليم الأساسية",
    ],
    english:
        "A physical recovery can precede stable reachability and routing convergence. Compare route event history and application evidence before declaring the branch recovered.",
    arabic:
        "قد يسبق التعافي المادي ثبات الوصول وتقارب التوجيه. قارن سجل تغييرات المسارات ودليل التطبيق قبل إعلان تعافي الفرع.",
    sourceLabel:
        "RFC 4271, A Border Gateway Protocol 4 (BGP-4); RFC 1812, Requirements for IP Version 4 Routers",
  ),
  NetworkStudyEntry(
    id: "wan-planned-drain",
    title:
        "Why prefer a coordinated route drain to dropping a BGP session during maintenance?",
    titleAr:
        "لماذا يفضّل تفريغ المرور المنسق على قطع جلسة توجيه أثناء الصيانة؟",
    aliases: [
      "Why prefer a coordinated route drain to dropping a BGP session during maintenance",
      "لماذا يفضّل تفريغ المرور المنسق على قطع جلسة توجيه أثناء الصيانة",
    ],
    english:
        "A supported graceful procedure can shift traffic before a planned session shutdown, when neighbors honor it and alternatives are available. Confirm service evidence rather than assuming a drain succeeded.",
    arabic:
        "تستطيع آلية منظمة مدعومة نقل المرور قبل إنهاء الجلسة إذا احترمها الجيران وتوفرت بدائل. أكد نتائج الخدمة ولا تفترض نجاح التفريغ.",
    sourceLabel: "RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-drain-vs-failover",
    title: "Does successful planned drain prove abrupt failure recovery time?",
    titleAr: "هل يثبت التفريغ المخطط الناجح زمن التعافي من انقطاع مفاجئ؟",
    aliases: [
      "Does successful planned drain prove abrupt failure recovery time",
      "هل يثبت التفريغ المخطط الناجح زمن التعافي من انقطاع مفاجئ",
    ],
    english:
        "No. A drain shifts selection with warning; sudden failure must first be detected and may behave differently. Record and evaluate these as separate cases.",
    arabic:
        "لا. ينقل التفريغ الاختيار بتحذير مسبق؛ يجب كشف العطل المفاجئ أولاً وقد يتصرف بشكل مختلف. سجّل الحالتين وقيّمهما منفصلتين.",
    sourceLabel: "RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-handoff-acceptance",
    title: "What belongs in the provider transition acceptance record?",
    titleAr: "ما البنود المطلوبة في سجل استلام انتقال المزود؟",
    aliases: [
      "What belongs in the provider transition acceptance record",
      "ما البنود المطلوبة في سجل استلام انتقال المزود",
    ],
    english:
        "Save branch and circuit identity, tested conditions, direction, tested services, timeline, known gaps and owner signoff. Identify any untested scenario instead of marking it as passed.",
    arabic:
        "احفظ هوية الفرع والدارة وظروف الاختبار والاتجاه والخدمات المختبرة والتوقيت والثغرات المعروفة واعتماد المسؤول. ميّز أي سيناريو غير مختبر ولا تسجله ناجحاً.",
    sourceLabel:
        "NIST SP 800-128, Guide for Security-Focused Configuration Management of Information Systems; IETF RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-slow-convergence-vs-dns",
    title:
        "How can a migration report distinguish route convergence from name caching?",
    titleAr: "كيف يميز تقرير الانتقال بين تقارب التوجيه وتخزين الأسماء؟",
    aliases: [
      "How can a migration report distinguish route convergence from name caching",
      "كيف يميز تقرير الانتقال بين تقارب التوجيه وتخزين الأسماء",
    ],
    english:
        "Compare time-aligned destination forwarding and resolver answers from the affected client view. A reachable new IP with an old DNS answer differs from a correct answer with no usable path.",
    arabic:
        "قارن توجيه الوجهة وإجابات المحلل بالتوقيت نفسه ومن منظور العميل المتأثر. يختلف عنوان جديد قابل للوصول مع إجابة قديمة عن إجابة صحيحة بلا مسار صالح.",
    sourceLabel:
        "RFC 4271, A Border Gateway Protocol 4 (BGP-4); RFC 1812, Requirements for IP Version 4 Routers",
  ),
  NetworkStudyEntry(
    id: "wan-flow-stickiness",
    title:
        "Why does a long-lived application flow not immediately move after SLA improves?",
    titleAr: "لماذا لا ينتقل تدفق تطبيق طويل العمر فور تحسن الأداء؟",
    aliases: [
      "Why does a long-lived application flow not immediately move after SLA improves",
      "لماذا لا ينتقل تدفق تطبيق طويل العمر فور تحسن الأداء",
    ],
    english:
        "Steering can affect new flows differently from existing ones, depending on platform and policy. Compare flow start times and selected paths rather than assuming a mid-flow move.",
    arabic:
        "قد تؤثر السياسة على التدفقات الجديدة بصورة مختلفة عن القائمة بحسب المنصة. قارن توقيت بدء التدفقات ومساراتها ولا تفترض انتقالاً في منتصف التدفق.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-loss-vs-state",
    title:
        "Why did the SD-WAN dashboard show a tunnel change but users report no outage?",
    titleAr:
        "لماذا أظهرت لوحة الأنفاق تغييراً دون أن يلاحظ المستخدمون انقطاعاً؟",
    aliases: [
      "Why did the SD-WAN dashboard show a tunnel change but users report no outage",
      "لماذا أظهرت لوحة الأنفاق تغييراً دون أن يلاحظ المستخدمون انقطاعاً",
    ],
    english:
        "A path transition may be limited to a different class or brief enough for affected applications to recover. Match tunnel events to actual traffic classes and service evidence.",
    arabic:
        "قد يخص الانتقال فئة أخرى أو يكون قصيراً بما يسمح بتعافي التطبيق. اربط أحداث النفق بفئات المرور الفعلية ودليل الخدمة.",
    sourceLabel:
        "Cisco Catalyst SD-WAN Application-Aware Routing Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "wan-maintenance-marks",
    title:
        "How should planned maintenance be shown in branch availability history?",
    titleAr: "كيف تظهر الصيانة المخططة في سجل توافر الفرع؟",
    aliases: [
      "How should planned maintenance be shown in branch availability history",
      "كيف تظهر الصيانة المخططة في سجل توافر الفرع",
    ],
    english:
        "Tag its approved window and observed effects separately. Keep raw events and reconcile any exclusion with the declared reporting rules rather than deleting inconvenient samples.",
    arabic:
        "علّم النافذة المعتمدة والآثار الفعلية منفصلين. احتفظ بالأحداث الخام وبرّر أي استثناء بقواعد التقرير المعلنة بدلاً من حذف العينات غير الملائمة.",
    sourceLabel:
        "NIST SP 800-128, Guide for Security-Focused Configuration Management of Information Systems; IETF RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-test-matrix",
    title:
        "What small failover test matrix gives better evidence than one successful switchover?",
    titleAr: "أي مصفوفة اختبار صغيرة تقدم دليلاً أفضل من تحويل ناجح واحد؟",
    aliases: [
      "What small failover test matrix gives better evidence than one successful switchover",
      "أي مصفوفة اختبار صغيرة تقدم دليلاً أفضل من تحويل ناجح واحد",
    ],
    english:
        "Separate hard loss, partial loss, normal failback and unstable recovery. In each approved case observe new and existing critical sessions, direction and time to service.",
    arabic:
        "افصل الانقطاع الكامل والتدهور الجزئي والعودة العادية والتعافي المتذبذب. راقب في كل حالة معتمدة الجلسات القائمة والجديدة والاتجاه وزمن استعادة الخدمة.",
    sourceLabel:
        "NIST SP 800-128, Guide for Security-Focused Configuration Management of Information Systems; IETF RFC 8326, Graceful BGP Session Shutdown",
  ),
  NetworkStudyEntry(
    id: "wan-latency-under-load",
    title:
        "Why check the backup at a realistic load instead of only while idle?",
    titleAr: "لماذا نفحص الاحتياطي تحت حمل واقعي لا عند الخمول فقط؟",
    aliases: [
      "Why check the backup at a realistic load instead of only while idle",
      "لماذا نفحص الاحتياطي تحت حمل واقعي لا عند الخمول فقط",
    ],
    english:
        "An idle run does not show queueing or competition after migration. Compare representative approved loads against service limits and reserve a separate test for normal idle health.",
    arabic:
        "لا يكشف اختبار الخمول الاصطفاف أو التنافس بعد التحويل. قارن الأحمال المعتمدة الممثلة بحدود الخدمة واترك اختباراً مستقلاً لصحة الخمول.",
    sourceLabel:
        "Cisco IOS XE IP SLAs Configuration Guide; Cisco IP SLAs Object Tracking Configuration",
  ),
];
