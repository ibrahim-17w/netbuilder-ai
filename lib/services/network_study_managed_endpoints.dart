import 'network_study_entry.dart';

/// Managed endpoint moves and classroom LAN evidence.
const List<NetworkStudyEntry> networkStudyManagedEndpoints = [
  NetworkStudyEntry(
    id: "managed-endpoint-rename",
    title: "Endpoint adapter label changes after docking",
    titleAr: "يتغير اسم محول الشبكة بعد توصيل قاعدة الإرساء",
    aliases: [
      "Endpoint adapter label changes after docking in a managed LAN",
      "يتغير اسم محول الشبكة بعد توصيل قاعدة الإرساء في شبكة محلية مدارة",
    ],
    english:
        "Record the endpoint adapter identifier as well as the display name. An inventory screenshot from the built-in wireless interface does not establish what the docking station's Ethernet interface negotiated.",
    arabic:
        "سجّل معرّف محول الطرف إضافة إلى اسمه الظاهر. لقطة جرد من واجهة اللاسلكي المدمجة لا تثبت نتيجة تفاوض واجهة إيثرنت في قاعدة الإرساء.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-separate-lease",
    title: "One laptop can have independent interface leases",
    titleAr: "قد يملك الحاسوب عقدي DHCP مستقلين",
    aliases: [
      "One laptop can have independent interface leases in a managed LAN",
      "قد يملك الحاسوب عقدي DHCP مستقلين في شبكة محلية مدارة",
    ],
    english:
        "A host with Ethernet and Wi-Fi can obtain network parameters on each interface separately. Tie an address or gateway claim to the exact adapter, not just to the computer name.",
    arabic:
        "قد يتلقى جهاز فيه إيثرنت ولاسلكي إعدادات شبكة مستقلة لكل واجهة. اربط الادعاء حول العنوان أو البوابة بالمحول المعين، لا باسم الحاسوب وحده.",
    sourceLabel: "RFC 2131 — Dynamic Host Configuration Protocol",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-renew-conflict",
    title: "Fresh DHCP lease rejected after address conflict",
    titleAr: "رفض عقد DHCP جديد عند تعارض العنوان",
    aliases: [
      "Fresh DHCP lease rejected after address conflict in a managed LAN",
      "رفض عقد DHCP جديد عند تعارض العنوان في شبكة محلية مدارة",
    ],
    english:
        "An offered address can be declined if the client detects it is already in use. Correlate the decline and conflict event before blaming an empty or unreachable pool.",
    arabic:
        "قد يرفض العميل عنوانًا معروضًا إذا اكتشف أنه قيد الاستخدام. طابق الرفض وحدث التعارض قبل إلقاء اللوم على حوض فارغ أو غير قابل للوصول.",
    sourceLabel: "RFC 5227 — IPv4 Address Conflict Detection",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-lease-identifier",
    title: "DHCP reservation attached to client identifier",
    titleAr: "حجز DHCP مرتبط بمعرّف العميل",
    aliases: [
      "DHCP reservation attached to client identifier in a managed LAN",
      "Why does a DHCP lease survive an Ethernet dock change only when the DHCP client identifier stays the same",
      "كيف أعرف إذا كان منفذ المحول للجهاز أو قاعدة التوصيل هو الذي حدّد عنوان العميل في DHCP",
      "حجز DHCP مرتبط بمعرّف العميل في شبكة محلية مدارة",
    ],
    english:
        "A client can present an explicit DHCP client identifier; a reservation keyed to a previous interface or identifier might not follow a new docking adapter. Check the identifier actually seen by the server.",
    arabic:
        "يمكن للعميل تقديم معرّف DHCP صريح. قد لا ينتقل حجز مرتبط بواجهة أو بمعرّف قديم إلى محول إرساء جديد. تحقق من المعرّف الذي رآه الخادم فعليًا.",
    sourceLabel: "RFC 2131 — Dynamic Host Configuration Protocol",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-renew-pool",
    title: "Lease renewal does not prove other ports reach DHCP",
    titleAr: "تجديد العقد لا يثبت وصول منافذ أخرى إلى DHCP",
    aliases: [
      "Lease renewal does not prove other ports reach DHCP in a managed LAN",
      "تجديد العقد لا يثبت وصول منافذ أخرى إلى DHCP في شبكة محلية مدارة",
    ],
    english:
        "A bound client often renews with its known server; an unconfigured client starts discovery differently. Document the phase observed rather than treating a successful renewal as a test of initial addressing everywhere.",
    arabic:
        "غالبًا يجدّد العميل المرتبط لدى خادمه المعروف؛ أما العميل غير المهيأ فيبدأ الاكتشاف بطريقة أخرى. وثّق المرحلة المرصودة ولا تعتبر نجاح التجديد اختبارًا للعنونة الأولى بكل المنافذ.",
    sourceLabel: "RFC 2131 — Dynamic Host Configuration Protocol",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-lease-family",
    title: "Retain separate leases in a two-adapter worksheet",
    titleAr: "افصل عقود المحولين في ورقة المختبر",
    aliases: [
      "Retain separate leases in a two-adapter worksheet in a managed LAN",
      "افصل عقود المحولين في ورقة المختبر في شبكة محلية مدارة",
    ],
    english:
        "Use one worksheet row per adapter with observed address, DHCP client identity and interface name. Do not overwrite an old row merely because a second adapter shares the device label.",
    arabic:
        "استخدم صفًا لكل محول مع العنوان المرصود وهوية عميل DHCP واسم الواجهة. لا تستبدل صفًا قديمًا لمجرد أن محولًا آخر يحمل اسم الجهاز نفسه.",
    sourceLabel: "RFC 2131 — Dynamic Host Configuration Protocol",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-conflict-hardware",
    title: "Duplicate IPv4 after switching docking stations",
    titleAr: "عنوان IPv4 مكرر بعد تبديل قاعدة الإرساء",
    aliases: [
      "Duplicate IPv4 after switching docking stations in a managed LAN",
      "عنوان IPv4 مكرر بعد تبديل قاعدة الإرساء في شبكة محلية مدارة",
    ],
    english:
        "Compare the recorded active adapter, subnet and address-conflict evidence. Confirm whether there are two simultaneous owners before assuming a reservation is portable across adapters.",
    arabic:
        "قارن المحول النشط المسجل والشبكة الفرعية ودليل تعارض العنوان. تحقق من وجود مالكين متزامنين قبل افتراض إمكان نقل الحجز بين المحولات.",
    sourceLabel: "RFC 5227 — IPv4 Address Conflict Detection",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-arp-probe",
    title: "An address probe is not normal application traffic",
    titleAr: "استعلام فحص العنوان ليس حركة تطبيق عادية",
    aliases: [
      "An address probe is not normal application traffic in a managed LAN",
      "استعلام فحص العنوان ليس حركة تطبيق عادية في شبكة محلية مدارة",
    ],
    english:
        "An ARP probe can query a candidate IPv4 address before the host starts using it. Read it as address-conflict detection rather than as proof an application already sent traffic from that address.",
    arabic:
        "قد يفحص طلب ARP عنوان IPv4 مرشحًا قبل أن يبدأ المضيف استخدامه. اعتبره فحص تعارض، لا إثباتًا أن تطبيقًا أرسل حركة من هذا العنوان بالفعل.",
    sourceLabel: "RFC 5227 — IPv4 Address Conflict Detection",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-ipv4ll",
    title: "Link-local address after docking is not a successful campus lease",
    titleAr: "العنوان المحلي بعد الإرساء ليس عقدًا ناجحًا لشبكة الحرم",
    aliases: [
      "Link-local address after docking is not a successful campus lease in a managed LAN",
      "العنوان المحلي بعد الإرساء ليس عقدًا ناجحًا لشبكة الحرم في شبكة محلية مدارة",
    ],
    english:
        "An IPv4 link-local address can support same-link communication but not routing to other links. Record it separately from a managed subnet address received successfully through DHCP.",
    arabic:
        "قد يدعم عنوان IPv4 المحلي للوصلة اتصالًا على الوصلة نفسها دون التوجيه إلى وصلات أخرى. وثّقه منفصلًا عن عنوان شبكة مُدارة استلمه الجهاز بنجاح عبر DHCP.",
    sourceLabel:
        "RFC 3927 — Dynamic Configuration of IPv4 Link-Local Addresses",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-client-parameter",
    title: "Address acquired without the expected router option",
    titleAr: "عنوان مستلم دون خيار البوابة المتوقع",
    aliases: [
      "Address acquired without the expected router option in a managed LAN",
      "عنوان مستلم دون خيار البوابة المتوقع في شبكة محلية مدارة",
    ],
    english:
        "A lease can bind successfully even when expected parameters differ. Record the received router and DNS options separately from the address and compare those fields with the intended endpoint role.",
    arabic:
        "قد ينجح ربط عقد رغم اختلاف المعاملات المنتظرة. سجّل خياري الموجه وDNS المستلمين منفصلين عن العنوان وقارنهما بالدور المقصود للجهاز.",
    sourceLabel: "RFC 2131 — Dynamic Host Configuration Protocol",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-client-renew-dns",
    title: "Old network parameters after moving a patch cable",
    titleAr: "إعدادات شبكة قديمة بعد نقل كابل التوصيل",
    aliases: [
      "Old network parameters after moving a patch cable in a managed LAN",
      "إعدادات شبكة قديمة بعد نقل كابل التوصيل في شبكة محلية مدارة",
    ],
    english:
        "After moving to a new managed segment, distinguish cached address state from a new accepted DHCP exchange. Link-up alone does not refresh the evidence for every configuration parameter.",
    arabic:
        "بعد النقل إلى مقطع مُدار جديد ميّز بين حالة العنوان المحفوظة وتبادل DHCP جديد مقبول. ارتفاع الوصلة لا يجدّد دليل كل معامل إعداد وحده.",
    sourceLabel: "RFC 2131 — Dynamic Host Configuration Protocol",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-no-lease-static",
    title: "Static endpoint missing from DHCP reports",
    titleAr: "طرف ثابت لا يظهر في تقارير DHCP",
    aliases: [
      "Static endpoint missing from DHCP reports in a managed LAN",
      "طرف ثابت لا يظهر في تقارير DHCP في شبكة محلية مدارة",
    ],
    english:
        "A manually configured equipment interface can be reachable without a DHCP lease. Treat the lease roster as one evidence source, not as the final authority for physical endpoint presence.",
    arabic:
        "قد يمكن الوصول إلى واجهة معدّة يدويًا دون عقد DHCP. اعتبر قائمة العقود مصدر دليل واحدًا لا مرجعًا نهائيًا لوجود الطرف المادي.",
    sourceLabel: "RFC 2131 — Dynamic Host Configuration Protocol",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-lifetime",
    title: "Interface alias stays useful after index change",
    titleAr: "يبقى الوصف الإداري مفيدًا بعد تغير فهرس الواجهة",
    aliases: [
      "Interface alias stays useful after index change in a managed LAN",
      "يبقى الوصف الإداري مفيدًا بعد تغير فهرس الواجهة في شبكة محلية مدارة",
    ],
    english:
        "Where supported, keep the persistent administrative alias separate from a numeric interface index. Use both to reconcile old logs instead of treating the index as a permanent asset ID.",
    arabic:
        "حيث يتوفر الدعم، افصل الوصف الإداري الدائم عن فهرس الواجهة الرقمي. استخدم الاثنين لمطابقة السجلات القديمة بدل اعتبار الفهرس معرّف أصل ثابتًا.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-alias-rename",
    title: "Port relabeling is not a physical move",
    titleAr: "إعادة تسمية المنفذ ليست نقلًا ماديًا",
    aliases: [
      "Port relabeling is not a physical move in a managed LAN",
      "إعادة تسمية المنفذ ليست نقلًا ماديًا في شبكة محلية مدارة",
    ],
    english:
        "When the label changes, compare device identity and actual port attachment before recording a cable move. Preserve the original and updated labels with the change time.",
    arabic:
        "عند تغير الملصق قارن هوية الجهاز ونقطة اتصال المنفذ الفعلية قبل تسجيل نقل الكابل. احتفظ بالاسمين القديم والجديد مع وقت التغيير.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-admin-up",
    title: "Enabled but no lower-layer path",
    titleAr: "الواجهة مفعلة دون مسار طبقة أدنى",
    aliases: [
      "Enabled but no lower-layer path in a managed LAN",
      "الواجهة مفعلة دون مسار طبقة أدنى في شبكة محلية مدارة",
    ],
    english:
        "Administrative up expresses the desired state. An interface can still report lowerLayerDown when an underlying interface is unavailable, so identify the lower interface before escalating.",
    arabic:
        "تعبر حالة التفعيل الإداري عن الوضع المرغوب. قد تشير الواجهة إلى تعطل طبقة أدنى حين تغيب واجهة تعتمد عليها، لذلك حدّد الواجهة الأساسية قبل التصعيد.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-dormant",
    title: "Dormant is different from unplugged",
    titleAr: "حالة الانتظار تختلف عن فصل الكابل",
    aliases: [
      "Dormant is different from unplugged in a managed LAN",
      "حالة الانتظار تختلف عن فصل الكابل في شبكة محلية مدارة",
    ],
    english:
        "An interface whose operational state is dormant may be awaiting an external event rather than lacking a cable. Check the expected state machine on its platform before classifying it.",
    arabic:
        "قد تنتظر الواجهة في حالة السكون حدثًا خارجيًا بدل غياب الكابل. تحقق من حالات التشغيل المتوقعة للمنصة قبل تصنيفها.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-lastchange",
    title: "Interface last-change timer is tied to device uptime",
    titleAr: "آخر تغير للواجهة مرتبط بمدة تشغيل الجهاز",
    aliases: [
      "Interface last-change timer is tied to device uptime in a managed LAN",
      "آخر تغير للواجهة مرتبط بمدة تشغيل الجهاز في شبكة محلية مدارة",
    ],
    english:
        "An ifLastChange value is relative to system uptime, not a wall-clock date. Use the device's uptime and capture timestamp to place the event on a change timeline.",
    arabic:
        "تعتمد قيمة آخر تغير للواجهة على زمن تشغيل النظام وليست تاريخًا تقويميًا. استخدم مدة تشغيل الجهاز ووقت الالتقاط لوضع الحدث على محور التغيير.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-lastchange-zero",
    title: "Zero last-change value can predate management startup",
    titleAr: "قد يسبق آخر تغير صفري بدء نظام الإدارة",
    aliases: [
      "Zero last-change value can predate management startup in a managed LAN",
      "قد يسبق آخر تغير صفري بدء نظام الإدارة في شبكة محلية مدارة",
    ],
    english:
        "An unchanged ifLastChange reading of zero can mean the current state began before the local network-management subsystem initialized. It does not prove the interface never changed in its lifetime.",
    arabic:
        "قد تعني قراءة صفر لآخر تغير أن الحالة الحالية بدأت قبل تهيئة نظام إدارة الشبكة المحلي. لا تثبت أن الواجهة لم تتغير قط طوال عمرها.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-status-epoch",
    title: "Ignore misleading before-after counters across a reboot",
    titleAr: "لا تقارن العدادات قبل إعادة التشغيل وبعدها مباشرة",
    aliases: [
      "Ignore misleading before-after counters across a reboot in a managed LAN",
      "لا تقارن العدادات قبل إعادة التشغيل وبعدها مباشرة في شبكة محلية مدارة",
    ],
    english:
        "If a network device restarted during endpoint moves, its counter context may have changed. Keep the earlier window separate and establish an independent new baseline before claiming fewer errors.",
    arabic:
        "إذا أعيد تشغيل جهاز الشبكة أثناء نقل الأطراف فقد يتغير سياق العدادات. احتفظ بالنافذة السابقة منفصلة وأنشئ خط أساس جديدًا قبل ادعاء انخفاض الأخطاء.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-stack-position",
    title: "Replaced switch member and reused interface number",
    titleAr: "استبدال عضو في رصة المحولات مع إعادة استخدام اسم المنفذ",
    aliases: [
      "Replaced switch member and reused interface number in a managed LAN",
      "استبدال عضو في رصة المحولات مع إعادة استخدام اسم المنفذ في شبكة محلية مدارة",
    ],
    english:
        "Compare the timestamped chassis or member inventory with the interface record. A matching port number after replacement can refer to a new physical endpoint.",
    arabic:
        "قارن جرد الهيكل أو عضو الرصة المؤرخ بسجل الواجهة. قد يشير رقم منفذ مطابق بعد الاستبدال إلى نقطة مادية جديدة.",
    sourceLabel: "RFC 6933 — Entity MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-phone-tlv",
    title: "An LLDP-MED policy TLV is not proof a phone applied it",
    titleAr: "إعلان سياسة LLDP-MED لا يثبت تطبيق الهاتف",
    aliases: [
      "An LLDP-MED policy TLV is not proof a phone applied it in a managed LAN",
      "إعلان سياسة LLDP-MED لا يثبت تطبيق الهاتف في شبكة محلية مدارة",
    ],
    english:
        "Keep the switch advertisement and the phone's applied voice settings as different observations. Matching the advertised policy alone does not show the endpoint accepted it or tagged traffic accordingly.",
    arabic:
        "افصل بين إعلان المحوّل وإعدادات الصوت التي طبقها الهاتف. تطابق الإعلان وحده لا يثبت قبول الجهاز للسياسة أو وسم الحركة وفقًا لها.",
    sourceLabel: "Cisco — LLDP-MED Network Policy and Port Settings",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-med-class",
    title: "LLDP-MED advertised priority versus observed classification",
    titleAr: "أولوية LLDP-MED المعلنة مقابل التصنيف المرصود",
    aliases: [
      "LLDP-MED advertised priority versus observed classification in a managed LAN",
      "أولوية LLDP-MED المعلنة مقابل التصنيف المرصود في شبكة محلية مدارة",
    ],
    english:
        "The advertised application policy can carry VLAN and priority information. To explain a classroom result, identify both the advertised values and the observed traffic classification separately.",
    arabic:
        "يمكن أن تحمل سياسة التطبيق المعلنة معلومات عن الشبكة الافتراضية والأولوية. لتفسير نتيجة مختبرية حدّد القيم المعلنة وتصنيف الحركة المرصود كلًا على حدة.",
    sourceLabel: "Cisco — LLDP-MED Network Policy and Port Settings",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-med-app",
    title: "LLDP-MED policy is scoped to an application type",
    titleAr: "سياسة LLDP-MED تخص نوع تطبيق محدد",
    aliases: [
      "LLDP-MED policy is scoped to an application type in a managed LAN",
      "سياسة LLDP-MED تخص نوع تطبيق محدد في شبكة محلية مدارة",
    ],
    english:
        "A real-time network policy can distinguish application types such as voice or video. Do not infer the settings of another endpoint application from a single voice-policy advertisement.",
    arabic:
        "قد تميّز سياسة الشبكة الفورية بين أنواع تطبيقات كالصوت والفيديو. لا تستنتج إعدادات تطبيق آخر في الجهاز من إعلان سياسة صوتية واحدة.",
    sourceLabel: "Cisco — LLDP-MED Network Policy and Port Settings",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-policy-port",
    title: "First verify which local port advertises the intended policy",
    titleAr: "تحقق أولًا من المنفذ المحلي الذي يعلن السياسة المطلوبة",
    aliases: [
      "First verify which local port advertises the intended policy in a managed LAN",
      "تحقق أولًا من المنفذ المحلي الذي يعلن السياسة المطلوبة في شبكة محلية مدارة",
    ],
    english:
        "For a moved lab phone, match the exact local switch port before comparing the expected and captured LLDP-MED policy. A policy configured on another port does not prove what the phone received.",
    arabic:
        "لهاتف مختبري منقول، طابق منفذ المحوّل المحلي بدقة قبل مقارنة سياسة LLDP-MED المتوقعة بالملتَقطة. ضبطها على منفذ آخر لا يثبت ما استلمه الهاتف.",
    sourceLabel: "Cisco — LLDP-MED Network Policy and Port Settings",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-lldp-peer",
    title: "Remote LLDP port label is not the local connection point",
    titleAr: "تسمية منفذ LLDP البعيد ليست موضع الاتصال المحلي",
    aliases: [
      "Remote LLDP port label is not the local connection point in a managed LAN",
      "تسمية منفذ LLDP البعيد ليست موضع الاتصال المحلي في شبكة محلية مدارة",
    ],
    english:
        "Record local interface separately from the neighbor's advertised port and system label. Reversing those fields can place a desktop endpoint on the wrong jack in a topology translation.",
    arabic:
        "سجّل الواجهة المحلية منفصلة عن منفذ الجار واسمه المعلنين. قلب الحقلين قد يضع الجهاز المكتبي على المأخذ الخطأ عند نقل المخطط.",
    sourceLabel: "Cisco — LLDP-MED Network Policy and Port Settings",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-lldp-policy-no-peer",
    title: "Missing MED capability and an unapplied profile",
    titleAr: "غياب قدرة MED وملف سياسة غير مطبق",
    aliases: [
      "Missing MED capability and an unapplied profile in a managed LAN",
      "غياب قدرة MED وملف سياسة غير مطبق في شبكة محلية مدارة",
    ],
    english:
        "If base discovery is visible but MED-specific data is absent, verify the exact endpoint and switch feature support before labeling the policy defective. Do not invent media-policy behavior in a simulator that lacks it.",
    arabic:
        "إذا ظهر الاكتشاف الأساسي وغابت بيانات MED فتأكد من دعم الجهاز والمحوّل قبل وصف السياسة بالمعطلة. لا تفترض سلوك سياسة الوسائط في محاكٍ لا ينفذها.",
    sourceLabel: "Cisco — LLDP-MED Network Policy and Port Settings",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-dns-option",
    title: "Selecting the address versus selecting the resolver",
    titleAr: "اختيار عنوان الجهاز مقابل اختيار محلّل الأسماء",
    aliases: [
      "Selecting the address versus selecting the resolver in a managed LAN",
      "اختيار عنوان الجهاز مقابل اختيار محلّل الأسماء في شبكة محلية مدارة",
    ],
    english:
        "A correct local address does not establish which DNS option was delivered or used. Match the adapter lease to the expected resolver and keep the observed application lookup separate.",
    arabic:
        "العنوان المحلي الصحيح لا يثبت أي خيار DNS تسلّمه الجهاز أو استخدمه. طابق عقد المحول مع المحلل المتوقع وافصل عنه استعلام التطبيق المرصود.",
    sourceLabel: "RFC 2131 — Dynamic Host Configuration Protocol",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-dns-suffix",
    title: "Short-name failure after moving a managed endpoint",
    titleAr: "فشل الاسم المختصر بعد نقل جهاز مُدار",
    aliases: [
      "Short-name failure after moving a managed endpoint in a managed LAN",
      "فشل الاسم المختصر بعد نقل جهاز مُدار في شبكة محلية مدارة",
    ],
    english:
        "Compare an explicit fully qualified name with the short-name behavior. The network can route correctly while the new interface lacks the expected DHCP domain-search list.",
    arabic:
        "قارن الاسم المؤهل بالكامل بسلوك الاسم المختصر. قد يعمل التوجيه فيما تفتقد الواجهة الجديدة قائمة نطاقات البحث المتوقعة عبر DHCP.",
    sourceLabel: "RFC 3397 — DHCP Domain Search Option",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-relay-id",
    title: "Relay circuit context versus endpoint identity",
    titleAr: "سياق دائرة الترحيل مقابل هوية الطرف",
    aliases: [
      "Relay circuit context versus endpoint identity in a managed LAN",
      "سياق دائرة الترحيل مقابل هوية الطرف في شبكة محلية مدارة",
    ],
    english:
        "A DHCP relay can attach circuit information to identify where a request entered. Keep that network-side context separate from the DHCP client's own identity when tracing a labeled jack move.",
    arabic:
        "قد يضيف مرحّل DHCP معلومات الدائرة لتحديد مكان دخول الطلب. افصل سياق الشبكة هذا عن هوية العميل نفسه عند تتبع نقل مأخذ موسوم.",
    sourceLabel: "RFC 3046 — DHCP Relay Agent Information Option",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-relay-reply",
    title: "Relay information echoed in DHCP reply",
    titleAr: "إعادة معلومات المرحّل في رد DHCP",
    aliases: [
      "Relay information echoed in DHCP reply in a managed LAN",
      "إعادة معلومات المرحّل في رد DHCP في شبكة محلية مدارة",
    ],
    english:
        "For an isolated relay scenario, compare the request and corresponding server reply at their respective observation points. A client-visible reply without relay-only information does not prove the path never used a relay.",
    arabic:
        "في سيناريو ترحيل معزول قارن الطلب ورد الخادم المطابق عند نقطتي الرصد. غياب بيانات خاصة بالمرحل من الرد المرئي للعميل لا يثبت أن المسار لم يستخدم مرحلًا.",
    sourceLabel: "RFC 3046 — DHCP Relay Agent Information Option",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-migration-clock",
    title: "Correlate port movement and lease evidence without guessing",
    titleAr: "مطابقة حركة المنفذ مع دليل العقد دون تخمين",
    aliases: [
      "Correlate port movement and lease evidence without guessing in a managed LAN",
      "مطابقة حركة المنفذ مع دليل العقد دون تخمين في شبكة محلية مدارة",
    ],
    english:
        "Record when the old port last reported link, when the new attachment appeared, and when the fresh binding was confirmed. Different clock sources should be labeled rather than merged into false precision.",
    arabic:
        "سجّل وقت آخر إشارة وصلة على المنفذ القديم وظهور الاتصال الجديد وتأكيد الربط الجديد. علّم مصادر الوقت المختلفة بدل دمجها بدقة زائفة.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-ethernet-ip-printer",
    title: "Wired printer linked but classified on wrong subnet",
    titleAr: "طابعة سلكية متصلة لكنها في شبكة فرعية خاطئة",
    aliases: [
      "Wired printer linked but classified on wrong subnet in a managed LAN",
      "طابعة سلكية متصلة لكنها في شبكة فرعية خاطئة في شبكة محلية مدارة",
    ],
    english:
        "Use an isolated printer surrogate to compare physical carrier, observed address and expected gateway from the port's intended role. Link-up is an early observation, not acceptance of the service.",
    arabic:
        "استخدم بديل طابعة معزولًا لمقارنة إشارة الوصلة والعنوان المرصود والبوابة المنتظرة لدور المنفذ. نشاط الوصلة ملاحظة أولية لا قبول للخدمة.",
    sourceLabel: "RFC 2131 — Dynamic Host Configuration Protocol",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-switch-port-move-proof",
    title: "Verify both ends after a classroom patch move",
    titleAr: "تحقق من الطرفين بعد تغيير توصيل مختبري",
    aliases: [
      "Verify both ends after a classroom patch move in a managed LAN",
      "تحقق من الطرفين بعد تغيير توصيل مختبري في شبكة محلية مدارة",
    ],
    english:
        "A switch record can identify its local interface and an endpoint record can identify its assigned address. Correlate them to the same controlled move before closing the worksheet row.",
    arabic:
        "يمكن لسجل المحوّل تحديد واجهته المحلية ولسجل الجهاز تحديد عنوانه. اربطهما بعملية النقل المختبرية نفسها قبل اعتماد صف ورقة العمل.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-stale-address",
    title: "Old address appears alongside the new link state",
    titleAr: "ظهور العنوان القديم مع حالة الوصلة الجديدة",
    aliases: [
      "Old address appears alongside the new link state in a managed LAN",
      "ظهور العنوان القديم مع حالة الوصلة الجديدة في شبكة محلية مدارة",
    ],
    english:
        "Record whether the address evidence was collected before or after the link changed. A stale display and a new switch event are not contemporaneous evidence of successful addressing.",
    arabic:
        "سجّل هل جُمع دليل العنوان قبل تغير الوصلة أم بعده. شاشة قديمة وحدث حديث في المحوّل ليسا دليلين متزامنين على نجاح العنونة.",
    sourceLabel: "RFC 2863 — The Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "managed-endpoint-two-defaults",
    title: "Two learned gateways are not two used forwarding paths",
    titleAr: "تعلم بوابتين لا يعني استخدام مساري تمرير",
    aliases: [
      "Two learned gateways are not two used forwarding paths in a managed LAN",
      "تعلم بوابتين لا يعني استخدام مساري تمرير في شبكة محلية مدارة",
    ],
    english:
        "A host with two managed interfaces may receive a default gateway on each. Record the route selected for one named destination; the list of received gateways alone does not identify the actual egress.",
    arabic:
        "قد يستلم مضيف بواجهتين مُدارتين بوابة افتراضية عند كل منهما. سجّل المسار المختار لوجهة محددة؛ لا تعرّف قائمة البوابات المستلمة واجهة الخروج الفعلية وحدها.",
    sourceLabel: "RFC 2131 — Dynamic Host Configuration Protocol",
  ),
];
