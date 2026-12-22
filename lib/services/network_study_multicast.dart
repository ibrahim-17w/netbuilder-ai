import 'network_study_entry.dart';

/// Enterprise multicast, IPTV and audio distribution for offline study.
const List<NetworkStudyEntry> networkStudyMulticast = [
  NetworkStudyEntry(
    id: "multicast-include-empty",
    title: "Empty IGMPv3 INCLUDE list",
    titleAr: "قائمة تضمين IGMPv3 الفارغة",
    aliases: [
      "Empty IGMPv3 INCLUDE list in a multicast lab",
      "قائمة تضمين IGMPv3 الفارغة في مختبر البث المتعدد",
    ],
    english:
        "INCLUDE means receive only listed sources. An empty INCLUDE list means no requested sources for that interface and group; it is not a wildcard join.",
    arabic:
        "يعني التضمين استقبال المصادر المدرجة فقط. قائمة التضمين الفارغة تعني عدم طلب أي مصدر لهذه الواجهة والمجموعة، وليست اشتراكًا شاملًا.",
    sourceLabel: "RFC 9776 — IGMPv3",
  ),
  NetworkStudyEntry(
    id: "multicast-exclude-empty",
    title: "Empty source exclusion list",
    titleAr: "قائمة استبعاد المصادر الفارغة",
    aliases: [
      "Empty source exclusion list in a multicast lab",
      "قائمة استبعاد المصادر الفارغة في مختبر البث المتعدد",
    ],
    english:
        "EXCLUDE with an empty list requests all sources for the group when using the any-source service. This is the opposite of INCLUDE with an empty list.",
    arabic:
        "يطلب الاستبعاد بقائمة فارغة استقبال كل مصادر المجموعة عند استخدام الخدمة متعددة المصادر. وهذا عكس التضمين بقائمة فارغة.",
    sourceLabel: "RFC 9776 — IGMPv3",
  ),
  NetworkStudyEntry(
    id: "multicast-host-merge",
    title: "Two local listeners share one membership",
    titleAr: "مستمعان محليان يشتركان في عضوية واجهة واحدة",
    aliases: [
      "Two local listeners share one membership in a multicast lab",
      "مستمعان محليان يشتركان في عضوية واجهة واحدة في مختبر البث المتعدد",
    ],
    english:
        "The host reports combined interface interest for the group. Closing one player does not necessarily remove upstream membership if another socket still needs the stream.",
    arabic:
        "يبلّغ المضيف عن مجموع اهتمام التطبيقات بالمجموعة على الواجهة. قد لا يزيل إغلاق أحد المشغلات العضوية الصاعدة إذا ظل تطبيق آخر يحتاج البث.",
    sourceLabel: "RFC 9776 — IGMPv3",
  ),
  NetworkStudyEntry(
    id: "multicast-query-specific",
    title: "Group-and-source-specific membership query",
    titleAr: "استعلام العضوية المحدد بالمجموعة والمصدر",
    aliases: [
      "Group-and-source-specific membership query in a multicast lab",
      "استعلام العضوية المحدد بالمجموعة والمصدر في مختبر البث المتعدد",
    ],
    english:
        "This query checks whether a particular set of sources is still wanted for a group. It is narrower than a general query for memberships on the link.",
    arabic:
        "يفحص هذا الاستعلام هل ما تزال مجموعة معينة من المصادر مطلوبة لمجموعة بث محددة. وهو أضيق من استعلام العضويات العام على الوصلة.",
    sourceLabel: "RFC 9776 — IGMPv3",
  ),
  NetworkStudyEntry(
    id: "multicast-refresh-v-change",
    title: "Current-state and state-change group reports",
    titleAr: "تقارير الحالة الحالية وتغيّر حالة المجموعة",
    aliases: [
      "Current-state and state-change group reports in a multicast lab",
      "تقارير الحالة الحالية وتغيّر حالة المجموعة في مختبر البث المتعدد",
    ],
    english:
        "A query response can reaffirm current state without implying a new viewer. An unsolicited state-change report describes a local change, so count neither kind as a reliable unique audience metric.",
    arabic:
        "قد يؤكد الرد على الاستعلام الحالة الحالية دون مشاهد جديد. وقد يصف تقرير غير مطلوب تغيرًا محليًا، لذلك لا يُعد أي منهما مقياسًا موثوقًا لعدد المشاهدين الفريدين.",
    sourceLabel: "RFC 9776 — IGMPv3",
  ),
  NetworkStudyEntry(
    id: "multicast-old-group-compat",
    title: "Older listener and group compatibility mode",
    titleAr: "المستمع الأقدم ووضع توافق المجموعة",
    aliases: [
      "Older listener and group compatibility mode in a multicast lab",
      "المستمع الأقدم ووضع توافق المجموعة في مختبر البث المتعدد",
    ],
    english:
        "An older report can change the group's compatibility behavior on that receiver link until the older state expires. Check the observed version before assuming source-aware reporting.",
    arabic:
        "قد يغير تقرير بإصدار أقدم وضع توافق المجموعة على وصلة المستقبل حتى تنتهي الحالة القديمة. تحقق من الإصدار المرصود قبل افتراض وجود تقارير خاصة بالمصدر.",
    sourceLabel: "RFC 9776 — IGMPv3",
  ),
  NetworkStudyEntry(
    id: "multicast-last-member",
    title: "Why a leave waits for the last listener",
    titleAr: "سبب انتظار آخر مستمع بعد المغادرة",
    aliases: [
      "Why a leave waits for the last listener in a multicast lab",
      "سبب انتظار آخر مستمع بعد المغادرة في مختبر البث المتعدد",
    ],
    english:
        "A router can send group or source-specific follow-up queries before stopping forwarding on a shared link; another listener may still want it. Treat this interval as expected until timers and remaining listeners are known.",
    arabic:
        "قد يرسل الموجّه استعلامات متابعة عن المجموعة أو المصدر قبل وقف التمرير على وصلة مشتركة، إذ قد يبقى مستمع آخر. توقع هذه الفترة حتى تتحقق من المؤقتات والمستمعين المتبقين.",
    sourceLabel: "RFC 9776 — IGMPv3",
  ),
  NetworkStudyEntry(
    id: "multicast-querier-backup",
    title: "Report timers across querier handover",
    titleAr: "مؤقتات التقارير أثناء تسليم دور المستعلِم",
    aliases: [
      "Report timers across querier handover in a multicast lab",
      "مؤقتات التقارير أثناء تسليم دور المستعلِم في مختبر البث المتعدد",
    ],
    english:
        "Check the selected querier and last general query on the receiver LAN. Election and timeout take time; a second configured router does not imply two active query schedules.",
    arabic:
        "تحقق من المستعلِم المنتخب وآخر استعلام عام على شبكة المستقبل. يحتاج الانتخاب وانتهاء المؤقت إلى وقت؛ وجود موجّهين مضبوطين لا يعني وجود جدولَي استعلام نشطين.",
    sourceLabel: "RFC 9776 — IGMPv3",
  ),
  NetworkStudyEntry(
    id: "multicast-mld-control",
    title: "MLD uses ICMPv6 control messages",
    titleAr: "يستخدم MLD رسائل تحكم ICMPv6",
    aliases: [
      "MLD uses ICMPv6 control messages in a multicast lab",
      "يستخدم MLD رسائل تحكم ICMPv6 في مختبر البث المتعدد",
    ],
    english:
        "IPv6 MLD messages are part of ICMPv6, not IGMP or UDP. Audit expected MLD and media dispositions separately in a lab policy diagram.",
    arabic:
        "رسائل إدارة مستمعي البث في IPv6 جزء من ICMPv6 وليست IGMP أو UDP. راجع في مخطط سياسة المختبر معاملة رسائل العضوية وحزم الوسائط بشكل منفصل.",
    sourceLabel: "RFC 9777 — MLDv2",
  ),
  NetworkStudyEntry(
    id: "multicast-mld-src",
    title: "MLDv2 source filtering on the receiver link",
    titleAr: "ترشيح المصادر في MLDv2 عند وصلة المستقبل",
    aliases: [
      "MLDv2 source filtering on the receiver link in a multicast lab",
      "ترشيح المصادر في MLDv2 عند وصلة المستقبل في مختبر البث المتعدد",
    ],
    english:
        "MLDv2 can report interest in selected sources for an IPv6 group. A correct IPv4 IGMP record by itself does not establish membership for the IPv6 rendition.",
    arabic:
        "يمكن لـ MLDv2 الإبلاغ عن الاهتمام بمصادر مختارة لمجموعة IPv6. لا يثبت سجل IGMP صحيح في IPv4 وجود عضوية للنسخة المرسلة عبر IPv6.",
    sourceLabel: "RFC 9777 — MLDv2",
  ),
  NetworkStudyEntry(
    id: "multicast-mld-scope",
    title: "MLD messages do not build a campus routing tree",
    titleAr: "رسائل MLD لا تبني شجرة توجيه الحرم",
    aliases: [
      "MLD messages do not build a campus routing tree in a multicast lab",
      "رسائل MLD لا تبني شجرة توجيه الحرم في مختبر البث المتعدد",
    ],
    english:
        "MLD maintains IPv6 listener state on the local link. It neither creates a remote receiver registration directly nor proves that a multicast routing tree is complete.",
    arabic:
        "يحفظ MLD حالة مستمعي IPv6 على الوصلة المحلية. لا ينشئ بنفسه تسجيلًا مباشرًا لمستقبل بعيد ولا يثبت اكتمال شجرة توجيه البث.",
    sourceLabel: "RFC 9777 — MLDv2",
  ),
  NetworkStudyEntry(
    id: "multicast-ssm-key",
    title: "SSM identity is the ordered source and group pair",
    titleAr: "هوية SSM هي زوج المصدر والمجموعة",
    aliases: [
      "SSM identity is the ordered source and group pair in a multicast lab",
      "هوية SSM هي زوج المصدر والمجموعة في مختبر البث المتعدد",
    ],
    english:
        "Two source addresses sending to the same group are two distinct SSM channels. Match both fields when comparing a channel catalog, a receiver join and forwarding state.",
    arabic:
        "عنوانا مصدر يرسلان إلى المجموعة نفسها يشكلان قناتين منفصلتين في SSM. طابق الحقلين عند مقارنة دليل القنوات واشتراك المستقبل وحالة التمرير.",
    sourceLabel: "RFC 4607 — Source-Specific Multicast for IP",
  ),
  NetworkStudyEntry(
    id: "multicast-ssm-no-rp",
    title: "No rendezvous point needed for an SSM join",
    titleAr: "لا تحتاج عضوية SSM إلى نقطة التقاء",
    aliases: [
      "No rendezvous point needed for an SSM join in a multicast lab",
      "لا تحتاج عضوية SSM إلى نقطة التقاء في مختبر البث المتعدد",
    ],
    english:
        "An SSM receiver supplies the named source and a routed network can join toward it directly. Troubleshoot source identity, listener signaling and source-facing routing rather than looking for a missing RP.",
    arabic:
        "يحدد مستقبل SSM المصدر، فتستطيع الشبكة الموجّهة الانضمام باتجاهه مباشرة. راجع هوية المصدر وإشارات العضوية والتوجيه نحوه بدل البحث عن نقطة التقاء مفقودة.",
    sourceLabel: "RFC 4607 — Source-Specific Multicast for IP",
  ),
  NetworkStudyEntry(
    id: "multicast-ssm-catalog",
    title: "A source address must reach the IPTV channel catalog",
    titleAr: "عنوان المصدر مطلوب في دليل قنوات IPTV",
    aliases: [
      "A source address must reach the IPTV channel catalog in a multicast lab",
      "عنوان المصدر مطلوب في دليل قنوات IPTV في مختبر البث المتعدد",
    ],
    english:
        "For SSM, delivering only the multicast group is incomplete signaling to the receiver application. The channel description must also tell the app which source to request.",
    arabic:
        "عند استخدام SSM لا يكفي أن يستلم التطبيق عنوان المجموعة وحده. يجب أن يعلم وصف القناة تطبيق الاستقبال بالمصدر الذي سيطلبه أيضًا.",
    sourceLabel: "RFC 4607 — SSM; RFC 4570 — SDP Source Filters",
  ),
  NetworkStudyEntry(
    id: "multicast-pim-not-protocol",
    title: "Protocol independent does not mean route independent",
    titleAr: "استقلال PIM عن البروتوكول لا يعني استقلاله عن المسارات",
    aliases: [
      "Protocol independent does not mean route independent in a multicast lab",
      "استقلال PIM عن البروتوكول لا يعني استقلاله عن المسارات في مختبر البث المتعدد",
    ],
    english:
        "PIM need not depend on one specific unicast routing protocol. It still uses multicast routing information to choose a path back toward a source or RP.",
    arabic:
        "لا يتقيد PIM ببروتوكول توجيه أحادي بعينه، لكنه يظل يستخدم معلومات التوجيه لاختيار المسار العكسي نحو المصدر أو نقطة الالتقاء.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-pim-dr",
    title: "Multiaccess PIM designated-router responsibility",
    titleAr: "مسؤولية الموجّه المعيّن في PIM على وصلة مشتركة",
    aliases: [
      "Multiaccess PIM designated-router responsibility in a multicast lab",
      "مسؤولية الموجّه المعيّن في PIM على وصلة مشتركة في مختبر البث المتعدد",
    ],
    english:
        "The PIM designated router originates tree control on behalf of directly connected listeners or senders as appropriate. It is a different role from the IGMP querier; verify both roles separately.",
    arabic:
        "ينشئ موجّه PIM المعيّن إشارات الشجرة نيابة عن المستمعين أو المرسلين المتصلين مباشرة وفق الحالة. هذا دور مختلف عن مستعلِم IGMP؛ تحقق من الدورين على حدة.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-pim-rp-match",
    title: "Rendezvous mapping per multicast group",
    titleAr: "مطابقة نقطة الالتقاء لكل مجموعة بث",
    aliases: [
      "Rendezvous mapping per multicast group in a multicast lab",
      "مطابقة نقطة الالتقاء لكل مجموعة بث في مختبر البث المتعدد",
    ],
    english:
        "Ordinary any-source routing requires routers to agree on the group-to-RP mapping. Verify the longest applicable group range, not merely that an RP address appears somewhere in the model.",
    arabic:
        "يتطلب التوجيه متعدد المصادر توافق الموجّهات على مطابقة المجموعة بنقطة الالتقاء. تحقق من نطاق المجموعة الأكثر تحديدًا المنطبق، لا من مجرد ظهور عنوان نقطة التقاء في النموذج.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-pim-shared-tree",
    title: "What wildcard group tree state proves",
    titleAr: "ما الذي تثبته حالة شجرة المجموعة العامة",
    aliases: [
      "What wildcard group tree state proves in a multicast lab",
      "ما الذي تثبته حالة شجرة المجموعة العامة في مختبر البث المتعدد",
    ],
    english:
        "In PIM-SM, (*,G) is group-wide shared-tree state rooted at the RP. It is evidence of group interest, not proof that a particular source is transmitting or a receiver has decoded media.",
    arabic:
        "تمثل حالة المجموعة العامة شجرة مشتركة جذرها نقطة الالتقاء. هي دليل اهتمام بالمجموعة وليست إثباتًا لإرسال مصدر بعينه أو فك المستقبل لترميز الوسائط.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-pim-register",
    title: "First-hop registration versus receiver delivery",
    titleAr: "تسجيل الموجّه الأول مقابل تسليم البث للمستقبل",
    aliases: [
      "First-hop registration versus receiver delivery in a multicast lab",
      "تسجيل الموجّه الأول مقابل تسليم البث للمستقبل في مختبر البث المتعدد",
    ],
    english:
        "PIM Register signaling can carry initial source data toward the RP in an any-source model. Registration at the RP and delivered media at a client are separate evidence milestones.",
    arabic:
        "قد تحمل إشارة تسجيل PIM بيانات المصدر الأولى إلى نقطة الالتقاء في النموذج متعدد المصادر. يظل التسجيل هناك ووصول الوسائط إلى العميل مرحلتين منفصلتين لإثبات العمل.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-pim-switch",
    title: "Shared tree versus shortest-path switchover",
    titleAr: "الشجرة المشتركة مقابل الانتقال لأقصر مسار",
    aliases: [
      "Shared tree versus shortest-path switchover in a multicast lab",
      "الشجرة المشتركة مقابل الانتقال لأقصر مسار في مختبر البث المتعدد",
    ],
    english:
        "A PIM-SM receiver-side router may move source traffic from the RP-rooted tree to a source-rooted tree. Compare the active inbound interface and packet counts, not just the existence of two entries.",
    arabic:
        "قد ينقل موجّه جهة المستقبل الحركة من شجرة نقطة الالتقاء إلى شجرة المصدر. قارن الواجهة الواردة النشطة وعدد الحزم لا مجرد وجود مدخلين.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-pim-register-stop",
    title: "Register-Stop does not mean all viewers stop",
    titleAr: "إيقاف التسجيل لا يعني توقف كل المشاهدين",
    aliases: [
      "pim register stop but source still sending",
      "المصدر يرسل رغم إيقاف تسجيل PIM",
    ],
    english:
        "Register-Stop asks the source-side router to stop sending encapsulated Registers for the flow. It can be expected after transition to native forwarding and is not itself evidence of a client outage.",
    arabic:
        "يطلب إيقاف التسجيل من موجّه المصدر التوقف عن إرسال رسائل التسجيل المغلّفة لهذا التدفق. قد يكون متوقعًا بعد الانتقال للتمرير الأصلي ولا يثبت وحده انقطاع خدمة العملاء.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-pim-neighbor",
    title: "PIM Hello visible without a completed tree",
    titleAr: "ظهور Hello في PIM دون اكتمال شجرة البث",
    aliases: [
      "PIM Hello visible without a completed tree in a multicast lab",
      "ظهور Hello في PIM دون اكتمال شجرة البث في مختبر البث المتعدد",
    ],
    english:
        "A PIM neighbor relationship confirms local control adjacency. It does not confirm correct group mapping, an upstream join, a wanted outgoing interface, or successful media delivery.",
    arabic:
        "تؤكد علاقة جوار PIM اتصال مستوى التحكم محليًا. لكنها لا تثبت صحة مطابقة المجموعة أو وجود انضمام صاعد أو واجهة خروج مطلوبة أو وصول الوسائط.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-pim-assert",
    title: "Why only one PIM forwarder wins on a LAN",
    titleAr: "سبب تمرير موجّه PIM واحد على شبكة مشتركة",
    aliases: [
      "duplicate pim forwarders on one lan",
      "موجهان يمرران نفس بث PIM",
    ],
    english:
        "When competing PIM forwarders are detected for the flow on a shared link, Assert can select which one forwards there. That state is separate from election of the designated router.",
    arabic:
        "عند اكتشاف موجّهين يمرران التدفق نفسه على وصلة مشتركة يمكن لآلية Assert اختيار الممرر. تختلف هذه الحالة عن انتخاب الموجّه المعيّن.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-pim-bsr",
    title: "Bootstrap router versus rendezvous point",
    titleAr: "موجّه التمهيد مقابل نقطة الالتقاء",
    aliases: [
      "Bootstrap router versus rendezvous point in a multicast lab",
      "موجّه التمهيد مقابل نقطة الالتقاء في مختبر البث المتعدد",
    ],
    english:
        "The PIM bootstrap router distributes RP information across its scope. An RP is the rendezvous anchor for mapped any-source groups; these roles need not be bound to the same device.",
    arabic:
        "يوزع موجّه التمهيد في PIM معلومات نقاط الالتقاء ضمن نطاقه. ونقطة الالتقاء مرساة الالتقاء للمجموعات المرتبطة بها، وليس لازمًا اجتماع الدورين في جهاز واحد.",
    sourceLabel: "RFC 5059 — PIM Bootstrap Router",
  ),
  NetworkStudyEntry(
    id: "multicast-rpf-upstream",
    title: "The expected RPF interface depends on tree root",
    titleAr: "الواجهة المتوقعة للتحقق العكسي تعتمد على جذر الشجرة",
    aliases: [
      "The expected RPF interface depends on tree root in a multicast lab",
      "الواجهة المتوقعة للتحقق العكسي تعتمد على جذر الشجرة في مختبر البث المتعدد",
    ],
    english:
        "Read RPF toward the RP for shared-tree state and toward the source for source-tree state. A source address lookup alone cannot explain every shared-tree arrival.",
    arabic:
        "اقرأ التحقق من المسار العكسي باتجاه نقطة الالتقاء للشجرة المشتركة وباتجاه المصدر لشجرة المصدر. لا يفسر بحث عنوان المصدر وحده كل حركة تصل على الشجرة المشتركة.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-rpf-delta",
    title: "RPF failure after upstream route migration",
    titleAr: "فشل المسار العكسي بعد ترحيل التوجيه الصاعد",
    aliases: [
      "RPF failure after upstream route migration in a multicast lab",
      "فشل المسار العكسي بعد ترحيل التوجيه الصاعد في مختبر البث المتعدد",
    ],
    english:
        "Compare the packet's observed incoming interface with the modeled RPF interface for the active tree. A new best reverse path can make packets arriving on the older interface fail the check.",
    arabic:
        "قارن واجهة دخول الحزمة المرصودة بالواجهة المتوقعة للتحقق العكسي للشجرة النشطة. قد يجعل مسار عكسي مفضل جديد الحزم الواردة عبر الواجهة القديمة تفشل التحقق.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-rpf-oil",
    title: "Correct RPF but no outgoing interface",
    titleAr: "تحقق عكسي صحيح دون واجهات خروج",
    aliases: [
      "rpf passes but oil empty",
      "التحقق العكسي ناجح وقائمة الخروج فارغة",
    ],
    english:
        "A valid incoming interface can coexist with an empty outgoing list. Look for downstream listener or branch state separately; passing the upstream check cannot create receivers.",
    arabic:
        "قد تكون الواجهة الواردة صالحة فيما تبقى قائمة الخروج فارغة. ابحث بشكل منفصل عن المستمعين أو حالة الفروع التابعة؛ نجاح التحقق الصاعد لا ينشئ مستقبلين.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-boundary-scope",
    title: "Administrative group scope at routed edges",
    titleAr: "نطاق المجموعة الإداري عند الحدود الموجّهة",
    aliases: [
      "Administrative group scope at routed edges in a multicast lab",
      "نطاق المجموعة الإداري عند الحدود الموجّهة في مختبر البث المتعدد",
    ],
    english:
        "An administrative group range is meaningful only when the intended boundaries enforce it. Document the owning domain and avoid treating the address assignment itself as confidentiality.",
    arabic:
        "لا يكون لنطاق المجموعة الإداري أثرٌ إلا إذا فرضته الحدود المقصودة. وثّق النطاق المسؤول ولا تعتبر تخصيص العنوان نفسه وسيلة سرية.",
    sourceLabel: "RFC 2365 — Administratively Scoped IP Multicast",
  ),
  NetworkStudyEntry(
    id: "multicast-scope-ttl",
    title: "IP hop limit versus administrative boundary",
    titleAr: "حد القفزات مقابل النطاق الإداري",
    aliases: [
      "IP hop limit versus administrative boundary in a multicast lab",
      "حد القفزات مقابل النطاق الإداري في مختبر البث المتعدد",
    ],
    english:
        "TTL or hop limit bounds a packet's forwarding distance. Administrative boundaries express where a multicast service belongs and are not equivalent to selecting a small hop count.",
    arabic:
        "يحدّ TTL أو حد القفزات من مسافة تمرير الحزمة. أما الحد الإداري فيحدد نطاق خدمة البث ولا يعادل اختيار عدد قفزات منخفض.",
    sourceLabel: "RFC 2365 — Administratively Scoped IP Multicast",
  ),
  NetworkStudyEntry(
    id: "multicast-boundary-policy",
    title: "Validate viewer and router boundary planes independently",
    titleAr: "تحقق مستقل من مستويات حدود المشاهد والموجّه",
    aliases: [
      "Validate viewer and router boundary planes independently in a multicast lab",
      "تحقق مستقل من مستويات حدود المشاهد والموجّه في مختبر البث المتعدد",
    ],
    english:
        "Map listener control, router tree control and media forwarding to the interfaces where each belongs. Allowing media alone does not prove that membership or routed tree construction works.",
    arabic:
        "وزع تحكم المستمع وتحكم شجرة الموجّهات وتمرير الوسائط على واجهات كل مستوى. مرور الوسائط وحده لا يثبت عمل العضوية أو بناء شجرة التوجيه.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-boundary-negative",
    title: "Lab acceptance for a scoped IPTV service",
    titleAr: "قبول خدمة IPTV محدودة النطاق في المختبر",
    aliases: [
      "Lab acceptance for a scoped IPTV service in a multicast lab",
      "قبول خدمة IPTV محدودة النطاق في المختبر في مختبر البث المتعدد",
    ],
    english:
        "Use a permitted subnet and a separate receiver subnet outside the service zone as a negative control. Record the expected control and media observations for both without testing any live viewers.",
    arabic:
        "استخدم شبكة فرعية مسموحة وأخرى خارج نطاق الخدمة كحالة ضابطة سلبية. سجّل الملاحظات المتوقعة للتحكم والوسائط لكلتيهما دون اختبار مشاهدين فعليين.",
    sourceLabel: "RFC 2365 — Administratively Scoped IP Multicast",
  ),
  NetworkStudyEntry(
    id: "multicast-ssm-no-auth",
    title: "Why a source filter is not viewer authorization",
    titleAr: "لماذا لا يشكّل مرشح المصدر تفويضًا للمشاهد",
    aliases: [
      "Why a source filter is not viewer authorization in a multicast lab",
      "لماذا لا يشكّل مرشح المصدر تفويضًا للمشاهد في مختبر البث المتعدد",
    ],
    english:
        "SSM source filtering selects which sender a receiver asks for. It does not verify viewer entitlements or replace the application's authorization policy.",
    arabic:
        "يحدد ترشيح المصدر في SSM أي مرسل يطلبه المستقبل. لا يتحقق هذا الترشيح من صلاحيات المشاهدة ولا يحل محل سياسة التفويض في التطبيق.",
    sourceLabel: "RFC 4607 — Source-Specific Multicast for IP",
  ),
  NetworkStudyEntry(
    id: "multicast-proxy-direction",
    title: "Upstream and downstream IGMP proxy roles",
    titleAr: "أدوار وكيل IGMP الصاعدة والتابعة",
    aliases: [
      "Upstream and downstream IGMP proxy roles in a multicast lab",
      "أدوار وكيل IGMP الصاعدة والتابعة في مختبر البث المتعدد",
    ],
    english:
        "A proxy behaves as a router toward downstream listeners and as a host upstream. It can aggregate downstream memberships and works in a suitable tree topology, not as a general substitute for multicast routing.",
    arabic:
        "يتصرف الوكيل كموجّه أمام المستمعين التابعين وكمضيف أمام الوصلة الصاعدة. يستطيع دمج العضويات في بنية شجرية مناسبة، لكنه ليس بديلًا عامًا لتوجيه البث.",
    sourceLabel: "RFC 4605 — IGMP/MLD Proxying",
  ),
  NetworkStudyEntry(
    id: "multicast-proxy-aggregation",
    title: "Why two receiver joins can look like one upstream",
    titleAr: "لماذا قد يظهر اشتراكان للمستقبلين كاشتراك صاعد واحد",
    aliases: [
      "Why two receiver joins can look like one upstream in a multicast lab",
      "لماذا قد يظهر اشتراكان للمستقبلين كاشتراك صاعد واحد في مختبر البث المتعدد",
    ],
    english:
        "An IGMP/MLD proxy aggregates compatible membership on its upstream interface. Use the downstream listener table for audience evidence instead of tallying upstream group reports as viewers.",
    arabic:
        "يدمج وكيل العضوية الاشتراكات المتوافقة على واجهته الصاعدة. استخدم جدول المستمعين التابعين بدل عد تقارير المجموعات الصاعدة لقياس عدد المشاهدين.",
    sourceLabel: "RFC 4605 — IGMP/MLD Proxying",
  ),
  NetworkStudyEntry(
    id: "multicast-snoop-router-port",
    title: "Multicast router ports in snooping VLANs",
    titleAr: "منافذ موجّهات البث في شبكات التلصص الافتراضية",
    aliases: [
      "Multicast router ports in snooping VLANs in a multicast lab",
      "منافذ موجّهات البث في شبكات التلصص الافتراضية في مختبر البث المتعدد",
    ],
    english:
        "Switch membership records and discovered multicast-router ports serve different purposes. Correct viewer ports alone do not prove that membership signaling reaches the upstream router port.",
    arabic:
        "تخدم سجلات عضوية المحوّل ومنافذ موجّه البث المكتشفة وظائف مختلفة. صحة منافذ المشاهدين وحدها لا تثبت وصول إشارات العضوية إلى منفذ الموجّه الصاعد.",
    sourceLabel: "RFC 4541 — IGMP and MLD Snooping Considerations",
  ),
  NetworkStudyEntry(
    id: "multicast-snoop-immediate-leave",
    title: "Immediate leave on a shared receiver port",
    titleAr: "المغادرة الفورية على منفذ مستقبل مشترك",
    aliases: [
      "fast leave behind shared switch port",
      "مغادرة سريعة خلف منفذ مشترك",
    ],
    english:
        "Fast leave can remove a shared switch port too soon if it has multiple listeners. Use one-listener assumptions only on links where the design actually guarantees one receiver context.",
    arabic:
        "قد تزيل المغادرة السريعة منفذ محوّل مشتركًا قبل الأوان إذا بقي خلفه عدة مستمعين. لا تفترض وجود مستمع واحد إلا على الوصلات التي يضمن تصميمها ذلك.",
    sourceLabel: "RFC 4541 — IGMP and MLD Snooping Considerations",
  ),
  NetworkStudyEntry(
    id: "multicast-snoop-vlan-key",
    title: "Snooping membership belongs to a bridge VLAN",
    titleAr: "عضوية التلصص مرتبطة بشبكة VLAN محددة",
    aliases: [
      "Snooping membership belongs to a bridge VLAN in a multicast lab",
      "عضوية التلصص مرتبطة بشبكة VLAN محددة في مختبر البث المتعدد",
    ],
    english:
        "Validate group, VLAN, receiver port and address family together. The same named group on another VLAN does not prove that the current receiver port is joined.",
    arabic:
        "تحقق من المجموعة والشبكة الافتراضية ومنفذ المستقبل وعائلة العناوين معًا. ظهور المجموعة نفسها في شبكة افتراضية أخرى لا يثبت اشتراك منفذ المستقبل الحالي.",
    sourceLabel: "RFC 9166 — IGMP/MLD Snooping YANG Model",
  ),
  NetworkStudyEntry(
    id: "multicast-snoop-source-awareness",
    title: "A switch can learn the group and not the source",
    titleAr: "قد يتعلم المحوّل المجموعة دون المصدر",
    aliases: [
      "A switch can learn the group and not the source in a multicast lab",
      "قد يتعلم المحوّل المجموعة دون المصدر في مختبر البث المتعدد",
    ],
    english:
        "A group-only snooping table can forward unwanted sources to the port while a host's source-aware receive state still filters them locally. Verify how much source detail the device exposes.",
    arabic:
        "قد يمرر جدول تلصص يعتمد على المجموعة فقط مصادر غير مطلوبة إلى المنفذ فيما يرشحها المضيف محليًا. تحقق من تفاصيل المصدر التي يوضحها الجهاز.",
    sourceLabel: "RFC 4541 — IGMP and MLD Snooping Considerations",
  ),
  NetworkStudyEntry(
    id: "multicast-snoop-unknown",
    title: "Unknown multicast behavior is not an entitlement rule",
    titleAr: "معاملة البث مجهول العضوية ليست قاعدة للصلاحيات",
    aliases: [
      "Unknown multicast behavior is not an entitlement rule in a multicast lab",
      "معاملة البث مجهول العضوية ليست قاعدة للصلاحيات في مختبر البث المتعدد",
    ],
    english:
        "A switch's unknown multicast handling depends on type and implementation. Do not infer permanent authorization or denial from a single early flooded or missing packet.",
    arabic:
        "تعتمد معاملة البث مجهول العضوية في المحوّل على نوعه وتنفيذه. لا تستنتج إذنًا أو منعًا دائمًا من حزمة مبكرة منتشرة أو غائبة وحدها.",
    sourceLabel: "RFC 4541 — IGMP and MLD Snooping Considerations",
  ),
  NetworkStudyEntry(
    id: "multicast-snoop-control-exception",
    title: "IPv4 link-local multicast range and snooping exceptions",
    titleAr: "نطاق IPv4 متعدد البث المحلي واستثناءات التلصص",
    aliases: [
      "IPv4 link-local multicast range and snooping exceptions in a multicast lab",
      "نطاق IPv4 متعدد البث المحلي واستثناءات التلصص في مختبر البث المتعدد",
    ],
    english:
        "IPv4 multicast in 224.0.0.0/24 is link-local control traffic and has special snooping guidance, distinct from ordinary media-group pruning. Do not evaluate it with an IPTV viewer-port expectation.",
    arabic:
        "البث في النطاق 224.0.0.0/24 حركة تحكم محلية للوصلة وله إرشادات تلصص خاصة تختلف عن تقليم مجموعات الوسائط العادية. لا تقسه بتوقعات منافذ مشاهدة IPTV.",
    sourceLabel: "RFC 4541 — IGMP and MLD Snooping Considerations",
  ),
  NetworkStudyEntry(
    id: "multicast-iptv-branches",
    title: "WAN multicast bandwidth is not viewers times stream rate",
    titleAr: "سعة البث عبر WAN ليست عدد المشاهدين في معدل التدفق",
    aliases: [
      "calculate multicast load across wan",
      "حساب استهلاك البث المتعدد عبر وصلة",
    ],
    english:
        "A shared path carries one copy of a flow until a branch replicates it. Estimate load per WAN segment from distinct flows with downstream interest plus their overhead, not from viewers worldwide.",
    arabic:
        "يحمل المسار المشترك نسخة واحدة من التدفق حتى نقطة التفرع التي تنسخها. قدّر حمل كل مقطع WAN من التدفقات المختلفة المطلوبة بعده وترويساتها، لا من إجمالي عدد المشاهدين.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-iptv-backup",
    title: "Capacity after shifting multicast to a backup link",
    titleAr: "السعة بعد نقل تدفقات البث إلى وصلة احتياطية",
    aliases: [
      "Capacity after shifting multicast to a backup link in a multicast lab",
      "السعة بعد نقل تدفقات البث إلى وصلة احتياطية في مختبر البث المتعدد",
    ],
    english:
        "Build a separate isolated failure scenario and count the distinct groups sharing each surviving WAN segment. A backup link can carry the normal stream mix poorly even if reachability survives.",
    arabic:
        "أنشئ سيناريو انقطاع معزولًا مستقلًا واحسب المجموعات المختلفة التي تتشارك كل مقطع WAN باقٍ. قد تضعف الوصلة الاحتياطية مع مزيج البث رغم استمرار الوصول.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-iptv-channel-change",
    title: "Separate channel change join from first decoded frame",
    titleAr: "فصل تبديل القناة عن فك ترميز أول إطار",
    aliases: [
      "Separate channel change join from first decoded frame in a multicast lab",
      "فصل تبديل القناة عن فك ترميز أول إطار في مختبر البث المتعدد",
    ],
    english:
        "A channel change includes membership and forwarding setup, media arrival, and a decodable starting point. Record these milestones separately so slow playback is not blamed solely on IGMP.",
    arabic:
        "يشمل تبديل القناة إعداد العضوية والتمرير ووصول الوسائط ونقطة بداية قابلة للفك. سجّل هذه المراحل منفصلة حتى لا يُنسب بطء التشغيل إلى IGMP وحده.",
    sourceLabel: "RFC 6285 — Rapid Acquisition of Multicast RTP Sessions",
  ),
  NetworkStudyEntry(
    id: "multicast-iptv-no-viewers",
    title: "No downstream viewers does not mean source stopped",
    titleAr: "غياب المشاهدين التابعين لا يعني توقف المصدر",
    aliases: [
      "No downstream viewers does not mean source stopped in a multicast lab",
      "غياب المشاهدين التابعين لا يعني توقف المصدر في مختبر البث المتعدد",
    ],
    english:
        "A sender can continue transmitting on its first link while intermediate branches are pruned for lack of listeners. Compare where you counted bytes before judging wasted WAN load.",
    arabic:
        "قد يستمر المرسل بالبث على وصلته الأولى فيما تزال الفروع الوسيطة لغياب المستمعين. حدد أين عُدّت البايتات قبل الحكم على ضياع سعة WAN.",
    sourceLabel: "RFC 7761 — PIM Sparse Mode",
  ),
  NetworkStudyEntry(
    id: "multicast-iptv-zap-overlap",
    title: "Temporary overlap between two IPTV channels",
    titleAr: "تداخل مؤقت بين قناتي IPTV",
    aliases: [
      "Temporary overlap between two IPTV channels in a multicast lab",
      "تداخل مؤقت بين قناتي IPTV في مختبر البث المتعدد",
    ],
    english:
        "A viewer may join a new stream before the old membership has aged out. Use per-group timestamps and account for temporary overlap rather than counting both as permanent subscriptions.",
    arabic:
        "قد ينضم المشاهد لبث جديد قبل انتهاء عضوية القناة القديمة. راقب أوقات كل مجموعة واحتسب التداخل المؤقت بدل عد كليهما كاشتراك دائم.",
    sourceLabel: "RFC 9776 — IGMPv3",
  ),
  NetworkStudyEntry(
    id: "multicast-audio-rtp-units",
    title: "RTP audio timestamps are not wall-clock milliseconds",
    titleAr: "الطابع الزمني الصوتي في RTP ليس ميلي ثانية تقويمية",
    aliases: [
      "rtp timestamp ticks millisecond conversion",
      "تحويل نبضات طابع RTP لزمن الوسائط",
    ],
    english:
        "Interpret timestamp steps using the signaled RTP clock rate. At 48 kHz a jump of 960 ticks represents 20 ms of media time, not 960 ms of network delay.",
    arabic:
        "فسّر فرق الطوابع وفق تردد ساعة RTP المعلن. على تردد ٤٨ كيلوهرتز تمثل ٩٦٠ نبضة ٢٠ ميلي ثانية من زمن الوسائط لا ٩٦٠ ميلي ثانية من تأخير الشبكة.",
    sourceLabel: "RFC 3550 — RTP and RTCP",
  ),
  NetworkStudyEntry(
    id: "multicast-audio-seq-gap",
    title: "RTP sequence gaps versus silence",
    titleAr: "فجوات تسلسل RTP مقابل الصمت الصوتي",
    aliases: [
      "RTP sequence gaps versus silence in a multicast lab",
      "فجوات تسلسل RTP مقابل الصمت الصوتي في مختبر البث المتعدد",
    ],
    english:
        "Network reception evidence and audible output are separate layers. A gap can reflect reorder or missing packets; a decoder may mask loss, and source silence may arrive without packet loss.",
    arabic:
        "دليل الاستقبال الشبكي والصوت المسموع طبقتان مختلفتان. قد تدل فجوة على تغيّر ترتيب أو فقد؛ قد يخفي المشغّل الفقد وقد يصل الصمت من المصدر دون فقد حزم.",
    sourceLabel: "RFC 3550 — RTP and RTCP",
  ),
  NetworkStudyEntry(
    id: "multicast-audio-rtcp",
    title: "Receiver-specific RTCP evidence for one multicast stream",
    titleAr: "دليل RTCP لكل مستقبل في بث مشترك واحد",
    aliases: [
      "Receiver-specific RTCP evidence for one multicast stream in a multicast lab",
      "دليل RTCP لكل مستقبل في بث مشترك واحد في مختبر البث المتعدد",
    ],
    english:
        "Identify the reporting receiver and interval when comparing loss or jitter. One receiver's report can differ from a sibling on the same group and does not represent every listener.",
    arabic:
        "حدد المستقبل الذي أرسل التقرير وفترته عند مقارنة الفقد أو التذبذب. قد يختلف تقريره عن مستقبل آخر في المجموعة نفسها ولا يمثل جميع المستمعين.",
    sourceLabel: "RFC 3550 — RTP and RTCP",
  ),
  NetworkStudyEntry(
    id: "multicast-audio-jitter-buf",
    title: "Network arrival versus audio playout deadline",
    titleAr: "الوصول الشبكي مقابل مهلة التشغيل الصوتي",
    aliases: [
      "Network arrival versus audio playout deadline in a multicast lab",
      "الوصول الشبكي مقابل مهلة التشغيل الصوتي في مختبر البث المتعدد",
    ],
    english:
        "A packet can arrive eventually and still miss the receiver's playout deadline. Record transport reception and playback discards separately before ruling out a late-packet problem.",
    arabic:
        "قد تصل الحزمة في النهاية لكن بعد مهلة التشغيل لدى المستقبل. سجّل وصول النقل واستبعاد المشغّل بشكل منفصل قبل استبعاد مشكلة التأخر.",
    sourceLabel: "RFC 3550 — RTP and RTCP",
  ),
  NetworkStudyEntry(
    id: "multicast-audio-pt",
    title: "Audio payload type must match the description",
    titleAr: "نوع الحمولة الصوتية يجب أن يطابق الوصف",
    aliases: [
      "RTP audio format identifier and SDP mismatch",
      "Audio payload type must match the description in a multicast lab",
      "نوع الحمولة الصوتية يجب أن يطابق الوصف في مختبر البث المتعدد",
    ],
    english:
        "A valid group and UDP port establish where to listen, not how to decode. Confirm the RTP payload type, encoding, clock rate and channel count against the session description.",
    arabic:
        "تحدد المجموعة والمنفذ الصحيحان أين نستمع لا طريقة فك الترميز. طابق نوع حمولة RTP والترميز وتردد الساعة وعدد القنوات مع وصف الجلسة.",
    sourceLabel: "RFC 8866 — Session Description Protocol",
  ),
  NetworkStudyEntry(
    id: "multicast-audio-clock-model",
    title: "RTP media clock versus clock reference",
    titleAr: "ساعة وسائط RTP مقابل مرجع التوقيت",
    aliases: [
      "RTP media clock versus clock reference in a multicast lab",
      "ساعة وسائط RTP مقابل مرجع التوقيت في مختبر البث المتعدد",
    ],
    english:
        "A media clock advances timestamps for the stream, while a reference clock can align separate devices. Identify both in the lab description before requiring synchronized output across receivers.",
    arabic:
        "تولد ساعة الوسائط طوابع التدفق، بينما قد يزامن مرجع توقيت أجهزة مختلفة. حدّد الاثنين في وصف المختبر قبل اشتراط إخراج متزامن عند عدة مستقبلين.",
    sourceLabel: "RFC 7273 — RTP Clock Source Signalling",
  ),
  NetworkStudyEntry(
    id: "multicast-audio-identity",
    title: "RTP synchronization source versus IP multicast source",
    titleAr: "مصدر مزامنة RTP مقابل مصدر البث بعناوين IP",
    aliases: [
      "RTP synchronization source versus IP multicast source in a multicast lab",
      "مصدر مزامنة RTP مقابل مصدر البث بعناوين IP في مختبر البث المتعدد",
    ],
    english:
        "An RTP SSRC identifies a synchronization source inside the RTP session; it is not the IP sender address used by an SSM membership. Change events should log both identities when known.",
    arabic:
        "يحدد SSRC مصدر مزامنة داخل جلسة RTP ولا يمثل عنوان المرسل المستخدم في عضوية SSM. سجّل الهويتين عند تغيّر المصدر حين تكونان معلومتين.",
    sourceLabel: "RFC 3550 — RTP and RTCP",
  ),
  NetworkStudyEntry(
    id: "multicast-audio-rtcp-port",
    title: "RTP and RTCP session port evidence",
    titleAr: "أدلة منافذ RTP وRTCP في الجلسة",
    aliases: [
      "RTP and RTCP session port evidence in a multicast lab",
      "أدلة منافذ RTP وRTCP في الجلسة في مختبر البث المتعدد",
    ],
    english:
        "Some sessions signal a separate RTCP port; some explicitly multiplex it with media. Trust the declared session and receiver implementation rather than assuming the next port will always be correct.",
    arabic:
        "تعلن بعض الجلسات منفذًا منفصلًا لـ RTCP فيما تجمعه أخرى مع الوسائط صراحةً. اعتمد وصف الجلسة وتنفيذ المستقبل بدل افتراض أن المنفذ التالي صحيح دائمًا.",
    sourceLabel: "RFC 5761 — Multiplexing RTP and RTCP on a Single Port",
  ),
  NetworkStudyEntry(
    id: "multicast-audio-packet-time",
    title: "Audio packet duration changes packet rate",
    titleAr: "مدة الحمولة الصوتية تغير معدل الحزم",
    aliases: [
      "Audio packet duration changes packet rate in a multicast lab",
      "مدة الحمولة الصوتية تغير معدل الحزم في مختبر البث المتعدد",
    ],
    english:
        "For an isolated design estimate, 20 ms per packet gives about 50 packets per second before loss. Changing packet time alters packet overhead and loss impact even if codec payload bit rate is unchanged.",
    arabic:
        "في تقدير تصميم معزول، تعطي ٢٠ ميلي ثانية للحزمة نحو ٥٠ حزمة في الثانية قبل الفقد. تغيير زمن الحزمة يؤثر في الترويسات وأثر الفقد ولو ثبت معدل بتات الترميز.",
    sourceLabel: "RFC 8866 — Session Description Protocol",
  ),
  NetworkStudyEntry(
    id: "multicast-audio-outage",
    title: "Receiver join present but live audio silent in a model",
    titleAr: "انضمام المستقبل موجود والصوت المباشر صامت في النموذج",
    aliases: [
      "multicast registered but no sound",
      "قناة مشتركة مسجلة لكن بلا صوت",
    ],
    english:
        "Follow ordered evidence: correct source/group and port, receiver membership, routed delivery to the receiver, then packet decoding and playout. Membership alone cannot distinguish those later failures.",
    arabic:
        "تتبّع الأدلة بالترتيب: عنوانا المصدر والمجموعة والمنفذ الصحيح، عضوية المستقبل، وصول الحزم إليه، ثم فك الترميز والتشغيل. لا تميز العضوية وحدها حالات الفشل اللاحقة.",
    sourceLabel: "RFC 3550 — RTP and RTCP",
  ),
  NetworkStudyEntry(
    id: "multicast-audio-late",
    title: "Compare two model-driven listener samples",
    titleAr: "مقارنة عينتين لمستمعين في نموذج البث",
    aliases: [
      "Compare two model-driven listener samples in a multicast lab",
      "مقارنة عينتين لمستمعين في نموذج البث في مختبر البث المتعدد",
    ],
    english:
        "Match sender identity, group, sample duration and expected playout budget. Compare reported received, late and missing packets rather than declaring a shared source fault from one listener.",
    arabic:
        "طابق هوية المرسل والمجموعة ومدة العينة ومهلة التشغيل. قارن الحزم المستقبلة والمتأخرة والمفقودة بدل إعلان عطل في المصدر المشترك بناءً على مستمع واحد.",
    sourceLabel: "RFC 3550 — RTP and RTCP",
  ),
];
