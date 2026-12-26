import 'network_study_entry.dart';

/// Bilingual offline case studies for data-center fabric operations.
const List<NetworkStudyEntry> networkStudyDatacenter = [
  // VXLAN underlay
  NetworkStudyEntry(
    id: "datacenter-identity",
    title: "Same tenant, different local VLAN numbers",
    titleAr: "المستأجر نفسه بأرقام VLAN محلية مختلفة",
    aliases: [
      "Same tenant, different local VLAN numbers",
      "المستأجر نفسه بأرقام VLAN محلية مختلفة",
      "VXLAN underlay same tenant, different local vlan numbers",
    ],
    english:
        "The two leaves use local VLANs 101 and 230 but bind them to the same tenant EVI and VNI. Compare bindings on both ends; identical local VLAN numbers are not required for overlay membership.",
    arabic:
        "تستخدم الورقتان رقمي VLAN مختلفين، 101 و230، لكنهما تربطانهما بنفس EVI وVNI للمستأجر. قارن الربط في الطرفين؛ تطابق الرقم المحلي ليس شرطًا للعضوية في الشبكة الافتراضية.",
    sourceLabel: "RFC 8365 — EVPN overlay",
  ),
  NetworkStudyEntry(
    id: "datacenter-loopback",
    title: "Uplinks up but a VTEP loopback is missing",
    titleAr: "الوصلات صاعدة لكن عنوان VTEP غير موجود في التوجيه",
    aliases: [
      "Uplinks up but a VTEP loopback is missing",
      "الوصلات صاعدة لكن عنوان VTEP غير موجود في التوجيه",
      "VXLAN underlay uplinks up but a vtep loopback is missing",
    ],
    english:
        "In the supplied underlay export, inspect the route and next hop to the peer's tunnel source loopback, not merely the spine-to-leaf adjacency. An up uplink can coexist with no route to that loopback.",
    arabic:
        "في سجل الطبقة الأساسية المرفق، افحص المسار والقفزة التالية نحو عنوان حلقة الطرف البعيد، لا مجرد تجاور الورقة مع العمود الفقري. قد تعمل الوصلة دون وجود مسار لهذا العنوان.",
    sourceLabel: "RFC 7348 — VXLAN",
  ),
  NetworkStudyEntry(
    id: "datacenter-source",
    title: "Using the wrong local VXLAN source interface",
    titleAr: "اختيار واجهة مصدر VXLAN المحلية الخاطئة",
    aliases: [
      "Using the wrong local VXLAN source interface",
      "اختيار واجهة مصدر VXLAN المحلية الخاطئة",
      "VXLAN underlay using the wrong local vxlan source interface",
    ],
    english:
        "A saved EVPN next hop describes leaf A's loopback, but A's overlay snapshot names a different active source. Compare identities in the same revision before attributing the failure to the remote leaf.",
    arabic:
        "يسمّي مسار EVPN المحفوظ عنوان حلقة الورقة A، لكن لقطة النفق فيها تعرض مصدرًا مختلفًا. قارن الهوية في النسخة الزمنية نفسها قبل إسناد الخلل إلى الورقة البعيدة.",
    sourceLabel: "RFC 8365 — EVPN overlay",
  ),
  NetworkStudyEntry(
    id: "datacenter-spine",
    title: "Spine underlay forwarding without tenant MAC learning",
    titleAr: "توجيه العمود الفقري دون تعلم عناوين المستأجر",
    aliases: [
      "Spine underlay forwarding without tenant MAC learning",
      "توجيه العمود الفقري دون تعلم عناوين المستأجر",
      "VXLAN underlay spine underlay forwarding without tenant mac learning",
    ],
    english:
        "In a leaf-terminated fabric, a transit spine forwards on the outer IP header. Missing tenant MACs on that spine is not a fault by itself; select the destination VTEP's forwarding evidence.",
    arabic:
        "في بنية تنتهي أنفاقها عند الأوراق، يوجّه العمود الفقري حسب عنوان IP الخارجي. غياب عناوين MAC للمستأجر هناك ليس خللًا بحد ذاته؛ افحص دليل التوجيه عند VTEP الوجهة.",
    sourceLabel: "RFC 7348 — VXLAN",
  ),
  NetworkStudyEntry(
    id: "datacenter-headers",
    title: "Distinguishing inner destination from outer destination",
    titleAr: "تمييز الوجهة الداخلية من الوجهة الخارجية",
    aliases: [
      "Distinguishing inner destination from outer destination",
      "تمييز الوجهة الداخلية من الوجهة الخارجية",
      "VXLAN underlay distinguishing inner destination from outer destination",
    ],
    english:
        "In the same decoded frame, the outer destination identifies the far VTEP, while the inner destination identifies the tenant receiver for this leg. Verify the VNI before matching the inner destination to tenant inventory.",
    arabic:
        "في الإطار نفسه، تحدد الوجهة الخارجية طرف النفق البعيد، بينما تحدد الداخلية مستقبل المستأجر في هذه المرحلة. تحقّق من VNI قبل مطابقة الوجهة الداخلية مع جرد المستأجر.",
    sourceLabel: "RFC 7348 — VXLAN",
  ),
  NetworkStudyEntry(
    id: "datacenter-mtu",
    title: "Large tenant frames fail while small frames pass",
    titleAr: "تعبر الإطارات الصغيرة وتفشل إطارات المستأجر الكبيرة",
    aliases: [
      "Large tenant frames fail while small frames pass",
      "تعبر الإطارات الصغيرة وتفشل إطارات المستأجر الكبيرة",
      "VXLAN underlay large tenant frames fail while small frames pass",
    ],
    english:
        "Compare path MTU with the inner frame plus encapsulation for the actual header family and tagging. A small successful sample proves neither adequate MTU on all fabric members nor a numeric overhead for every deployment.",
    arabic:
        "قارن MTU للمسار بحجم الإطار الداخلي مضافًا إليه تغليف نوع العناوين والوسوم المستخدم فعليًا. نجاح عينة صغيرة لا يثبت كفاية MTU على كل الوصلات ولا قيمة ثابتة للتغليف في جميع التصاميم.",
    sourceLabel: "RFC 7348 — VXLAN",
  ),
  NetworkStudyEntry(
    id: "datacenter-mapping",
    title: "One VNI erroneously shared across unrelated services",
    titleAr: "اشتراك خدمتين مستقلتين في VNI واحد عن طريق الخطأ",
    aliases: [
      "One VNI erroneously shared across unrelated services",
      "اشتراك خدمتين مستقلتين في VNI واحد عن طريق الخطأ",
      "VXLAN underlay one vni erroneously shared across unrelated services",
    ],
    english:
        "Compare service ownership, VNI scope and import policy on the affected leaves. Treat the reuse as suspect only inside the same overlay domain; the number alone is not a global tenant identifier.",
    arabic:
        "قارن مالك كل خدمة ونطاق VNI وسياسة الاستيراد على الأوراق المعنية. افحص إعادة الاستخدام ضمن نطاق الشبكة الافتراضية نفسه؛ الرقم وحده ليس معرّف مستأجر عالميًا.",
    sourceLabel: "RFC 8365 — EVPN overlay",
  ),
  NetworkStudyEntry(
    id: "datacenter-gateway-path",
    title: "Underlay trace and tenant trace disagree",
    titleAr: "اختلاف مسار التتبع الأساسي عن مسار المستأجر",
    aliases: [
      "Underlay trace and tenant trace disagree",
      "اختلاف مسار التتبع الأساسي عن مسار المستأجر",
      "VXLAN underlay underlay trace and tenant trace disagree",
    ],
    english:
        "An underlay trace follows the outer tunnel endpoints and their IP hops. A tenant trace concerns the inner routed flow; bridging and encapsulation hide different portions. Label which endpoints and plane each saved observation covers.",
    arabic:
        "يتبع التتبع الأساسي عناوين النفق الخارجية وقفزاتها. أما تتبع المستأجر فيخص التدفق الداخلي الموجّه، وقد يحجب التجسير والتغليف أجزاء مختلفة. حدّد المستوى وأطراف كل ملاحظة محفوظة.",
    sourceLabel: "RFC 7348 — VXLAN",
  ),
  // EVPN route evidence
  NetworkStudyEntry(
    id: "datacenter-type2",
    title: "MAC-only Type 2 versus MAC and IP",
    titleAr: "مسار Type 2 بعنوان MAC فقط أو مع عنوان IP",
    aliases: [
      "MAC-only Type 2 versus MAC and IP",
      "مسار Type 2 بعنوان MAC فقط أو مع عنوان IP",
      "EVPN route evidence mac-only type 2 versus mac and ip",
    ],
    english:
        "Read whether the route includes an IP binding. A MAC-only advertisement is not evidence that a remote device learned the host IP for neighbor proxying.",
    arabic:
        "تحقّق مما إذا كان الإعلان يتضمن ربطًا بعنوان IP. إعلان MAC وحده لا يثبت أن الجهاز البعيد تعلّم عنوان المضيف لاستخدامه في الرد نيابة عنه.",
    sourceLabel: "RFC 7432 — BGP EVPN",
  ),
  NetworkStudyEntry(
    id: "datacenter-type3",
    title: "Type 3 present without a known host route",
    titleAr: "وجود مسار Type 3 دون مسار لمضيف معروف",
    aliases: [
      "Type 3 present without a known host route",
      "وجود مسار Type 3 دون مسار لمضيف معروف",
      "EVPN route evidence type 3 present without a known host route",
    ],
    english:
        "The IMET route signals participation for inclusive multicast handling, not ownership of an individual station. Check a Type 2 entry separately when the question is where a specific host is known.",
    arabic:
        "يشير مسار IMET إلى المشاركة في معالجة الإرسال الجماعي المشمول، لا إلى ملكية محطة بعينها. افحص Type 2 على حدة لمعرفة موقع مضيف محدد.",
    sourceLabel: "RFC 7432 — BGP EVPN",
  ),
  NetworkStudyEntry(
    id: "datacenter-type5",
    title: "Type 5 aggregates without host MAC entries",
    titleAr: "إعلان شبكة مجمّعة بـ Type 5 دون عناوين MAC للمضيفين",
    aliases: [
      "Type 5 aggregates without host MAC entries",
      "إعلان شبكة مجمّعة بـ Type 5 دون عناوين MAC للمضيفين",
      "EVPN route evidence type 5 aggregates without host mac entries",
    ],
    english:
        "An IP prefix route may describe many tenant hosts. Compare prefix, route target and next-hop resolution in the tenant context rather than requiring a MAC row for each address inside the aggregate.",
    arabic:
        "قد يصف مسار بادئة IP عددًا كبيرًا من مضيفي المستأجر. قارن البادئة ووسم الاستيراد وحل القفزة التالية ضمن سياق المستأجر بدل اشتراط سجل MAC لكل عنوان.",
    sourceLabel: "RFC 9136 — EVPN IP Prefix Route",
  ),
  NetworkStudyEntry(
    id: "datacenter-rd-rt",
    title: "Different route distinguishers with a common import target",
    titleAr: "مميّزات مسارات مختلفة ووسم استيراد مشترك",
    aliases: [
      "Different route distinguishers with a common import target",
      "مميّزات مسارات مختلفة ووسم استيراد مشترك",
      "EVPN route evidence different route distinguishers with a common import target",
    ],
    english:
        "RD distinguishes otherwise overlapping routes; RT governs membership in import/export policy. Two distinct RDs can coexist with the same intended RT. Identify which field differs before assuming an import fault.",
    arabic:
        "يميّز RD مسارات قد تتداخل عناوينها، بينما يتحكم RT بعضوية سياسة الاستيراد والتصدير. قد يختلف RD مع اشتراكهما في RT المقصود. حدّد الحقل المختلف قبل استنتاج خلل في الاستيراد.",
    sourceLabel: "RFC 7432 — BGP EVPN",
  ),
  NetworkStudyEntry(
    id: "datacenter-received-not-imported",
    title: "A prefix is visible globally but absent in its tenant",
    titleAr: "ظهور بادئة في العرض العام وغيابها لدى المستأجر",
    aliases: [
      "A prefix is visible globally but absent in its tenant",
      "ظهور بادئة في العرض العام وغيابها لدى المستأجر",
      "EVPN route evidence a prefix is visible globally but absent in its tenant",
    ],
    english:
        "Compare the received EVPN route targets with the intended VRF import list and selected route state. Seeing the route in the global EVPN table does not show it was imported or installed into the tenant table.",
    arabic:
        "قارن وسوم RT للإعلان المستلم بقائمة الاستيراد المقصودة لـ VRF وبحالة اختيار المسار. ظهور المسار في جدول EVPN العام لا يثبت استيراده أو تثبيته لدى المستأجر.",
    sourceLabel: "RFC 9136 — EVPN IP Prefix Route",
  ),
  NetworkStudyEntry(
    id: "datacenter-mobility",
    title: "Reading a MAC mobility sequence after a guest moves",
    titleAr: "قراءة تسلسل تنقل MAC بعد نقل جهاز افتراضي",
    aliases: [
      "Reading a MAC mobility sequence after a guest moves",
      "قراءة تسلسل تنقل MAC بعد نقل جهاز افتراضي",
      "EVPN route evidence reading a mac mobility sequence after a guest moves",
    ],
    english:
        "Compare the same tenant/MAC and current advertisements from old and new leaves. A greater mobility sequence indicates the newer mobility advertisement, not a wall-clock timestamp or proof that forwarding already converged.",
    arabic:
        "قارن نفس المستأجر وMAC والإعلانات الحالية من الورقتين القديمة والجديدة. الرقم الأعلى يشير إلى إعلان تنقل أحدث، لا إلى طابع زمني أو دليل على اكتمال التقارب.",
    sourceLabel: "RFC 7432 — BGP EVPN",
  ),
  NetworkStudyEntry(
    id: "datacenter-same-address",
    title: "Overlapping addresses in separate tenants",
    titleAr: "عناوين متداخلة بين مستأجرين منفصلين",
    aliases: [
      "Overlapping addresses in separate tenants",
      "عناوين متداخلة بين مستأجرين منفصلين",
      "EVPN route evidence overlapping addresses in separate tenants",
    ],
    english:
        "The same bare IPv4 prefix in two intentionally isolated VRFs is not automatically a collision. Compare VRF, RT and route provenance; the collision concern arises when routes are mistakenly imported into the same forwarding context.",
    arabic:
        "تكرار بادئة IPv4 في اثنين من جداول VRF المعزولة عمدًا لا يعني تضاربًا تلقائيًا. قارن السياق وRT ومصدر المسار؛ يظهر خطر التضارب عند استيرادها خطأً إلى سياق توجيه واحد.",
    sourceLabel: "RFC 9136 — EVPN IP Prefix Route",
  ),
  NetworkStudyEntry(
    id: "datacenter-overlay-index",
    title: "Type 5 is present but its overlay index is unresolved",
    titleAr: "مسار Type 5 موجود لكن فهرسه في الشبكة الافتراضية غير محلول",
    aliases: [
      "Type 5 is present but its overlay index is unresolved",
      "مسار Type 5 موجود لكن فهرسه في الشبكة الافتراضية غير محلول",
      "EVPN route evidence type 5 is present but its overlay index is unresolved",
    ],
    english:
        "Where the advertisement uses an overlay index, verify the dependent entry used to resolve it. Merely seeing the prefix and a reachable advertising peer is not proof that the index resolves to a forwarding endpoint.",
    arabic:
        "عندما يتضمن الإعلان فهرسًا في الشبكة الافتراضية، افحص الإدخال الذي يعتمد عليه لحله. وجود البادئة وإمكانية الوصول إلى المعلن لا يثبتان إمكان ربط الفهرس بطرف يعيد توجيه الحزم.",
    sourceLabel: "RFC 9136 — EVPN IP Prefix Route",
  ),
  // EVPN IRB
  NetworkStudyEntry(
    id: "datacenter-l2-only",
    title: "Same-subnet forwarding does not prove tenant routing",
    titleAr: "التواصل داخل الشبكة الفرعية لا يثبت توجيه المستأجر",
    aliases: [
      "Same-subnet forwarding does not prove tenant routing",
      "التواصل داخل الشبكة الفرعية لا يثبت توجيه المستأجر",
      "EVPN IRB same-subnet forwarding does not prove tenant routing",
    ],
    english:
        "A same-subnet sample can succeed through the L2 service even if the IP-VRF or its L3 VNI is absent. Examine an explicitly cross-subnet observation if the acceptance criterion is routing.",
    arabic:
        "قد ينجح اتصال ضمن الشبكة الفرعية عبر خدمة الطبقة الثانية رغم غياب IP-VRF أو L3 VNI. افحص عينة بين شبكتين فرعيتين إذا كان المطلوب إثبات التوجيه.",
    sourceLabel: "RFC 9135 — EVPN IRB",
  ),
  NetworkStudyEntry(
    id: "datacenter-l3vn",
    title: "One L3 VNI can serve multiple tenant subnets",
    titleAr: "يمكن لـ L3 VNI واحد خدمة عدة شبكات فرعية للمستأجر",
    aliases: [
      "One L3 VNI can serve multiple tenant subnets",
      "يمكن لـ L3 VNI واحد خدمة عدة شبكات فرعية للمستأجر",
      "EVPN IRB one l3 vni can serve multiple tenant subnets",
    ],
    english:
        "In a symmetric IRB example, the L3 VNI represents the tenant routing context, not a count of access VLANs. Track each L2 service separately and tie it to the correct IP-VRF.",
    arabic:
        "في مثال IRB متماثل، يعبّر L3 VNI عن سياق توجيه المستأجر، لا عن عدد شبكات VLAN. سجّل كل خدمة طبقة ثانية على حدة واربطها بـ IP-VRF المناسب.",
    sourceLabel: "RFC 9135 — EVPN IRB",
  ),
  NetworkStudyEntry(
    id: "datacenter-irb-choice",
    title: "Comparing subnet presence in asymmetric and symmetric IRB",
    titleAr: "مقارنة حضور الشبكات الفرعية في IRB المتماثل وغير المتماثل",
    aliases: [
      "Comparing subnet presence in asymmetric and symmetric IRB",
      "مقارنة حضور الشبكات الفرعية في IRB المتماثل وغير المتماثل",
      "EVPN IRB comparing subnet presence in asymmetric and symmetric irb",
    ],
    english:
        "In the asymmetric case the ingress gateway routes into the destination L2 service, so its leaf needs that L2 service. In the symmetric case ingress and egress both route using the tenant L3 context; do not infer identical leaf membership needs.",
    arabic:
        "في الوضع غير المتماثل، توجّه بوابة الدخول إلى خدمة الطبقة الثانية للوجهة، فتحتاج الورقة المصدر إلى تلك الخدمة. في الوضع المتماثل يوجّه الطرفان ضمن سياق الطبقة الثالثة للمستأجر؛ لا تفترض تطابق شروط العضوية.",
    sourceLabel: "RFC 9135 — EVPN IRB",
  ),
  NetworkStudyEntry(
    id: "datacenter-gateway",
    title: "Same anycast gateway across tenant attachment leaves",
    titleAr: "بوابة Anycast نفسها عبر أوراق اتصال المستأجر",
    aliases: [
      "Same anycast gateway across tenant attachment leaves",
      "بوابة Anycast نفسها عبر أوراق اتصال المستأجر",
      "EVPN IRB same anycast gateway across tenant attachment leaves",
    ],
    english:
        "The design deliberately presents one default-gateway identity to hosts in the same subnet from multiple attachment leaves. Compare its IP and virtual MAC per tenant/subnet; do not confuse it with a shared tunnel endpoint.",
    arabic:
        "يقدّم التصميم عمدًا هوية بوابة افتراضية واحدة لمضيفي الشبكة الفرعية نفسها عبر أوراق عدة. قارن IP وMAC الافتراضيين ضمن المستأجر والشبكة، ولا تخلطهما مع عنوان نفق مشترك.",
    sourceLabel: "RFC 9135 — EVPN IRB",
  ),
  NetworkStudyEntry(
    id: "datacenter-gateway-mismatch",
    title: "Gateway IP matches but its MAC differs right after a move",
    titleAr: "تطابق عنوان البوابة واختلاف MAC مباشرة بعد النقل",
    aliases: [
      "Gateway IP matches but its MAC differs right after a move",
      "تطابق عنوان البوابة واختلاف MAC مباشرة بعد النقل",
      "EVPN IRB gateway ip matches but its mac differs right after a move",
    ],
    english:
        "Check both leaves against the intended anycast-gateway identity and the saved host neighbor entry. An unchanged gateway IP does not rule out stale or inconsistent layer-two resolution.",
    arabic:
        "قارن الورقتين بهوية بوابة Anycast المقصودة وبإدخال الجار المحفوظ للمضيف. ثبات عنوان IP للبوابة لا يستبعد وجود ربط قديم أو غير متسق في الطبقة الثانية.",
    sourceLabel: "RFC 9135 — EVPN IRB",
  ),
  NetworkStudyEntry(
    id: "datacenter-direction",
    title: "Tenant routing evidence in only one direction",
    titleAr: "دليل توجيه المستأجر في اتجاه واحد فقط",
    aliases: [
      "Tenant routing evidence in only one direction",
      "دليل توجيه المستأجر في اتجاه واحد فقط",
      "EVPN IRB tenant routing evidence in only one direction",
    ],
    english:
        "Map source-to-destination and destination-to-source independently in their tenant routing contexts. A selected prefix and egress in one direction is not proof of a usable reverse path.",
    arabic:
        "ارسم الاتجاه من المصدر للوجهة وعكسه كلًا على حدة في سياق التوجيه للمستأجر. اختيار بادئة ومخرج في أحد الاتجاهين لا يثبت توفر مسار عودة صالح.",
    sourceLabel: "RFC 9135 — EVPN IRB",
  ),
  NetworkStudyEntry(
    id: "datacenter-bum",
    title: "Known unicast works while BUM delivery fails",
    titleAr: "نجاح الإرسال الأحادي المعروف وفشل حركة BUM",
    aliases: [
      "Known unicast works while BUM delivery fails",
      "نجاح الإرسال الأحادي المعروف وفشل حركة BUM",
      "EVPN IRB known unicast works while bum delivery fails",
    ],
    english:
        "A known unicast destination can use its tunnel route while broadcast, unknown unicast and multicast depend on separate replication or delivery state. Compare the recipient set for the service with the expected VTEPs.",
    arabic:
        "قد تستخدم الوجهة الأحادية المعروفة مسار نفقها، بينما يعتمد البث والأحادي المجهول والمتعدد على حالة نسخ أو إيصال منفصلة. قارن مجموعة المستلمين في الخدمة بأطراف النفق المتوقعة.",
    sourceLabel: "RFC 8365 — EVPN overlay",
  ),
  NetworkStudyEntry(
    id: "datacenter-proxy",
    title: "Neighbor proxy success without remote delivery",
    titleAr: "نجاح رد الجار بالوكالة دون إيصال إلى الطرف البعيد",
    aliases: [
      "Neighbor proxy success without remote delivery",
      "نجاح رد الجار بالوكالة دون إيصال إلى الطرف البعيد",
      "EVPN IRB neighbor proxy success without remote delivery",
    ],
    english:
        "A local proxy can reply based on a learned binding. Treat that as address-resolution evidence only; require separate tunnel and remote host reachability evidence before calling the tenant path healthy.",
    arabic:
        "قد يرد الوكيل المحلي اعتمادًا على ربط تعلّمه سابقًا. اعتبره دليلًا على حل العنوان فقط؛ اطلب دليلًا منفصلًا لمسار النفق والوصول إلى المضيف البعيد قبل الحكم على المسار.",
    sourceLabel: "RFC 9135 — EVPN IRB",
  ),
  // EVPN multihoming
  NetworkStudyEntry(
    id: "datacenter-esi",
    title: "Ethernet segment identity versus ordinary switch port labels",
    titleAr: "هوية Ethernet Segment تختلف عن اسم منفذ المحوّل",
    aliases: [
      "Ethernet segment identity versus ordinary switch port labels",
      "هوية Ethernet Segment تختلف عن اسم منفذ المحوّل",
      "EVPN multihoming ethernet segment identity versus ordinary switch port labels",
    ],
    english:
        "On a multihomed segment, compare the saved nonzero ESI and service scope at both PEs. Port names can differ, and matching port labels do not establish that two attachments represent the same segment.",
    arabic:
        "في المقطع متعدد الاتصالات، قارن ESI غير الصفري ونطاق الخدمة عند الطرفين. قد تختلف أسماء المنافذ، وتطابقها لا يثبت أن الاتصالين يمثلان المقطع نفسه.",
    sourceLabel: "RFC 7432 — BGP EVPN",
  ),
  NetworkStudyEntry(
    id: "datacenter-df",
    title: "Designated forwarder is not the whole active path",
    titleAr: "الموجّه المعين لا يمثل وحده كامل التوجيه النشط",
    aliases: [
      "Designated forwarder is not the whole active path",
      "الموجّه المعين لا يمثل وحده كامل التوجيه النشط",
      "EVPN multihoming designated forwarder is not the whole active path",
    ],
    english:
        "In an all-active case, DF selection controls which PE forwards designated multi-destination traffic toward the segment for the service. It does not mean only that PE can carry all known unicast.",
    arabic:
        "في وضع النشاط المتزامن، يحدد DF أي طرف يرسل حركة الوجهات المتعددة المعنية نحو المقطع لهذه الخدمة. لا يعني ذلك أن الطرف المختار وحده يمرّر كل الإرسال الأحادي المعروف.",
    sourceLabel: "RFC 8584 — EVPN DF election",
  ),
  NetworkStudyEntry(
    id: "datacenter-df-per-service",
    title: "Different designated forwarders for two services on one pair",
    titleAr: "اختلاف الموجّه المعيّن بين خدمتين على الزوج نفسه",
    aliases: [
      "Different designated forwarders for two services on one pair",
      "اختلاف الموجّه المعيّن بين خدمتين على الزوج نفسه",
      "EVPN multihoming different designated forwarders for two services on one pair",
    ],
    english:
        "Read the service and segment keys along with each DF result. The same pair can select different DFs per service; opposite elections are not an inconsistency unless the same scope disagrees.",
    arabic:
        "اقرأ معرّفي الخدمة والمقطع مع كل نتيجة DF. يمكن للزوج نفسه اختيار طرف مختلف لكل خدمة؛ الاختلاف مشكلة فقط عند اختلاف النتيجة للنطاق نفسه.",
    sourceLabel: "RFC 8584 — EVPN DF election",
  ),
  NetworkStudyEntry(
    id: "datacenter-mass-withdraw",
    title: "One Ethernet A-D withdrawal affecting many host paths",
    titleAr: "سحب إعلان Ethernet A-D واحد يؤثر على مسارات مضيفين عدة",
    aliases: [
      "One Ethernet A-D withdrawal affecting many host paths",
      "سحب إعلان Ethernet A-D واحد يؤثر على مسارات مضيفين عدة",
      "EVPN multihoming one ethernet a-d withdrawal affecting many host paths",
    ],
    english:
        "A withdrawn per-ES A-D route can invalidate reachability via that attachment for many previously advertised hosts. Compare remaining segment paths before interpreting it as simultaneous movement of every host.",
    arabic:
        "قد يؤدي سحب إعلان A-D الخاص بالمقطع إلى إبطال الوصول عبر اتصال واحد لعدد كبير من المضيفين المعلنين. افحص المسارات الباقية قبل تفسيره على أنه انتقال جميع المضيفين في اللحظة نفسها.",
    sourceLabel: "RFC 7432 — BGP EVPN",
  ),
  NetworkStudyEntry(
    id: "datacenter-aliasing",
    title:
        "Remote leaf uses an alternate multihoming path without a second MAC advertisement",
    titleAr: "طرف بعيد يستخدم مسار اتصال بديلًا دون إعلان MAC ثانٍ",
    aliases: [
      "Remote leaf uses an alternate multihoming path without a second MAC advertisement",
      "طرف بعيد يستخدم مسار اتصال بديلًا دون إعلان MAC ثانٍ",
      "EVPN multihoming remote leaf uses an alternate multihoming path without a second mac advertisement",
    ],
    english:
        "EVPN aliasing can make a multihomed segment reachable over multiple PEs using segment/service information in addition to a MAC route. Look for matching A-D evidence and the applicable redundancy mode.",
    arabic:
        "قد يتيح EVPN الوصول إلى مقطع متعدد الاتصالات عبر عدة أطراف اعتمادًا على بيانات المقطع والخدمة إلى جانب مسار MAC. ابحث عن دليل A-D مطابق ووضع التكرار المعمول به.",
    sourceLabel: "RFC 7432 — BGP EVPN",
  ),
  NetworkStudyEntry(
    id: "datacenter-split-horizon",
    title: "One BUM copy should not return to its own segment",
    titleAr: "نسخة حركة BUM لا يفترض أن تعود إلى مقطعها الأصلي",
    aliases: [
      "One BUM copy should not return to its own segment",
      "نسخة حركة BUM لا يفترض أن تعود إلى مقطعها الأصلي",
      "EVPN multihoming one bum copy should not return to its own segment",
    ],
    english:
        "Check origin segment and egress attachment on the saved observation. Multihoming split horizon prevents sending eligible flooded traffic back where it entered; shared service membership does not override that rule.",
    arabic:
        "افحص المقطع المصدر واتصال الخروج في العينة المحفوظة. يمنع مبدأ الفصل الأفقي إعادة حركة الإغراق المعنية إلى المقطع الذي دخلت منه؛ الاشتراك في الخدمة لا يلغي القاعدة.",
    sourceLabel: "RFC 8365 — EVPN overlay",
  ),
  NetworkStudyEntry(
    id: "datacenter-mode",
    title:
        "Expectations differ for single-active and all-active Ethernet segments",
    titleAr: "اختلاف المتوقع بين النشاط الفردي والمتزامن لمقطع Ethernet",
    aliases: [
      "Expectations differ for single-active and all-active Ethernet segments",
      "اختلاف المتوقع بين النشاط الفردي والمتزامن لمقطع Ethernet",
      "EVPN multihoming expectations differ for single-active and all-active ethernet segments",
    ],
    english:
        "Label the redundancy mode before interpreting a standby attachment's counters. No traffic on a standby path does not by itself prove that single-active redundancy failed.",
    arabic:
        "حدّد وضع التكرار قبل تفسير عدادات الاتصال الاحتياطي. غياب الحركة عن المسار الاحتياطي لا يثبت بحد ذاته فشل التكرار بالنشاط الفردي.",
    sourceLabel: "RFC 7432 — BGP EVPN",
  ),
  NetworkStudyEntry(
    id: "datacenter-df-time",
    title: "DF disagreement observed in noncontemporaneous exports",
    titleAr: "اختلاف DF بين تقريرين ملتقطين في توقيتين مختلفين",
    aliases: [
      "DF disagreement observed in noncontemporaneous exports",
      "اختلاف DF بين تقريرين ملتقطين في توقيتين مختلفين",
      "EVPN multihoming df disagreement observed in noncontemporaneous exports",
    ],
    english:
        "Align timestamps and segment/service keys; a changed election during recovery can explain different observations. Preserve an unknown outcome if snapshots cannot establish what peers believed at the same time.",
    arabic:
        "طابق الأزمنة ومعرّفات المقطع والخدمة؛ قد يفسّر تغيّر الاختيار أثناء التعافي اختلاف اللقطتين. اترك النتيجة غير معروفة إذا تعذّر إثبات ما رآه الطرفان في الوقت نفسه.",
    sourceLabel: "RFC 8584 — EVPN DF election",
  ),
  // Fabric ECMP
  NetworkStudyEntry(
    id: "datacenter-ecmp-installed",
    title: "Equal-cost route candidates versus installed next hops",
    titleAr: "مسارات متساوية التكلفة مقابل قفزات مثبتة فعليًا",
    aliases: [
      "Equal-cost route candidates versus installed next hops",
      "مسارات متساوية التكلفة مقابل قفزات مثبتة فعليًا",
      "Fabric ECMP equal-cost route candidates versus installed next hops",
    ],
    english:
        "The saved control-plane export lists four equal paths but forwarding state lists two next hops. Count the installed set for forwarding claims and keep the control-plane set as a separate observation.",
    arabic:
        "يعرض سجل التحكم أربعة مسارات متساوية بينما تعرض حالة التوجيه قفزتين تاليتين فقط. احسب المسارات المثبتة عند الحكم على التوجيه واحتفظ بالقائمة الأولى كملاحظة منفصلة.",
    sourceLabel: "RFC 2992 — ECMP analysis",
  ),
  NetworkStudyEntry(
    id: "datacenter-ecmp-single",
    title: "One flow stays on one fabric uplink",
    titleAr: "تدفّق واحد يستمر عبر وصلة واحدة في النسيج",
    aliases: [
      "One flow stays on one fabric uplink",
      "تدفّق واحد يستمر عبر وصلة واحدة في النسيج",
      "Fabric ECMP one flow stays on one fabric uplink",
    ],
    english:
        "A stable single flow can map to one member of an ECMP set. A single direction from a single capture cannot establish distribution across flows or prove that the other uplinks are broken.",
    arabic:
        "قد يُسنَد تدفق ثابت إلى عضو واحد من مجموعة ECMP. لقطـة واحدة لاتجاه واحد لا تثبت التوزيع بين تدفقات متعددة ولا تعني أن الوصلات الأخرى معطلة.",
    sourceLabel: "RFC 2992 — ECMP analysis",
  ),
  NetworkStudyEntry(
    id: "datacenter-ecmp-remap",
    title: "An uplink loss changes the captured path",
    titleAr: "تغيّر المسار المرصود بعد فقدان وصلة صاعدة",
    aliases: [
      "An uplink loss changes the captured path",
      "تغيّر المسار المرصود بعد فقدان وصلة صاعدة",
      "Fabric ECMP an uplink loss changes the captured path",
    ],
    english:
        "Compare the installed next-hop groups before and afterward and record where the same synthetic flow landed. Remapping depends on the platform and algorithm; never infer which percentage moved from one observation.",
    arabic:
        "قارن مجموعتي القفزات المثبتتين قبل وبعد وسجّل أين أصبح التدفق الاصطناعي نفسه. يعتمد تغيير التوزيع على المنصة والخوارزمية؛ لا تستنتج النسبة من عينة واحدة.",
    sourceLabel: "RFC 2992 — ECMP analysis",
  ),
  NetworkStudyEntry(
    id: "datacenter-ecmp-independence",
    title: "Four logical next hops share one physical failure domain",
    titleAr: "أربع قفزات منطقية تشترك في نطاق عطل مادي واحد",
    aliases: [
      "Four logical next hops share one physical failure domain",
      "أربع قفزات منطقية تشترك في نطاق عطل مادي واحد",
      "Fabric ECMP four logical next hops share one physical failure domain",
    ],
    english:
        "Trace each logical next hop to its physical fiber path, rack and power domain in the supplied topology. Multipath counts do not certify independent failure coverage.",
    arabic:
        "تتبّع كل قفزة منطقية إلى مسار الألياف والخزانة ومصدر التغذية في المخطط المرفق. عدد المسارات لا يثبت استقلالها في حال الأعطال.",
    sourceLabel: "RFC 2992 — ECMP analysis",
  ),
  NetworkStudyEntry(
    id: "datacenter-ecmp-imbalance",
    title: "Equal path count does not imply equal byte counts",
    titleAr: "تساوي عدد المسارات لا يستلزم تساوي حجم البيانات",
    aliases: [
      "Equal path count does not imply equal byte counts",
      "تساوي عدد المسارات لا يستلزم تساوي حجم البيانات",
      "Fabric ECMP equal path count does not imply equal byte counts",
    ],
    english:
        "A few large flows can dominate byte totals even when more distinct flows are spread across the paths. Pair flow-count and byte-count evidence over the same interval before diagnosing an imbalance.",
    arabic:
        "قد تهيمن تدفقات كبيرة قليلة على حجم البيانات حتى لو توزعت التدفقات بصورة أوسع. قارن عدد التدفقات وحجم البيانات للفترة نفسها قبل تشخيص اختلال التوزيع.",
    sourceLabel: "RFC 2992 — ECMP analysis",
  ),
  NetworkStudyEntry(
    id: "datacenter-ecmp-entropy",
    title: "Overlay flow variety and outer entropy are different evidence",
    titleAr: "تنوع التدفقات الداخلية يختلف عن تنوع حقول الغلاف الخارجي",
    aliases: [
      "Overlay flow variety and outer entropy are different evidence",
      "تنوع التدفقات الداخلية يختلف عن تنوع حقول الغلاف الخارجي",
      "Fabric ECMP overlay flow variety and outer entropy are different evidence",
    ],
    english:
        "A VXLAN source UDP port may encode entropy for underlay ECMP. If many inner flows share one outer tuple in the sample, inspect the observed entropy and platform hashing support rather than assuming inner diversity reaches the spines.",
    arabic:
        "قد يحمل منفذ UDP المصدر في VXLAN تنوعًا يساعد ECMP الأساسي. إذا اشتركت تدفقات داخلية كثيرة في مجموعة الحقول الخارجية نفسها، افحص التنوع المرصود ودعم التجزئة بدل افتراض أن الأوراق تنقله للعمود الفقري.",
    sourceLabel: "RFC 7348 — VXLAN",
  ),
  NetworkStudyEntry(
    id: "datacenter-ecmp-reverse",
    title: "The return flow selects a different spine",
    titleAr: "تدفق العودة يختار عمودًا فقريًا مختلفًا",
    aliases: [
      "The return flow selects a different spine",
      "تدفق العودة يختار عمودًا فقريًا مختلفًا",
      "Fabric ECMP the return flow selects a different spine",
    ],
    english:
        "Different forward and reverse paths can both be valid in a fabric. If a requirement needs path symmetry, record it separately and measure both directions in the same time window.",
    arabic:
        "قد يصح مسارا الذهاب والعودة رغم اختلاف العمود الفقري. إذا اشترط التصميم تناظر المسار، سجّله كشرط مستقل وافحص الاتجاهين خلال النافذة الزمنية نفسها.",
    sourceLabel: "RFC 2992 — ECMP analysis",
  ),
  NetworkStudyEntry(
    id: "datacenter-ecmp-observation",
    title: "Control-plane convergence is not immediate flow recovery",
    titleAr: "تقارب التحكم لا يثبت تعافي التدفق فورًا",
    aliases: [
      "Control-plane convergence is not immediate flow recovery",
      "تقارب التحكم لا يثبت تعافي التدفق فورًا",
      "Fabric ECMP control-plane convergence is not immediate flow recovery",
    ],
    english:
        "Order the evidence: path withdrawn, next-hop group changed in forwarding state, then observed recovery in the lab's recorded flow. Report unknown delay when samples lack comparable timestamps.",
    arabic:
        "رتّب الأدلة: سحب المسار، ثم تغيّر مجموعة القفزات في حالة التوجيه، ثم تعافي التدفق المرصود في المختبر. أبقِ زمن التعافي مجهولًا عند عدم قابلية الطوابع الزمنية للمقارنة.",
    sourceLabel: "RFC 2992 — ECMP analysis",
  ),
  // MLAG fabric
  NetworkStudyEntry(
    id: "datacenter-mlag-cables",
    title: "One host bond terminates on two MLAG peers",
    titleAr: "تجميعة مضيف واحدة تنتهي على طرفي MLAG",
    aliases: [
      "One host bond terminates on two MLAG peers",
      "تجميعة مضيف واحدة تنتهي على طرفي MLAG",
      "MLAG fabric one host bond terminates on two mlag peers",
    ],
    english:
        "In supplied diagrams, verify both member links belong to the same intended logical bond and to a consistent MLAG ID on the pair. Two physical links alone do not show that aggregation is usable.",
    arabic:
        "في المخطط المرفق، تحقّق أن الرابطين تابعان للتجميعة المنطقية نفسها ولمعرّف MLAG متسق بين الطرفين. وجود رابطين وحده لا يثبت أن التجميع صالح للاستخدام.",
    sourceLabel: "NVIDIA Cumulus Linux 5.11 — Multi-Chassis Link Aggregation",
  ),
  NetworkStudyEntry(
    id: "datacenter-mlag-peer",
    title: "Peer link differs from the MLAG backup session path",
    titleAr: "وصلة الأقران تختلف عن مسار جلسة احتياط MLAG",
    aliases: [
      "Peer link differs from the MLAG backup session path",
      "وصلة الأقران تختلف عن مسار جلسة احتياط MLAG",
      "MLAG fabric peer link differs from the mlag backup session path",
    ],
    english:
        "Distinguish the peer-link's synchronization and traffic role from the backup reachability used for peer discrimination, where implemented. One healthy observation is not proof of the other path.",
    arabic:
        "ميّز دور وصلة الأقران في المزامنة والحركة عن مسار التحقق الاحتياطي من القرين، حيث يكون مدعومًا. سلامة أحد المسارين لا تثبت سلامة الآخر.",
    sourceLabel: "NVIDIA Cumulus Linux 5.11 — Multi-Chassis Link Aggregation",
  ),
  NetworkStudyEntry(
    id: "datacenter-mlag-orphan",
    title: "Single-attached host during an MLAG peer fault",
    titleAr: "مضيف أحادي الاتصال أثناء عطل أحد طرفي MLAG",
    aliases: [
      "Single-attached host during an MLAG peer fault",
      "مضيف أحادي الاتصال أثناء عطل أحد طرفي MLAG",
      "MLAG fabric single-attached host during an mlag peer fault",
    ],
    english:
        "Inventory orphan ports separately. A host with one cable lacks the dual-attached host's alternate physical path; assess its specific peer and any documented orphan-port behavior.",
    arabic:
        "اجرِ جردًا مستقلًا للمنافذ أحادية الاتصال. يفتقر المضيف ذو الوصلة الواحدة إلى البديل المادي للمضيف مزدوج الاتصال؛ افحص الطرف الذي يتصل به والسلوك الموثق لمنفذه.",
    sourceLabel: "NVIDIA Cumulus Linux 5.11 — Multi-Chassis Link Aggregation",
  ),
  NetworkStudyEntry(
    id: "datacenter-mlag-vlan",
    title: "Logical bond appears up despite asymmetric VLAN membership",
    titleAr: "التجميعة المنطقية تبدو عاملة رغم اختلاف عضوية VLAN",
    aliases: [
      "Logical bond appears up despite asymmetric VLAN membership",
      "التجميعة المنطقية تبدو عاملة رغم اختلاف عضوية VLAN",
      "MLAG fabric logical bond appears up despite asymmetric vlan membership",
    ],
    english:
        "Compare allowed and native/access VLAN intent for the matching member group on both peers. The bond's reported up state does not prove each required VLAN works through either peer.",
    arabic:
        "قارن شبكات VLAN المسموحة والأصلية أو شبكة منفذ الوصول في مجموعة الأعضاء نفسها على الطرفين. حالة التجميعة لا تثبت عمل كل شبكة مطلوبة عبر كلا الطرفين.",
    sourceLabel: "NVIDIA Cumulus Linux 5.11 — Multi-Chassis Link Aggregation",
  ),
  NetworkStudyEntry(
    id: "datacenter-mlag-vtep",
    title: "Anycast VTEP IP is not the host's gateway",
    titleAr: "عنوان VTEP المشترك ليس بوابة المضيف",
    aliases: [
      "Anycast VTEP IP is not the host's gateway",
      "عنوان VTEP المشترك ليس بوابة المضيف",
      "MLAG fabric anycast vtep ip is not the host's gateway",
    ],
    english:
        "The shared tunnel termination address belongs to the overlay transport design. The tenant gateway is an IP/MAC presented to clients inside a given subnet. Verify both independently instead of comparing them as if they were equal.",
    arabic:
        "عنوان نهاية النفق المشترك يخص نقل الشبكة الافتراضية؛ بوابة المستأجر هي IP وMAC يقدّمان للمضيفين ضمن شبكة فرعية. تحقّق من كل منهما على حدة بدل توقع التطابق.",
    sourceLabel: "NVIDIA Cumulus Linux 5.14 — VXLAN Active-active Mode",
  ),
  NetworkStudyEntry(
    id: "datacenter-mlag-primary",
    title: "Shared and primary tunnel identities can coexist",
    titleAr: "تعايش الهوية المشتركة والأساسية للنفق",
    aliases: [
      "Shared and primary tunnel identities can coexist",
      "تعايش الهوية المشتركة والأساسية للنفق",
      "MLAG fabric shared and primary tunnel identities can coexist",
    ],
    english:
        "Some documented active-active symmetric deployments use a device-specific primary identity for certain prefix advertisements and a shared address for other traffic. Match the route type and platform behavior rather than flagging two addresses by count.",
    arabic:
        "تستخدم بعض التصاميم المتماثلة ذات النشاط المتزامن هوية أساسية للجهاز في إعلانات بادئات معينة وعنوانًا مشتركًا لحركة أخرى. طابق نوع المسار وسلوك المنصة بدل اعتبار وجود عنوانين خطأ تلقائيًا.",
    sourceLabel: "NVIDIA Cumulus Linux 5.14 — VXLAN Active-active Mode",
  ),
  NetworkStudyEntry(
    id: "datacenter-mlag-restart",
    title: "Peer comes back before dual attachment is ready",
    titleAr: "عودة القرين قبل جاهزية الاتصال المزدوج",
    aliases: [
      "Peer comes back before dual attachment is ready",
      "عودة القرين قبل جاهزية الاتصال المزدوج",
      "MLAG fabric peer comes back before dual attachment is ready",
    ],
    english:
        "Treat boot, peer synchronization and restored forwarding as different milestones in a recorded restart test. Check the platform's documented recovery behavior and mark any missing milestone unobserved.",
    arabic:
        "اعتبر الإقلاع ومزامنة الأقران واستعادة التوجيه مراحل مختلفة في تجربة إعادة تشغيل مسجلة. راجع سلوك الاستعادة الموثق للمنصة وضع علامة غير مرصود على كل مرحلة بلا دليل.",
    sourceLabel: "NVIDIA Cumulus Linux 5.11 — Multi-Chassis Link Aggregation",
  ),
  NetworkStudyEntry(
    id: "datacenter-mlag-overlap",
    title: "EVPN multihoming and MLAG solve overlapping but different scopes",
    titleAr: "التعدد في EVPN وMLAG يغطيان نطاقين متداخلين لا متطابقين",
    aliases: [
      "EVPN multihoming and MLAG solve overlapping but different scopes",
      "التعدد في EVPN وMLAG يغطيان نطاقين متداخلين لا متطابقين",
      "MLAG fabric evpn multihoming and mlag solve overlapping but different scopes",
    ],
    english:
        "MLAG commonly pairs systems for access aggregation; EVPN multihoming advertises segment reachability to the fabric. Compare ownership of each access port and the documented coexistence model before expecting both mechanisms on it.",
    arabic:
        "يجمع MLAG عادةً طرفين لتجميع وصلات الوصول، بينما يعلن تعدد اتصالات EVPN قابلية الوصول إلى المقطع لبقية النسيج. قارن ملكية كل منفذ ونموذج التعايش الموثق قبل توقع عمل الآليتين عليه.",
    sourceLabel: "NVIDIA Cumulus Linux 5.14 — VXLAN Active-active Mode",
  ),
  // Fabric orchestration
  NetworkStudyEntry(
    id: "datacenter-commit-proof",
    title: "A commit receipt is not service-level evidence",
    titleAr: "إيصال اعتماد التهيئة ليس دليلًا على عمل الخدمة",
    aliases: [
      "A commit receipt is not service-level evidence",
      "إيصال اعتماد التهيئة ليس دليلًا على عمل الخدمة",
      "Fabric orchestration a commit receipt is not service-level evidence",
    ],
    english:
        "A successful configuration transaction proves acceptance within its stated scope. Keep the later tenant routes and forwarding observations separate from this receipt.",
    arabic:
        "تثبت المعاملة الناجحة قبول التهيئة في نطاقها المحدد. أبقِ ملاحظات مسارات المستأجر والتوجيه اللاحقة منفصلة عن الإيصال.",
    sourceLabel: "RFC 6241 — NETCONF",
  ),
  NetworkStudyEntry(
    id: "datacenter-intended",
    title: "Rendered, intended and operational state mean different things",
    titleAr: "التهيئة المولدة والمقصودة والتشغيلية مفاهيم مختلفة",
    aliases: [
      "Rendered, intended and operational state mean different things",
      "التهيئة المولدة والمقصودة والتشغيلية مفاهيم مختلفة",
      "Fabric orchestration rendered, intended and operational state mean different things",
    ],
    english:
        "A plan can compile to a candidate while the device's intended state is different from both the candidate and the operational snapshot. Identify datastore, origin and captured time before equating any two values.",
    arabic:
        "قد ينتج المخطط تهيئة مرشحة، بينما تختلف الحالة المقصودة في الجهاز عن المرشح وعن اللقطة التشغيلية. حدّد المخزن والمصدر ووقت الالتقاط قبل مساواة قيمتين.",
    sourceLabel: "RFC 8342 — NMDA",
  ),
  NetworkStudyEntry(
    id: "datacenter-missing-schema",
    title: "An absent model leaf does not mean the value is false",
    titleAr: "غياب حقل من النموذج لا يعني أن قيمته خطأ",
    aliases: [
      "An absent model leaf does not mean the value is false",
      "غياب حقل من النموذج لا يعني أن قيمته خطأ",
      "Fabric orchestration an absent model leaf does not mean the value is false",
    ],
    english:
        "If an export does not support a particular path or model version, classify that field as unknown. Only convert a default when the schema and datastore origin show which default applies.",
    arabic:
        "إذا لم يدعم التصدير مسارًا أو نسخة نموذج معينة، صنّف الحقل كمجهول. لا تستخدم قيمة افتراضية إلا إذا بيّن المخطط ومصدر البيانات أي قيمة تنطبق.",
    sourceLabel: "OpenConfig — gNMI and data path specifications",
  ),
  NetworkStudyEntry(
    id: "datacenter-preexisting",
    title: "Hand-maintained fabric row is missing from the plan diff",
    titleAr: "إدخال مُدار يدويًا في النسيج لا يظهر في فرق المخطط",
    aliases: [
      "Hand-maintained fabric row is missing from the plan diff",
      "إدخال مُدار يدويًا في النسيج لا يظهر في فرق المخطط",
      "Fabric orchestration hand-maintained fabric row is missing from the plan diff",
    ],
    english:
        "Before treating unmodeled state as an unwanted addition, confirm that intended ownership includes that service and field. Keep unmanaged rows explicitly outside a plan's reconciliation claim.",
    arabic:
        "قبل اعتبار الحالة غير الممثلة إضافة غير مرغوبة، تحقّق من شمول الملكية المقصودة لهذه الخدمة والحقل. أبقِ الإدخالات غير المُدارة خارج نطاق ادعاء المطابقة.",
    sourceLabel: "RFC 8342 — NMDA",
  ),
  NetworkStudyEntry(
    id: "datacenter-partial-rollout",
    title: "A mixed revision across leaves invalidates an end-state claim",
    titleAr: "اختلاط نسخ التهيئة بين الأوراق يبطل ادعاء اكتمال النشر",
    aliases: [
      "A mixed revision across leaves invalidates an end-state claim",
      "اختلاط نسخ التهيئة بين الأوراق يبطل ادعاء اكتمال النشر",
      "Fabric orchestration a mixed revision across leaves invalidates an end-state claim",
    ],
    english:
        "Record per-device revision and timestamp, then label old and new service bindings. A controller saying the overall plan is ready does not establish that all leaves have adopted the same state.",
    arabic:
        "سجّل نسخة كل جهاز ووقت التقرير، ثم حدّد ربط الخدمات القديم والجديد. جاهزية الخطة في وحدة التحكم لا تثبت أن جميع الأوراق اعتمدت الحالة نفسها.",
    sourceLabel: "RFC 8342 — NMDA",
  ),
  NetworkStudyEntry(
    id: "datacenter-wrong-target",
    title: "Evidence from a matching hostname but wrong fabric role",
    titleAr: "دليل من اسم مضيف مطابق لكن بدور مختلف داخل النسيج",
    aliases: [
      "Evidence from a matching hostname but wrong fabric role",
      "دليل من اسم مضيف مطابق لكن بدور مختلف داخل النسيج",
      "Fabric orchestration evidence from a matching hostname but wrong fabric role",
    ],
    english:
        "Compare device identity, role, target path and tenant against the lab's intended scope. Identical filenames or hostnames are not sufficient to attach a result to the right revision or fabric.",
    arabic:
        "قارن هوية الجهاز ودوره ومسار البيانات والمستأجر مع النطاق المقصود في المختبر. تشابه أسماء الملفات أو المضيفين لا يكفي لإسناد النتيجة إلى النسخة أو النسيج الصحيح.",
    sourceLabel: "OpenConfig — gNMI and data path specifications",
  ),
  NetworkStudyEntry(
    id: "datacenter-rollback-proof",
    title: "A reverted fabric plan still needs recovery evidence",
    titleAr: "إرجاع خطة النسيج يتطلب دليلًا على التعافي",
    aliases: [
      "A reverted fabric plan still needs recovery evidence",
      "إرجاع خطة النسيج يتطلب دليلًا على التعافي",
      "Fabric orchestration a reverted fabric plan still needs recovery evidence",
    ],
    english:
        "Record reset configuration separately from forwarding recovery. Neighbor or forwarding state can converge later, so preserve old, failed and restored observations instead of replacing them with one green state.",
    arabic:
        "سجّل التهيئة المُعادة منفصلة عن تعافي التوجيه. قد تتقارب حالة الجيران والتوجيه لاحقًا، فاحتفظ بلقطات ما قبل الخلل وأثناءه وبعده بدل استبدالها بمؤشر نجاح واحد.",
    sourceLabel: "RFC 6241 — NETCONF",
  ),
  NetworkStudyEntry(
    id: "datacenter-sample-skew",
    title: "Semantically identical snapshots can disagree on timing",
    titleAr: "قد تختلف اللقطات المتماثلة في معناها بسبب التوقيت",
    aliases: [
      "Semantically identical snapshots can disagree on timing",
      "قد تختلف اللقطات المتماثلة في معناها بسبب التوقيت",
      "Fabric orchestration semantically identical snapshots can disagree on timing",
    ],
    english:
        "When comparing a route event to forwarding telemetry, identify when each was sampled and whether its paths were collected together. Do not claim an order or outage length below the sampling resolution.",
    arabic:
        "عند مقارنة حدث مسار ببيانات التوجيه، حدّد زمن أخذ كل عينة وهل جُمعت مساراتها معًا. لا تستنتج ترتيبًا أو مدة انقطاع أدق من دقة القياس.",
    sourceLabel: "OpenConfig — gNMI and data path specifications",
  ),
  // Fabric acceptance
  NetworkStudyEntry(
    id: "datacenter-host-fib",
    title: "A valid MAC/IP route is present but forwarding is unconfirmed",
    titleAr: "وجود مسار MAC وIP صالح دون إثبات تثبيته للتوجيه",
    aliases: [
      "A valid MAC/IP route is present but forwarding is unconfirmed",
      "وجود مسار MAC وIP صالح دون إثبات تثبيته للتوجيه",
      "Fabric acceptance a valid mac/ip route is present but forwarding is unconfirmed",
    ],
    english:
        "Separate advertisement, local route selection and forwarding programming. Compare the tenant table and forwarding evidence for the same host and VNI; the control plane alone is not a dataplane result.",
    arabic:
        "افصل الإعلان عن اختيار المسار محليًا وعن تثبيته للتوجيه. طابق جدول المستأجر ودليل التوجيه لنفس المضيف وVNI؛ ظهور المسار في التحكم لا يثبت أداء مستوى البيانات.",
    sourceLabel: "Cisco Nexus 9000 NX-OS 10.2(x) — VXLAN BGP EVPN guide",
  ),
  NetworkStudyEntry(
    id: "datacenter-peer-state",
    title: "A tunnel peer looks up but one VNI is absent",
    titleAr: "طرف النفق يبدو متصلًا لكن أحد معرّفات VNI غائب",
    aliases: [
      "A tunnel peer looks up but one VNI is absent",
      "طرف النفق يبدو متصلًا لكن أحد معرّفات VNI غائب",
      "Fabric acceptance a tunnel peer looks up but one vni is absent",
    ],
    english:
        "Treat peer state and the set of active services separately. Verify the missing VNI's local binding, remote membership and imported announcements with matching timestamps.",
    arabic:
        "عامل حالة الطرف ومجموعة الخدمات العاملة كدليلين منفصلين. افحص الربط المحلي والعضوية البعيدة والإعلانات المستوردة لمعرّف VNI الغائب في التوقيت نفسه.",
    sourceLabel: "Cisco Nexus 9000 NX-OS 10.2(x) — VXLAN BGP EVPN guide",
  ),
  NetworkStudyEntry(
    id: "datacenter-border-origin",
    title: "A border summary shows intent but not the original contributor",
    titleAr: "ملخص التوجيه الحدودي يثبت وجود الإعلان لا مصدره الأصلي",
    aliases: [
      "A border summary shows intent but not the original contributor",
      "ملخص التوجيه الحدودي يثبت وجود الإعلان لا مصدره الأصلي",
      "Fabric acceptance a border summary shows intent but not the original contributor",
    ],
    english:
        "An aggregate exported from the border may remain even though some underlying destinations changed. Compare the aggregate's stated scope and the required contributing details instead of treating it as per-host evidence.",
    arabic:
        "قد يبقى الإعلان المجمع عند الحدود رغم تغيّر بعض الوجهات الأساسية. قارن نطاق التجميع المعلن وتفاصيل المسارات المطلوبة، ولا تعتبره دليلًا لكل مضيف.",
    sourceLabel: "RFC 9136 — EVPN IP Prefix Route",
  ),
  NetworkStudyEntry(
    id: "datacenter-rmac",
    title: "A remote router MAC is not an endpoint MAC",
    titleAr: "عنوان MAC للموجّه البعيد ليس عنوان MAC لمضيف الوجهة",
    aliases: [
      "A remote router MAC is not an endpoint MAC",
      "عنوان MAC للموجّه البعيد ليس عنوان MAC لمضيف الوجهة",
      "Fabric acceptance a remote router mac is not an endpoint mac",
    ],
    english:
        "For a routed overlay leg, distinguish the remote router MAC used as the inner Ethernet destination on that leg from the host MAC learned at final delivery. Match the correct evidence to each hop.",
    arabic:
        "في مرحلة توجيه عبر النفق، ميّز عنوان MAC للموجّه البعيد المستخدم كوجهة للإطار الداخلي عن MAC للمضيف عند التسليم النهائي. طابق كل دليل مع مرحلته المناسبة.",
    sourceLabel: "RFC 9135 — EVPN IRB",
  ),
  NetworkStudyEntry(
    id: "datacenter-move-stable",
    title: "Successful mobility case keeps identity while attachment changes",
    titleAr: "حالة نقل ناجحة تبقي الهوية وتغيّر موضع الاتصال",
    aliases: [
      "Successful mobility case keeps identity while attachment changes",
      "حالة نقل ناجحة تبقي الهوية وتغيّر موضع الاتصال",
      "Fabric acceptance successful mobility case keeps identity while attachment changes",
    ],
    english:
        "Compare old and new advertisements for the same scoped MAC/IP and inspect time-aligned forwarding evidence. A changed VTEP is expected for a move; identical tenant address is not proof the move failed.",
    arabic:
        "قارن الإعلانين القديم والجديد لنفس MAC وIP ضمن النطاق نفسه وافحص دليل التوجيه المتزامن. تغيّر VTEP متوقع عند النقل؛ ثبات عنوان المستأجر لا يثبت الفشل.",
    sourceLabel: "RFC 7432 — BGP EVPN",
  ),
  NetworkStudyEntry(
    id: "datacenter-replicas",
    title: "A replication list includes peers outside the expected service",
    titleAr: "قائمة النسخ تضم أطرافًا خارج الخدمة المتوقعة",
    aliases: [
      "A replication list includes peers outside the expected service",
      "قائمة النسخ تضم أطرافًا خارج الخدمة المتوقعة",
      "Fabric acceptance a replication list includes peers outside the expected service",
    ],
    english:
        "Compare the service's intended receiving VTEPs with the observed inclusive distribution or ingress replication membership for exactly that VNI. A healthy peer list for another VNI cannot explain the discrepancy.",
    arabic:
        "قارن أطراف الاستقبال المقصودة للخدمة بأعضاء التوزيع المشمول أو النسخ عند الدخول لذات VNI. سلامة قائمة الأطراف في VNI آخر لا تفسّر الاختلاف.",
    sourceLabel: "RFC 8365 — EVPN overlay",
  ),
  NetworkStudyEntry(
    id: "datacenter-scale-proof",
    title: "Growth plan cannot inherit old forwarding capacity evidence",
    titleAr: "خطة التوسع لا ترث دليل سعة التوجيه القديم",
    aliases: [
      "Growth plan cannot inherit old forwarding capacity evidence",
      "خطة التوسع لا ترث دليل سعة التوجيه القديم",
      "Fabric acceptance growth plan cannot inherit old forwarding capacity evidence",
    ],
    english:
        "Inventory expected VRFs, VNIs, host routes and prefix routes separately. Compare the new set with platform and software limits and mark forwarding capacity unverified when scope exceeds the prior measurement.",
    arabic:
        "اجرِ جردًا منفصلًا لجداول VRF ومعرّفات VNI ومسارات المضيفين والبادئات. قارن المجموعة الجديدة بحدود المنصة والبرمجيات، واعتبر السعة غير محققة عند تجاوز نطاق القياس السابق.",
    sourceLabel: "Cisco Nexus 9000 NX-OS 10.2(x) — VXLAN BGP EVPN guide",
  ),
  NetworkStudyEntry(
    id: "datacenter-acceptance",
    title:
        "Two acceptance rows for cross-tenant isolation and same-tenant service",
    titleAr: "معياران منفصلان للعزل بين المستأجرين وخدمة المستأجر نفسه",
    aliases: [
      "Two acceptance rows for cross-tenant isolation and same-tenant service",
      "معياران منفصلان للعزل بين المستأجرين وخدمة المستأجر نفسه",
      "Fabric acceptance two acceptance rows for cross-tenant isolation and same-tenant service",
    ],
    english:
        "For the supplied sample, record expected membership and forwarding evidence for the allowed tenant flow separately from excluded tenant import. A failed probe alone cannot prove why a route was unavailable.",
    arabic:
        "في العينة المرفقة، وثّق العضوية ودليل التوجيه للتدفق المسموح داخل المستأجر بمعزل عن منع استيراد مسار المستأجر الآخر. فشل محاولة واحدة لا يثبت سبب عدم توفر المسار.",
    sourceLabel: "RFC 8365 — EVPN overlay",
  ),
];
