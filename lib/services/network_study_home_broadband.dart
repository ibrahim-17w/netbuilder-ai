import 'network_study_entry.dart';

const networkStudyHomeBroadband = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "home-bb-ap-ownership",
    title: "Choose one primary router before extending Wi-Fi",
    titleAr: "اختر موجهاً رئيسياً واحداً قبل توسيع Wi-Fi",
    aliases: [
      "choose one primary router before extending wi-fi",
      "home AP mode gateway ownership",
      "اختر موجهاً رئيسياً واحداً قبل توسيع Wi-Fi",
    ],
    english:
        "Decide which device owns routing, DHCP and guest policy before selecting AP mode on the extender. Write those responsibilities on the diagram instead of relying on what the box is called.",
    arabic:
        "حدّد الجهاز المسؤول عن التوجيه وDHCP وسياسة الضيوف قبل اختيار وضع نقطة الوصول في الموسّع. اكتب المسؤوليات على الرسم ولا تعتمد على اسم الجهاز.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-bridge-vs-ap",
    title: "ISP bridge mode and downstream AP mode are different decisions",
    titleAr: "جسر جهاز المزود ووضع نقطة الوصول قراران مختلفان",
    aliases: [
      "isp bridge mode and downstream ap mode are different decisions",
      "ISP bridge versus mesh AP mode",
      "جسر جهاز المزود ووضع نقطة الوصول قراران مختلفان",
    ],
    english:
        "Bridging a supported ISP combination unit usually moves the edge-routing job downstream. Putting the downstream system in AP mode leaves that job upstream. Choose the arrangement whose active router can own your required features.",
    arabic:
        "عادةً ينقل وضع الجسر في جهاز المزود المدعوم وظيفة التوجيه إلى الجهاز التالي. أما وضع نقطة الوصول في النظام التالي فيبقي المهمة لدى الجهاز الأول. اختر الترتيب الذي يستطيع موجّهه الفعلي توفير الميزات المطلوبة.",
    sourceLabel:
        "Google Home and Nest official Bridge Mode and Double NAT guidance",
  ),
  NetworkStudyEntry(
    id: "home-bb-ap-no-gateway",
    title: "Wi-Fi association works but the AP-mode client has no gateway",
    titleAr: "يتصل العميل لاسلكياً في وضع نقطة الوصول دون بوابة",
    aliases: [
      "wi-fi association works but the ap-mode client has no gateway",
      "AP mode DHCP missing default gateway",
      "يتصل العميل لاسلكياً في وضع نقطة الوصول دون بوابة",
    ],
    english:
        "Check whether the intended upstream router offered a usable lease on the AP's wired path. Association to the SSID is independent of obtaining address, gateway and DNS settings.",
    arabic:
        "افحص هل قدم الموجّه الأمامي عقد عنوان صالحاً عبر المسار السلكي لنقطة الوصول. الارتباط بـ SSID مستقل عن الحصول على العنوان والبوابة وDNS.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-ap-feature-map",
    title: "List which features move when the mesh changes mode",
    titleAr: "تحديد الميزات التي تنتقل عند تغيير وضع الشبكة المتداخلة",
    aliases: [
      "list which features move when the mesh changes mode",
      "mesh AP mode lost features preflight",
      "تحديد الميزات التي تنتقل عند تغيير وضع الشبكة المتداخلة",
    ],
    english:
        "Before an approved mode change, inventory parental controls, DHCP reservations, guest controls and status screens against the exact hardware model. Mark who will own each feature afterwards and which is unavailable.",
    arabic:
        "قبل تغيير الوضع المصرح به راجع الرقابة الأسرية وحجوزات DHCP وضوابط الضيوف وشاشات الحالة بحسب الطراز. حدّد مالك كل ميزة بعد التغيير والتي لن تتوفر.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-switch-mode-dual-dhcp",
    title: "An old router used as an AP may still advertise DHCP",
    titleAr: "قد يظل موجّه قديم يُستخدم كنقطة وصول يعلن DHCP",
    aliases: [
      "an old router used as an ap may still advertise dhcp",
      "old router AP unexpected DHCP lease",
      "قد يظل موجّه قديم يُستخدم كنقطة وصول يعلن DHCP",
    ],
    english:
        "Compare lease server identity, assigned prefix and gateway from two test clients on your own lab LAN. If different devices issue leases unexpectedly, establish intended authority before interpreting results; do not assume Wi-Fi itself is the cause.",
    arabic:
        "قارن هوية خادم التأجير والبادئة والبوابة على عميلين في شبكتك المختبرية. إذا وزع جهازان عناوين دون قصد حدّد الجهة المسؤولة أولاً، ولا تفترض أن Wi-Fi السبب.",
    sourceLabel: "IETF RFC 2131 — Dynamic Host Configuration Protocol",
  ),
  NetworkStudyEntry(
    id: "home-bb-wan-lan-label",
    title: "Read WAN and LAN labels before reusing hardware",
    titleAr: "اقرأ تسميات WAN وLAN قبل إعادة استخدام جهاز",
    aliases: [
      "read wan and lan labels before reusing hardware",
      "AP mode uplink WAN LAN vendor label",
      "اقرأ تسميات WAN وLAN قبل إعادة استخدام جهاز",
    ],
    english:
        "The port roles used in AP and router modes can differ by vendor and model. Diagram the supported uplink and expected address source from the actual manual, not the port color or advice from another brand.",
    arabic:
        "قد تختلف وظائف المنافذ في وضعي نقطة الوصول والموجّه بحسب الطراز. ارسم الوصلة المدعومة ومصدر العناوين المتوقع من الدليل الفعلي، لا من لون المنفذ أو تعليمات علامة أخرى.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-ap-managed-address",
    title: "Preserve management discovery after AP conversion",
    titleAr: "المحافظة على معرفة عنوان الإدارة بعد التحويل لنقطة وصول",
    aliases: [
      "preserve management discovery after ap conversion",
      "AP mode management IP moved upstream DHCP",
      "المحافظة على معرفة عنوان الإدارة بعد التحويل لنقطة وصول",
    ],
    english:
        "When a supported AP-mode conversion changes address ownership, use the upstream router's own client view to identify the managed device in your approved network. Record the updated identifier without publishing credentials or device tables.",
    arabic:
        "عند انتقال مسؤولية العناوين بعد التحويل المدعوم، استخدم قائمة أجهزة الموجّه الأمامي لتحديد جهاز الإدارة على شبكتك المصرح بها. سجّل معرّفه الجديد دون نشر بيانات الاعتماد أو قوائم الأجهزة.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-ap-mode-scope",
    title: "A mesh AP mode may still require a wired root",
    titleAr: "قد يتطلب وضع نقطة الوصول للشبكة المتداخلة وصلة رئيسية سلكية",
    aliases: [
      "a mesh ap mode may still require a wired root",
      "mesh AP mode root requires Ethernet",
      "قد يتطلب وضع نقطة الوصول للشبكة المتداخلة وصلة رئيسية سلكية",
    ],
    english:
        "AP mode describes routing ownership, not a universal wireless repeater feature. Confirm whether the main node must wire to the upstream router while satellite nodes may use wireless links.",
    arabic:
        "يصف وضع نقطة الوصول من يدير التوجيه ولا يعني وجود مكرر لاسلكي عام. تحقق هل يجب ربط العقدة الرئيسية بالموجّه الأساسي سلكياً بينما تتصل العقد الفرعية لاسلكياً.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-double-nat-local-edges",
    title: "Two routing boundaries do not imply a broken Internet connection",
    titleAr: "وجود حدَّي توجيه لا يعني انقطاع الإنترنت",
    aliases: [
      "two routing boundaries do not imply a broken internet connection",
      "home double NAT topology proof",
      "وجود حدَّي توجيه لا يعني انقطاع الإنترنت",
    ],
    english:
        "In your documented topology, identify whether client traffic crosses two routing and address-translation boundaries. Ordinary outbound access can still work. Compare any actual symptom against the boundary design rather than diagnosing from two boxes alone.",
    arabic:
        "حدّد في رسم شبكتك هل تمر حركة العميل بحدَّي توجيه وترجمة عناوين. قد يبقى التصفح الصادر متاحاً. اربط العرض الفعلي بتصميم الحدود بدلاً من الاستنتاج من وجود جهازين فقط.",
    sourceLabel:
        "Google Home and Nest official Bridge Mode and Double NAT guidance",
  ),
  NetworkStudyEntry(
    id: "home-bb-change-wan-recovery",
    title: "Plan a rollback before changing WAN ownership",
    titleAr: "خطط للتراجع قبل تغيير مسؤولية وصلة WAN",
    aliases: [
      "plan a rollback before changing wan ownership",
      "ISP router bridge rollback checklist",
      "خطط للتراجع قبل تغيير مسؤولية وصلة WAN",
    ],
    english:
        "Record the supported original wiring, original active mode, current lease owner, and ISP-approved recovery contact. A lab runbook should say how to recognize a failed change without requiring unsafe guesses on a live gateway.",
    arabic:
        "سجّل التوصيل المدعوم أولاً والوضع النشط سابقاً ومسؤول عقد العنوان وجهة الدعم. يجب أن يبيّن دليل المختبر طريقة معرفة فشل التغيير دون تخمينات خطرة على الموجّه الفعلي.",
    sourceLabel:
        "Google Home and Nest official Bridge Mode and Double NAT guidance",
  ),
  NetworkStudyEntry(
    id: "home-bb-upstream-port-map",
    title: "Separate switch expansion from another routed network",
    titleAr: "فرّق بين توسيع المحوّل وإضافة شبكة موجّهة",
    aliases: [
      "separate switch expansion from another routed network",
      "home unmanaged switch not a router",
      "فرّق بين توسيع المحوّل وإضافة شبكة موجّهة",
    ],
    english:
        "A plain Ethernet switch expands the existing LAN rather than providing a new routed subnet or address service. Record which upstream interface owns the segment before using it as a design substitute.",
    arabic:
        "يوسّع محوّل Ethernet البسيط الشبكة المحلية القائمة بدلاً من إنشاء شبكة موجّهة أو خدمة عناوين جديدة. حدّد المنفذ الأمامي المسؤول عن الشبكة قبل استخدام المحوّل بديلاً.",
    sourceLabel: "IEEE 802.1Q — Bridges and Bridged Networks",
  ),
  NetworkStudyEntry(
    id: "home-bb-isp-demarc",
    title: "Document the ISP and customer handoff boundary",
    titleAr: "توثيق الحد الفاصل بين المزود وشبكة العميل",
    aliases: [
      "document the isp and customer handoff boundary",
      "ISP demarcation ONT Ethernet boundary",
      "توثيق الحد الفاصل بين المزود وشبكة العميل",
    ],
    english:
        "Identify the supplied service endpoint and the accessible customer Ethernet handoff from your service paperwork. Separate provider-owned equipment from the customer gateway and building cabling in incident notes. Ownership can vary by service agreement.",
    arabic:
        "حدّد نهاية خدمة المزود ونقطة تسليم Ethernet من وثائق الخدمة. افصل في تقرير العطل بين معدات المزود وموجّه العميل وتمديدات المبنى. قد تختلف الملكية حسب الاتفاق.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-fiber-port-status",
    title: "Distinguish fiber registration from Ethernet link",
    titleAr: "افصل تسجيل طرفية الألياف عن وصلة Ethernet",
    aliases: [
      "distinguish fiber registration from ethernet link",
      "ONT optical registered Ethernet down",
      "افصل تسجيل طرفية الألياف عن وصلة Ethernet",
    ],
    english:
        "A healthy provider-side optical indication and a missing customer Ethernet link are different observations. Record both indicators and the approved handoff cable, without touching the fiber connector. Use ISP guidance to interpret model-specific lights.",
    arabic:
        "مؤشر الألياف السليم عند المزود وغياب Ethernet عند العميل ملاحظتان مختلفتان. سجّل المؤشرين وكابل التسليم المعتمد دون لمس موصل الألياف. اتبع دليل المزود لتفسير مؤشرات طرازك.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-coax-customer-ticket",
    title: "Distinguish modem registration from local router state",
    titleAr: "افصل تسجيل مودم الكابل عن حالة الموجّه المحلي",
    aliases: [
      "distinguish modem registration from local router state",
      "cable modem online router WAN disabled",
      "افصل تسجيل مودم الكابل عن حالة الموجّه المحلي",
    ],
    english:
        "Report plant registration and customer gateway link separately. If the modem stays online but the Ethernet side drops repeatedly, that is different evidence from losing provider registration. Do not interpret a particular LED color without its manual.",
    arabic:
        "أبلغ عن تسجيل المودم وعن وصلة موجّه العميل بشكل منفصل. إذا ظل المودم متصلاً وتكرّر فقد Ethernet فهذا دليل مختلف عن فقد تسجيل المزود. لا تفسّر لون مؤشر بمفرده دون دليله.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-isp-voice-bundles",
    title: "Confirm bundled voice before replacing ISP equipment",
    titleAr: "تحقّق من خدمة الهاتف قبل تغيير معدات المزود",
    aliases: [
      "confirm bundled voice before replacing isp equipment",
      "ISP voice service gateway replacement check",
      "تحقّق من خدمة الهاتف قبل تغيير معدات المزود",
    ],
    english:
        "A provider gateway may terminate voice or other subscribed services independently of normal Internet traffic. Verify supported dependencies and separate recovery instructions before planning a change; a working Internet test does not test voice.",
    arabic:
        "قد ينهي جهاز المزود خدمة الهاتف أو خدمات اشتراك أخرى مستقلة عن الإنترنت. تحقّق من الاعتمادات المدعومة وتعليمات استعادتها قبل التغيير؛ نجاح الإنترنت لا يثبت عمل الهاتف.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-isp-approved-wan-params",
    title: "A copied WAN recipe is not a provider handoff specification",
    titleAr: "إعداد WAN من الإنترنت لا يُعد مواصفات المزود",
    aliases: [
      "a copied wan recipe is not a provider handoff specification",
      "ISP confirmed WAN DHCP PPPoE VLAN parameters",
      "إعداد WAN من الإنترنت لا يُعد مواصفات المزود",
    ],
    english:
        "Use the provider-approved handoff type and parameters for the actual service. A router's support for VLAN or PPPoE does not assert which settings your line requires. Keep secret values out of diagrams and support screenshots.",
    arabic:
        "اتبع نوع التسليم والمعلمات المعتمدة من مزود الخدمة الفعلي. دعم الموجّه لـ VLAN أو PPPoE لا يحدد إعدادات خطك. أبقِ القيم السرية خارج الرسوم ولقطات الدعم.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-isp-evidence-compare",
    title: "Personal hotspot is not an equivalent broadband benchmark",
    titleAr: "نقطة اتصال الهاتف ليست معياراً مماثلاً للخط الثابت",
    aliases: [
      "personal hotspot is not an equivalent broadband benchmark",
      "broadband hotspot comparison limitations",
      "نقطة اتصال الهاتف ليست معياراً مماثلاً للخط الثابت",
    ],
    english:
        "A hotspot can suggest whether an issue follows the client, but the radio path, service and time may differ. Write it as a comparative clue, not proof that one provider caused the issue.",
    arabic:
        "تساعد نقطة الهاتف على معرفة هل تتبع المشكلة جهاز العميل، لكن المسار الراديوي والخدمة والوقت قد تختلف. سجّلها كقرينة مقارنة لا كإثبات لسبب المشكلة.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-internet-reach-vs-wifi",
    title: "Loss of Internet and loss of local Wi-Fi are different",
    titleAr: "انقطاع الإنترنت غير انقطاع Wi-Fi المحلي",
    aliases: [
      "loss of internet and loss of local wi-fi are different",
      "home link local access internet outage distinction",
      "انقطاع الإنترنت غير انقطاع Wi-Fi المحلي",
    ],
    english:
        "For your own network, compare association, local gateway access and an approved Internet check separately. A local file share can still work while WAN is down. Record whether failures include a wired reference device.",
    arabic:
        "على شبكتك افحص الارتباط والوصول للبوابة المحلية واختبار الإنترنت المعتمد بشكل منفصل. قد تعمل مشاركة ملفات محلية رغم تعطل WAN. سجّل إن كان جهاز سلكي مرجعي متأثراً.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-one-socket-boundary",
    title: "The building jack is not necessarily the ISP endpoint",
    titleAr: "مقبس الحائط ليس بالضرورة نهاية خدمة المزود",
    aliases: [
      "the building jack is not necessarily the isp endpoint",
      "building Ethernet jack ISP boundary ownership",
      "مقبس الحائط ليس بالضرورة نهاية خدمة المزود",
    ],
    english:
        "In apartments and small offices record the jack, any shared switch and the agreed provider handoff. Identify what you are allowed to inspect before reporting a physical fault; do not alter shared wiring.",
    arabic:
        "في الشقق والمكاتب سجّل المقبس والمحوّل المشترك إن وُجد ونقطة تسليم المزود المتفق عليها. حدّد ما يُسمح بفحصه قبل الإبلاغ عن خلل مادي ولا تغيّر التمديدات المشتركة.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-mesh-node-parent",
    title: "Record where each mesh node gets its upstream link",
    titleAr: "سجّل مسار الوصلة الصاعدة لكل عقدة متداخلة",
    aliases: [
      "record where each mesh node gets its upstream link",
      "mesh upstream parent topology check",
      "سجّل مسار الوصلة الصاعدة لكل عقدة متداخلة",
    ],
    english:
        "Draw the parent and actual medium of every satellite from the supported controller view. A visible satellite can be reached through a different parent than the floor plan suggests. Compare the drawn path to measured room performance.",
    arabic:
        "حدّد العقدة الأم والوسيط الفعلي لكل عقدة فرعية من واجهة الإدارة المدعومة. قد تمر العقدة عبر أم تختلف عما يوحي به رسم المنزل. قارن المسار المرسوم بنتائج قياس الغرفة.",
    sourceLabel:
        "TP-Link official Deco Ethernet Backhaul Setup, Wiring Rules and Troubleshooting",
  ),
  NetworkStudyEntry(
    id: "home-bb-mesh-wired-advertised",
    title: "A wired port LED does not prove mesh wired backhaul",
    titleAr: "مؤشر Ethernet لا يثبت استخدام النقل السلكي للشبكة المتداخلة",
    aliases: [
      "a wired port led does not prove mesh wired backhaul",
      "mesh Ethernet Ethernet LED not backhaul",
      "مؤشر Ethernet لا يثبت استخدام النقل السلكي للشبكة المتداخلة",
    ],
    english:
        "Check the mesh software's active backhaul path and switch-side link evidence. An Ethernet patch can light a port while the mesh still uses its wireless uplink. Use the product's supported cabling topology as reference.",
    arabic:
        "افحص مسار الربط الفعّال من برنامج الشبكة ووصلة المحوّل. قد يضيء الكابل منفذاً وتواصل العقدة استخدام الربط اللاسلكي. استخدم مخطط التوصيل المدعوم من المصنّع.",
    sourceLabel:
        "TP-Link official Deco Ethernet Backhaul Setup, Wiring Rules and Troubleshooting",
  ),
  NetworkStudyEntry(
    id: "home-bb-mesh-satellite-placement",
    title:
        "Shift a satellite toward the upstream node, not always toward the weak room",
    titleAr: "قدّم العقدة الفرعية نحو مصدرها لا نحو الغرفة الضعيفة دائماً",
    aliases: [
      "shift a satellite toward the upstream node, not always toward the weak room",
      "mesh satellite midpoint placement weak upstream",
      "قدّم العقدة الفرعية نحو مصدرها لا نحو الغرفة الضعيفة دائماً",
    ],
    english:
        "A far satellite may show a strong client signal but have a weak upstream. Compare placing it between rooms with a wired option. Keep the client position and test workload fixed in both trials.",
    arabic:
        "قد تعطي عقدة بعيدة إشارة قوية للعميل بينما وصلتها الصاعدة ضعيفة. قارن وضعاً بين الغرف بخيار سلكي مع تثبيت مكان العميل وحمل الاختبار.",
    sourceLabel:
        "TP-Link official Deco Ethernet Backhaul Setup, Wiring Rules and Troubleshooting",
  ),
  NetworkStudyEntry(
    id: "home-bb-mesh-wired-layout",
    title: "Read the vendor's wired topology requirements",
    titleAr: "راجع شروط المصنّع لمخطط الشبكة السلكية المتداخلة",
    aliases: [
      "read the vendor's wired topology requirements",
      "mesh wired backhaul cabling rules star switch",
      "راجع شروط المصنّع لمخطط الشبكة السلكية المتداخلة",
    ],
    english:
        "Some systems expect satellite switches downstream of the primary node in router mode, whereas supported AP-mode wiring may differ. Check actual model instructions and diagram switch placement before changing cable topology.",
    arabic:
        "تتوقع بعض الأنظمة أن تكون محوّلات العقد الفرعية بعد العقدة الرئيسية في وضع الموجّه وقد يختلف وضع نقطة الوصول. راجع تعليمات الطراز وارسم مكان المحوّل قبل تغيير الكابلات.",
    sourceLabel:
        "TP-Link official Deco Ethernet Backhaul Setup, Wiring Rules and Troubleshooting",
  ),
  NetworkStudyEntry(
    id: "home-bb-mesh-mixed-path",
    title: "Measure mixed wired and wireless mesh paths separately",
    titleAr: "قِس المسارات السلكية واللاسلكية المختلطة بشكل منفصل",
    aliases: [
      "measure mixed wired and wireless mesh paths separately",
      "mixed mesh Ethernet wireless path baseline",
      "قِس المسارات السلكية واللاسلكية المختلطة بشكل منفصل",
    ],
    english:
        "Use the same device and test in a wired-satellite room, wireless-satellite room and near the main node. Record attachment and actual backhaul for each; one fast room is not whole-system evidence.",
    arabic:
        "استخدم الجهاز والاختبار نفسيهما في غرفة بعقدة سلكية وأخرى لاسلكية وقرب العقدة الرئيسية. سجّل نقطة الاتصال ومسار الربط لكل حالة؛ غرفة سريعة لا تثبت سرعة النظام كله.",
    sourceLabel:
        "TP-Link official Deco Ethernet Backhaul Setup, Wiring Rules and Troubleshooting",
  ),
  NetworkStudyEntry(
    id: "home-bb-mesh-fallback",
    title: "Wired backhaul fallback can change the baseline",
    titleAr: "الانتقال الاحتياطي من الربط السلكي يغيّر خط الأساس",
    aliases: [
      "wired backhaul fallback can change the baseline",
      "mesh Ethernet fallback to Wi-Fi detection",
      "الانتقال الاحتياطي من الربط السلكي يغيّر خط الأساس",
    ],
    english:
        "If your own mesh supports fallback, distinguish a functioning radio fallback from normal wired capacity. Preserve timestamped backhaul identity and link state when comparing the affected and healthy intervals.",
    arabic:
        "إذا دعم نظامك ربطاً احتياطياً فميّز بقاء الخدمة لاسلكياً عن سعة المسار السلكي المعتادة. احفظ هوية الربط وحالة الوصلة مع التوقيت عند المقارنة.",
    sourceLabel:
        "TP-Link official Deco Ethernet Backhaul Setup, Wiring Rules and Troubleshooting",
  ),
  NetworkStudyEntry(
    id: "home-bb-mesh-old-ap",
    title: "An old Wi-Fi network can confuse a mesh comparison",
    titleAr: "قد تُربك شبكة Wi-Fi قديمة مقارنة أداء الشبكة المتداخلة",
    aliases: [
      "an old wi-fi network can confuse a mesh comparison",
      "mesh client connected to old ISP Wi-Fi",
      "قد تُربك شبكة Wi-Fi قديمة مقارنة أداء الشبكة المتداخلة",
    ],
    english:
        "Before comparing speeds, confirm which actual network and access point served the client. A reused display name does not prove connection to the new mesh. Capture active association for each run.",
    arabic:
        "قبل مقارنة الأداء تأكد من الشبكة ونقطة الوصول اللتين خدمتا العميل فعلاً. الاسم المعروض المكرر لا يثبت الاتصال بالنظام الجديد. سجّل الارتباط الفعلي لكل اختبار.",
    sourceLabel:
        "Google Home and Nest official Bridge Mode and Double NAT guidance",
  ),
  NetworkStudyEntry(
    id: "home-bb-mesh-firmware-inventory",
    title: "Inventory mesh model and firmware before mixing nodes",
    titleAr: "جرد طراز وبرامج العقد قبل خلطها",
    aliases: [
      "inventory mesh model and firmware before mixing nodes",
      "mixed model mesh compatibility official",
      "جرد طراز وبرامج العقد قبل خلطها",
    ],
    english:
        "Do not assume similar exterior or branding makes nodes compatible. Compare documented model generation, required software and support for the intended backhaul and guest mode before proposing a purchase.",
    arabic:
        "لا تفترض توافق العقد لتشابه الشكل أو العلامة. قارن جيل الطراز والبرامج المطلوبة ودعم الربط المقصود ووضع الضيوف قبل اقتراح شراء.",
    sourceLabel:
        "TP-Link official Deco Ethernet Backhaul Setup, Wiring Rules and Troubleshooting",
  ),
  NetworkStudyEntry(
    id: "home-bb-guest-role-change",
    title: "Recheck guest boundaries after changing router mode",
    titleAr: "أعد اختبار حدود الضيوف بعد تغيير وضع الموجّه",
    aliases: [
      "recheck guest boundaries after changing router mode",
      "guest network router to AP isolation behavior",
      "أعد اختبار حدود الضيوف بعد تغيير وضع الموجّه",
    ],
    english:
        "Treat guest boundary as a policy that may be implemented differently in AP and router modes. After an authorized change, verify what a guest is intended to reach without exposing internal services in the check.",
    arabic:
        "عامل حدود الضيوف كسياسة قد تختلف بين وضع نقطة الوصول والموجّه. بعد تغيير مصرح به تحقق من الوجهات المفترض أن يبلغها الضيف دون كشف خدمات داخلية ضمن الاختبار.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-guest-lab-allow-deny",
    title: "Use a benign guest access matrix",
    titleAr: "استخدم مصفوفة آمنة لوصول الضيوف",
    aliases: [
      "use a benign guest access matrix",
      "home guest positive negative checks",
      "استخدم مصفوفة آمنة لوصول الضيوف",
    ],
    english:
        "Write down approved Internet-like test destination, a synthetic private destination expected to be unreachable, and whether two guest devices should communicate. Test these separate expectations only on owned equipment or in the lab.",
    arabic:
        "حدّد وجهة اختبار تمثل الإنترنت ووجهة خاصة اصطناعية لا يُفترض بلوغها وهل يجب أن يتواصل جهازا ضيف. افحص التوقعات منفصلة على معدات تملكها أو داخل المختبر.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-guest-wired-ownership",
    title: "A guest wireless policy may not apply to spare Ethernet ports",
    titleAr: "قد لا تنطبق سياسة Wi-Fi للضيوف على منافذ Ethernet",
    aliases: [
      "a guest wireless policy may not apply to spare ethernet ports",
      "guest Wi-Fi vs wired guest access ports",
      "قد لا تنطبق سياسة Wi-Fi للضيوف على منافذ Ethernet",
    ],
    english:
        "Identify the policy owner for every intended guest connection, wired or wireless. A labeled guest SSID says nothing about the VLAN or access policy of an unlabelled wall jack.",
    arabic:
        "حدّد مالك السياسة لكل اتصال ضيف سلكي أو لاسلكي. اسم SSID للضيوف لا يحدد VLAN أو سياسة الوصول لمقبس غير معلّم.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-guest-print-policy",
    title: "Allow a shared printer only where policy calls for it",
    titleAr: "السماح بالطابعة المشتركة حيث تقصده السياسة فقط",
    aliases: [
      "allow a shared printer only where policy calls for it",
      "guest print reachability design exception",
      "السماح بالطابعة المشتركة حيث تقصده السياسة فقط",
    ],
    english:
        "If guests should print, define one approved shared print service and test its selected behavior without opening other private resources. Discovery, queue access and printer access are separate expected outcomes.",
    arabic:
        "إذا سُمح للضيوف بالطباعة فحدّد خدمة مشتركة معتمدة واحدة واختبر سلوكها دون إتاحة موارد خاصة أخرى. الاكتشاف والوصول للطابور والوصول للطابعة نتائج منفصلة.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-tenant-vs-guest",
    title: "Long-term tenants and visitors need separate assumptions",
    titleAr: "المستأجرون الدائمون والزائرون يحتاجون افتراضات مختلفة",
    aliases: [
      "long-term tenants and visitors need separate assumptions",
      "small office tenant versus guest network design",
      "المستأجرون الدائمون والزائرون يحتاجون افتراضات مختلفة",
    ],
    english:
        "Document the audience, lifetime, ownership and permitted destinations for each intended LAN. A guest SSID intended for short visitors is not evidence of appropriate multi-tenant boundaries.",
    arabic:
        "وثّق الجمهور ومدة الاستخدام والملكية والوجهات المسموح بها لكل شبكة. SSID لزوار مؤقتين لا يثبت ملاءمته لعزل مستأجرين متعددين.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-iot-scope-home",
    title: "Verify home devices keep needed functions in the intended segment",
    titleAr: "تحقق من استمرار وظائف الأجهزة المنزلية ضمن نطاقها المقصود",
    aliases: [
      "verify home devices keep needed functions in the intended segment",
      "home IoT segment needed dependencies",
      "تحقق من استمرار وظائف الأجهزة المنزلية ضمن نطاقها المقصود",
    ],
    english:
        "For an approved local test, list device setup, regular operation and controller interaction separately before and after segmentation. An online status icon does not prove local control or intentional cross-network policy.",
    arabic:
        "في اختبار محلي معتمد سجّل إعداد الجهاز وتشغيله المعتاد وتفاعل وحدة التحكم منفصلة قبل التقسيم وبعده. أيقونة الاتصال لا تثبت التحكم المحلي أو تطبيق السياسة بين الشبكات.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-guest-status-privacy",
    title: "Share guest acceptance results without device identities",
    titleAr: "شارك نتائج قبول شبكة الضيوف دون هويات الأجهزة",
    aliases: [
      "share guest acceptance results without device identities",
      "guest Wi-Fi evidence privacy device list",
      "شارك نتائج قبول شبكة الضيوف دون هويات الأجهزة",
    ],
    english:
        "Use synthetic labels and keep only observed outcomes, location and time. Do not attach actual guest device names, identifiers or checkout information to a support screenshot.",
    arabic:
        "استخدم تسميات اصطناعية واحفظ النتائج المرصودة والموقع والوقت فقط. لا ترفق أسماء أجهزة الضيوف أو معرفاتها أو معلومات عملية الدفع في لقطة دعم.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-load-baseline",
    title: "Compare latency at idle and under controlled load",
    titleAr: "قارن التأخير في الخمول وتحت حمل مضبوط",
    aliases: [
      "compare latency at idle and under controlled load",
      "bufferbloat idle loaded latency test",
      "قارن التأخير في الخمول وتحت حمل مضبوط",
    ],
    english:
        "Measure the same approved reference and connection with no background transfer, then under separately controlled downlink and uplink loads. Similar peak throughput can coexist with very different interactive latency.",
    arabic:
        "قِس المرجع والوصلة المعتمدين نفسيهما دون نقل خلفي ثم تحت حمل نزول وصعود مضبوطين بشكل منفصل. قد تتشابه السرعة القصوى ويختلف التأخير التفاعلي كثيراً.",
    sourceLabel:
        "IETF RFC 7567 and RFC 8290 — Active Queue Management and FQ-CoDel",
  ),
  NetworkStudyEntry(
    id: "home-bb-load-upload-cases",
    title: "Upload saturation can harm an apparently fast connection",
    titleAr: "قد يضر تشبع الرفع باتصال سريع ظاهرياً",
    aliases: [
      "upload saturation can harm an apparently fast connection",
      "upload bufferbloat backup calls home office",
      "قد يضر تشبع الرفع باتصال سريع ظاهرياً",
    ],
    english:
        "Compare an approved call-like transaction while an upload is idle and while a test upload is active. Keep downstream demand and test destination similar. If delay appears under upload, it is not automatically a wireless coverage issue.",
    arabic:
        "قارن معاملة معتمدة تشبه المكالمة حين لا يوجد رفع وحين يعمل رفع تجريبي. ثبّت طلب التنزيل والوجهة. إذا ظهر التأخير أثناء الرفع فلا يعني تلقائياً ضعف التغطية اللاسلكية.",
    sourceLabel:
        "IETF RFC 7567 and RFC 8290 — Active Queue Management and FQ-CoDel",
  ),
  NetworkStudyEntry(
    id: "home-bb-load-percentile",
    title: "Report loaded tail latency as well as median",
    titleAr: "اعرض ذيل التأخير تحت الحمل مع الوسيط",
    aliases: [
      "report loaded tail latency as well as median",
      "bufferbloat p95 loaded latency comparison",
      "اعرض ذيل التأخير تحت الحمل مع الوسيط",
    ],
    english:
        "A median can hide interactive stalls. Keep sample count and load duration, report a high percentile if enough samples exist, and distinguish timeouts from answered probes.",
    arabic:
        "قد يخفي الوسيط التوقفات. سجّل عدد العينات ومدة الحمل وأبلغ عن نسبة مئوية عالية عند توفر عينات كافية، وميّز المهل المنتهية من القياسات المجابة.",
    sourceLabel:
        "IETF RFC 7567 and RFC 8290 — Active Queue Management and FQ-CoDel",
  ),
  NetworkStudyEntry(
    id: "home-bb-load-two-routes",
    title: "Locate the first delay increase without assuming the WAN",
    titleAr: "ابحث عن أول زيادة في التأخير دون افتراض أن WAN السبب",
    aliases: [
      "locate the first delay increase without assuming the wan",
      "bufferbloat gateway versus internet probe comparison",
      "ابحث عن أول زيادة في التأخير دون افتراض أن WAN السبب",
    ],
    english:
        "Compare a local reference and an approved remote reference while controlling load. If delay rises on both, the local path may contribute. If only remote rises, it narrows the location but does not prove which upstream device queued.",
    arabic:
        "قارن مرجعاً محلياً وآخر بعيداً معتمداً تحت حمل مضبوط. إذا ارتفع التأخير عند كليهما فقد يساهم المسار المحلي. إذا ارتفع البعيد وحده يضيق نطاق البحث دون إثبات جهاز الطابور.",
    sourceLabel:
        "IETF RFC 7567 and RFC 8290 — Active Queue Management and FQ-CoDel",
  ),
  NetworkStudyEntry(
    id: "home-bb-sqm-rate-tradeoff",
    title: "A modest throughput trade can shorten queues",
    titleAr: "قد يخفّض هامش بسيط في السرعة زمن الطوابير",
    aliases: [
      "a modest throughput trade can shorten queues",
      "SQM throughput versus latency tradeoff",
      "قد يخفّض هامش بسيط في السرعة زمن الطوابير",
    ],
    english:
        "In an authorized test, a local shaper slightly below the stable bottleneck can move queue control to the router. Compare goodput and loaded latency before recommending it, especially if the line rate varies.",
    arabic:
        "في اختبار معتمد يمكن لضبط معدل محلي أدنى قليلاً من الاختناق المستقر نقل التحكم في الطابور إلى الموجّه. قارن معدل البيانات المفيدة والتأخير تحت الحمل، خصوصاً مع تغير سعة الخط.",
    sourceLabel:
        "IETF RFC 7567 and RFC 8290 — Active Queue Management and FQ-CoDel",
  ),
  NetworkStudyEntry(
    id: "home-bb-sqm-before-after-rates",
    title: "Compare queue changes at the same traffic load",
    titleAr: "قارن تغييرات الطوابير تحت الحمل نفسه",
    aliases: [
      "compare queue changes at the same traffic load",
      "SQM before after controlled workload",
      "قارن تغييرات الطوابير تحت الحمل نفسه",
    ],
    english:
        "Keep client, cable, endpoint and offered load similar across runs. If the changed configuration limits the offered traffic, note that tradeoff rather than presenting only the improved latency number.",
    arabic:
        "ثبّت العميل والكابل والطرف والحمل المعروض قدر الإمكان. إذا قيّد الإعداد الجديد معدل الحركة فاذكر المفاضلة ولا تعرض رقم التحسن في التأخير وحده.",
    sourceLabel:
        "IETF RFC 7567 and RFC 8290 — Active Queue Management and FQ-CoDel",
  ),
  NetworkStudyEntry(
    id: "home-bb-fq-vs-tiers",
    title: "Flow scheduling is not a guarantee about application classes",
    titleAr: "جدولة التدفقات ليست ضماناً لفئات التطبيقات",
    aliases: [
      "flow scheduling is not a guarantee about application classes",
      "FQ CoDel fairness not app priority guarantee",
      "جدولة التدفقات ليست ضماناً لفئات التطبيقات",
    ],
    english:
        "Fair queueing can isolate competing flows while queue management controls delay. That does not establish a fixed per-application bandwidth guarantee. Verify the experience of relevant concurrent synthetic workloads.",
    arabic:
        "قد تعزل الجدولة العادلة التدفقات المتنافسة وتضبط إدارة الطوابير التأخير. لا يثبت ذلك ضمان سعة ثابتة لكل تطبيق. اختبر الأحمال الاصطناعية المتزامنة ذات الصلة.",
    sourceLabel:
        "IETF RFC 7567 and RFC 8290 — Active Queue Management and FQ-CoDel",
  ),
  NetworkStudyEntry(
    id: "home-bb-sqm-variable-line",
    title: "A fixed queue setting may not fit variable broadband rate",
    titleAr: "قد لا يناسب ضبط الطابور الثابت خطاً متغيّر السرعة",
    aliases: [
      "a fixed queue setting may not fit variable broadband rate",
      "SQM variable connection peak evening line rate",
      "قد لا يناسب ضبط الطابور الثابت خطاً متغيّر السرعة",
    ],
    english:
        "Compare busy-hour and quiet-hour measurements before choosing a static shaping target. A rate that fits a quiet run may exceed the stable service during a busy run. Report its observation window.",
    arabic:
        "قارن قياسات الذروة والهدوء قبل اختيار معدل ضبط ثابت. قد يتجاوز معدل مناسب للهدوء سعة الخدمة المستقرة وقت الذروة. اذكر نافذة الرصد.",
    sourceLabel:
        "IETF RFC 7567 and RFC 8290 — Active Queue Management and FQ-CoDel",
  ),
  NetworkStudyEntry(
    id: "home-bb-sqm-router-cpu",
    title: "Separate shaping benefit from router processing limits",
    titleAr: "افصل فائدة ضبط الطوابير عن حد معالجة الموجّه",
    aliases: [
      "separate shaping benefit from router processing limits",
      "SQM CPU bottleneck throughput small router",
      "افصل فائدة ضبط الطوابير عن حد معالجة الموجّه",
    ],
    english:
        "In a supported lab configuration, check whether enabling queue features increases CPU utilization enough to constrain throughput. A slower speed test after a change can reflect processing headroom rather than lost ISP capacity.",
    arabic:
        "في إعداد مختبري مدعوم افحص هل ترفع ميزات الطوابير استهلاك المعالج بما يحد السرعة. قد يعكس الاختبار الأبطأ نقص سعة المعالجة لا انخفاض سعة المزود.",
    sourceLabel:
        "IETF RFC 7567 and RFC 8290 — Active Queue Management and FQ-CoDel",
  ),
  NetworkStudyEntry(
    id: "home-bb-low-load-jitter",
    title: "Do not diagnose bufferbloat from idle jitter alone",
    titleAr: "لا تشخّص تضخم الطوابير من تذبذب الخمول وحده",
    aliases: [
      "do not diagnose bufferbloat from idle jitter alone",
      "idle jitter vs actual bufferbloat diagnosis",
      "لا تشخّص تضخم الطوابير من تذبذب الخمول وحده",
    ],
    english:
        "Look for persistent delay growth when an identified bottleneck is loaded, and compare with idle readings. Variation without a controlled load can have other causes; label the finding inconclusive when the test lacks a baseline.",
    arabic:
        "ابحث عن ارتفاع مستمر في التأخير عند تحميل اختناق معلوم وقارنه بالخمول. قد يكون للتذبذب بلا حمل مضبوط أسباب أخرى؛ صنّف النتيجة غير حاسمة دون خط أساس.",
    sourceLabel:
        "IETF RFC 7567 and RFC 8290 — Active Queue Management and FQ-CoDel",
  ),
  NetworkStudyEntry(
    id: "home-bb-measure-wired-first",
    title: "Use a wired reference before blaming the broadband plan",
    titleAr: "استخدم مرجعاً سلكياً قبل لوم باقة الإنترنت",
    aliases: [
      "use a wired reference before blaming the broadband plan",
      "wired broadband baseline versus Wi-Fi speed",
      "استخدم مرجعاً سلكياً قبل لوم باقة الإنترنت",
    ],
    english:
        "Measure with a supported Ethernet reference at the customer gateway, then repeat over Wi-Fi on the same approved endpoint and time window. This separates much of the radio influence without pretending either result proves the provider's entire network.",
    arabic:
        "قِس بجهاز Ethernet مدعوم عند موجّه العميل ثم كرّر عبر Wi-Fi نحو الطرف المعتمد وفي نفس الفترة. يعزل ذلك جزءاً كبيراً من أثر الراديو دون اعتباره إثباتاً لشبكة المزود كاملة.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-measure-client-link",
    title: "Verify Ethernet reference link capacity before trusting it",
    titleAr: "تحقق من سعة وصلة مرجع Ethernet قبل الاعتماد عليها",
    aliases: [
      "verify ethernet reference link capacity before trusting it",
      "broadband test NIC link rate bottleneck",
      "تحقق من سعة وصلة مرجع Ethernet قبل الاعتماد عليها",
    ],
    english:
        "Record negotiated rate and target service tier before judging a shortfall. A reference adapter or switch port below the service tier can limit the test even while the ISP service is healthy.",
    arabic:
        "سجّل معدل الوصلة المتفاوض وفئة الخدمة قبل الحكم على النقص. قد يحد محوّل شبكة مرجعي أو منفذ محوّل أقل من الباقة نتيجة الاختبار رغم سلامة الخدمة.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-measure-single-multi",
    title: "Single flow and many flows answer different questions",
    titleAr: "تدفق واحد وتدفقات عديدة تجيب عن أسئلة مختلفة",
    aliases: [
      "single flow and many flows answer different questions",
      "broadband single flow multistream throughput",
      "تدفق واحد وتدفقات عديدة تجيب عن أسئلة مختلفة",
    ],
    english:
        "Run an approved single-flow and multi-flow fixture, label them separately and use the same reference path. Higher aggregate goodput does not mean one file transfer will reach that rate.",
    arabic:
        "شغّل اختبار تدفق منفرد وآخر متعدد معتمدين وسمِّهما منفصلين مع نفس المسار المرجعي. ارتفاع المعدل الإجمالي لا يعني أن نقل ملف واحد سيبلغه.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-measure-repeated-hours",
    title: "Measure across repeated time windows",
    titleAr: "القياس عبر فترات زمنية متكررة",
    aliases: [
      "measure across repeated time windows",
      "home broadband peak hour baseline repeat",
      "القياس عبر فترات زمنية متكررة",
    ],
    english:
        "Collect comparable results at multiple times using the same wired method. Record date, endpoint and direction with each number. A poor one-off test cannot establish a recurring busy-hour problem.",
    arabic:
        "اجمع نتائج قابلة للمقارنة في أوقات متعددة بالطريقة السلكية نفسها. سجّل التاريخ والطرف والاتجاه مع كل قيمة. اختبار سيئ واحد لا يثبت مشكلة متكررة وقت الذروة.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-measure-units",
    title: "Keep Mbps, MB/s and payload length separate",
    titleAr: "افصل Mbps وMB/s وحجم البيانات المفيدة",
    aliases: [
      "keep mbps, mb/s and payload length separate",
      "broadband Mbps versus MBps download speed",
      "افصل Mbps وMB/s وحجم البيانات المفيدة",
    ],
    english:
        "One byte contains eight bits. A 100 Mbps payload rate is 12.5 MB/s in decimal units before other overhead or limitations. Use explicit units and measurement layer in comparisons.",
    arabic:
        "البايت ثمانية بتات. معدل بيانات 100 ميغابت/ث يساوي 12.5 ميغابايت/ث بوحدات عشرية قبل الأعباء والقيود الأخرى. اكتب الوحدات وطبقة القياس صراحة.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-measure-count-loss",
    title: "Compare broadband loss over equal sample periods",
    titleAr: "مقارنة فقد الاتصال عبر فترات عينات متساوية",
    aliases: [
      "compare broadband loss over equal sample periods",
      "home broadband loss denominator and run duration",
      "مقارنة فقد الاتصال عبر فترات عينات متساوية",
    ],
    english:
        "Record how many probes were sent, how many returned and the observation window. Distinguish a brief disconnect from random single missing samples, and do not compare percentages without denominators.",
    arabic:
        "سجّل عدد المحاولات والردود ومدة الرصد. ميّز انقطاعاً قصيراً عن عينات مفقودة متفرقة ولا تقارن نسباً دون معرفة أساس حسابها.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-measure-endpoint-bias",
    title: "A speed-test destination can create an apparent discrepancy",
    titleAr: "قد تخلق وجهة اختبار السرعة اختلافاً ظاهرياً",
    aliases: [
      "a speed-test destination can create an apparent discrepancy",
      "ISP broadband speed endpoint comparison bias",
      "قد تخلق وجهة اختبار السرعة اختلافاً ظاهرياً",
    ],
    english:
        "Different endpoints have different capacity and upstream paths. Use a consistent approved reference for regressions and label any second endpoint as an independent comparison, not a replacement measurement.",
    arabic:
        "تختلف الوجهات في السعة والمسارات. استخدم مرجعاً معتمداً ثابتاً للمقارنات الزمنية وسمِّ الوجهة الثانية مقارنة مستقلة لا بديلاً للقياس.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-business-pos-isolate",
    title: "Separate checkout network evidence from payment data",
    titleAr: "افصل أدلة شبكة نقاط البيع عن بيانات الدفع",
    aliases: [
      "separate checkout network evidence from payment data",
      "small business POS network diagnosis no payments",
      "افصل أدلة شبكة نقاط البيع عن بيانات الدفع",
    ],
    english:
        "In a lab use demo devices and a fabricated transaction outcome. Compare local attachment, required path and approved test service without logging card data, receipts or merchant credentials.",
    arabic:
        "في المختبر استخدم أجهزة تجريبية ونتيجة معاملة مختلقة. قارن الاتصال المحلي والمسار اللازم وخدمة اختبار معتمدة دون تسجيل بيانات البطاقات أو الإيصالات أو اعتماد التاجر.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-business-ups-inventory",
    title: "List every device that needs backup power",
    titleAr: "اجرد كل جهاز يحتاج طاقة احتياطية",
    aliases: [
      "list every device that needs backup power",
      "small business broadband UPS ONT switch AP inventory",
      "اجرد كل جهاز يحتاج طاقة احتياطية",
    ],
    english:
        "Backup power and backup Internet cover different failures. Put the ONT or modem, edge router/gateway, key switch, and required access points on appropriately sized UPS power if they all must stay online. A powered switch alone cannot restore an unpowered upstream box, and even a complete local battery chain cannot keep the ISP online if its equipment fails.",
    arabic:
        "تغطي الطاقة الاحتياطية وخط الإنترنت الاحتياطي نوعين مختلفين من الأعطال. إذا كان يلزم استمرار الشبكة فضع جهاز ONT أو المودم والراوتر والسويتش الرئيسي ونقاط الوصول الضرورية على UPS مناسب. بقاء السويتش وحده على الكهرباء لا يعيد خط الإنترنت إن انطفأ الجهاز قبله، ولا تضمن البطارية عمل شبكة المزود نفسها.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-business-downstairs",
    title: "Record who owns and labels shared cabling",
    titleAr: "سجّل المسؤول عن الكابلات المشتركة وتسمياتها",
    aliases: [
      "record who owns and labels shared cabling",
      "small business Ethernet demarc inventory label",
      "سجّل المسؤول عن الكابلات المشتركة وتسمياتها",
    ],
    english:
        "Record closet identifier, wall jack label and known switch port in local documentation. Never infer a shared cable's role from appearance or move it to test another outlet. Escalate unclear shared ownership.",
    arabic:
        "سجّل معرف خزانة الشبكة ومقبس الحائط ومنفذ المحوّل المعروف في التوثيق. لا تستنتج وظيفة كابل مشترك من مظهره ولا تنقله لاختبار مقبس آخر. ارفع مشكلة الملكية غير الواضحة للمسؤول.",
    sourceLabel: "IEEE 802.1Q — Bridges and Bridged Networks",
  ),
  NetworkStudyEntry(
    id: "home-bb-business-guest-acceptance",
    title: "Schedule guest network validation away from peak checkout",
    titleAr: "اختبر شبكة الضيوف بعيداً عن ذروة المبيعات",
    aliases: [
      "schedule guest network validation away from peak checkout",
      "small business guest test change window",
      "اختبر شبكة الضيوف بعيداً عن ذروة المبيعات",
    ],
    english:
        "Write down test devices, allowed results and rollback time before the approved window. Validate the staff lab path and guest lab path separately. A successful guest test does not verify staff access.",
    arabic:
        "دوّن أجهزة الاختبار والنتائج المسموح بها وزمن التراجع قبل النافذة المعتمدة. تحقق من مسار الموظفين ومسار الضيوف المختبريين بشكل منفصل. نجاح اختبار الضيوف لا يثبت وصول الموظفين.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-business-end-date",
    title: "Record expiry for temporary event networking",
    titleAr: "سجّل انتهاء صلاحية تجهيز الشبكة المؤقتة للفعاليات",
    aliases: [
      "record expiry for temporary event networking",
      "small business temporary event guest LAN expiry",
      "سجّل انتهاء صلاحية تجهيز الشبكة المؤقتة للفعاليات",
    ],
    english:
        "For a short event, set an owner, approved duration and removal check for temporary SSIDs and cabling. An event network left enabled can produce confusing future measurements and unwanted access practices.",
    arabic:
        "لفعالية قصيرة حدّد مسؤولاً ومدة معتمدة وفحص إزالة لأسماء الشبكات والكابلات المؤقتة. قد تربك شبكة فعالية متروكة القياسات لاحقاً وتخلق ممارسات وصول غير مرغوبة.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-business-inventory",
    title: "Make a before-and-after topology receipt",
    titleAr: "اكتب سجل مخطط قبل وبعد التغيير",
    aliases: [
      "make a before-and-after topology receipt",
      "small business replacement router topology receipt",
      "اكتب سجل مخطط قبل وبعد التغيير",
    ],
    english:
        "Keep a short before-and-after record of active router, AP mode, DHCP owner, guest path and known test devices. Exclude secrets and annotate planned versus verified behavior so a later operator can reproduce the check.",
    arabic:
        "احتفظ بسجل مختصر قبل التغيير وبعده للموجّه النشط ووضع نقطة الوصول ومسؤول DHCP ومسار الضيوف وأجهزة الاختبار. احذف الأسرار وميّز السلوك المخطط من المثبت كي يمكن إعادة الفحص لاحقاً.",
    sourceLabel:
        "TP-Link official Deco Access Point Mode Setup and Router/AP Mode Comparison",
  ),
  NetworkStudyEntry(
    id: "home-bb-business-isp-ticket",
    title: "Build a clean broadband support timeline",
    titleAr: "رتّب خطاً زمنياً واضحاً لدعم الإنترنت",
    aliases: [
      "build a clean broadband support timeline",
      "ISP escalation evidence handoff ticket",
      "رتّب خطاً زمنياً واضحاً لدعم الإنترنت",
    ],
    english:
        "Include incident time and time zone, affected directions, wired reference outcome and coarse endpoint comparison. Keep account numbers, full device lists and Wi-Fi secrets out of group messages. Distinguish provider readings from your own observations.",
    arabic:
        "أدرج زمن الحادث ومنطقته والاتجاهات المتأثرة ونتيجة المرجع السلكي ومقارنة عامة للوجهات. لا تضع أرقام الحسابات وقوائم الأجهزة الكاملة وأسرار Wi-Fi في الرسائل الجماعية. ميّز قراءات المزود من ملاحظاتك.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
  NetworkStudyEntry(
    id: "home-bb-business-service-assumptions",
    title: "Declare which workloads actually need broadband failover",
    titleAr: "حدّد الأحمال التي تحتاج اتصالاً احتياطياً بالفعل",
    aliases: [
      "declare which workloads actually need broadband failover",
      "small business broadband backup workload table",
      "حدّد الأحمال التي تحتاج اتصالاً احتياطياً بالفعل",
    ],
    english:
        "List required workflows and the acceptable delay or downtime for each before choosing backup capacity. A continuity plan for a demo checkout terminal need not carry guest bulk downloads. Verify only allowed trial workflows on the isolated setup.",
    arabic:
        "اذكر سير العمل اللازم وحد التأخير أو التوقف لكل مهمة قبل اختيار سعة احتياطية. لا يلزم تشغيل تنزيلات الضيوف الكبيرة ضمن خطة استمرار نقطة بيع تجريبية. اختبر فقط المهام المسموح بها في الإعداد المعزول.",
    sourceLabel:
        "FCC Measuring Broadband America Fixed Broadband reports and technical methodology; applicable ISP equipment guide",
  ),
];
