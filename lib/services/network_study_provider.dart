import 'network_study_entry.dart';

/// Practical offline provider and service-engineering diagnostics.
const List<NetworkStudyEntry> networkStudyProvider = [
  NetworkStudyEntry(
    id: "provider-ce-uni-evc",
    title: "Physical Ethernet link vs carrier service",
    titleAr: "الرابط الفيزيائي مقابل خدمة الناقل",
    aliases: [
      "carrier ethernet uni up evc down",
      "منفذ uni يعمل لكن evc متوقف",
    ],
    english:
        "A UNI is the customer–provider handoff; an EVC is the logical service joining designated UNIs. A live UNI is not proof that frames are mapped to the intended service or forwarded across it.",
    arabic:
        "‏UNI نقطة التسليم بين العميل والناقل، أما EVC فهي الخدمة المنطقية التي تربط نقاط تسليم محددة. عمل المنفذ لا يثبت إدخال الإطارات في الخدمة الصحيحة أو مرورها عبرها.",
    sourceLabel:
        "MEF 6.3 Ethernet Services Definitions; MEF 10.4 Subscriber Ethernet Services Attributes",
  ),
  NetworkStudyEntry(
    id: "provider-ce-eline-lan-tree",
    title: "Choose E-Line, E-LAN, or E-Tree by permitted paths",
    titleAr: "اختيار E-Line أو E-LAN أو E-Tree وفق المسارات المسموحة",
    aliases: [
      "which carrier ethernet service e line e lan e tree",
      "اختيار نوع خدمة إيثرنت حسب الاتصال بين المواقع",
    ],
    english:
        "Use point-to-point E-Line for a pair, multipoint E-LAN for any-to-any, and rooted-multipoint E-Tree where leaves must not exchange frames directly. Draw the permitted matrix before choosing service names.",
    arabic:
        "استخدم E-Line لنقطتين، وE-LAN لاتصال متعدد الأطراف من أي موقع لآخر، وE-Tree عندما يجب ألا تتبادل الفروع الإطارات مباشرة. ارسم مصفوفة الاتصالات المسموحة قبل اختيار الخدمة.",
    sourceLabel:
        "MEF 6.3 Ethernet Services Definitions; MEF 10.4 Subscriber Ethernet Services Attributes",
  ),
  NetworkStudyEntry(
    id: "provider-ce-elane-leaf-policy",
    title: "Two E-Tree spokes reach the hub but not each other",
    titleAr: "فرعان في E-Tree يصلان إلى المركز دون اتصال بينهما",
    aliases: [
      "e tree spokes can reach root but not each other",
      "فروع e-tree تصل للجذر وليس لبعضها",
    ],
    english:
        "This can be expected: a leaf can exchange frames with roots but not other leaves through that EVC. If direct spoke-to-spoke reachability is required, compare a different service or intended Layer 3 paths via the hub.",
    arabic:
        "قد يكون هذا مقصودًا: يستطيع الفرع تبادل الإطارات مع الجذر لا مع الفروع الأخرى عبر EVC نفسها. إذا لزم التواصل المباشر، قارن خدمة مختلفة أو مسارات طبقة ثالثة مقصودة عبر المركز.",
    sourceLabel:
        "MEF 6.3 Ethernet Services Definitions; MEF 10.4 Subscriber Ethernet Services Attributes",
  ),
  NetworkStudyEntry(
    id: "provider-ce-evpl-multiple-services",
    title: "Multiple services can share one Ethernet handoff",
    titleAr: "خدمات متعددة قد تشترك في منفذ تسليم واحد",
    aliases: [
      "evpl multiple services one uni vlan service multiplexing",
      "خدمات evpl متعددة على منفذ uni واحد",
    ],
    english:
        "A VLAN-based service can multiplex separately identified EVCs over one UNI. Keep the VLAN-to-service mapping explicit at each endpoint; two services sharing the same physical port do not automatically share Layer 2 reachability.",
    arabic:
        "يمكن لخدمة قائمة على VLAN حمل عدة دوائر EVC مميزة عبر UNI واحدة. وضّح ربط VLAN بالخدمة عند كل طرف؛ اشتراك خدمتين في منفذ مادي لا يجعلهما متصلتين في الطبقة الثانية.",
    sourceLabel:
        "MEF 6.3 Ethernet Services Definitions; MEF 10.4 Subscriber Ethernet Services Attributes",
  ),
  NetworkStudyEntry(
    id: "provider-ce-service-vlan-id-translation",
    title:
        "The same service need not use the same handoff VLAN ID at both ends",
    titleAr: "الخدمة نفسها لا تتطلب معرّف VLAN واحدًا عند طرفي التسليم",
    aliases: [
      "evc different customer vlan id each uni",
      "معرف vlan مختلف عند طرفي نفس evc",
    ],
    english:
        "A service may use different customer VLAN mappings at different UNIs when the service contract does not preserve the ID. Check the ingress mapping and the expected egress tag separately rather than equating matching numbers with service identity.",
    arabic:
        "قد تستخدم الخدمة ربط VLAN مختلفًا عند كل UNI إذا لم ينص العقد على حفظ المعرّف. افحص ربط الإدخال والوسم المتوقع عند الإخراج على حدة؛ تطابق الرقم لا يثبت أن المسار هو الخدمة نفسها.",
    sourceLabel:
        "MEF 6.3 Ethernet Services Definitions; MEF 10.4 Subscriber Ethernet Services Attributes",
  ),
  NetworkStudyEntry(
    id: "provider-ce-frame-service-size",
    title: "Tagged traffic can exceed the service frame-size limit",
    titleAr: "الإطارات الموسومة قد تتجاوز حد حجم إطار الخدمة",
    aliases: [
      "carrier ethernet maximum service frame double tag overhead",
      "وسم إضافي يجعل إطار خدمة الناقل كبيرا",
    ],
    english:
        "Check the agreed maximum service-frame size and its counting convention. A customer Ethernet payload that fits locally may exceed a service’s frame-size limit after permitted tagging. Compare like-for-like sizes; do not substitute a local IP MTU for the carrier attribute.",
    arabic:
        "تحقق من الحجم الأقصى لإطار الخدمة ومن طريقة حسابه المتفق عليها. قد تتجاوز حمولة صالحة محليًا حد الخدمة بعد إضافة الوسوم. قارن أحجامًا محسوبة بالطريقة نفسها ولا تستبدل خاصية الناقل بقيمة IP MTU محلية.",
    sourceLabel:
        "MEF 6.3 Ethernet Services Definitions; MEF 10.4 Subscriber Ethernet Services Attributes",
  ),
  NetworkStudyEntry(
    id: "provider-ce-cir-eir-not-line-rate",
    title: "A fast Ethernet handoff does not promise its line rate",
    titleAr: "سرعة منفذ التسليم لا تعني سعة خدمة مساوية",
    aliases: [
      "carrier ethernet line rate faster than CIR committed bandwidth",
      "سرعة المنفذ أعلى من معدل الخدمة الملتزم به",
    ],
    english:
        "The physical port rate is a transmission ceiling; CIR is the committed service profile, and EIR describes eligible excess traffic. EIR is not a guarantee. Compare the service profile with the offered load before calling line-rate shortfall a fault.",
    arabic:
        "سرعة المنفذ سقف إرسال، وCIR معدل الخدمة الملتزم به، بينما EIR يصف الحركة الزائدة المؤهلة وليس ضمانًا لها. قارن ملف الخدمة بالحمل المعروض قبل اعتبار الفرق بين السرعتين عطلًا.",
    sourceLabel:
        "MEF 6.3 Ethernet Services Definitions; MEF 10.4 Subscriber Ethernet Services Attributes",
  ),
  NetworkStudyEntry(
    id: "provider-ce-color-aware-profile",
    title: "Why a pre-marked frame may not get promoted",
    titleAr: "لماذا لا تُرفع أولوية إطار مصنف مسبقًا",
    aliases: [
      "carrier ethernet color aware bandwidth profile green yellow promotion",
      "ملف عرض نطاق يراعي لون الحركة الوارد",
    ],
    english:
        "A color-aware profile can use incoming eligibility as well as token state. A frame previously marked excess does not automatically regain committed status just because downstream capacity is free. The agreement defines where color is trusted or reset.",
    arabic:
        "قد يستخدم الملف الذي يراعي اللون التصنيف الوارد إلى جانب حالة الرموز. الإطار المصنف سابقًا كحركة زائدة لا يستعيد صفة الحركة الملتزم بها لمجرد توفر سعة لاحقة. يحدد الاتفاق أين يُعتمد التصنيف أو يُعاد تعيينه.",
    sourceLabel:
        "MEF 6.3 Ethernet Services Definitions; MEF 10.4 Subscriber Ethernet Services Attributes",
  ),
  NetworkStudyEntry(
    id: "provider-ce-service-pair-single-fiber",
    title: "Two contracted circuits may still share a physical failure domain",
    titleAr: "دائرتان متعاقد عليهما قد تشتركان في نقطة تعطل مادية",
    aliases: [
      "two carrier circuits diverse path shared duct",
      "دائرتان من الناقل تمران في نفس القناة",
    ],
    english:
        "Separate EVCs, device ports, or invoices do not prove physical diversity. Ask for the documented access-path, duct, entry and provider-node diversity before counting two logical services as independent resilience.",
    arabic:
        "اختلاف دوائر EVC أو المنافذ أو الفواتير لا يثبت التنوع المادي. تحقق من وثائق تنوع مسار الوصول والقناة ومدخل المبنى وعقدة الناقل قبل اعتبار الخدمتين مستقلتين.",
    sourceLabel:
        "MEF 6.3 Ethernet Services Definitions; MEF 10.4 Subscriber Ethernet Services Attributes",
  ),
  NetworkStudyEntry(
    id: "provider-ce-oam-level-scope",
    title:
        "A continuity check covers its maintenance association, not every segment",
    titleAr: "فحص الاستمرارية يغطي نطاق صيانته لا جميع المقاطع",
    aliases: [
      "carrier ethernet cfm mep maintenance level scope",
      "مستوى الصيانة في cfm يحدد نطاق الفحص",
    ],
    english:
        "A continuity check is scoped to its association and configured maintenance endpoints. A pass within a provider segment does not prove customer-edge service beyond it. Label the level and which endpoints sent and received continuity messages.",
    arabic:
        "فحص الاستمرارية محدود بارتباط الصيانة ونقاطه الطرفية المضبوطة. نجاحه داخل جزء من شبكة الناقل لا يثبت سلامة الخدمة حتى طرف العميل. سجّل المستوى والنقاط التي أرسلت رسائل الاستمرارية واستقبلتها.",
    sourceLabel: "ITU-T G.8013/Y.1731 Ethernet OAM; IEEE 802.1Q CFM",
  ),
  NetworkStudyEntry(
    id: "provider-ce-ccm-loss-vs-data",
    title: "Continuity message loss does not measure customer frame loss",
    titleAr: "فقد رسائل الاستمرارية لا يقيس فقد إطارات العميل",
    aliases: [
      "cfm continuity check loss vs frame loss measurement",
      "الفرق بين فقد ccm وفقد إطارات الخدمة",
    ],
    english:
        "Missing continuity messages indicate a continuity fault at the observation scope; they are not a percentage-loss estimate for user traffic. Use a supported frame-loss measurement function and report its test window separately.",
    arabic:
        "غياب رسائل الاستمرارية يدل على خلل ضمن نطاق المراقبة، وليس تقديرًا لنسبة فقد حركة المستخدم. استخدم وظيفة قياس فقد الإطارات المدعومة وسجّل فترة اختبارها بشكل منفصل.",
    sourceLabel: "ITU-T G.8013/Y.1731 Ethernet OAM; IEEE 802.1Q CFM",
  ),
  NetworkStudyEntry(
    id: "provider-ce-oam-delay-two-way",
    title: "Two-way Ethernet service delay cannot identify the slow direction",
    titleAr: "التأخير ثنائي الاتجاه لا يحدد اتجاه البطء",
    aliases: [
      "y1731 two way frame delay vs one way synchronization",
      "تأخير إيثرنت ثنائي الاتجاه وقياس اتجاه واحد",
    ],
    english:
        "Round-trip frame delay combines both directions (and reflects the measurement method). One-way delay needs a supported directional measurement with appropriately synchronized time. Report the method before assigning blame to a direction.",
    arabic:
        "تأخير الإطار ذهابًا وإيابًا يجمع الاتجاهين ويتأثر بطريقة القياس. يتطلب تأخير اتجاه واحد قياسًا اتجاهيًا مدعومًا مع مزامنة زمنية مناسبة. اذكر الطريقة قبل نسبة المشكلة إلى اتجاه بعينه.",
    sourceLabel: "ITU-T G.8013/Y.1731 Ethernet OAM; IEEE 802.1Q CFM",
  ),
  NetworkStudyEntry(
    id: "provider-ce-activation-y1564-multi",
    title: "Test each service profile and then the services together",
    titleAr: "اختبار كل ملف خدمة ثم الخدمات معًا",
    aliases: [
      "y1564 separate per service configuration performance test",
      "فرق اختبار تفعيل الخدمة منفردة ومجتمعة y1564",
    ],
    english:
        "A service activation plan can verify each profile against its criteria and later exercise the services together. Separate those results: an individual pass may miss shared contention when multiple services run at committed rates.",
    arabic:
        "قد تتحقق خطة التفعيل من كل ملف خدمة وفق معاييره ثم تختبر الخدمات معًا. افصل النتيجتين؛ نجاح كل خدمة وحدها قد لا يكشف التنافس المشترك عند عمل عدة خدمات بمعدلاتها الملتزم بها.",
    sourceLabel: "ITU-T Y.1564 Ethernet Service Activation Test Methodology",
  ),
  NetworkStudyEntry(
    id: "provider-ce-gpon-upstream-grants",
    title: "Why GPON upstream capacity is pooled rather than dedicated by ONT",
    titleAr: "لماذا تُشارك سعة الرفع في GPON بين الوحدات",
    aliases: [
      "gpon ont shared upstream grant DBA timeline",
      "سعة رفع gpon مشتركة وتخصيص فرص الإرسال",
    ],
    english:
        "GPON allocates upstream transmission opportunities across ONUs to coordinate a shared medium. Variable upstream service can reflect allocation and aggregate demand. The optical link being synchronized does not prove a fixed dedicated rate for each subscriber.",
    arabic:
        "توزع GPON فرص الرفع بين وحدات المشترك لتنسيق وسيط مشترك. قد يتغير معدل الرفع بحسب التخصيص والطلب الإجمالي. تزامن الوصلة الضوئية لا يثبت وجود معدل مخصص وثابت لكل مشترك.",
    sourceLabel: "ITU-T G.984.3 GPON transmission convergence",
  ),
  NetworkStudyEntry(
    id: "provider-ce-pon-split-coverage",
    title: "A higher PON split ratio trades optical margin and shared capacity",
    titleAr: "زيادة نسبة تقسيم PON تقلل هامش الضوء وتقاسم السعة",
    aliases: [
      "pon splitter ratio optical margin provisioning",
      "نسبة تقسيم الألياف وهامش الفقد الضوئي",
    ],
    english:
        "A larger passive split introduces additional optical loss and shares the same PON resources among more endpoints. Evaluate full optical loss and aggregate demand separately; passing the optical budget is not a capacity guarantee.",
    arabic:
        "يزيد التقسيم السلبي الأكبر الفقد الضوئي ويشارك الموارد بين نقاط أكثر. قيّم مسار الفقد الضوئي والطلب الإجمالي كلًا على حدة؛ نجاح ميزانية الضوء لا يضمن السعة.",
    sourceLabel: "ITU-T G.984.2 optical media requirements; ITU-T G.984.3",
  ),
  NetworkStudyEntry(
    id: "provider-ce-ont-bridge-router",
    title: "Where to place routing around a provider ONT",
    titleAr: "أين يوضع التوجيه بالنسبة إلى وحدة الألياف",
    aliases: [
      "ont bridge mode router mode handoff routing boundary",
      "نمط جهاز الألياف الجسري مقابل نمط الموجه",
    ],
    english:
        "An ONT terminates the access medium; an integrated gateway may also perform routing. In a lab design, record who terminates the subscriber session, gives addresses, and owns the next hop. Avoid assuming every optical terminal is the IP gateway.",
    arabic:
        "تنهي وحدة ONT وسيط الوصول، وقد تضيف البوابة المدمجة وظائف التوجيه. في التصميم سجّل من ينهي جلسة المشترك ومن يمنح العناوين ومن يملك القفزة التالية. لا تفترض أن كل وحدة ضوئية هي بوابة IP.",
    sourceLabel: "Broadband Forum TR-156 GPON access architecture",
  ),
  NetworkStudyEntry(
    id: "provider-qos-parent-shaper-subrate",
    title: "The local link is faster than the downstream service profile",
    titleAr: "الرابط المحلي أسرع من ملف الخدمة بعده",
    aliases: [
      "parent shaper match upstream provider policer smaller than port",
      "تشكيل عند معدل الناقل لا عند سرعة المنفذ",
    ],
    english:
        "A parent shaper can pace the aggregate toward the slower contracted service; child classes decide which traffic waits or goes first. Match the actual profile and accounting overhead. Local policy does not remove provider-side burst limits.",
    arabic:
        "يمكن لمُشكّل أب ضبط الحركة المجمعة وفق معدل الخدمة الأبطأ، ثم تحدد الفئات الفرعية ما ينتظر أو يتقدم. طابق ملف الخدمة وحمل الترويسات المحتسب. السياسة المحلية لا تلغي حدود الدفقات عند الناقل.",
    sourceLabel: "Cisco IOS XE QoS Configuration Guide: Policing and Shaping",
  ),
  NetworkStudyEntry(
    id: "provider-qos-police-vs-shape-latency",
    title: "A policer and a shaper create different symptoms",
    titleAr: "المحدد والمُشكّل يسببان أعراضًا مختلفة",
    aliases: [
      "difference policer drops vs shaper buffers latency",
      "محدد السرعة يسقط بينما التشكيل يؤخر الحزم",
    ],
    english:
        "A shaper can queue excess traffic to send later. A policer meters the stream and usually drops or re-marks traffic outside the policy rather than waiting. A loss spike vs added delay points to different mechanisms, but counters are needed to confirm.",
    arabic:
        "يمكن للمُشكّل وضع الحركة الزائدة في طابور لإرسالها لاحقًا. يقيس المحدد الحركة وعادة يسقط ما يخالف السياسة أو يعيد وسمه بدل الانتظار. قارن الفقد والتأخير واستخدم العدادات لتأكيد الآلية.",
    sourceLabel: "Cisco IOS XE QoS Configuration Guide: Policing and Shaping",
  ),
  NetworkStudyEntry(
    id: "provider-qos-token-bucket-burst",
    title: "A stream within its average rate can still break the burst rule",
    titleAr: "متوسط تدفق ضمن الحد قد يخالف حجم الدفقة",
    aliases: [
      "policer token bucket burst drops below average cir",
      "محدد رموز يسقط دفقات رغم متوسط دون cir",
    ],
    english:
        "A token bucket constrains bursts as well as average rate. A short, concentrated burst may exhaust tokens despite a low long-interval average. Compare burst size and timing with the bucket parameters, not just the average.",
    arabic:
        "تقيّد دلو الرموز حجم الدفقة إلى جانب متوسط السرعة. قد تستنفد دفقة شديدة ومركزة الرموز رغم متوسط منخفض على فترة طويلة. قارن حجم الدفقة وتوقيتها بمعلمات الدلو لا بالمتوسط وحده.",
    sourceLabel: "Cisco IOS XE QoS Configuration Guide: Policing and Shaping",
  ),
  NetworkStudyEntry(
    id: "provider-qos-llq-starvation-rule",
    title: "Strict priority may need a bound to protect other classes",
    titleAr: "الأولوية الصارمة قد تحتاج حدًا لحماية الفئات الأخرى",
    aliases: [
      "low latency queue strict priority starvation bounded rate",
      "طابور الأولوية الصارمة قد يحرم باقي الفئات",
    ],
    english:
        "Strict priority reduces delay for an eligible class, but an unbounded continuously busy priority class can starve others. Review available priority limits and test the remainder under contention. A priority label alone is not a complete design.",
    arabic:
        "تقلل الأولوية الصارمة التأخير للفئة المؤهلة، لكن فئة أولوية مستمرة وغير محدودة قد تحرم الفئات الأخرى. راجع حدود الأولوية واختبر بقية الحركة تحت التنافس. وجود تسمية أولوية وحده لا يكفي.",
    sourceLabel: "Cisco IOS XE QoS Configuration Guide: Congestion Management",
  ),
  NetworkStudyEntry(
    id: "provider-qos-bandwidth-reserve-not-cap",
    title: "A bandwidth guarantee is not necessarily a maximum",
    titleAr: "ضمان عرض النطاق ليس بالضرورة سقفًا",
    aliases: [
      "qos scheduler bandwidth guarantee versus rate cap",
      "الفرق بين ضمان حصة وسقف معدل التشكيل",
    ],
    english:
        "A scheduling share usually specifies entitlement during contention; a class may use otherwise idle capacity depending on policy. A shaper or policer imposes a rate-like constraint. Inspect both roles before reading a bandwidth share as a hard ceiling.",
    arabic:
        "تحدد حصة الجدولة عادة الاستحقاق عند التنافس، وقد تستخدم الفئة السعة الخاملة بحسب السياسة. أما المُشكّل أو المحدد فيفرض قيدًا على المعدل. افحص الوظيفتين قبل تفسير حصة الجدولة على أنها سقف ثابت.",
    sourceLabel: "Cisco IOS XE QoS Configuration Guide: Congestion Management",
  ),
  NetworkStudyEntry(
    id: "provider-qos-trust-boundary-policy",
    title: "Markings are classified at a deliberate trust boundary",
    titleAr: "اعتماد وسوم الحركة يتم عند حد ثقة مقصود",
    aliases: [
      "where to trust or remark traffic class marking boundary",
      "أين نعتمد علامات الحركة أو نعيد وسمها",
    ],
    english:
        "Identify which interface or service first accepts external markings and what its policy does with them. A deliberate rewrite can be correct; record the expected packet class on either side. Don't confuse a customer tag with a provider's class policy.",
    arabic:
        "حدد الواجهة أو الخدمة التي تعتمد العلامات الخارجية أولًا وما تفعله سياستها. قد تكون إعادة الوسم مقصودة؛ سجّل الفئة المتوقعة على جانبي الحد. لا تخلط وسم العميل بسياسة فئات الناقل.",
    sourceLabel: "RFC 2474; RFC 4594 DiffServ Service Classes",
  ),
  NetworkStudyEntry(
    id: "provider-qos-dscp-trust-vs-ecn",
    title: "Congestion marking is distinct from class marking",
    titleAr: "وسم الازدحام يختلف عن وسم الفئة",
    aliases: [
      "ecn ce vs dscp class diffserv field distinction",
      "الفرق بين وسم ازدحام ecn ووسم فئة dscp",
    ],
    english:
        "DSCP identifies a treatment class; ECN can signal incipient congestion on ECN-capable traffic. The fields share an octet but have different semantics. Preserving a class marking does not prove that congestion information was preserved.",
    arabic:
        "يحدد DSCP فئة المعاملة بينما يستطيع ECN الإشارة إلى ازدحام ناشئ للحزم الداعمة له. يشتركان في بايت واحد لكنهما يعبّران عن شيئين مختلفين. حفظ الفئة لا يثبت حفظ إشارة الازدحام.",
    sourceLabel: "RFC 7567 AQM Recommendations; RFC 3168 ECN",
  ),
  NetworkStudyEntry(
    id: "provider-qos-aqm-vs-tail-drop",
    title: "Early queue signaling differs from dropping only at a full buffer",
    titleAr: "الإشارة المبكرة من الطابور تختلف عن الإسقاط عند الامتلاء",
    aliases: [
      "aqm early detection tail drop queue compare",
      "الفرق بين aqm والإسقاط عند امتلاء الطابور",
    ],
    english:
        "Tail drop rejects arrivals when capacity is exhausted. AQM can mark or drop earlier to limit persistent buildup. Compare latency and loss at the same traffic load and verify whether the modeled endpoints respond to the signal.",
    arabic:
        "يسقط Tail Drop الحزم الواردة عند نفاد المساحة. يمكن لـ AQM الوسم أو الإسقاط قبل ذلك للحد من التراكم المستمر. قارن التأخير والفقد عند الحمل نفسه وتحقق هل تستجيب نقاط النهاية المحاكية للإشارة.",
    sourceLabel: "RFC 7567 AQM Recommendations; RFC 3168 ECN",
  ),
  NetworkStudyEntry(
    id: "provider-qos-queue-depth-bytes-vs-time",
    title:
        "The same queue byte limit means different delays on different rates",
    titleAr: "السعة نفسها للطابور تعطي تأخيرات مختلفة عند سرعات مختلفة",
    aliases: [
      "queue buffer bytes divide by rate serialization delay",
      "تحويل حجم الطابور إلى زمن انتظار حسب السرعة",
    ],
    english:
        "Divide the queued bits by the service rate to estimate drain time, excluding newly arriving traffic. The same buffer is much slower to empty on a slower egress. Treat a byte limit as a latency tradeoff, not a portable delay target.",
    arabic:
        "اقسم البتات الموجودة في الطابور على معدل خدمته لتقدير زمن تصريفه دون احتساب حركة جديدة. يستغرق تفريغ الذاكرة نفسها وقتًا أطول عبر منفذ أبطأ. حجم الطابور مقايضة تخص التأخير لا هدفًا زمنيًا محمولًا بين الروابط.",
    sourceLabel: "RFC 7567 AQM Recommendations; Cisco congestion management",
  ),
  NetworkStudyEntry(
    id: "provider-qos-choice-observation-window",
    title:
        "Queue snapshots can miss brief congestion even when counters preserve it",
    titleAr: "لقطة الطابور قد تفوّت ازدحامًا وجيزًا تسجّله العدادات",
    aliases: [
      "queue depth zero output drops microburst telemetry sample",
      "عمق الطابور صفر لكن عداد إسقاط الدفقات يرتفع",
    ],
    english:
        "Instantaneous depth may read zero after a burst has drained. Rising per-class drop counters show prior events in the interval; high-water or finer samples provide complementary evidence. Keep the observation window and queue identity consistent.",
    arabic:
        "قد تقرأ لقطة عمق الطابور صفرًا بعد زوال الدفقة. عدادات إسقاط الفئة المتزايدة تكشف أحداث الفترة السابقة، بينما يوفر العمق الأقصى أو أخذ عينات أدق معلومات إضافية. وحّد فترة الرصد وهوية الطابور.",
    sourceLabel: "Cisco congestion management and queue counters",
  ),
  NetworkStudyEntry(
    id: "provider-qos-hierarchy-child-parent-evidence",
    title: "Decide whether the parent shape or child queue is the bottleneck",
    titleAr: "تمييز اختناق المُشكّل الأب عن اختناق الطابور الفرعي",
    aliases: [
      "hierarchical qos parent child where drops occur",
      "أين يقع إسقاط الحزم في تسلسل qos الأب والفرع",
    ],
    english:
        "Look at aggregate offered and shaped rates, then the per-class backlog, drops and scheduling within that aggregate. A class can lose traffic while the physical interface looks underused because the parent rate, not line rate, is the active ceiling.",
    arabic:
        "تحقق من الحمل الكلي ومعدل التشكيل ثم من تراكم وإسقاط وجدولة كل فئة ضمن ذلك الحمل. قد تفقد فئة حزمًا رغم انخفاض استغلال المنفذ لأن سقف التشكيل الأب هو القيد الفعلي لا سرعة الرابط.",
    sourceLabel: "Cisco IOS XE hierarchical QoS documentation",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-p-pe-ce-role",
    title: "Separate customer and provider roles in MPLS VPN diagrams",
    titleAr: "تمييز أدوار العميل والناقل في مخططات MPLS VPN",
    aliases: [
      "mpls pe p ce roles where vrf belongs",
      "الفرق بين p و pe و ce وأين توجد vrf",
    ],
    english:
        "A CE exchanges customer reachability with a PE. The PE classifies that edge traffic into a VRF and carries it across the provider service. A transit P router normally forwards based on transport labels without holding each customer’s IP routes.",
    arabic:
        "يتبادل CE المسارات مع PE، ويصنف PE حركة الطرف ضمن VRF وينقلها عبر خدمة الناقل. عادة يمرر الموجّه العابر P وفق وسوم النقل دون حفظ مسارات IP لكل عميل.",
    sourceLabel: "RFC 4364 BGP/MPLS IP VPNs",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-rd-vs-rt",
    title: "The route distinguisher does not control VPN import",
    titleAr: "مميّز المسار RD لا يتحكم باستيراد VPN",
    aliases: [
      "route distinguisher vs route target controls import vrf",
      "الفرق بين rd و rt وما الذي يتحكم بالاستيراد",
    ],
    english:
        "The RD makes otherwise overlapping IP prefixes distinct in VPN address space. Route targets carry policy membership used in import decisions. The same RD does not create reachability; missing the expected import target can keep a distinct route out of a VRF.",
    arabic:
        "يجعل RD بادئات IP المتداخلة مميزة في فضاء VPN. أما RT فيحمل عضوية السياسة المستخدمة في الاستيراد. تطابق RD لا ينشئ الوصول؛ غياب RT المطلوب قد يمنع دخول مسار مميز إلى VRF.",
    sourceLabel: "RFC 4364 BGP/MPLS IP VPNs",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-shared-services-bidirectional",
    title: "A shared-services VRF needs deliberate return visibility",
    titleAr: "خدمات VRF المشتركة تحتاج رؤية مقصودة لمسار العودة",
    aliases: [
      "mpls vpn shared services vrf reverse route import",
      "خدمات مشتركة بين vrf ومسار العودة مفقود",
    ],
    english:
        "A site importing the service prefix has a forward path, but the shared-services VRF also needs a permitted return route to the site. Document imports, exports and permitted prefixes in both directions; avoid broad mutual imports merely to make a test pass.",
    arabic:
        "استيراد الموقع لبادئة الخدمة يوفر مسار الذهاب، لكن VRF الخدمات المشتركة تحتاج مسار عودة مسموحًا نحو الموقع. وثّق الاستيراد والتصدير والبادئات في الاتجاهين، ولا توسع الاستيراد المتبادل لمجرد إنجاح الاختبار.",
    sourceLabel: "RFC 4364 BGP/MPLS IP VPNs",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-overlapping-vrf-addresses",
    title:
        "Two customers can use the same prefix only while contexts stay separate",
    titleAr: "يمكن لعميلين استخدام البادئة نفسها ما دامت السياقات منفصلة",
    aliases: [
      "overlapping ipv4 prefixes separate vrfs mpls vpn",
      "عناوين متطابقة في vrf منفصلة",
    ],
    english:
        "Separate VRFs allow identical customer prefixes to coexist. Merging or indiscriminately importing routes can collapse that separation and make a prefix ambiguous inside a shared table. Verify the ingress context and intended export policy before comparing addresses.",
    arabic:
        "تسمح VRF المنفصلة بتعايش بادئات عملاء متطابقة. قد يؤدي دمج الجداول أو استيراد غير منضبط إلى غموض البادئة داخل جدول مشترك. تحقق من سياق الدخول وسياسة التصدير المقصودة قبل مقارنة العناوين.",
    sourceLabel: "RFC 4364 BGP/MPLS IP VPNs",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-two-label-evidence",
    title: "The outer label and inner VPN label answer different questions",
    titleAr: "وسم MPLS الخارجي ووسم VPN الداخلي يؤديان وظيفتين",
    aliases: [
      "mpls two labels transport versus vpn label lookup",
      "وظيفة الوسم الخارجي والداخلي لشبكة mpls vpn",
    ],
    english:
        "The outer transport label carries traffic toward the egress PE; a VPN label identifies egress forwarding/service context. A working transport path does not prove the egress can interpret the VPN service label.",
    arabic:
        "يوجه وسم النقل الخارجي الحزم نحو PE المخرج، بينما يحدد وسم VPN سياق الخدمة أو التمرير عند الخروج. وصول النقل لا يثبت أن الطرف المخرج يملك تفسيرًا صحيحًا لوسم الخدمة.",
    sourceLabel: "RFC 4364 BGP/MPLS IP VPNs",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-popped-transport-normal",
    title: "A transport label may disappear before reaching the egress",
    titleAr: "قد يختفي وسم النقل قبل وصول الحزمة للمخرج",
    aliases: [
      "mpls penultimate hop pop label gone expected",
      "اختفاء الوسم قبل القفزة الأخيرة في mpls",
    ],
    english:
        "Penultimate-hop popping can remove the outer transport label at the prior hop when signaled appropriately. The remaining VPN label may still be present. Compare expected label operations by hop rather than treating fewer labels as loss.",
    arabic:
        "قد تزيل القفزة قبل الأخيرة وسم النقل الخارجي عندما تُعلن الإشارة المناسبة. وقد يبقى وسم VPN الداخلي. قارن عمليات الوسم المتوقعة عند كل قفزة بدل اعتبار نقص عدد الوسوم فقدًا للحزم.",
    sourceLabel: "RFC 3031 MPLS Architecture; RFC 3032 Label Stack Encoding",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-label-local-not-global",
    title:
        "The same label number can mean different things at different routers",
    titleAr: "الرقم نفسه لوسم MPLS قد يحمل معاني مختلفة بين الموجّهات",
    aliases: [
      "mpls label value changes node local significance",
      "معنى وسم mpls محلي ويختلف بين الموجهات",
    ],
    english:
        "A downstream label is meaningful in its receiving label space and forwarding context. Swapping it across hops is normal. Diagnose by comparing incoming label, forwarding action and outgoing label on the correct router, not by looking for one number across the domain.",
    arabic:
        "معنى الوسم مرتبط بفضاء الوسوم لدى الطرف المستقبل وسياق التمرير. تبديله عبر القفزات طبيعي. قارن وسم الدخول وعملية التمرير ووسم الخروج على الموجّه الصحيح بدل البحث عن رقم ثابت عبر الشبكة.",
    sourceLabel: "RFC 3031 MPLS Architecture; RFC 3032 Label Stack Encoding",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-ttl-model-visibility",
    title: "MPLS TTL modes change the visibility of transit hops",
    titleAr: "أنماط TTL في MPLS تغير ظهور القفزات العابرة",
    aliases: [
      "mpls pipe uniform ttl traceroute hop visibility",
      "فرق نمط ttl في ظهور قفزات mpls",
    ],
    english:
        "Uniform and pipe TTL models differ in how TTL is propagated between label layers. This changes what a trace can reveal about internal hops, not necessarily whether the service forwards correctly. Record the expected model before interpreting hop counts.",
    arabic:
        "تختلف أنماط Uniform وPipe في نقل TTL بين طبقات الوسوم. يؤثر ذلك فيما يكشفه التتبّع عن القفزات الداخلية دون أن يثبت خلل الخدمة. سجّل النمط المتوقع قبل تفسير عدد القفزات.",
    sourceLabel: "RFC 3443 TTL Processing in MPLS Networks",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-tc-not-dscp-identical",
    title: "MPLS Traffic Class is not a full copy of IP DSCP",
    titleAr: "حقل فئة MPLS ليس نسخة كاملة من DSCP",
    aliases: [
      "mpls traffic class three bit vs dscp six bit mapping",
      "ربط حقل tc في mpls بحقل dscp مختلف",
    ],
    english:
        "MPLS Traffic Class has three bits while IP DSCP has six. Mapping class behavior across the edge requires policy, not a one-to-one numeric copy. Verify what treatment is carried in the label context and what marking appears after it is removed.",
    arabic:
        "يضم حقل MPLS Traffic Class ثلاث بتات بينما يضم DSCP ستًا. يتطلب نقل المعاملة بين السياقين سياسة ربط لا نسخة مباشرة للأرقام. تحقق من المعاملة أثناء وجود الوسم ومن العلامة بعد إزالته.",
    sourceLabel: "RFC 3270 MPLS Support of Differentiated Services; RFC 5462",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-pseudowire-vs-ip-vpn",
    title: "Pseudowire extends a frame service, not the VPN routing table",
    titleAr: "توصل Pseudowire إطارات ولا تمدد جدول توجيه VPN",
    aliases: [
      "ethernet pseudowire vs layer3 mpls vpn distinction",
      "فرق الدائرة الوهمية إيثرنت عن شبكة mpls لطبقة ثالثة",
    ],
    english:
        "An Ethernet pseudowire carries an emulated Ethernet service across the provider core. A Layer 3 VPN exchanges IP reachability with the customer edge. Choose by the contract: a remote Ethernet attachment or a routed service.",
    arabic:
        "تنقل Pseudowire خدمة Ethernet محاكية عبر شبكة الناقل، بينما تتبادل VPN للطبقة الثالثة قابلية الوصول على IP مع طرف العميل. اختر حسب المطلوب: وصلة Ethernet بعيدة أم خدمة موجّهة.",
    sourceLabel: "RFC 4448 Ethernet over MPLS Pseudowires",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-pseudowire-control-word",
    title: "An Ethernet pseudowire control word changes payload handling",
    titleAr: "كلمة التحكم في Pseudowire تؤثر في معالجة الحمولة",
    aliases: [
      "ethernet pseudowire control word agreement both ends",
      "كلمة التحكم في الدائرة الوهمية تحتاج اتفاق الطرفين",
    ],
    english:
        "The optional pseudowire control word provides information such as sequencing where used and helps distinguish the encapsulation from an IP payload. Verify both ends agree on usage; the presence of an MPLS transport path alone does not settle the service format.",
    arabic:
        "توفر كلمة التحكم الاختيارية معلومات مثل التسلسل عند استخدامه، وتساعد على تمييز التغليف عن حمولة IP. تحقق من اتفاق الطرفين على استخدامها؛ وجود مسار نقل MPLS لا يحسم شكل تغليف الخدمة.",
    sourceLabel: "RFC 4448 Ethernet over MPLS Pseudowires",
  ),
  NetworkStudyEntry(
    id: "provider-mpls-control-plane-vs-transport-check",
    title: "VPN routes can exist while the provider transport path does not",
    titleAr: "قد توجد مسارات VPN دون مسار نقل الناقل",
    aliases: [
      "vpn route present but missing transport label path mpls",
      "مسار vpn موجود لكن مسار نقل الوسوم غير متاح",
    ],
    english:
        "Check the customer route in its VRF, the resolved egress PE next hop and the available provider transport separately. A VPN advertisement can be known without a usable transport path to its next hop. Report which layer failed instead of declaring the whole VPN absent.",
    arabic:
        "افحص مسار العميل ضمن VRF وحل القفزة التالية نحو PE المخرج ومسار نقل الناقل كلًا على حدة. قد يكون إعلان VPN معروفًا دون مسار نقل صالح نحو القفزة التالية. حدد الطبقة المتعطلة بدل اعتبار VPN غائبة بالكامل.",
    sourceLabel: "RFC 4364 BGP/MPLS IP VPNs",
  ),
  NetworkStudyEntry(
    id: "provider-res-bfd-detection-vs-repair",
    title: "BFD detects a failed path; another mechanism changes forwarding",
    titleAr: "يرصد BFD فشل المسار وتعيد آلية أخرى التوجيه",
    aliases: [
      "bfd detects failure not reroute recovery",
      "bfd يكتشف العطل لكنه لا يعيد التوجيه وحده",
    ],
    english:
        "BFD provides fast liveness detection along a configured path and notifies its client. A routing protocol or protection mechanism decides what to install next. Measure detection, route change and first recovered packet as different events.",
    arabic:
        "يوفر BFD كشفًا سريعًا لحيوية مسار محدد وينبه البروتوكول العميل. يتولى بروتوكول التوجيه أو آلية الحماية قرار المسار التالي. قِس اكتشاف العطل وتبدل المسار وأول حزمة ناجحة كأحداث مختلفة.",
    sourceLabel: "RFC 5880 Bidirectional Forwarding Detection; RFC 5881",
  ),
  NetworkStudyEntry(
    id: "provider-res-bfd-timers-not-absolute",
    title:
        "A configured BFD interval alone does not state the detection deadline",
    titleAr: "فاصل BFD المضبوط وحده لا يحدد مهلة اكتشاف العطل",
    aliases: [
      "bfd negotiated transmit receive detection multiplier",
      "كيف تتحدد مهلة bfd من التفاوض ومعامل الكشف",
    ],
    english:
        "In asynchronous BFD, peers exchange transmit and receive interval constraints and a detection multiplier. Effective timing follows their negotiated values and direction, not one local line on its own. Allow for scheduling behavior in a software simulator.",
    arabic:
        "في BFD غير المتزامن يتبادل الطرفان قيود فواصل الإرسال والاستقبال ومعامل الكشف. يعتمد التوقيت الفعلي على القيم المتفاوض عليها واتجاه القياس لا قيمة محلية واحدة. راعِ جدولة المحاكي البرمجي.",
    sourceLabel: "RFC 5880 Bidirectional Forwarding Detection; RFC 5881",
  ),
  NetworkStudyEntry(
    id: "provider-res-local-protection-vs-global",
    title: "Local MPLS protection is not global convergence",
    titleAr: "الحماية المحلية في MPLS ليست تقاربًا عالميًا",
    aliases: [
      "mpls fast reroute local repair versus routing convergence",
      "إعادة توجيه سريعة mpls مقابل تقارب الشبكة كاملة",
    ],
    english:
        "A local detour or bypass can carry traffic around a protected failure before end-to-end recomputation. The local recovery milestone and the eventual stable route are separate. Verify the protected resource and whether the bypass covers that failure type.",
    arabic:
        "يمكن لتجاوز محلي حمل الحركة حول عطل محمي قبل إعادة الحساب الشاملة. استعادة التمرير المحلّي والمسار المستقر النهائي مرحلتان مختلفتان. تحقق من المورد المحمي وهل يغطي التجاوز نوع العطل.",
    sourceLabel: "RFC 4090 Fast Reroute Extensions to RSVP-TE",
  ),
  NetworkStudyEntry(
    id: "provider-res-link-vs-node-protection",
    title: "A link-protection bypass may still use the failed node",
    titleAr: "تجاوز حماية الرابط قد يمر بالعقدة المتعطلة",
    aliases: [
      "difference mpls fast reroute link node protection",
      "فرق حماية الرابط وحماية العقدة في mpls",
    ],
    english:
        "Link protection avoids a particular link. Node protection also avoids the protected neighbor. A bypass that reaches the same neighbor over another link may satisfy the first objective and fail the second. Review the failure domain, not merely alternate connectivity.",
    arabic:
        "تحمي حماية الرابط من فشل وصلة بعينها. أما حماية العقدة فتتجنب الجار المحمي أيضًا. تجاوز يصل إلى الجار نفسه عبر وصلة أخرى قد يحقق الأولى دون الثانية. راجع نطاق العطل لا مجرد وجود اتصال بديل.",
    sourceLabel: "RFC 4090 Fast Reroute Extensions to RSVP-TE",
  ),
  NetworkStudyEntry(
    id: "provider-res-ethernet-ring-blocked-owner",
    title: "A healthy protected ring normally keeps a segment blocked",
    titleAr: "حلقة Ethernet المحمية تبقي مقطعًا محجوبًا عادة",
    aliases: [
      "g8032 normal rpl blocked ring protection",
      "سبب حجب rpl في حلقة إيثرنت سليمة",
    ],
    english:
        "In a G.8032 protection ring, the ring protection link is normally blocked in the no-failure state to prevent a forwarding loop. The control mechanism changes forwarding on fault. Do not assume that every physical segment should simultaneously forward.",
    arabic:
        "في حلقة G.8032 يبقى رابط حماية الحلقة محجوبًا عادة عند غياب الأعطال لمنع حلقة تمرير. تغيّر آلية التحكم التمرير عند العطل. لا تفترض أن كل المقاطع الفيزيائية يجب أن تمرّر في الوقت نفسه.",
    sourceLabel: "ITU-T G.8032/Y.1344 Ethernet Ring Protection",
  ),
  NetworkStudyEntry(
    id: "provider-res-ldp-igp-recovery-gap",
    title: "IP routing can recover before the MPLS label path is ready",
    titleAr: "قد يتعافى توجيه IP قبل جاهزية مسار وسوم MPLS",
    aliases: [
      "ldp igp synchronization route up labels not ready",
      "تزامن ldp و igp ومسار ip يعمل دون الوسوم",
    ],
    english:
        "An IGP may consider a restored link usable while LDP has not completed label distribution for it. Synchronization mechanisms can delay choosing that link for labeled traffic. Verify IP adjacency and the label state independently after restoration.",
    arabic:
        "قد يعتبر IGP رابطًا مستعادًا صالحًا قبل إكمال LDP توزيع الوسوم عليه. يمكن لآليات التزامن تأخير اختيار الرابط للحركة الموسومة. تحقق من تجاور IP وحالة الوسوم بصورة مستقلة بعد الاستعادة.",
    sourceLabel: "RFC 5036 LDP Specification; RFC 5443 LDP-IGP Synchronization",
  ),
  NetworkStudyEntry(
    id: "provider-res-pseudowire-secondary-standby",
    title:
        "A standby pseudowire can remain inactive while its transport is healthy",
    titleAr: "قد تبقى Pseudowire احتياطية غير نشطة رغم سلامة نقلها",
    aliases: [
      "pseudowire redundancy standby healthy but not forwarding",
      "الدائرة الوهمية الاحتياطية سليمة لكنها لا تمرر",
    ],
    english:
        "A protection design can nominate one active pseudowire and keep another available as standby. Healthy transport does not mean both should forward customer frames. Check the recorded active/standby state and what defect actually changes it.",
    arabic:
        "قد يحدد تصميم الحماية دائرة وهمية نشطة ويحتفظ بأخرى جاهزة احتياطيًا. سلامة النقل لا تعني أن الدائرتين يجب أن تمررا إطارات العميل. تحقق من الحالة المسجلة ومن العطل الذي يبدلها فعليًا.",
    sourceLabel: "RFC 6718 Pseudowire Redundancy",
  ),
  NetworkStudyEntry(
    id: "provider-res-test-revertive-transition",
    title: "Restoration can cause a second transition in a revertive design",
    titleAr: "قد تؤدي استعادة الرابط إلى تبدل ثان في نمط الرجوع",
    aliases: [
      "revertive nonrevertive restoration second failover event",
      "عودة الرابط قد تسبب تبدلا ثانيا حسب نمط الحماية",
    ],
    english:
        "A revertive policy can return traffic to the preferred path after recovery (often after a hold period); a non-revertive design may stay on the protection path. Record and measure the fault and restoration transitions independently.",
    arabic:
        "قد تعيد سياسة الرجوع الحركة إلى المسار المفضّل بعد التعافي، وغالبًا بعد مهلة تثبيت. قد يبقى التصميم غير الرجوعي على مسار الحماية. سجّل وقِس تبدل العطل وتبدل الاستعادة كلًا على حدة.",
    sourceLabel: "ITU-T G.8032/Y.1344 Ethernet Ring Protection",
  ),
];
