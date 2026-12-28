import 'network_study_entry.dart';

/// Simulator evidence, physical-vs-modeled reasoning and classroom reproducibility.
const List<NetworkStudyEntry> networkStudySimulationReasoning = [
  NetworkStudyEntry(
    id: "simulation-reasoning-event-v-wall",
    title: "Packet Tracer event time versus stopwatch time",
    titleAr: "وقت أحداث Packet Tracer مقابل ساعة التوقيت",
    aliases: [
      "Packet Tracer event time versus stopwatch time in a classroom simulator",
      "وقت أحداث Packet Tracer مقابل ساعة التوقيت في مختبر المحاكاة التعليمي",
    ],
    english:
        "Capture/Forward advances the simulation through events. Time spent reading a panel does not represent time a packet spent on a cable, and a simulator timestamp is not a physical benchmark.",
    arabic:
        "ينتقل زر الالتقاط والتقدم عبر أحداث المحاكاة. الوقت الذي تمضيه في قراءة اللوحة ليس زمن الحزمة على الكابل، والطابع الزمني للمحاكي ليس معيار أداء ماديًا.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-step-v-packet",
    title: "One simulation step is not one end-to-end packet",
    titleAr: "خطوة محاكاة واحدة ليست رحلة حزمة كاملة",
    aliases: [
      "packet tracer capture forward steps",
      "خطوات الالتقاط والتقدم في المحاكي",
    ],
    english:
        "A normal ping summary reports the replies received, loss and round-trip time. Simulation mode shows the modeled events step by step: select an Event List row to see which device handled the packet and inspect its PDU details. The same packet can appear at several devices, so the number of rows is not the number of packets the sender created.",
    arabic:
        "يعرض ملخص Ping الردود المستلمة والفقد وزمن الرحلة ذهاباً وإياباً. يعرض وضع Simulation الأحداث المُحاكاة خطوة بخطوة: اختر صفاً من Event List لمعرفة الجهاز الذي عالج الحزمة وفحص تفاصيل PDU. قد تظهر الحزمة نفسها لدى عدة أجهزة، لذلك لا يساوي عدد الصفوف عدد الحزم التي أنشأها المرسل.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-event-v-animation",
    title: "Animated envelope versus selected PDU row",
    titleAr: "المغلف المتحرك مقابل صف وحدة البيانات المحدد",
    aliases: [
      "Animated envelope versus selected PDU row in a classroom simulator",
      "المغلف المتحرك مقابل صف وحدة البيانات المحدد في مختبر المحاكاة التعليمي",
    ],
    english:
        "Use the event row and its details to label which device and stage are being inspected. A moving envelope alone does not show which fields the device received or sent.",
    arabic:
        "استخدم صف الحدث وتفاصيله لتحديد الجهاز والمرحلة قيد الفحص. لا يبين المغلف المتحرك وحده الحقول التي استلمها الجهاز أو أرسلها.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-filter-v-network",
    title: "Event filter hides rows without changing lab policy",
    titleAr: "مرشح الأحداث يخفي الصفوف ولا يغير سياسة المختبر",
    aliases: [
      "packet tracer event filter versus acl",
      "مرشح العرض مقابل قائمة وصول",
    ],
    english:
        "A display filter narrows the protocol events shown. It is not an ACL and does not establish that an omitted protocol did not run; recheck the event selection before concluding absence.",
    arabic:
        "يضيّق مرشح العرض نطاق أحداث البروتوكولات الظاهرة. ليس قائمة تحكم وصول ولا يثبت أن بروتوكولًا مخفيًا لم يعمل؛ راجع اختيار العرض قبل استنتاج الغياب.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-tab-origin",
    title: "No inbound PDU tab at initial transmission",
    titleAr: "غياب تبويب وحدة الدخول عند الإرسال الأول",
    aliases: [
      "No inbound PDU tab at initial transmission in a classroom simulator",
      "غياب تبويب وحدة الدخول عند الإرسال الأول في مختبر المحاكاة التعليمي",
    ],
    english:
        "At the source's initial send there is no incoming copy of that PDU to inspect. Missing Inbound PDU Details at that event can therefore be normal rather than an interface failure.",
    arabic:
        "عند الإرسال الأول في المصدر لا توجد نسخة واردة من تلك الوحدة لفحصها. لذا قد يكون غياب تبويب تفاصيل الدخول في هذا الحدث أمرًا طبيعيًا لا عطلًا في الواجهة.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-tab-dest",
    title: "No outbound PDU tab at final receipt",
    titleAr: "غياب تبويب وحدة الخروج عند الاستقبال النهائي",
    aliases: [
      "why only inbound pdu details",
      "لماذا تظهر تفاصيل وحدة الدخول فقط",
    ],
    english:
        "A terminating event can show inbound details and no outbound copy of the same PDU. A reply, if generated, is another PDU and appears in its own later events.",
    arabic:
        "قد يعرض حدث الاستقبال النهائي تفاصيل الدخول دون نسخة خروج للوحدة ذاتها. الرد إن أُنشئ وحدة أخرى تظهر في أحداث لاحقة تخصها.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-why-osi",
    title: "OSI explanation versus observed header detail",
    titleAr: "شرح طبقة OSI مقابل تفاصيل الترويسة المعروضة",
    aliases: [
      "OSI explanation versus observed header detail in a classroom simulator",
      "شرح طبقة OSI مقابل تفاصيل الترويسة المعروضة في مختبر المحاكاة التعليمي",
    ],
    english:
        "Use the OSI Model view to read the simulator's explanation of the selected device action and PDU Details for header fields. Neither view is a packet capture from physical wire hardware.",
    arabic:
        "اقرأ من تبويب نموذج OSI تفسير المحاكي لإجراء الجهاز المحدد، ومن تفاصيل الوحدة حقول الترويسة. ولا يمثل أي منهما التقاطًا من وصلة مادية.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-ping-first",
    title: "First simulated echo blocked by neighbor learning",
    titleAr: "صدى المحاكاة الأول قد يتأخر بسبب تعلم الجار",
    aliases: [
      "First simulated echo blocked by neighbor learning in a classroom simulator",
      "صدى المحاكاة الأول قد يتأخر بسبب تعلم الجار في مختبر المحاكاة التعليمي",
    ],
    english:
        "If the first test fails and a later one passes, inspect the earlier neighbor-resolution events before treating it as a configuration correction. Preserve both attempts in the classroom record.",
    arabic:
        "إذا فشل الاختبار الأول ثم نجح آخر فافحص أحداث حل عنوان الجار قبل اعتبار ذلك إصلاحًا في الإعداد. احتفظ بالمحاولتين في سجل المختبر التعليمي.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-request-reply",
    title: "Echo request arrival versus completed echo round trip",
    titleAr: "وصول طلب الصدى مقابل اكتمال رحلة الصدى",
    aliases: [
      "Echo request arrival versus completed echo round trip in a classroom simulator",
      "وصول طلب الصدى مقابل اكتمال رحلة الصدى في مختبر المحاكاة التعليمي",
    ],
    english:
        "A row at the target can be arrival of the request, not return of the reply. Track the reply as its own PDU back to the initiating device to demonstrate the full modeled exchange.",
    arabic:
        "قد يكون صف الوجهة وصول الطلب لا عودة الرد. تتبّع الرد كوحدة مستقلة حتى الجهاز الذي بدأ الطلب لإثبات اكتمال التبادل المحاكى.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate Unicast, Broadcast, and Multicast Traffic",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-l2-chain",
    title: "Switch ingress and egress PDU views for one frame",
    titleAr: "منظورا دخول وخروج إطار واحد عبر المحوّل",
    aliases: [
      "Switch ingress and egress PDU views for one frame in a classroom simulator",
      "منظورا دخول وخروج إطار واحد عبر المحوّل في مختبر المحاكاة التعليمي",
    ],
    english:
        "Compare the inbound and outbound fields at the same event. A normal Layer 2 switch can choose a different egress port without replacing the packet's IP destination or routing it.",
    arabic:
        "قارن حقول الدخول والخروج عند الحدث نفسه. قد يختار محوّل الطبقة الثانية منفذ خروج آخر دون تغيير وجهة حزمة IP أو توجيهها.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-l3-chain",
    title: "Router changes link-layer headers between modeled hops",
    titleAr: "يغيّر الموجّه ترويسة الوصلة بين القفزات المحاكاة",
    aliases: [
      "Router changes link-layer headers between modeled hops in a classroom simulator",
      "يغيّر الموجّه ترويسة الوصلة بين القفزات المحاكاة في مختبر المحاكاة التعليمي",
    ],
    english:
        "Compare ingress and egress at the router: next-link addresses change, while IP endpoints generally remain unless a configured translation applies. Do not infer a new application destination from the changed link-layer header.",
    arabic:
        "قارن الدخول بالخروج على الموجّه: تتغير عناوين الوصلة التالية فيما تبقى عادة عناوين IP الطرفية ما لم توجد ترجمة مضبوطة. لا تستنتج وجهة تطبيق جديدة من تغير ترويسة الوصلة.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-broadcast-copy",
    title: "Broadcast copies in a simulated event list",
    titleAr: "نسخ البث العام في قائمة أحداث المحاكاة",
    aliases: [
      "Broadcast copies in a simulated event list in a classroom simulator",
      "نسخ البث العام في قائمة أحداث المحاكاة في مختبر المحاكاة التعليمي",
    ],
    english:
        "Multiple egress events for one broadcast can represent replication by a switch. Separate the original PDU identity from branch copies when explaining event counts in the worksheet.",
    arabic:
        "قد تمثل عدة أحداث خروج لبث واحد نسخ المحوّل للإطار. ميّز وحدة البيانات الأصلية عن نسخ الفروع عند شرح عدد الأحداث في ورقة المختبر.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate Unicast, Broadcast, and Multicast Traffic",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-drop-reason",
    title: "Read the stopping device before assigning a cause",
    titleAr: "اقرأ جهاز توقف وحدة البيانات قبل تعيين السبب",
    aliases: [
      "Read the stopping device before assigning a cause in a classroom simulator",
      "اقرأ جهاز توقف وحدة البيانات قبل تعيين السبب في مختبر المحاكاة التعليمي",
    ],
    english:
        "If the model shows a dropped PDU, inspect the stopping event, device, implicated layer and stated reason. A drop marker elsewhere on the diagram does not identify the cause by itself.",
    arabic:
        "إذا أظهر النموذج إسقاط الوحدة فافحص حدث التوقف والجهاز والطبقة والسبب المبين. علامة الإسقاط في مكان آخر على الرسم لا تعرّف السبب وحدها.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-tcp-in-path",
    title: "TCP connection establishment events before request data",
    titleAr: "أحداث إنشاء اتصال TCP قبل بيانات الطلب",
    aliases: [
      "TCP connection establishment events before request data in a classroom simulator",
      "أحداث إنشاء اتصال TCP قبل بيانات الطلب في مختبر المحاكاة التعليمي",
    ],
    english:
        "The first transport events of a connection-oriented demonstration can be setup rather than application data. Use protocol and flags to find where the planned payload exchange actually begins.",
    arabic:
        "قد تكون أول أحداث النقل إعدادًا للاتصال لا بيانات للتطبيق. استخدم البروتوكول والأعلام لتحديد بداية تبادل الحمولة المقصودة فعليًا.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Exploration of TCP and UDP",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-udp-built-success",
    title: "A sent UDP event is not delivery confirmation",
    titleAr: "حدث إرسال UDP ليس تأكيد استلام",
    aliases: [
      "A sent UDP event is not delivery confirmation in a classroom simulator",
      "حدث إرسال UDP ليس تأكيد استلام في مختبر المحاكاة التعليمي",
    ],
    english:
        "A sender-side event shows that the model emitted a datagram. To demonstrate one-way delivery in a classroom scenario, find its matching destination event rather than assuming a transport acknowledgment.",
    arabic:
        "يبين حدث المرسل أن النموذج أصدر مخطط بيانات. لإثبات الوصول أحادي الاتجاه اعثر على حدث الوجهة المطابق بدل افتراض إقرار استلام من طبقة النقل.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Exploration of TCP and UDP",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-flattened",
    title: "Flattened simulator links conceal real cabling components",
    titleAr: "روابط المحاكي المبسطة تخفي مكونات الكابلات الواقعية",
    aliases: [
      "Flattened simulator links conceal real cabling components in a classroom simulator",
      "روابط المحاكي المبسطة تخفي مكونات الكابلات الواقعية في مختبر المحاكاة التعليمي",
    ],
    english:
        "One drawn link can stand for patch leads, a passive panel and a horizontal run in a physical lab. Preserve the logical adjacency mapping without assuming every physical component is drawn.",
    arabic:
        "قد تمثل وصلة مرسومة واحدة أسلاك توصيل ولوحة سلبية وتمديدًا أفقيًا في المختبر المادي. حافظ على مطابقة الجوار المنطقي دون افتراض رسم كل مكون مادي.",
    sourceLabel:
        "GNS3 documentation — Getting Started and Switching and GNS3, with classroom translation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-screen-equivalence",
    title: "A matching screenshot does not prove equivalent networking",
    titleAr: "تطابق اللقطات لا يثبت تكافؤ الشبكتين",
    aliases: [
      "A matching screenshot does not prove equivalent networking in a classroom simulator",
      "تطابق اللقطات لا يثبت تكافؤ الشبكتين في مختبر المحاكاة التعليمي",
    ],
    english:
        "When two representations look alike, compare exact endpoints, interface modes and routing boundaries. Similar positions or line colors are not evidence of equivalent forwarding.",
    arabic:
        "عند تشابه التمثيلين قارن الأطراف المحددة وأنماط الواجهات وحدود التوجيه. تشابه الأماكن أو ألوان الخطوط لا يدل على تكافؤ التمرير.",
    sourceLabel:
        "GNS3 documentation — Getting Started and Switching and GNS3, with classroom translation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-vlan-v-subnet",
    title: "Same subnet label does not prove the same bridge domain",
    titleAr: "تشابه اسم الشبكة الفرعية لا يثبت نطاق تبديل واحدًا",
    aliases: [
      "Same subnet label does not prove the same bridge domain in a classroom simulator",
      "تشابه اسم الشبكة الفرعية لا يثبت نطاق تبديل واحدًا في مختبر المحاكاة التعليمي",
    ],
    english:
        "During translation, record Layer 2 VLAN membership separately from IP addressing. Matching subnet labels on the drawing cannot show which virtual ports share a bridge domain.",
    arabic:
        "خلال الترجمة بين المختبرات وثّق عضوية VLAN في الطبقة الثانية منفصلة عن العنونة. تطابق أسماء الشبكات الفرعية في الرسم لا يكشف المنافذ المشتركة في نطاق تبديل واحد.",
    sourceLabel:
        "GNS3 documentation — Getting Started and Switching and GNS3, with classroom translation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-trunk-map",
    title: "Access and trunk intent when translating a lab",
    titleAr: "نية منافذ الوصول والوصلات الجذعية عند نقل المختبر",
    aliases: [
      "Access and trunk intent when translating a lab in a classroom simulator",
      "نية منافذ الوصول والوصلات الجذعية عند نقل المختبر في مختبر المحاكاة التعليمي",
    ],
    english:
        "Carry over native or untagged behavior, permitted tagged VLANs and access membership, not just a cable between switch icons. Check ingress and egress roles at both ends.",
    arabic:
        "انقل سلوك الشبكة غير الموسومة أو الأصلية والشبكات الموسومة المسموحة وعضوية الوصول، لا مجرد كابل بين رمزي محوّلين. افحص دور الدخول والخروج عند الطرفين.",
    sourceLabel:
        "GNS3 documentation — Getting Started and Switching and GNS3, with classroom translation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-bond-map",
    title: "Link bundle abstraction versus individual members",
    titleAr: "تجريد حزمة الوصلات مقابل أعضائها",
    aliases: [
      "Link bundle abstraction versus individual members in a classroom simulator",
      "تجريد حزمة الوصلات مقابل أعضائها في مختبر المحاكاة التعليمي",
    ],
    english:
        "One logical aggregate can correspond to multiple physical or virtual ports. If a compact model shows one line, it cannot by itself demonstrate member loss, hashing, or renegotiation.",
    arabic:
        "قد يمثل التجميع المنطقي عدة منافذ مادية أو افتراضية. إذا رسم النموذج خطًا واحدًا فلا يشرح وحده فقد عضو أو توزيع التدفقات أو إعادة التفاوض.",
    sourceLabel:
        "GNS3 documentation — Getting Started and Switching and GNS3, with classroom translation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-platform-map",
    title: "Different image names can express the same lab role",
    titleAr: "قد تعبر صور أجهزة مختلفة عن الدور المختبري نفسه",
    aliases: [
      "Different image names can express the same lab role in a classroom simulator",
      "قد تعبر صور أجهزة مختلفة عن الدور المختبري نفسه في مختبر المحاكاة التعليمي",
    ],
    english:
        "Map the lab role and required capabilities before choosing a virtual template. A router icon alike across platforms does not guarantee equivalent port types, options, or implemented features.",
    arabic:
        "طابق دور الجهاز والقدرات اللازمة قبل اختيار القالب الافتراضي. رمز موجّه متشابه في منصتين لا يضمن تكافؤ أنواع المنافذ أو الخيارات أو الميزات المنفذة.",
    sourceLabel:
        "GNS3 documentation — Getting Started and Switching and GNS3, with classroom translation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-bridge-image",
    title: "Built-in bridge versus virtual switch image",
    titleAr: "الجسر المدمج مقابل صورة محوّل افتراضي",
    aliases: [
      "Built-in bridge versus virtual switch image in a classroom simulator",
      "الجسر المدمج مقابل صورة محوّل افتراضي في مختبر المحاكاة التعليمي",
    ],
    english:
        "A simple simulated bridge and a system image can satisfy a basic connectivity exercise while exposing different control-plane behavior. Verify which device type the worksheet requires.",
    arabic:
        "قد يحقق جسر محاكى بسيط وصورة نظام تمرين اتصال أساسي رغم اختلاف سلوك التحكم المعروض. تحقق من نوع الجهاز الذي تتطلبه ورقة المختبر.",
    sourceLabel: "GNS3 documentation — Switching and GNS3",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-console-role",
    title: "Console adjacency is not a data-path link",
    titleAr: "مجاورة منفذ التحكم ليست وصلة لمسار البيانات",
    aliases: [
      "Console adjacency is not a data-path link in a classroom simulator",
      "مجاورة منفذ التحكم ليست وصلة لمسار البيانات في مختبر المحاكاة التعليمي",
    ],
    english:
        "In a classroom translation keep management and console access distinct from the packet-forwarding topology. Seeing a console connection is not proof that usable paths exist for test frames.",
    arabic:
        "عند نقل المختبر افصل وصول الإدارة والتحكم عن مخطط تمرير الحزم. ظهور اتصال بوحدة التحكم لا يثبت وجود مسار صالح لإطارات الاختبار.",
    sourceLabel:
        "GNS3 documentation — Getting Started and Switching and GNS3, with classroom translation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-port-renumber",
    title: "Port renumbering must update both ends of lab evidence",
    titleAr: "إعادة ترقيم المنافذ تتطلب تحديث الدليل عند الطرفين",
    aliases: [
      "Port renumbering must update both ends of lab evidence in a classroom simulator",
      "إعادة ترقيم المنافذ تتطلب تحديث الدليل عند الطرفين في مختبر المحاكاة التعليمي",
    ],
    english:
        "Maintain an explicit old-to-new interface map when a virtual image enumerates ports differently. Match each link endpoint and each relevant configuration reference rather than copying port numbers blindly.",
    arabic:
        "احتفظ بمطابقة صريحة بين أسماء الواجهات القديمة والجديدة إذا رقّمت صورة افتراضية المنافذ بشكل مختلف. طابق طرفي كل وصلة ومراجع الإعداد بدل نسخ الأرقام بلا مراجعة.",
    sourceLabel:
        "GNS3 documentation — Getting Started and Switching and GNS3, with classroom translation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-hybrid-hops",
    title: "Virtual translation can hide or add a network hop",
    titleAr: "قد يخفي النقل الافتراضي قفزة أو يضيفها",
    aliases: [
      "Virtual translation can hide or add a network hop in a classroom simulator",
      "قد يخفي النقل الافتراضي قفزة أو يضيفها في مختبر المحاكاة التعليمي",
    ],
    english:
        "An inserted virtual bridge preserves a Layer 2 boundary differently from a router step. When comparing traces, identify which nodes actually route IP instead of treating every graphical intermediate as an IP hop.",
    arabic:
        "الجسر الافتراضي يحافظ على حدود الطبقة الثانية بطريقة مختلفة عن الموجّه. عند مقارنة المسارات حدّد أي العقد توجه IP ولا تعامل كل وسيط مرسوم كقفزة IP.",
    sourceLabel:
        "GNS3 documentation — Getting Started and Switching and GNS3, with classroom translation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-cable-abstraction",
    title: "Virtual carrier indication cannot diagnose optics",
    titleAr: "حالة الوصلة الافتراضية لا تشخص الألياف",
    aliases: [
      "Virtual carrier indication cannot diagnose optics in a classroom simulator",
      "حالة الوصلة الافتراضية لا تشخص الألياف في مختبر المحاكاة التعليمي",
    ],
    english:
        "An up indication in a software lab describes the simulated or virtual link. It does not prove optical levels, polarity, physical connector cleanliness or electrical negotiation on a hardware bench.",
    arabic:
        "تشير حالة مرفوعة في المختبر البرمجي إلى رابط افتراضي أو محاكى. لا تثبت مستويات الضوء أو القطبية أو نظافة الموصل أو التفاوض الكهربائي في مختبر مادي.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-asic-offload",
    title: "Unsupported silicon feature in a virtual image",
    titleAr: "ميزة عتادية غير مدعومة في صورة افتراضية",
    aliases: [
      "Unsupported silicon feature in a virtual image in a classroom simulator",
      "ميزة عتادية غير مدعومة في صورة افتراضية في مختبر المحاكاة التعليمي",
    ],
    english:
        "Features implemented in switching hardware may not be available unless the vendor provides a software implementation. Confirm the image's support before marking a missing behavior as configuration error.",
    arabic:
        "قد لا تتوفر الميزات المنفذة في عتاد التبديل ما لم يوفر المزود تنفيذًا برمجيًا. راجع دعم الصورة قبل وصف غياب السلوك بأنه خطأ إعداد.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-virtual-platform",
    title: "Virtual success and hardware support are separate verdicts",
    titleAr: "نجاح البيئة الافتراضية ودعم العتاد حكمان منفصلان",
    aliases: [
      "Virtual success and hardware support are separate verdicts in a classroom simulator",
      "نجاح البيئة الافتراضية ودعم العتاد حكمان منفصلان في مختبر المحاكاة التعليمي",
    ],
    english:
        "A virtual implementation can validate supported logic without confirming the exact physical chassis, line card or forwarding limits. Keep hardware confirmation as an independent requirement.",
    arabic:
        "قد يثبت التنفيذ الافتراضي منطقًا مدعومًا دون تأكيد الهيكل المادي أو بطاقة الخط أو حدود التمرير. احتفظ بتأكيد العتاد كمتطلب مستقل.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-silicon-reject",
    title: "Accepted configuration but missing hardware behavior",
    titleAr: "قبول الإعداد مع غياب السلوك العتادي",
    aliases: [
      "virtual command accepted but no forwarding feature",
      "أمر افتراضي مقبول لكن ميزة التمرير غائبة",
    ],
    english:
        "Configuration syntax and data-plane support are separate. Verify the exact simulator image and capability documentation when a command is accepted but no corresponding behavior is modeled.",
    arabic:
        "تختلف صحة صيغة الإعداد عن دعم مستوى البيانات. راجع صورة المحاكي المعينة ووثائق قدراتها إذا قُبل أمر ولم يظهر السلوك المقابل في النموذج.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-parser-negative",
    title: "Unsupported CLI syntax is not a protocol verdict",
    titleAr: "غياب صيغة أمر لا يحكم على البروتوكول",
    aliases: [
      "Unsupported CLI syntax is not a protocol verdict in a classroom simulator",
      "غياب صيغة أمر لا يحكم على البروتوكول في مختبر المحاكاة التعليمي",
    ],
    english:
        "A rejected example command can reflect device image, release, or feature vocabulary. Establish whether the lab supports the behavior before concluding that the intended protocol design is wrong.",
    arabic:
        "قد يرجع رفض أمر مثالي إلى صورة الجهاز أو الإصدار أو صيغة الميزة. تحقق من دعم المختبر للسلوك قبل الحكم على تصميم البروتوكول المقصود بالخطأ.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-different-templates",
    title: "Feature behavior across images with similar release names",
    titleAr: "سلوك الميزات بين صور تحمل أسماء إصدارات متشابهة",
    aliases: [
      "Feature behavior across images with similar release names in a classroom simulator",
      "سلوك الميزات بين صور تحمل أسماء إصدارات متشابهة في مختبر المحاكاة التعليمي",
    ],
    english:
        "Identify image family and release together. Features provided by a virtual router or switch image can differ from similarly numbered physical products or another virtual template.",
    arabic:
        "حدد عائلة الصورة وإصدارها معًا. قد تختلف ميزات صورة موجّه أو محوّل افتراضي عما توفره أجهزة مادية بإصدار مشابه أو قالب افتراضي آخر.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-resource-host",
    title: "Host load can shift a virtual lab timeline",
    titleAr: "حمل المضيف قد يغيّر الجدول الزمني للمختبر الافتراضي",
    aliases: [
      "Host load can shift a virtual lab timeline in a classroom simulator",
      "حمل المضيف قد يغيّر الجدول الزمني للمختبر الافتراضي في مختبر المحاكاة التعليمي",
    ],
    english:
        "When timing shifts while configuration stays fixed, note simulator workload and host scheduling. Validate protocol order independently; do not treat elapsed wall time from an overloaded VM as physical-device convergence.",
    arabic:
        "إذا تغيّر الزمن مع ثبات الإعداد فدوّن حمل المحاكي وجدولة المضيف. تحقق من ترتيب البروتوكول مستقلًا ولا تعتبر زمن جهاز افتراضي مثقل قياسًا لتقارب جهاز مادي.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-clock-modes",
    title: "Instruction counting is not cycle accuracy",
    titleAr: "عد التعليمات ليس محاكاة دقيقة للدورات",
    aliases: ["qemu icount cycle accurate", "هل عد تعليمات QEMU يماثل الدورات"],
    english:
        "QEMU instruction counting can help deterministic execution but does not model the real cost of each instruction. Stable repetitions do not make the virtual timing equivalent to device silicon.",
    arabic:
        "قد يساعد عد التعليمات في QEMU على ثبات التكرار لكنه لا يمثل الكلفة الفعلية لكل تعليمة. تكرار النتائج بثبات لا يجعل زمن البيئة الافتراضية مكافئًا لعتاد الجهاز.",
    sourceLabel: "QEMU documentation — TCG Instruction Counting and Invocation",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-clock-pause",
    title: "Suspended virtual time versus elapsed classroom time",
    titleAr: "الزمن الافتراضي الموقوف مقابل زمن المختبر المنقضي",
    aliases: [
      "Suspended virtual time versus elapsed classroom time in a classroom simulator",
      "الزمن الافتراضي الموقوف مقابل زمن المختبر المنقضي في مختبر المحاكاة التعليمي",
    ],
    english:
        "A guest clock can be configured to use virtual time rather than host time. Record pauses and clock mode before comparing timestamps across a resumed emulated exercise and a physical bench.",
    arabic:
        "يمكن ضبط ساعة الضيف على زمن افتراضي بدل زمن المضيف. سجل التوقفات ونمط الساعة قبل مقارنة أوقات تمرين محاكاة مستأنف بمختبر مادي.",
    sourceLabel: "QEMU documentation — TCG Instruction Counting and Invocation",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-packet-bulk",
    title: "Bursts observed in virtual capture may reflect scheduling",
    titleAr: "قد يعكس تجمع الحزم في الالتقاط الافتراضي جدولة المضيف",
    aliases: [
      "Bursts observed in virtual capture may reflect scheduling in a classroom simulator",
      "قد يعكس تجمع الحزم في الالتقاط الافتراضي جدولة المضيف في مختبر المحاكاة التعليمي",
    ],
    english:
        "Software timestamps can bunch when execution resumes after scheduling delay. Check capture placement and host load before attributing the burst solely to a physical queue or traffic shaper.",
    arabic:
        "قد تتجمع الطوابع البرمجية عند استئناف التنفيذ بعد تأخير الجدولة. افحص موضع الالتقاط وحمل المضيف قبل نسب الدفعة بالكامل لطابور مادي أو مشكّل للحركة.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-same-speed",
    title: "Same configured speed does not guarantee same throughput",
    titleAr: "ضبط السرعة نفسها لا يضمن معدل النقل نفسه",
    aliases: [
      "Same configured speed does not guarantee same throughput in a classroom simulator",
      "ضبط السرعة نفسها لا يضمن معدل النقل نفسه في مختبر المحاكاة التعليمي",
    ],
    english:
        "A virtual interface speed attribute and a physical interface's negotiated rate have different meanings. Do not use matching labels to assert equal forwarding capacity or queue behavior.",
    arabic:
        "تختلف دلالة خاصية سرعة واجهة افتراضية عن المعدل المتفاوض عليه في واجهة مادية. تشابه القيم الظاهرة لا يثبت تكافؤ سعة التمرير أو سلوك الطوابير.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-switch-fabric",
    title: "VM interface counters cannot certify ASIC fabric behavior",
    titleAr: "عدادات واجهة افتراضية لا تثبت سلوك عتاد التبديل",
    aliases: [
      "VM interface counters cannot certify ASIC fabric behavior in a classroom simulator",
      "عدادات واجهة افتراضية لا تثبت سلوك عتاد التبديل في مختبر المحاكاة التعليمي",
    ],
    english:
        "Virtual counters can be useful in supported exercises but cannot establish physical buffer pressure or loss modes absent from the model. Classify which counts are implemented before comparing them.",
    arabic:
        "تفيد العدادات الافتراضية في التمارين المدعومة، لكنها لا تثبت ضغط المخازن المادية أو أشكال الفقد الغائبة من النموذج. حدد العدادات المنفذة قبل مقارنتها.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-modeled-impairment",
    title: "Configured link impairment is not measured impairment",
    titleAr: "إعاقة الوصلة المضبوطة ليست إعاقة مقاسة",
    aliases: [
      "Configured link impairment is not measured impairment in a classroom simulator",
      "إعاقة الوصلة المضبوطة ليست إعاقة مقاسة في مختبر المحاكاة التعليمي",
    ],
    english:
        "An explicit delay or loss setting is a scenario input. Report it as configured and separately report what the receiver observes; implementation limits and platform overhead can affect the observed result.",
    arabic:
        "إعداد التأخير أو الفقد مدخل للسيناريو. اذكره كقيمة مضبوطة وأبلغ منفصلًا عن رصد المستقبل؛ قد تؤثر حدود التنفيذ وعبء المنصة على النتيجة المرصودة.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-aggregate-interfaces",
    title: "Counters from virtual bridge and guest port overlap",
    titleAr: "قد تتداخل عدادات الجسر الافتراضي ومنفذ الضيف",
    aliases: [
      "Counters from virtual bridge and guest port overlap in a classroom simulator",
      "قد تتداخل عدادات الجسر الافتراضي ومنفذ الضيف في مختبر المحاكاة التعليمي",
    ],
    english:
        "The same lab frame can be counted at more than one logical boundary. Record the measurement layer and attachment point rather than summing guest port and virtual bridge totals as unique traffic.",
    arabic:
        "قد يُعد إطار المختبر نفسه عند أكثر من حد منطقي. سجل طبقة القياس ونقطة الاتصال ولا تجمع إجماليات منفذ الضيف والجسر الافتراضي باعتبارها حركة فريدة.",
    sourceLabel:
        "RFC 2863 — Interfaces Group MIB; classroom measurement guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-unknown-zero",
    title: "Unavailable simulated counter is not measured zero",
    titleAr: "العداد غير المتوفر في المحاكاة ليس صفرًا مقاسًا",
    aliases: [
      "Unavailable simulated counter is not measured zero in a classroom simulator",
      "العداد غير المتوفر في المحاكاة ليس صفرًا مقاسًا في مختبر المحاكاة التعليمي",
    ],
    english:
        "An unimplemented, unshown, or reset counter cannot prove absence of errors. Record unavailable separately from zero and verify that the source observes the defect you are trying to measure.",
    arabic:
        "لا يثبت غياب عداد غير منفذ أو غير معروض أو معاد ضبطه غياب الأخطاء. ميّز غير المتوفر عن الصفر وتحقق من أن المصدر يرصد الظاهرة المقاسة.",
    sourceLabel:
        "RFC 2863 — Interfaces Group MIB; classroom measurement guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-counter-basis",
    title: "Packets in a GUI trace versus background interface traffic",
    titleAr: "حزم التتبع الرسومي مقابل حركة الواجهة الخلفية",
    aliases: [
      "Packets in a GUI trace versus background interface traffic in a classroom simulator",
      "حزم التتبع الرسومي مقابل حركة الواجهة الخلفية في مختبر المحاكاة التعليمي",
    ],
    english:
        "Event lists can be filtered to one exchange while an interface total counts additional control traffic. Start with events in scope and do not infer packet-loss from raw totals differing.",
    arabic:
        "يمكن تصفية قائمة الأحداث لتبادل واحد فيما يشمل إجمالي الواجهة حركة تحكم إضافية. ابدأ بالأحداث الداخلة في النطاق ولا تستنتج فقدًا من اختلاف المجاميع الخام.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-snapshot-stale",
    title: "Route snapshot captured after the modeled packet",
    titleAr: "لقطة جدول التوجيه التقطت بعد مرور الحزمة المحاكاة",
    aliases: [
      "packet arrived before the routing snapshot",
      "مرت الحزمة قبل لقطة التوجيه",
    ],
    english:
        "The selected table describes its capture time, not necessarily the forwarding state when an earlier PDU crossed. Record the event time and bracket it with table readings where practical.",
    arabic:
        "يصف الجدول لحظة التقاطه لا حالة التمرير بالضرورة عند عبور وحدة سابقة. سجل زمن الحدث وأحطه بقراءتين للجدول متى أمكن.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer PDU event evidence; classroom correlation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-view-v-forwarding",
    title: "Route selection evidence versus forwarding evidence",
    titleAr: "دليل اختيار الطريق مقابل دليل التمرير",
    aliases: [
      "Route selection evidence versus forwarding evidence in a classroom simulator",
      "دليل اختيار الطريق مقابل دليل التمرير في مختبر المحاكاة التعليمي",
    ],
    english:
        "A routing-table entry shows a control decision at one view. For the actual modeled flow also observe the forwarding outcome and the selected outgoing interface, without assuming instant synchronization of views.",
    arabic:
        "يبين مدخل التوجيه قرار التحكم في مشاهدة معينة. راقب أيضًا نتيجة تمرير التدفق المحاكى وواجهة خروجه، دون افتراض مزامنة فورية بين المشاهد المختلفة.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-refresh-v-sample",
    title: "Screen refresh is not a network event timestamp",
    titleAr: "تحديث الشاشة ليس طابعًا زمنيًا لحدث الشبكة",
    aliases: [
      "Screen refresh is not a network event timestamp in a classroom simulator",
      "تحديث الشاشة ليس طابعًا زمنيًا لحدث الشبكة في مختبر المحاكاة التعليمي",
    ],
    english:
        "A table can refresh after the underlying state changed. In a classroom discrepancy, correlate the simulator event sequence and source timestamp rather than ordering packets by screenshot capture time.",
    arabic:
        "قد يتحدث الجدول بعد تغير الحالة الفعلية. اربط في التشخيص التعليمي ترتيب أحداث المحاكي والطابع المقدم من المصدر ولا ترتب الحزم بزمن أخذ لقطة الشاشة.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer PDU event evidence; classroom correlation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-equal-time",
    title: "Events sharing a displayed timestamp can be ordered",
    titleAr: "قد تترتب أحداث تعرض طابعًا زمنيًا متساويًا",
    aliases: [
      "Events sharing a displayed timestamp can be ordered in a classroom simulator",
      "قد تترتب أحداث تعرض طابعًا زمنيًا متساويًا في مختبر المحاكاة التعليمي",
    ],
    english:
        "Display precision can hide small differences. Use the recorded event ordering and device handoff to discuss what happened first rather than treating identical visible times as simultaneous proof.",
    arabic:
        "قد تخفي دقة العرض فروقًا صغيرة. استخدم الترتيب المسجل وانتقال الحدث بين الأجهزة لشرح السابق، لا تطابق الزمن المعروض باعتباره دليل تزامن.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-capture-boundary",
    title: "Guest-side capture versus simulated device ingress",
    titleAr: "التقاط الضيف مقابل دخول الجهاز المحاكى",
    aliases: [
      "Guest-side capture versus simulated device ingress in a classroom simulator",
      "التقاط الضيف مقابل دخول الجهاز المحاكى في مختبر المحاكاة التعليمي",
    ],
    english:
        "Two capture points may bracket a bridge or virtual interface. Assign each trace to its attachment and direction so absence on one side is not attributed to the wrong device.",
    arabic:
        "قد تقع نقطتا التقاط على جانبي جسر أو واجهة افتراضية. اربط كل تتبع بموضعه واتجاهه حتى لا تنسب الغياب عند أحد الجانبين للجهاز الخطأ.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer PDU event evidence; classroom correlation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-scenario-barrier",
    title: "Stabilize the intended starting condition before stepping",
    titleAr: "تثبيت حالة البدء المقصودة قبل التقدم",
    aliases: [
      "Stabilize the intended starting condition before stepping in a classroom simulator",
      "تثبيت حالة البدء المقصودة قبل التقدم في مختبر المحاكاة التعليمي",
    ],
    english:
        "If an exercise starts after routing or learning settles, document that precondition separately. Starting from a fresh uninitialized lab answers a different question even with the same topology file.",
    arabic:
        "إذا بدأ التمرين بعد استقرار التوجيه أو التعلم فوثّق الشرط أولًا. البدء من بيئة غير مهيأة يجيب عن سؤال مختلف ولو استعملت ملف المخطط نفسه.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-record-stop",
    title: "A useful evidence stop before the complete result",
    titleAr: "نقطة توقف مفيدة قبل اكتمال النتيجة",
    aliases: [
      "A useful evidence stop before the complete result in a classroom simulator",
      "نقطة توقف مفيدة قبل اكتمال النتيجة في مختبر المحاكاة التعليمي",
    ],
    english:
        "Capture the last matching incoming event and the first clearly changed or missing outgoing event. Include device and fields; this is more reproducible than a screenshot of the whole topology alone.",
    arabic:
        "وثّق آخر حدث دخول مطابق وأول حدث خروج تغير بوضوح أو غاب. اذكر الجهاز والحقول ليكون الدليل أسهل للتكرار من لقطة للمخطط كاملًا وحدها.",
    sourceLabel:
        "Cisco Networking Academy — Packet Tracer: Investigate the TCP/IP and OSI Models in Action",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-share-manifest",
    title: "Evidence bundle for a classroom simulator handoff",
    titleAr: "حزمة أدلة لتسليم مختبر محاكاة تعليمي",
    aliases: [
      "Evidence bundle for a classroom simulator handoff in a classroom simulator",
      "حزمة أدلة لتسليم مختبر محاكاة تعليمي في مختبر المحاكاة التعليمي",
    ],
    english:
        "Give the lab revision, device image families and versions, declared starting state, evidence captures, and action order. Remove unrelated files and do not distribute device images unless authorized.",
    arabic:
        "أرفق مراجعة المختبر وعائلات صور الأجهزة وإصداراتها وحالة البدء واللقطات وترتيب الإجراءات. استبعد الملفات غير المرتبطة ولا توزع صور الأجهزة دون إذن.",
    sourceLabel:
        "GNS3 documentation — Getting Started and Switching and GNS3, with classroom translation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-reopen-startup",
    title: "Saved lab file versus saved device startup configuration",
    titleAr: "ملف المختبر المحفوظ مقابل إعداد بدء الجهاز المحفوظ",
    aliases: [
      "Saved lab file versus saved device startup configuration in a classroom simulator",
      "ملف المختبر المحفوظ مقابل إعداد بدء الجهاز المحفوظ في مختبر المحاكاة التعليمي",
    ],
    english:
        "Saving a Packet Tracer topology file and saving the device configuration are separate checks. On a supported IOS lab device, copy running-config to startup-config before an intentional reload and confirm the expected startup settings. Saving the .pkt or seeing links reopen does not by itself prove the device will boot with all changes.",
    arabic:
        "حفظ ملف طوبولوجيا Packet Tracer وفحص حفظ إعداد الجهاز أمران منفصلان. على جهاز IOS مختبري يدعم ذلك انسخ running-config إلى startup-config قبل إعادة تشغيل مقصودة وتحقق من الإعدادات المتوقعة. حفظ ملف .pkt أو عودة ظهور الروابط وحده لا يثبت أن الجهاز يبدأ بكل التغييرات.",
    sourceLabel:
        "GNS3 documentation — Getting Started and Switching and GNS3, with classroom translation guidance",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-model-not-recreate",
    title: "Do not retune the physical lab just to match the model",
    titleAr: "لا تعِد ضبط المختبر المادي لمجرد مطابقة النموذج",
    aliases: [
      "Do not retune the physical lab just to match the model in a classroom simulator",
      "لا تعِد ضبط المختبر المادي لمجرد مطابقة النموذج في مختبر المحاكاة التعليمي",
    ],
    english:
        "If the traces disagree, log the smallest evidence difference and check model support. Change a physical training setup only when the written requirement says it is wrong, not simply to imitate a screenshot.",
    arabic:
        "إذا اختلفت الأدلة سجّل أصغر فرق وتحقق من دعم النموذج. غيّر المختبر المادي إذا خالف المتطلب المكتوب لا لمجرد تقليد لقطة شاشة للمحاكاة.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-three-column",
    title: "Classroom worksheet with three evidence columns",
    titleAr: "ورقة مختبر بثلاثة أعمدة للأدلة",
    aliases: [
      "Classroom worksheet with three evidence columns in a classroom simulator",
      "ورقة مختبر بثلاثة أعمدة للأدلة في مختبر المحاكاة التعليمي",
    ],
    english:
        "Label expected protocol behavior, simulator observation, and physical bench observation separately. An unexecuted or unsupported column remains blank or explicitly unknown rather than inheriting another verdict.",
    arabic:
        "افصل السلوك المتوقع للبروتوكول وملاحظة المحاكي ورصد المختبر المادي. اترك العمود غير المنفذ أو المدعوم فارغًا أو مجهولًا صراحة بدل نقل حكم عمود آخر إليه.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-properties-carried",
    title: "Declare preserved and excluded properties in lab migration",
    titleAr: "تحديد الخصائص المنقولة والمستبعدة عند نقل المختبر",
    aliases: [
      "Declare preserved and excluded properties in lab migration in a classroom simulator",
      "تحديد الخصائص المنقولة والمستبعدة عند نقل المختبر في مختبر المحاكاة التعليمي",
    ],
    english:
        "List what remains equivalent, such as subnets and forwarding boundaries, and what is outside scope, such as chassis optics or hardware queues. Then assess the exercise only against the stated properties.",
    arabic:
        "اكتب ما يبقى مكافئًا مثل الشبكات الفرعية وحدود التمرير، وما يخرج عن النطاق مثل الألياف المادية أو طوابير العتاد. قيّم التمرين مقابل الخصائص المعلنة فقط.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-sim-saturation",
    title: "A virtual scheduling bottleneck can look like cable saturation",
    titleAr: "قد يبدو اختناق الجدولة الافتراضية كتشبع كابل",
    aliases: [
      "A virtual scheduling bottleneck can look like cable saturation in a classroom simulator",
      "قد يبدو اختناق الجدولة الافتراضية كتشبع كابل في مختبر المحاكاة التعليمي",
    ],
    english:
        "If a packet-rate result tracks host CPU load or several unrelated virtual links slow together, treat platform limitations as a candidate. It does not prove a real link is full.",
    arabic:
        "إذا تزامن انخفاض المعدل مع حمل المضيف أو تباطؤ وصلات افتراضية غير مرتبطة، فاعتبر قيود المنصة احتمالًا. لا يثبت ذلك امتلاء وصلة مادية فعلًا.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-link-delay-causality",
    title: "Configured delay demonstrates sequence effects, not PHY fidelity",
    titleAr: "التأخير المضبوط يوضح أثر الترتيب لا دقة الطبقة المادية",
    aliases: [
      "Configured delay demonstrates sequence effects, not PHY fidelity in a classroom simulator",
      "التأخير المضبوط يوضح أثر الترتيب لا دقة الطبقة المادية في مختبر المحاكاة التعليمي",
    ],
    english:
        "A controlled model can demonstrate how slower arrivals affect a protocol, even when it cannot reproduce signal propagation or hardware processing. Phrase the conclusion at the layer actually tested.",
    arabic:
        "قد يبيّن النموذج المضبوط أثر الوصول المتأخر على البروتوكول رغم عجزه عن تمثيل انتشار الإشارة أو المعالجة العتادية. صغ النتيجة ضمن الطبقة المختبرة بالفعل.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
  NetworkStudyEntry(
    id: "simulation-reasoning-mediums-bucket",
    title: "A simulated medium choice is not a physical certification",
    titleAr: "اختيار وسيط افتراضي ليس اعتمادًا ماديًا",
    aliases: [
      "A simulated medium choice is not a physical certification in a classroom simulator",
      "اختيار وسيط افتراضي ليس اعتمادًا ماديًا في مختبر المحاكاة التعليمي",
    ],
    english:
        "The simulator may use interface and cable type to decide whether a modeled connection is permitted. That does not validate measured length, optical budget, connector condition or installation quality.",
    arabic:
        "قد يستعمل المحاكي نوع الواجهة والكابل لتحديد قبول الوصلة المحاكاة. لا يثبت ذلك طول المسار المقاس أو ميزانية الإشارة الضوئية أو حالة الموصل أو جودة التركيب.",
    sourceLabel:
        "Cisco Modeling Labs DevNet — VM Images for CML Labs: hardware abstraction, timing and throughput",
  ),
];
