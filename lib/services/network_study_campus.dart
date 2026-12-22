import 'network_study_entry.dart';

/// Campus wireless engineering, evidence, and accessible handoff.
const networkStudyCampus = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "campus-branch-path",
    title: "Central versus local client egress",
    titleAr: "خروج حركة العميل مركزياً أو محلياً",
    aliases: [
      "central versus local client egress",
      "خروج حركة العميل مركزياً أو محلياً",
      "FlexConnect data path",
      "مسار بيانات الفرع",
    ],
    english:
        "Draw two paths from the client. With central switching, follow client traffic through the controller tunnel to the central border. With local switching, follow it out of the AP Ethernet uplink into the branch VLAN. The AP's controller registration alone proves neither path.",
    arabic:
        "ارسم مسارين من العميل. مع التحويل المركزي تمر حركة العميل في نفق إلى المتحكّم ثم الحدّ المركزي. ومع التحويل المحلي تخرج من وصلة Ethernet لنقطة الوصول إلى شبكة VLAN في الفرع. لا يكفي تسجيل نقطة الوصول لدى المتحكّم لتحديد المسار.",
    sourceLabel: "Cisco Catalyst 9800 FlexConnect Branch Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-split-auth-data",
    title: "Separate authentication from switching policy",
    titleAr: "افصل المصادقة عن سياسة تحويل البيانات",
    aliases: [
      "separate authentication from switching policy",
      "افصل المصادقة عن سياسة تحويل البيانات",
      "central auth local switching",
      "مصادقة مركزية وتحويل محلي",
    ],
    english:
        "A branch may authenticate centrally while forwarding data locally. Record who admits the client, where its VLAN exits, and who provides DHCP as three independent facts. A successful authentication result does not establish the data path.",
    arabic:
        "قد يعتمد الفرع المصادقة المركزية ويمرّر البيانات محلياً. سجّل جهة قبول العميل ومكان خروج VLAN ومزوّد DHCP كحقائق مستقلة. نجاح المصادقة لا يثبت مسار البيانات.",
    sourceLabel: "Cisco Catalyst 9800 FlexConnect Branch Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-site-tag-mismatch",
    title: "Two identical SSIDs at branches behave differently",
    titleAr: "الاسم اللاسلكي نفسه يعمل بشكل مختلف في فرعين",
    aliases: [
      "two identical ssids at branches behave differently",
      "الاسم اللاسلكي نفسه يعمل بشكل مختلف في فرعين",
      "Flex site tag mismatch",
      "اختلاف وسم موقع Flex",
    ],
    english:
        "Compare the effective site and policy profiles on the affected and working AP, not only the name broadcast. Compare the WLAN-to-policy binding and local VLAN availability before changing radio settings. Express intended and observed profile names in your lab notes.",
    arabic:
        "قارن ملفات الموقع والسياسة الفعّالة على نقطتي الوصول السليمة والمتأثرة، لا الاسم المعلن فقط. قارن ربط WLAN بالسياسة وتوفر VLAN المحلية قبل تغيير إعدادات الراديو. سجّل الملفات المقصودة والمرصودة في ملاحظات المختبر.",
    sourceLabel: "Cisco Catalyst 9800 FlexConnect Branch Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-branch-dhcp",
    title: "Client connects but branch DHCP is absent",
    titleAr: "العميل يتصل لكن DHCP في الفرع لا يستجيب",
    aliases: [
      "client connects but branch dhcp is absent",
      "العميل يتصل لكن DHCP في الفرع لا يستجيب",
      "FlexConnect branch DHCP evidence",
      "أدلة DHCP في فرع FlexConnect",
    ],
    english:
        "Identify the VLAN at the client egress first. Then check whether the intended branch subnet has a local DHCP server or a relay and a valid return path. A controller management address lease is unrelated to the client lease.",
    arabic:
        "حدّد VLAN عند نقطة خروج العميل أولاً. تحقّق بعدها من وجود خادم DHCP محلي أو مرحّل ومسار عودة صحيح للشبكة المقصودة. إيجار عنوان إدارة المتحكّم لا يدل على إيجار العميل.",
    sourceLabel: "Cisco Catalyst 9800 FlexConnect Branch Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-wan-loss-matrix",
    title: "Branch WAN loss: existing and new clients",
    titleAr: "انقطاع وصلة الفرع: العملاء الحاليون والجدد",
    aliases: [
      "branch wan loss: existing and new clients",
      "انقطاع وصلة الفرع: العملاء الحاليون والجدد",
      "FlexConnect standalone matrix",
      "مصفوفة FlexConnect المستقل",
    ],
    english:
        "Use a matrix with separate rows for existing clients, new associations and central services. Local data persistence and new authentication during controller loss depend on the configured modes and reachable services. Do not write that the branch either all works or all fails.",
    arabic:
        "ضع مصفوفة تفصل العملاء الحاليين والاتصالات الجديدة والخدمات المركزية. يعتمد استمرار البيانات المحلية وقبول العملاء أثناء فقد المتحكّم على الأوضاع المضبوطة والخدمات المتاحة. لا تختزل النتيجة إلى أن الفرع يعمل كله أو يتوقف كله.",
    sourceLabel: "Cisco Catalyst 9800 FlexConnect Branch Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-policy-before-after",
    title: "Audit a wireless policy change without a live rollout",
    titleAr: "مراجعة تغيير سياسة لاسلكية دون نشر فعلي",
    aliases: [
      "audit a wireless policy change without a live rollout",
      "مراجعة تغيير سياسة لاسلكية دون نشر فعلي",
      "offline wireless policy diff",
      "مقارنة السياسة اللاسلكية دون اتصال",
    ],
    english:
        "For each SSID, compare old and new interface, switching mode, DHCP ownership and permitted destinations. Mark whether each observation is configured, modeled or measured. A missing old policy is an unknown baseline, not evidence that it had no effect.",
    arabic:
        "قارن لكل SSID الواجهة ووضع التحويل والجهة المسؤولة عن DHCP والوجهات المسموح بها قبل التغيير وبعده. ميّز بين معلومات الإعداد والمحاكاة والقياس. غياب السياسة القديمة يعني أن خط الأساس مجهول، لا أنها بلا أثر.",
    sourceLabel: "Cisco Catalyst 9800 FlexConnect Branch Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-controller-scope",
    title: "Keep AP management and client VLAN evidence separate",
    titleAr: "فصل أدلة إدارة نقطة الوصول عن VLAN العملاء",
    aliases: [
      "keep ap management and client vlan evidence separate",
      "فصل أدلة إدارة نقطة الوصول عن VLAN العملاء",
      "AP management versus client VLAN",
      "شبكة إدارة نقطة الوصول والعملاء",
    ],
    english:
        "An AP may be registered and reachable on its management VLAN while a client VLAN cannot exit the uplink. Test or inspect each scope independently in the lab. A good management ping is not an acceptance test for the SSID.",
    arabic:
        "قد تكون نقطة الوصول مسجّلة ويمكن الوصول إلى إدارتها بينما لا تستطيع VLAN العملاء الخروج من الوصلة. افحص كل نطاق على حدة. نجاح اختبار إدارة نقطة الوصول لا يكفي لاعتماد SSID.",
    sourceLabel: "Cisco Catalyst 9800 FlexConnect Branch Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-branch-routing-budget",
    title: "Budget branch WAN for centrally carried classroom clients",
    titleAr: "تقدير سعة وصلة الفرع لفصل يمرّر بياناته مركزياً",
    aliases: [
      "budget branch wan for centrally carried classroom clients",
      "تقدير سعة وصلة الفرع لفصل يمرّر بياناته مركزياً",
      "central WLAN branch WAN sizing",
      "سعة وصلة الفرع لشبكة مركزية",
    ],
    english:
        "Estimate simultaneous application rates in both directions before choosing central carriage. Twenty active 2 Mbps downloads already need about 40 Mbps of application payload before protocol headroom and unrelated users. Traffic truly switched locally should not be counted twice on that WAN estimate.",
    arabic:
        "قدّر حركة التطبيقات المتزامنة في الاتجاهين قبل اختيار التمرير المركزي. عشرون تنزيلاً نشطاً بسرعة 2 ميغابت/ث تحتاج نحو 40 ميغابت/ث من بيانات التطبيقات قبل احتساب الهوامش والمستخدمين الآخرين. لا تحسب الحركة المحلية مرتين ضمن وصلة الفرع.",
    sourceLabel: "Cisco Catalyst 9800 FlexConnect Branch Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-walk-roam-trace",
    title: "Build one synchronized roaming timeline",
    titleAr: "إعداد خط زمني متزامن للتجوال",
    aliases: [
      "build one synchronized roaming timeline",
      "إعداد خط زمني متزامن للتجوال",
      "roam timestamp correlation",
      "ربط أوقات أحداث التجوال",
    ],
    english:
        "Record last stable old BSSID, client association to the new BSSID, first usable IP traffic, and app recovery against one clock. Keep gaps explicit. If both device clocks differ, report the uncertainty rather than drawing a millisecond-level causal conclusion.",
    arabic:
        "سجّل آخر اتصال مستقر مع BSSID القديم والارتباط بـ BSSID الجديد وأول حركة IP صالحة وتعافي التطبيق على ساعة مرجعية واحدة. وضّح الفراغات. عند اختلاف الساعات اذكر عدم اليقين بدلاً من استنتاج سبب على مستوى الملّي ثانية.",
    sourceLabel:
        "Cisco Unified Wireless Network Solution Guide and Wireless Vocera Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-same-ap-drop",
    title: "A wireless pause without a BSSID change",
    titleAr: "توقف لاسلكي دون تغيّر BSSID",
    aliases: [
      "a wireless pause without a bssid change",
      "توقف لاسلكي دون تغيّر BSSID",
      "same BSSID voice stall",
      "توقف الصوت مع BSSID نفسه",
    ],
    english:
        "If the client remains on the same BSSID during a voice pause, do not call it a failed roam. Compare retransmissions, airtime, local gateway traffic and application timing in the same interval. A short sample that missed the event remains inconclusive.",
    arabic:
        "إذا بقي العميل على BSSID نفسه عند توقف الصوت فلا تسمّه فشل تجوال. قارن إعادة الإرسال وزمن إشغال القناة وحركة البوابة وتوقيت التطبيق في الفترة نفسها. العيّنة القصيرة التي لم تشمل الحدث لا تكفي للحكم.",
    sourceLabel:
        "Cisco Unified Wireless Network Solution Guide and Wireless Vocera Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-sticky-handset",
    title: "One handheld holds an old AP too long",
    titleAr: "جهاز محمول يتمسك بنقطة الوصول القديمة",
    aliases: [
      "one handheld holds an old ap too long",
      "جهاز محمول يتمسك بنقطة الوصول القديمة",
      "sticky scanner roam",
      "ماسح يتأخر في التجوال",
    ],
    english:
        "Walk the same aisle with the affected scanner and a reference device. Compare candidate BSSIDs, observed signal at the transition, and each client's roam timing. If only one model delays, record its driver and power settings before redesigning the whole floor.",
    arabic:
        "سر في الممر نفسه بالماسح المتأثر وجهاز مرجعي. قارن نقاط BSSID المرشحة والإشارة عند الانتقال وتوقيت التجوال لكل عميل. إذا تأخر طراز واحد فقط فسجّل برنامج تشغيله وإعدادات الطاقة قبل إعادة تصميم الطابق.",
    sourceLabel:
        "Cisco Unified Wireless Network Solution Guide and Wireless Vocera Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-roam-l3-change",
    title: "Fast Wi-Fi transition still breaks the application",
    titleAr: "انتقال لاسلكي سريع لكن التطبيق ينقطع",
    aliases: [
      "fast wi-fi transition still breaks the application",
      "انتقال لاسلكي سريع لكن التطبيق ينقطع",
      "roam IP subnet change",
      "تغير شبكة IP أثناء التجوال",
    ],
    english:
        "A fast association change does not preserve an application if the IP subnet or reachable gateway changes. Compare IP, prefix, gateway and app resume after moving. Treat a same-subnet roam and a cross-subnet handoff as different acceptance cases.",
    arabic:
        "لا يحافظ الانتقال اللاسلكي السريع على التطبيق إذا تغيرت شبكة IP أو البوابة المتاحة. قارن العنوان والبادئة والبوابة واستئناف التطبيق بعد الحركة. اختبر التجوال داخل الشبكة والانتقال بين الشبكات كحالتين مختلفتين.",
    sourceLabel:
        "Cisco Unified Wireless Network Solution Guide and Wireless Vocera Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-neighbor-list-evidence",
    title: "Neighbor reports help discovery, not handoff proof",
    titleAr: "تقارير الجوار تساعد الاكتشاف ولا تثبت التسليم",
    aliases: [
      "neighbor reports help discovery, not handoff proof",
      "تقارير الجوار تساعد الاكتشاف ولا تثبت التسليم",
      "802.11k neighbor report evidence",
      "أدلة تقرير الجوار 802.11k",
    ],
    english:
        "A neighbor report may help a supported client discover candidate APs without a full scan. It does not show that the client chose the best AP or stayed on the same IP network. Check the eventual BSSID and application recovery separately.",
    arabic:
        "قد يساعد تقرير الجوار العميل الداعم في اكتشاف نقاط مرشحة دون مسح كامل. لكنه لا يثبت اختيار أفضل نقطة أو بقاء شبكة IP نفسها. تحقّق من BSSID النهائي وتعافي التطبيق بشكل مستقل.",
    sourceLabel:
        "Cisco Unified Wireless Network Solution Guide and Wireless Vocera Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-transition-advice",
    title: "Transition advice is not client compliance",
    titleAr: "اقتراح الانتقال لا يعني أن العميل نفّذه",
    aliases: [
      "transition advice is not client compliance",
      "اقتراح الانتقال لا يعني أن العميل نفّذه",
      "802.11v management suggestion",
      "اقتراح الانتقال 802.11v",
    ],
    english:
        "Separate a transition recommendation from the client response and its eventual attachment. Some devices decline or ignore advice. Log the offered and chosen BSSID separately instead of assuming the infrastructure controlled the move.",
    arabic:
        "افصل توصية الانتقال عن رد العميل واتصاله النهائي. قد ترفض بعض الأجهزة التوصية أو تتجاهلها. سجّل BSSID المقترح والمختار كلّاً على حدة بدلاً من افتراض أن البنية فرضت الانتقال.",
    sourceLabel:
        "Cisco Unified Wireless Network Solution Guide and Wireless Vocera Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-roam-application-budget",
    title: "Set an acceptable recovery budget per application",
    titleAr: "حدّد زمن تعافٍ مقبول لكل تطبيق",
    aliases: [
      "set an acceptable recovery budget per application",
      "حدّد زمن تعافٍ مقبول لكل تطبيق",
      "roam recovery acceptance budget",
      "حد قبول مدة التعافي عند التجوال",
    ],
    english:
        "Specify what matters before testing: audio gap, scanner transaction recovery, or background sync. Use several repeats along the same path and show the slowest and typical results. A tolerated audio gap is a design requirement, not a universal Wi-Fi threshold.",
    arabic:
        "حدّد ما يهم قبل الاختبار: فجوة الصوت أو استعادة معاملة الماسح أو المزامنة الخلفية. كرّر السير على المسار نفسه واذكر النتيجة المعتادة والأبطأ. فجوة الصوت المقبولة متطلب تصميم وليست حدّاً عاماً لكل الشبكات.",
    sourceLabel:
        "Cisco Unified Wireless Network Solution Guide and Wireless Vocera Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-walk-both-directions",
    title: "Walk roaming paths in both directions",
    titleAr: "اختبار مسار التجوال في الاتجاهين",
    aliases: [
      "walk roaming paths in both directions",
      "اختبار مسار التجوال في الاتجاهين",
      "bidirectional roaming walk",
      "مسح مسار التجوال ذهاباً وإياباً",
    ],
    english:
        "Repeat A to B and B to A with the same handset posture and traffic. A client can hold a serving AP differently depending on direction, current load, or prior attachment. Save each trace as a separate case rather than averaging away the worst one.",
    arabic:
        "كرّر A إلى B ثم B إلى A مع الوضعية والحركة نفسيهما. قد يتمسك العميل بنقطة خدمته بشكل مختلف حسب الاتجاه أو الحمل أو الاتصال السابق. سجّل كل حالة منفصلة حتى لا يخفي المتوسط أسوأ حالة.",
    sourceLabel:
        "Cisco Unified Wireless Network Solution Guide and Wireless Vocera Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-antenna-views",
    title: "Read both antenna pattern planes",
    titleAr: "قراءة مستويَي نمط الإشعاع للهوائي",
    aliases: [
      "read both antenna pattern planes",
      "قراءة مستويَي نمط الإشعاع للهوائي",
      "azimuth elevation antenna plot",
      "مخطط سمت وارتفاع الهوائي",
    ],
    english:
        "A horizontal pattern alone cannot show where energy goes above or below the antenna. Match the datasheet orientation to the mounting bracket, then compare azimuth and elevation plots for the actual band. Verify at working client height rather than on the ceiling.",
    arabic:
        "لا يبيّن النمط الأفقي وحده الإشعاع فوق الهوائي وتحته. طابق اتجاه ورقة المواصفات مع الحامل ثم قارن مخططي السمت والارتفاع للتردد المستخدم. تحقّق عند ارتفاع العميل في العمل لا عند السقف.",
    sourceLabel:
        "Cisco Wireless Vocera Deployment Guide and Design Guide CX – Wireless for Large Public Networks",
  ),
  NetworkStudyEntry(
    id: "campus-pola-holding",
    title: "Client orientation can change survey results",
    titleAr: "اتجاه حمل جهاز العميل قد يغيّر نتائج المسح",
    aliases: [
      "client orientation can change survey results",
      "اتجاه حمل جهاز العميل قد يغيّر نتائج المسح",
      "antenna polarization handheld orientation",
      "استقطاب الهوائي واتجاه الماسح",
    ],
    english:
        "Repeat reference readings with the scanner upright, rotated, and held normally by an operator. Polarization and body shadow can change the result, but multipath means a single orientation is not always worst. Record the holding method along with the reading.",
    arabic:
        "كرّر القياسات والماسح عمودي ومدوّر ومحمول بالطريقة المعتادة. قد يؤثر الاستقطاب وحجب جسم المستخدم، لكن تعدد المسارات يعني أن وضعية واحدة ليست دائماً الأسوأ. سجّل طريقة الحمل مع القياس.",
    sourceLabel:
        "Cisco Wireless Vocera Deployment Guide and Design Guide CX – Wireless for Large Public Networks",
  ),
  NetworkStudyEntry(
    id: "campus-pattern-gain",
    title: "Antenna gain changes where energy is sent",
    titleAr: "كسب الهوائي يعيد توزيع طاقة الإشارة",
    aliases: [
      "antenna gain changes where energy is sent",
      "كسب الهوائي يعيد توزيع طاقة الإشارة",
      "directional antenna gain footprint",
      "تغطية الهوائي الاتجاهي والكسب",
    ],
    english:
        "A higher-gain antenna redistributes radiated energy; it does not amplify every direction. Check what lies outside the intended lobe and on neighboring floors. A map drawn as a uniform circle cannot represent a narrow-beam placement.",
    arabic:
        "يعيد الهوائي الأعلى كسباً توزيع الطاقة ولا يزيدها في كل الاتجاهات. افحص المناطق خارج الحزمة المقصودة والطوابق المجاورة. لا تمثّل الدائرة المنتظمة تركيب هوائي بحزمة ضيقة.",
    sourceLabel:
        "Cisco Wireless Vocera Deployment Guide and Design Guide CX – Wireless for Large Public Networks",
  ),
  NetworkStudyEntry(
    id: "campus-eirp-check",
    title: "Account for radio power, cable loss and antenna gain",
    titleAr: "حساب قدرة الراديو وفقد الكابل وكسب الهوائي",
    aliases: [
      "account for radio power, cable loss and antenna gain",
      "حساب قدرة الراديو وفقد الكابل وكسب الهوائي",
      "EIRP transmit cable loss budget",
      "ميزانية EIRP وفقد الكابل",
    ],
    english:
        "For an approximate conducted-power calculation, add antenna gain in dBi and subtract feeder losses in dB from transmit dBm. Example: 14 dBm + 6 dBi - 2 dB gives 18 dBm EIRP. Check the actual radio, antenna approval and local rules separately.",
    arabic:
        "في الحساب التقريبي أضف كسب الهوائي بالديسيبل النسبي واطرح فقد الكابل بالديسيبل من قدرة الإرسال بالديسيبل ميلي واط. مثال: 14 + 6 - 2 يعطي قدرة مكافئة 18 dBm. تحقّق منفصلاً من الراديو والهوائي المسموح والقواعد المحلية.",
    sourceLabel:
        "Cisco Wireless Vocera Deployment Guide and Design Guide CX – Wireless for Large Public Networks",
  ),
  NetworkStudyEntry(
    id: "campus-warehouse-stock",
    title: "Measure aisles loaded and empty",
    titleAr: "قياس الممرات حين تكون الرفوف ممتلئة وفارغة",
    aliases: [
      "measure aisles loaded and empty",
      "قياس الممرات حين تكون الرفوف ممتلئة وفارغة",
      "warehouse full racks RF survey",
      "مسح مستودع برفوف ممتلئة",
    ],
    english:
        "Metal racks and stored goods alter shadows and reflections. Measure the same aisle during both stocking states, including intersections, turns and high shelves. Sign off against the working condition and scanner height, not the empty warehouse map alone.",
    arabic:
        "تغيّر الرفوف المعدنية والبضائع مناطق الحجب والانعكاس. قِس الممر نفسه في الحالتين مع التقاطعات والمنعطفات والرفوف العالية. اعتمد حالة العمل وارتفاع الماسح لا خريطة المستودع الفارغ فقط.",
    sourceLabel:
        "Cisco Wireless Vocera Deployment Guide and Design Guide CX – Wireless for Large Public Networks",
  ),
  NetworkStudyEntry(
    id: "campus-warehouse-end-mount",
    title: "Compare overhead versus end-of-aisle mounting",
    titleAr: "مقارنة التثبيت فوق الممر وعند نهايته",
    aliases: [
      "compare overhead versus end-of-aisle mounting",
      "مقارنة الثبيت فوق الممر وعند نهايته",
      "warehouse end aisle directional mount",
      "تثبيت هوائي اتجاهي في نهاية الممر",
    ],
    english:
        "Compare an overhead candidate with an end-of-aisle candidate on a temporary mount. Record scanner coverage down the aisle and leakage into adjacent aisles before choosing. A stronger centerline reading is insufficient if turns lose connectivity.",
    arabic:
        "قارن تجربة تثبيت مؤقت فوق الممر بأخرى عند نهايته. سجّل تغطية الماسحات على امتداد الممر والتسرب إلى الممرات المجاورة قبل الاختيار. لا تكفي إشارة أقوى في منتصف الممر إذا انقطع الاتصال عند المنعطفات.",
    sourceLabel:
        "Cisco Wireless Vocera Deployment Guide and Design Guide CX – Wireless for Large Public Networks",
  ),
  NetworkStudyEntry(
    id: "campus-floor-leakage",
    title: "Measure wireless leakage to adjacent floors",
    titleAr: "قياس تسرب الإشارة إلى الطوابق المجاورة",
    aliases: [
      "measure wireless leakage to adjacent floors",
      "قياس تسرب الإشارة إلى الطوابق المجاورة",
      "vertical RF leakage floor survey",
      "مسح التسرب الرأسي بين الطوابق",
    ],
    english:
        "Check the vertical projection of each candidate AP in the occupied floor above and below. Record any strong reused channel at the overlap. A good single-floor map can hide cross-floor contention in an atrium or stairwell.",
    arabic:
        "افحص الإسقاط الرأسي لكل نقطة مقترحة في الطابق المشغول أعلى وأسفل منها. سجّل القنوات المعاد استخدامها بقوة عند التداخل. قد تخفي خريطة طابق واحد تزاحماً بين الطوابق قرب البهو أو الدرج.",
    sourceLabel:
        "Cisco Wireless Vocera Deployment Guide and Design Guide CX – Wireless for Large Public Networks",
  ),
  NetworkStudyEntry(
    id: "campus-reference-client",
    title: "Reference client versus actual fleet",
    titleAr: "مقارنة جهاز المسح بأجهزة المستخدمين الفعلية",
    aliases: [
      "reference client versus actual fleet",
      "مقارنة جهاز المسح بأجهزة المستخدمين الفعلية",
      "survey reference client fleet correction",
      "جهاز مرجعي لمسح أجهزة المستخدمين",
    ],
    english:
        "Use both a repeatable reference device and the least capable important device in the fleet. Their antennas and receive behavior may differ. Keep their readings separate and do not silently apply the reference laptop result to warehouse scanners.",
    arabic:
        "استخدم جهازاً مرجعياً قابلاً للتكرار وأضعف جهاز مهم في مجموعة المستخدمين. قد تختلف الهوائيات وسلوك الاستقبال. افصل النتائج ولا تعمّم قياس الحاسوب المرجعي على ماسحات المستودع.",
    sourceLabel:
        "Cisco Unified Wireless Network Solution Guide and Wireless Vocera Deployment Guide",
  ),
  NetworkStudyEntry(
    id: "campus-survey-building-plan",
    title: "Record masks for unmapped and inaccessible areas",
    titleAr: "تمييز المناطق التي لم تُمسح أو لا يمكن الوصول إليها",
    aliases: [
      "record masks for unmapped and inaccessible areas",
      "تمييز المناطق التي لم تُمسح أو لا يمكن الوصول إليها",
      "unmeasured spaces heatmap masking",
      "إخفاء المناطق غير المقاسة في خريطة الإشارة",
    ],
    english:
        "Mark locked rooms, ceiling voids and unsurveyed stairwells as not measured. Do not color them by nearest measured point and label that result verified. A prediction layer may fill those spaces if it is distinctly identified as predicted.",
    arabic:
        "ضع علامة غير مقاس على الغرف المغلقة وفراغات السقف والسلالم التي لم تُمسح. لا تلوّنها اعتماداً على أقرب نقطة ثم تعدّها مؤكدة. يمكن استكمالها بطبقة توقع مميزة بوضوح.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-ap-stick-repeat",
    title: "Repeat an AP-on-a-stick setup consistently",
    titleAr: "تكرار اختبار نقطة وصول مؤقتة بنفس الشروط",
    aliases: [
      "repeat an ap-on-a-stick setup consistently",
      "تكرار اختبار نقطة وصول مؤقتة بنفس الشروط",
      "AP on a stick repeatability",
      "قياس نقطة وصول مثبتة مؤقتاً",
    ],
    english:
        "Document height, tilt, mounting side, operating band and power for every temporary survey mount. Change one variable between runs. Measurements from a waist-high test AP are not directly comparable to a ceiling-height candidate.",
    arabic:
        "سجّل الارتفاع والميل وجهة التركيب والنطاق والقدرة لكل تثبيت مسحي مؤقت. غيّر متغيراً واحداً بين الاختبارات. لا تقارن قياسات نقطة على ارتفاع الخصر مباشرةً بمرشحة عند السقف.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-wireless-map-scales",
    title: "Do not compare auto-scaled heatmap colors",
    titleAr: "ألوان الخرائط ذات المقاييس التلقائية لا تُقارن مباشرة",
    aliases: [
      "do not compare auto-scaled heatmap colors",
      "ألوان الخرائط ذات المقاييس التلقائية لا تُقارن مباشرة",
      "fixed legend wireless heatmap compare",
      "مقياس ثابت لمقارنة خرائط تغطية",
    ],
    english:
        "Use identical dBm boundaries, device type and measurement mode in before-and-after images. Label thresholds numerically and provide a table of weak locations. Two green plots with different legends may describe very different results.",
    arabic:
        "استخدم حدود dBm ونوع الجهاز ووضع القياس نفسها في صور قبل وبعد. اكتب العتبات بالأرقام وأرفق جدولاً بالأماكن الضعيفة. قد تعني خريطتان خضراوان بنتائج مختلفة إذا اختلف مفتاح الألوان.",
    sourceLabel:
        "W3C WAI WCAG 2.2: Use of Color, Non-text Contrast and complex image alternatives",
  ),
  NetworkStudyEntry(
    id: "campus-missing-ap-hole",
    title: "Verify the site survives a planned AP outage assumption",
    titleAr: "تحقّق من أثر غياب نقطة وصول في خطة الاستمرارية",
    aliases: [
      "verify the site survives a planned ap outage assumption",
      "تحقّق من أثر غياب نقطة وصول في خطة الاستمرارية",
      "wireless N minus one coverage",
      "تغطية لاسلكية عند فقد نقطة واحدة",
    ],
    english:
        "In an offline design review, remove one modeled AP and examine coverage, remaining demand per cell and wired power dependency separately. Do not promise resilience from geometric overlap alone; list what still needs measured acceptance.",
    arabic:
        "في مراجعة دون اتصال أزل نقطة وصول واحدة من النموذج وافحص التغطية والحمل الباقي لكل خلية واعتمادها على التغذية السلكية. لا تعد بالاستمرارية من تداخل الخرائط وحده، وحدّد ما يحتاج قياساً لاعتماده.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-classroom-download-wave",
    title: "Plan for the classroom download burst",
    titleAr: "التخطيط لدفعة التنزيلات المتزامنة في الفصل",
    aliases: [
      "plan for the classroom download burst",
      "التخطيط لدفعة التنزيلات المتزامنة في الفصل",
      "classroom simultaneous download airtime",
      "تنزيل متزامن في فصل دراسي",
    ],
    english:
        "Model the case where a teacher asks every student to open the same resource at once. Separate the airtime bottleneck, wired uplink, service fetch rate and WAN path. Staggering lab downloads can isolate a server bottleneck but cannot certify Wi-Fi capacity.",
    arabic:
        "نمذج لحظة طلب المدرّس من الجميع فتح المورد نفسه. افصل اختناق زمن القناة والوصلة السلكية ومعدل خدمة الخادم ومسار WAN. قد يحدّد التنزيل المتدرّج اختناق الخادم لكنه لا يثبت سعة Wi-Fi.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-room-schedule-model",
    title: "Count simultaneous active clients, not enrollment",
    titleAr: "إحصاء العملاء النشطين لحظياً لا المسجّلين",
    aliases: [
      "count simultaneous active clients, not enrollment",
      "إحصاء العملاء النشطين لحظياً لا المسجّلين",
      "classroom busy hour device demand",
      "حمل الأجهزة في ساعة ذروة دراسية",
    ],
    english:
        "A roster is not a concurrency forecast. Estimate devices per learner, fraction trying the same app, and the overlap between adjacent classes. Keep low, expected and busy-hour cases separate rather than promising one precise client count.",
    arabic:
        "قائمة الطلاب ليست توقعاً للتزامن. قدّر عدد الأجهزة لكل متعلم ونسبة من يستخدم التطبيق نفسه والتداخل بين الحصص المجاورة. اعرض حالات الحمل المنخفض والمتوقّع والذروة بدلاً من وعد بعدد واحد دقيق.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-association-acceptance",
    title: "Association count is not a performance SLA",
    titleAr: "عدد الأجهزة المرتبطة ليس ضمان أداء",
    aliases: [
      "association count is not a performance sla",
      "عدد الأجهزة المرتبطة ليس ضمان أداء",
      "AP client count versus benchmark",
      "عدد عملاء نقطة الوصول مقابل قياس الأداء",
    ],
    english:
        "A radio can maintain associations for many idle devices without meeting latency for the same number actively transferring. Record associated and active-client samples separately, with airtime, loss and application requirements nearby. A vendor association maximum is not an application capacity target.",
    arabic:
        "قد تحتفظ نقطة الوصول باتصالات أجهزة خاملة كثيرة ولا تحقق زمناً مقبولاً إذا نقل العدد نفسه البيانات. سجّل المرتبطين والنشطين منفصلين مع إشغال القناة والفقد ومتطلبات التطبيقات. حد الارتباط لدى المصنّع ليس سعة مستهدفة للتطبيق.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-lecture-under-seat",
    title: "Compare under-seat and ceiling placement for lecture seating",
    titleAr: "مقارنة تركيب تحت المقاعد والسقف في قاعة المحاضرة",
    aliases: [
      "compare under-seat and ceiling placement for lecture seating",
      "مقارنة تركيب تحت المقاعد والسقف في قاعة المحاضرة",
      "under seat lecture WLAN placement",
      "تغطية لاسلكية تحت المقاعد",
    ],
    english:
        "The crowd and seats change both isolation and propagation. Evaluate placement using occupied seating and normal device posture; measure transitions on entries and stairs as well as in rows. Reject drawings that omit client height or seat material.",
    arabic:
        "يغيّر الجمهور والمقاعد العزل وانتشار الإشارة. قيّم التركيب عند إشغال المقاعد والوضعية الطبيعية للأجهزة، واختبر الانتقال عند المداخل والسلالم وداخل الصفوف. لا تعتمد رسماً يهمل ارتفاع العميل أو مادة المقاعد.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-hallway-placement",
    title: "Hallway signal is not classroom service",
    titleAr: "إشارة الممر لا تضمن خدمة الصف",
    aliases: [
      "hallway signal is not classroom service",
      "إشارة الممر لا تضمن خدمة الصف",
      "classroom door closed RF measurement",
      "قياس الصف والباب مغلق",
    ],
    english:
        "Test representative desks with doors in their normal operating state, then compare busy-room results with hallway samples. A hallway AP may look strong in a survey path while interior seating is weak or has insufficient airtime.",
    arabic:
        "اختبر مقاعد ممثلة والباب في وضعه المعتاد، ثم قارن نتائج الغرفة المزدحمة بقياسات الممر. قد تبدو إشارة نقطة الممر قوية على مسار المسح، بينما التغطية أو زمن القناة داخل الصف غير كافيين.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-power-budget-room",
    title: "Reserve PoE budget for all classroom APs at once",
    titleAr: "حجز قدرة PoE لجميع نقاط الوصول في الفصل معاً",
    aliases: [
      "reserve poe budget for all classroom aps at once",
      "حجز قدرة PoE لجميع نقاط الوصول في الفصل معاً",
      "AP simultaneous PoE watt allocation",
      "حساب قدرة PoE المتزامنة",
    ],
    english:
        "Start with allocated power per AP, not its current idle draw. Eight ports allocating 23 W each need 184 W; a 170 W switch budget is insufficient even if each port can individually provide 23 W. Check PSU layout and existing devices too.",
    arabic:
        "ابدأ بالقدرة المحجوزة لكل نقطة لا استهلاكها الخامل الحالي. ثمانية منافذ بقدرة 23 واط لكل منها تحتاج 184 واط. ميزانية 170 واط لا تكفي حتى لو دعم كل منفذ 23 واط منفرداً. افحص المزوّدات والأجهزة الموجودة أيضاً.",
    sourceLabel: "Cisco Catalyst 9000 PoE Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "campus-power-fault-domain",
    title: "Spread APs across PoE failure domains",
    titleAr: "وزّع نقاط الوصول على مجموعات تغذية مستقلة",
    aliases: [
      "spread aps across poe failure domains",
      "وزّع نقاط الوصول على مجموعات تغذية مستقلة",
      "wireless AP PoE failure domain",
      "مجموعة أعطال تغذية نقاط الوصول",
    ],
    english:
        "If adjacent APs all rely on one power domain, their coverage overlap does not help after that domain fails. Annotate switch, PSU and backup-power dependencies on the plan. Check both radio coverage and remaining powered client capacity in a modeled failure.",
    arabic:
        "إذا اعتمدت النقاط المتجاورة على مصدر تغذية واحد فلا يفيد تداخل تغطيتها عند تعطله. حدّد اعتمادها على المحوّل والمزوّد والطاقة الاحتياطية. افحص تغطية الراديو والسعة المتاحة للأجهزة بعد العطل المحاكى.",
    sourceLabel: "Cisco Catalyst 9000 PoE Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "campus-power-peer-label",
    title: "Distinguish negotiated from measured draw",
    titleAr: "تمييز القدرة المتفاوض عليها عن الاستهلاك المقاس",
    aliases: [
      "distinguish negotiated from measured draw",
      "تمييز القدرة المتفاوض عليها عن الاستهلاك المقاس",
      "LLDP negotiated versus measured PoE",
      "قدرة PoE المتفاوض عليها والمقاسة",
    ],
    english:
        "List the AP's supported power mode, port allocation, switch-wide remaining budget and measured draw in separate columns. A low measured idle draw does not mean the switch reclaims allocation. Check which hardware readings your exercise actually models.",
    arabic:
        "ضع وضع القدرة المدعوم وحصة المنفذ والميزانية الباقية للمحوّل والاستهلاك المقاس في أعمدة منفصلة. انخفاض الاستهلاك في الخمول لا يعني استرداد الحصة المحجوزة. بيّن ما تحاكيه الأداة فعلاً من قراءات الأجهزة.",
    sourceLabel: "Cisco Catalyst 9000 PoE Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "campus-power-cap-client-model",
    title: "Separate power mode from client count limits",
    titleAr: "افصل وضع القدرة عن حدود عدد العملاء",
    aliases: [
      "separate power mode from client count limits",
      "افصل وضع القدرة عن حدود عدد العملاء",
      "PoE client capability model planning",
      "تخطيط قدرة أجهزة Wi-Fi وحدود العملاء",
    ],
    english:
        "Write two constraints: supported AP radios at negotiated power, and verified client-performance capacity under that radio configuration. Do not infer a fixed client count directly from wattage. If a radio is unavailable in your AP model's power mode, redo the channel/cell assumptions.",
    arabic:
        "اكتب قيدين: أجهزة الراديو التي يدعمها وضع القدرة المتفاوض، والسعة المثبتة للعملاء تحت هذا الوضع. لا تستنتج عدداً ثابتاً للعملاء من الواط. إذا غاب أحد أجهزة الراديو بسبب وضع القدرة فأعد حساب القنوات والخلايا.",
    sourceLabel: "Cisco Catalyst 9000 PoE Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "campus-measurement-air-app",
    title: "Separate airtime trouble from application stalling",
    titleAr: "افصل ازدحام القناة عن تعثر التطبيق",
    aliases: [
      "separate airtime trouble from application stalling",
      "افصل ازدحام القناة عن تعثر التطبيق",
      "airtime high application stall control",
      "فصل زمن القناة عن تعثر التطبيق",
    ],
    english:
        "Compare channel busy time and retries with transactions to a controlled local endpoint and the application. If only the application slows while local transfer and RF remain stable, investigate the application or wired path. Use timestamps; no single counter establishes cause.",
    arabic:
        "قارن زمن انشغال القناة وإعادة الإرسال بمعاملات نحو طرف محلي مضبوط ونحو التطبيق نفسه. إذا تباطأ التطبيق وحده واستقر النقل المحلي والراديو فافحص التطبيق أو المسار السلكي. اربط الطوابع الزمنية لأن عدّاداً واحداً لا يثبت السبب.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-retry-input-output",
    title: "Wi-Fi retries should be compared by direction",
    titleAr: "مقارنة إعادة الإرسال اللاسلكية حسب الاتجاه",
    aliases: [
      "wi-fi retries should be compared by direction",
      "مقارنة إعادة الإرسال اللاسلكية حسب الاتجاه",
      "uplink downlink WLAN retries asymmetry",
      "عدم تماثل إعادة الإرسال اللاسلكي",
    ],
    english:
        "Collect client-to-AP and AP-to-client observations separately when the equipment exposes them. Better downlink need not imply better uplink because client radios, power and noise differ. A combined retry percentage can hide that asymmetry.",
    arabic:
        "اجمع قياسات العميل إلى نقطة الوصول والعكس بشكل منفصل إن أتاحت الأجهزة ذلك. تحسن التنزيل لا يعني تحسن الرفع، فقد تختلف قدرة الراديو والضوضاء عند العميل. قد تخفي نسبة إعادة إرسال مجمّعة عدم التماثل.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-local-throughput-variables",
    title: "Use a controlled local throughput baseline",
    titleAr: "قياس أداء محلي بظروف مضبوطة",
    aliases: [
      "use a controlled local throughput baseline",
      "قياس أداء محلي بظروف مضبوطة",
      "local WLAN throughput baseline methodology",
      "قياس خط أساس محلي لأداء WLAN",
    ],
    english:
        "Keep distance, client, radio band, traffic direction, endpoint and test duration fixed while comparing positions or configurations. A remote speed test includes upstream paths and service load. Report application goodput, not the negotiated PHY number alone.",
    arabic:
        "ثبّت المسافة والعميل والنطاق واتجاه الحركة والطرف المقابل والمدة عند المقارنة. يضم اختبار السرعة البعيد أثر المسار الخارجي وحمل الخدمة. أبلغ عن معدل بيانات التطبيق المفيدة لا الرقم الفيزيائي المتفاوض عليه وحده.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-wmm-evidence",
    title: "Verify queue handling, not just a voice label",
    titleAr: "تحقّق من عمل الطوابير لا مجرد تسمية الصوت",
    aliases: [
      "verify queue handling, not just a voice label",
      "تحقّق من عمل الطوابير لا مجرد تسمية الصوت",
      "WMM queue evidence voice latency",
      "أدلة طابور WMM وزمن الصوت",
    ],
    english:
        "An application classified as voice should be assessed under normal concurrent traffic, with delay and loss observed at the receiver. A Wi-Fi marking or queue label only describes a policy or observation point; it does not guarantee end-to-end treatment or sufficient airtime.",
    arabic:
        "قيّم تطبيق الصوت مع حركة متزامنة معتادة وراقب التأخير والفقد عند المستقبل. تصنيف Wi-Fi أو اسم الطابور يصف سياسة أو نقطة ملاحظة، ولا يضمن المعاملة من طرف لطرف أو زمناً كافياً على القناة.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-broadcast-preamble",
    title: "Count SSID overhead per radio, not per building",
    titleAr: "احسب حمل إعلانات SSID لكل راديو لا لكل مبنى",
    aliases: [
      "count ssid overhead per radio, not per building",
      "احسب حمل إعلانات SSID لكل راديو لا لكل مبنى",
      "per-radio SSID beacon overhead",
      "حمل إعلانات SSID لكل جهاز راديو",
    ],
    english:
        "Audit which SSIDs each radio actually advertises. Unneeded profiles can increase management airtime, especially on a busy cell; compare a reduced-list model and its service impact before recommending changes. A building-wide SSID count alone misses per-radio differences.",
    arabic:
        "راجع أسماء SSID التي يعلنها كل راديو فعلياً. قد تزيد الملفات غير اللازمة زمن رسائل الإدارة خصوصاً في الخلايا المزدحمة. قارن نموذجاً بقائمة أقصر وأثره على الخدمة. العدد الإجمالي للمبنى يخفي اختلاف الراديوهات.",
    sourceLabel: "Cisco Wireless High Client Density Design Guide",
  ),
  NetworkStudyEntry(
    id: "campus-sleep-multicast-delivery",
    title: "Check sleeping receiver delivery separately",
    titleAr: "اختبار وصول البث الجماعي إلى المستقبل النائم",
    aliases: [
      "check sleeping receiver delivery separately",
      "اختبار وصول البث الجماعي إلى المستقبل النائم",
      "DTIM sleeping wireless multicast",
      "تسليم البث الجماعي عند DTIM",
    ],
    english:
        "For a benign announcement stream, compare powered and power-saving client behavior. Buffering and delivery timing may affect when sleeping stations receive group traffic; verify the configured policy and actual receiver experience. A sender timestamp alone is not the delivery time.",
    arabic:
        "في بث إعلانات غير ضار قارن العملاء النشطين ومن يوفّرون الطاقة. قد يؤثر التخزين وتوقيت التسليم على وصول حركة المجموعة إلى الأجهزة النائمة. تحقّق من السياسة وتجربة المستقبل، فزمن الإرسال وحده لا يثبت زمن الوصول.",
    sourceLabel: "Cisco Catalyst 9800 Wireless Multicast Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "campus-local-multicast-egress",
    title: "Follow group traffic at the actual switching point",
    titleAr: "تتبّع حركة المجموعة عند نقطة التحويل الفعلية",
    aliases: [
      "follow group traffic at the actual switching point",
      "تتبّع حركة المجموعة عند نقطة التحويل الفعلية",
      "FlexConnect local multicast forwarding",
      "تمرير بث جماعي محلي في FlexConnect",
    ],
    english:
        "For a classroom stream, track sender, intended group and joining receiver on the actual WLAN data path. Centrally switched and locally switched WLANs observe different links; a controller counter need not represent local forwarding. Document unknown checks rather than concluding the stream died.",
    arabic:
        "في بث صفي تتبّع المرسل والمجموعة والمستقبل المنضم على مسار بيانات WLAN الفعلي. تختلف نقاط القياس بين التحويل المركزي والمحلي، ولا يمثّل عدّاد المتحكّم التمرير المحلي بالضرورة. اذكر الفحوص المجهولة بدلاً من إعلان انقطاع البث.",
    sourceLabel: "Cisco Catalyst 9800 Wireless Multicast Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "campus-group-to-unicast",
    title: "Estimate tradeoffs when a stream is replicated per receiver",
    titleAr: "تقدير كلفة نسخ البث لكل مستقبل",
    aliases: [
      "estimate tradeoffs when a stream is replicated per receiver",
      "تقدير كلفة نسخ البث لكل مستقبل",
      "wireless multicast to unicast airtime estimate",
      "تقدير تحويل البث الجماعي إلى إرسال فردي",
    ],
    english:
        "Replication for individual receivers can improve delivery behavior but adds transmissions as listeners grow. Compare a small listening group with the expected busy class before choosing. Treat each WLAN product's implementation and measured airtime separately.",
    arabic:
        "قد يحسن نسخ البيانات لكل مستقبل سلوك التسليم لكنه يزيد الإرسال مع عدد المستمعين. قارن مجموعة صغيرة بحصة مزدحمة متوقعة قبل الاختيار. قيّم تنفيذ كل منتج والزمن المقاس على القناة بشكل مستقل.",
    sourceLabel: "Cisco Catalyst 9800 Wireless Multicast Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "campus-discovery-vs-data",
    title: "Device discovery does not prove playback delivery",
    titleAr: "اكتشاف الجهاز لا يثبت نجاح تشغيل البث",
    aliases: [
      "device discovery does not prove playback delivery",
      "اكتشاف الجهاز لا يثبت نجاح تشغيل البث",
      "mDNS display discovery versus media path",
      "فرق اكتشاف الشاشة ومسار الوسائط",
    ],
    english:
        "In a benign display-sharing exercise, distinguish discovery, session negotiation and the media path. A screen appearing in the receiver list proves discovery only. Record the stage where failure begins instead of assuming all traffic uses the discovery mechanism.",
    arabic:
        "في تمرين مشاركة شاشة غير ضار افصل الاكتشاف والتفاوض ومسار الوسائط. ظهور الشاشة في القائمة يثبت الاكتشاف فقط. سجّل المرحلة التي يبدأ فيها الفشل بدلاً من افتراض أن كل الحركة تمر بآلية الاكتشاف.",
    sourceLabel: "Cisco Catalyst 9800 Wireless Multicast Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "campus-bilingual-rf-checklist",
    title: "A wireless notebook should be readable without color",
    titleAr: "ملاحظات المسح اللاسلكي يجب أن تُفهم بلا ألوان",
    aliases: [
      "a wireless notebook should be readable without color",
      "ملاحظات المسح اللاسلكي يجب أن تُفهم بلا ألوان",
      "accessible RF plan labels",
      "تسميات ميسّرة لخطة لاسلكية",
    ],
    english:
        "Use AP and room IDs, explicit band labels, measured numbers, and dashed or solid patterns alongside colors. Supply a matching text table. Keep device IDs, BSSIDs and CIDRs left-to-right when embedded in Arabic sentences.",
    arabic:
        "استخدم معرّفات الغرف ونقاط الوصول وتسميات النطاق والأرقام المقاسة وخطوطاً متصلة أو متقطعة إلى جانب الألوان. أرفق جدولاً نصياً مطابقاً. أبقِ المعرفات وBSSID وعناوين CIDR من اليسار إلى اليمين داخل الجملة العربية.",
    sourceLabel:
        "W3C WAI WCAG 2.2: Use of Color, Non-text Contrast and complex image alternatives",
  ),
  NetworkStudyEntry(
    id: "campus-survey-screen-reader",
    title: "Summarize a heatmap as decisions in text",
    titleAr: "تلخيص خريطة الإشارة كقرارات نصية",
    aliases: [
      "summarize a heatmap as decisions in text",
      "تلخيص خريطة الإشارة كقرارات نصية",
      "screen reader wireless heatmap alternative",
      "وصف نصي لخريطة حرارة لاسلكية",
    ],
    english:
        "State the floor, reference device, date, scope, threshold, exception locations and next check. A label saying only 'Wi-Fi heatmap' does not carry the findings. Put the text adjacent to the image and retain meaningful units.",
    arabic:
        "اذكر الطابق والجهاز المرجعي والتاريخ والنطاق والعتبة والأماكن المستثناة والفحص التالي. عبارة خريطة Wi-Fi وحدها لا تنقل النتائج. ضع النص بجانب الصورة وأبقِ الوحدات واضحة.",
    sourceLabel:
        "W3C WAI WCAG 2.2: Use of Color, Non-text Contrast and complex image alternatives",
  ),
  NetworkStudyEntry(
    id: "campus-campus-handoff-notes",
    title: "Use an accessible wireless acceptance handoff",
    titleAr: "تسليم نتائج اعتماد الشبكة اللاسلكية بصيغة ميسّرة",
    aliases: [
      "use an accessible wireless acceptance handoff",
      "تسليم نتائج اعتماد الشبكة اللاسلكية بصيغة ميسّرة",
      "accessible wireless acceptance evidence",
      "إثبات اعتماد لاسلكي ميسّر",
    ],
    english:
        "List pass, fail and not measured as written states for each room and scenario. Include a stable location identifier and note the evidence type. A green road through a diagram is not enough for someone reviewing a text export or using a screen reader.",
    arabic:
        "اكتب ناجح أو فاشل أو غير مقاس لكل غرفة وحالة. أضف معرف مكان ثابتاً ونوع الدليل. المسار الأخضر في رسم لا يكفي لمن يراجع نسخة نصية أو يستخدم قارئ شاشة.",
    sourceLabel:
        "W3C WAI WCAG 2.2: Use of Color, Non-text Contrast and complex image alternatives",
  ),
];
