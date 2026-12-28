import 'network_study_entry.dart';

const networkStudyWireless = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "rf-bands",
    title: "Wi-Fi radio bands",
    titleAr: "نطاقات الواي فاي",
    aliases: [
      "wifi bands",
      "2.4 ghz vs 5 ghz",
      "2.4 ghz vs 6 ghz",
      "واي فاي 2.4 و 5",
    ],
    english:
        "2.4 GHz usually reaches farther through walls, but has fewer non-overlapping channels. 5 and 6 GHz offer more channel choices where permitted, but may need denser coverage. The client and access point both need to support the band, and channel availability depends on the region.",
    arabic:
        "نطاق 2.4 غيغاهرتز يصل عادةً أبعد عبر الجدران لكن قنواته غير المتداخلة أقل. يوفر نطاقا 5 و6 قنوات أكثر حيث يسمح التنظيم المحلي، وقد تحتاج التغطية فيهما إلى نقاط وصول أقرب. يجب أن يدعم الجهاز ونقطة الوصول النطاق.",
    sourceLabel:
        'Cisco Wireless RF Reference Guide and deployment documentation',
  ),
  NetworkStudyEntry(
    id: "rf-width",
    title: "Wi-Fi channel width",
    titleAr: "عرض قناة الواي فاي",
    aliases: [
      "channel width",
      "20 mhz vs 80 mhz",
      "wider wifi channels",
      "عرض القناة اللاسلكية",
    ],
    english:
        "An 80 MHz channel can raise one link's peak speed when the band is clean and the client supports it, but bonding four 20 MHz channels leaves fewer channels to reuse. In a crowded deployment, 20 MHz can reduce interference and improve total usable capacity. Compare utilization, retries and actual throughput rather than assuming wider is always faster.",
    arabic:
        "قد ترفع قناة 80 MHz السرعة القصوى لوصلة واحدة عندما يكون النطاق نظيفاً ويدعمها الجهاز، لكنها تجمع أربع قنوات بعرض 20 MHz فتقل القنوات المتاحة لإعادة الاستخدام. في مكان مزدحم قد يقلل عرض 20 MHz التداخل ويحسّن السعة الإجمالية. قارن إشغال القنوات وإعادة الإرسال والسرعة الفعلية بدل افتراض أن الأوسع أفضل دائماً.",
    sourceLabel:
        'https://www.cisco.com/c/en/us/products/collateral/wireless/access-points/enterprise-best-practices-ios-ipados-wp.html',
  ),
  NetworkStudyEntry(
    id: "rf-rssi-snr",
    title: "Signal strength versus noise",
    titleAr: "قوة الإشارة مقابل الضجيج",
    aliases: [
      "rssi and snr",
      "signal to noise ratio",
      "strong signal but slow wifi",
      "نسبة الإشارة إلى الضجيج",
      "قوة الإشارة والضجيج",
    ],
    english:
        "RSSI indicates received signal strength. SNR is signal level minus the noise floor in dB. At −62 dBm signal and −85 dBm noise, SNR is 23 dB. Good signal bars alone do not rule out interference or airtime congestion.",
    arabic:
        "يدل RSSI على قوة الإشارة المستقبلة. وتمثل SNR الفرق بين مستوى الإشارة وأرضية الضجيج بالديسيبل. إذا كانت الإشارة ‎−62 dBm والضجيج ‎−85 dBm فالفرق 23 dB. قوة الإشارة وحدها لا تستبعد التداخل أو ازدحام القناة.",
    sourceLabel:
        'Cisco Wireless RF Reference Guide and deployment documentation',
  ),
  NetworkStudyEntry(
    id: "rf-reuse",
    title: "Co-channel airtime",
    titleAr: "مشاركة زمن الإرسال على القناة",
    aliases: [
      "co channel interference",
      "same wifi channel",
      "airtime contention",
      "نفس قناة الواي فاي",
      "ازدحام زمن الإرسال",
    ],
    english:
        "Nearby Wi-Fi radios on the same channel share airtime when they can hear each other. More APs on that channel do not automatically add capacity. Plan channel reuse and power, compare busy-time and retries, and do not confuse adjacent-channel overlap with same-channel sharing.",
    arabic:
        "تتقاسم أجهزة الواي فاي القريبة التي تسمع بعضها زمن الإرسال على القناة نفسها. لا تزيد نقاط الوصول السعة تلقائياً إذا أضيفت على القناة ذاتها. خطط لإعادة استخدام القنوات وقدرة الإرسال وراقب الانشغال وإعادة الإرسال.",
    sourceLabel:
        'Cisco Wireless RF Reference Guide and deployment documentation',
  ),
  NetworkStudyEntry(
    id: "rf-roam",
    title: "Wi-Fi roaming between access points",
    titleAr: "تجوال الواي فاي بين نقاط الوصول",
    aliases: [
      "wifi roaming",
      "sticky client",
      "client not roaming",
      "تجوال الواي فاي",
      "لا ينتقل بين نقاط الوصول",
    ],
    english:
        "The client generally decides when to move to another access point. A shared SSID is not a promise of seamless roaming. Check overlap and consistent network/authentication settings, then test the actual phones or laptops along walking paths.",
    arabic:
        "يقرر جهاز المستخدم عادةً توقيت الانتقال إلى نقطة وصول أخرى. اشتراك النقاط في اسم الشبكة لا يضمن انتقالاً سلساً. افحص تداخل التغطية وتطابق إعدادات الشبكة والمصادقة ثم اختبر الأجهزة الفعلية أثناء التنقل.",
    sourceLabel:
        'Cisco Wireless RF Reference Guide and deployment documentation',
  ),
  NetworkStudyEntry(
    id: "rf-backhaul",
    title: "Mesh backhaul",
    titleAr: "وصلة الربط الخلفية في الشبكة المتداخلة",
    aliases: [
      "mesh backhaul",
      "wireless mesh hops",
      "ethernet backhaul",
      "ربط خلفي للشبكة المتداخلة",
    ],
    english:
        "A mesh node needs a path back to the distribution network. Wireless backhaul can share airtime with clients and other hops, so a strong local signal does not prove high end-to-end capacity. When possible compare a wired uplink and verify performance at the far node.",
    arabic:
        "تحتاج كل عقدة في الشبكة المتداخلة إلى وصلة تعيدها إلى شبكة التوزيع. قد يشارك الربط اللاسلكي الخلفي زمن الإرسال مع العملاء والعقد الأخرى، لذا لا تضمن الإشارة المحلية القوية معدل نقل مرتفعاً من النهاية إلى النهاية.",
    sourceLabel:
        'Cisco Wireless RF Reference Guide and deployment documentation',
  ),
  NetworkStudyEntry(
    id: "rf-capacity",
    title: "Wi-Fi coverage versus capacity",
    titleAr: "تغطية الواي فاي مقابل السعة",
    aliases: [
      "coverage vs capacity",
      "wifi coverage and capacity",
      "full signal slow wifi",
      "التغطية مقابل السعة",
      "تغطية الواي فاي وسعتها",
    ],
    english:
        "Coverage asks whether a usable signal reaches a place. Capacity asks how many active users and how much traffic the available airtime and wired uplinks can support. Test both in busy periods, not just an empty building.",
    arabic:
        "التغطية تعني وصول إشارة قابلة للاستخدام إلى المكان. أما السعة فتعني عدد المستخدمين النشطين وحجم الحركة الذي تحتمله القنوات والوصلات السلكية. اختبر الأمرين وقت الذروة لا في مبنى فارغ فقط.",
    sourceLabel:
        'Cisco Wireless RF Reference Guide and deployment documentation',
  ),
  NetworkStudyEntry(
    id: "rf-ssid",
    title: "SSID and BSSID",
    titleAr: "اسم الشبكة ومعرّف نقطة البث",
    aliases: [
      "ssid vs bssid",
      "ssid and bssid",
      "difference between ssid and bssid",
      "الفرق بين ssid و bssid",
    ],
    english:
        "The SSID is the Wi-Fi network name. The BSSID identifies a specific basic service set and normally appears as a MAC address. Several radios can advertise the same SSID with different BSSIDs; this is useful when interpreting roam and survey measurements.",
    arabic:
        "SSID هو اسم شبكة الواي فاي، أما BSSID فيعرّف مجموعة خدمة أساسية محددة ويظهر عادةً بصيغة عنوان MAC. يمكن لعدة نقاط أو واجهات بث الإعلان عن الاسم نفسه بمعرّفات BSSID مختلفة.",
    sourceLabel:
        'Cisco Wireless RF Reference Guide and deployment documentation',
  ),
  NetworkStudyEntry(
    id: "rf-survey",
    title: "Wireless site survey",
    titleAr: "مسح تغطية الشبكة اللاسلكية",
    aliases: [
      "wifi site survey",
      "wireless site survey",
      "survey access point placement",
      "مسح تغطية الواي فاي",
      "مسح مواقع نقاط الوصول",
    ],
    english:
        "Start with the floor plan and intended devices, then test signal, noise, channel use, and roaming where people actually work. Retest after moving APs or changing layout. A predictive heatmap is a starting point, not field evidence.",
    arabic:
        "ابدأ بمخطط المكان والأجهزة المتوقعة ثم قِس الإشارة والضجيج واستخدام القنوات والتجوال عند أماكن العمل الفعلية. أعد القياس بعد نقل نقاط الوصول أو تغيير تقسيم المكان. خريطة التغطية التقديرية ليست قياساً ميدانياً.",
    sourceLabel:
        'Cisco Wireless RF Reference Guide and deployment documentation',
  ),
  NetworkStudyEntry(
    id: "rf-ofdma",
    title: "Wi-Fi OFDMA",
    titleAr: "تقسيم القناة باستخدام OFDMA",
    aliases: [
      "wifi ofdma",
      "ofdma wifi 6",
      "ofdma resource units",
      "تقسيم قناة ofdma",
    ],
    english:
        "OFDMA allows a compatible AP to schedule different groups of subcarriers for different devices within a transmission opportunity, useful for multiple small flows. It is not a guarantee of faster downloads; client support, signal and channel contention still matter.",
    arabic:
        "تتيح OFDMA لنقطة وصول متوافقة جدولة مجموعات مختلفة من الحوامل الفرعية لأجهزة متعددة ضمن فرصة إرسال واحدة. يفيد ذلك للحركات الصغيرة المتعددة لكنه لا يضمن تنزيلات أسرع؛ يدعم الأداء أيضاً توافق الأجهزة وجودة الإشارة ومدى الازدحام.",
    sourceLabel:
        'Cisco Wireless RF Reference Guide and deployment documentation',
  ),
];
