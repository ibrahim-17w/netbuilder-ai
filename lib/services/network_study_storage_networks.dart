import 'network_study_entry.dart';

// Storage data-plane and management evidence; no access or live commands.
const networkStudyStorageNetworks = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "storage-net-iscsi-tcp-vs-session",
    title: "Connected socket versus usable iSCSI session",
    titleAr: "اتصال TCP مفتوح مقابل جلسة iSCSI صالحة",
    aliases: [
      "iscsi connected tcp socket no session",
      "مقبس iSCSI مفتوح بلا جلسة",
    ],
    english:
        "TCP establishment only proves transport setup. iSCSI also needs successful session login and a usable target mapping; inspect initiator session state separately from socket state.",
    arabic:
        "إنشاء TCP يثبت الطبقة الناقلة فقط. يحتاج iSCSI أيضًا إلى دخول ناجح وتعيين هدف قابل للاستخدام؛ افحص حالة الجلسة منفصلة عن حالة المقبس.",
    sourceLabel: "RFC 7143",
  ),
  NetworkStudyEntry(
    id: "storage-net-iscsi-portal-name",
    title: "What changes when an iSCSI target changes address?",
    titleAr: "ما الذي يتغير عند تغيير عنوان هدف iSCSI؟",
    aliases: [
      "iscsi iqn versus portal ip same target",
      "فرق اسم هدف iSCSI عن عنوان البوابة",
    ],
    english:
        "The target name identifies an iSCSI node; a portal is a network access point for it. A changed portal does not inherently change target identity, while a familiar address does not prove it exposes the same target.",
    arabic:
        "يعرّف اسم الهدف عقدة iSCSI؛ والبوابة نقطة وصول شبكية إليها. تغير البوابة لا يغيّر بالضرورة هوية الهدف، كما لا يثبت العنوان المألوف وجود الهدف نفسه.",
    sourceLabel: "RFC 7143 §4",
  ),
  NetworkStudyEntry(
    id: "storage-net-iscsi-discovery-vs-access",
    title: "Discoverable iSCSI targets are not necessarily accessible",
    titleAr: "اكتشاف هدف iSCSI لا يعني امتلاك وصول إليه",
    aliases: [
      "iscsi discovery target visible no lun mapping",
      "هدف مكتشف بلا وحدة تخزين ظاهرة",
    ],
    english:
        "Discovery reveals advertised target information. Normal session establishment and configured target-side presentation determine which logical units the host actually sees.",
    arabic:
        "يكشف الاكتشاف معلومات الهدف المعلن، بينما يحدد إنشاء جلسة عادية وسياسة إظهار الوحدات على الهدف وحدات التخزين التي يراها المضيف.",
    sourceLabel: "RFC 7143 §§6, 12",
  ),
  NetworkStudyEntry(
    id: "storage-net-iscsi-portal-group",
    title: "Multiple iSCSI portal addresses versus multiple fabrics",
    titleAr: "تعدد عناوين بوابات iSCSI لا يعني تعدد الشبكات",
    aliases: [
      "iscsi portal group not physical redundancy",
      "مجموعة عناوين iSCSI وعزل المسارات",
    ],
    english:
        "A target portal group is a logical iSCSI grouping; its identifiers do not describe switch, uplink or power diversity. Trace actual path dependencies before claiming independent failure domains.",
    arabic:
        "مجموعة بوابات الهدف تنظيم منطقي في iSCSI، ولا تصف معرفاتها استقلال المبدّلات أو الوصلات أو التغذية. تتبّع اعتمادات المسارات قبل وصفها بالمستقلة.",
    sourceLabel: "RFC 7143 §4; Red Hat DM Multipath documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-iscsi-mcs-vs-mpio",
    title: "Multiple TCP connections versus host storage multipathing",
    titleAr: "عدة اتصالات TCP مقابل تعدد مسارات التخزين",
    aliases: [
      "iscsi multiple connections session mcs vs mpio",
      "فرق اتصالات الجلسة عن MPIO",
    ],
    english:
        "iSCSI can represent multiple TCP connections in one session where supported. Host multipathing combines paths to the same storage device at the storage stack; verify which mechanism your host and array actually expose.",
    arabic:
        "قد تضم جلسة iSCSI أكثر من اتصال TCP عند دعمه. يجمع تعدد المسارات طرق الوصول إلى جهاز التخزين نفسه في طبقة التخزين؛ تحقق من الآلية التي يستخدمها المضيف والمصفوفة.",
    sourceLabel: "RFC 7143; Red Hat DM Multipath documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-lag-vs-mpio",
    title: "Why a link aggregate is not proof of storage multipathing",
    titleAr: "لماذا لا يثبت تجميع الوصلات تعدد مسارات التخزين؟",
    aliases: [
      "iscsi mpio versus ethernet lag host paths",
      "فرق LAG عن مسارات iSCSI الفعلية",
    ],
    english:
        "A LAG can keep one logical Ethernet link available across member failure. MPIO knows distinct storage paths to one device and can select another path; a two-member LAG can still carry only one storage session.",
    arabic:
        "قد يبقي LAG واجهة إيثرنت منطقية فعالة عند فقد عضو. يعرف MPIO طرقًا مستقلة للوصول إلى جهاز واحد ويختار بديلًا؛ وقد يحمل تجميع من وصلتين جلسة تخزين واحدة فقط.",
    sourceLabel: "IEEE 802.1AX; Red Hat DM Multipath documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-mpio-unique-device",
    title: "Why four paths should not look like four usable disks",
    titleAr: "لماذا لا يفترض أن تظهر أربعة مسارات كأربعة أقراص مستقلة؟",
    aliases: [
      "multipath same wwid four paths one disk",
      "معرف WWID موحد لمسارات تخزين متعددة",
    ],
    english:
        "A stable storage device identifier lets multipath software group distinct paths to one device. Four paths are not four independent copies; verify grouping before assigning storage to an application.",
    arabic:
        "تتيح هوية جهاز تخزين ثابتة جمع المسارات المختلفة إلى الجهاز نفسه. أربعة مسارات ليست أربع نسخ مستقلة؛ تحقق من تجميعها قبل تخصيص التخزين لتطبيق.",
    sourceLabel: "Red Hat Configuring Device Mapper Multipath",
  ),
  NetworkStudyEntry(
    id: "storage-net-mpio-path-asymmetric",
    title: "Healthy paths can have different storage preference",
    titleAr: "قد تختلف أفضلية مسارات التخزين السليمة",
    aliases: [
      "alua optimized nonoptimized active paths",
      "مسارات ALUA محسنة وغير محسنة",
    ],
    english:
        "An asymmetric array may service a LUN through different controllers with different preference or overhead. A non-optimized active path is not necessarily failed; compare the array’s access state and host path policy.",
    arabic:
        "قد تتيح المصفوفة غير المتماثلة وحدة تخزين عبر متحكمات مختلفة من حيث الأفضلية أو الحمل. المسار الفعال غير المحسن ليس بالضرورة معطلاً؛ قارن حالة الوصول بسياسة المضيف.",
    sourceLabel: "SCSI ALUA; Red Hat DM Multipath documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-mpio-failover-vs-failback",
    title: "Path recovery need not move traffic back immediately",
    titleAr: "عودة المسار لا تعني تحويل الحركة إليه فورًا",
    aliases: [
      "storage multipath failover failback different timing",
      "فرق التحويل الاحتياطي والعودة في التخزين",
    ],
    english:
        "Failover selects an available path after a fault. Failback is a separate policy for when to return to a recovered preferred path. Track both before interpreting unchanged throughput as failed recovery.",
    arabic:
        "يختار التحويل الاحتياطي مسارًا متاحًا بعد العطل. أما العودة إلى المسار المفضل بعد إصلاحه فلها سياسة منفصلة. راقب المرحلتين قبل اعتبار ثبات معدل النقل فشلًا.",
    sourceLabel: "Red Hat Configuring Device Mapper Multipath",
  ),
  NetworkStudyEntry(
    id: "storage-net-mpio-queue-no-path",
    title: "Application hangs can reflect storage no-path handling",
    titleAr: "قد يعكس تجمد التطبيق سياسة التعامل مع غياب مسار التخزين",
    aliases: [
      "mpio all paths down queue io versus fail",
      "انتظار عمليات الإدخال والإخراج عند فقد جميع المسارات",
    ],
    english:
        "After every storage path fails, host policy can queue I/O temporarily or return errors. A waiting application is not proof that a network link remains available; inspect host path counts and timeout policy.",
    arabic:
        "عند تعطل كل المسارات قد يصفّ المضيف العمليات مؤقتًا أو يرجع أخطاء وفق سياسته. انتظار التطبيق لا يثبت توفر وصلة؛ افحص عدد المسارات وسياسة المهلة.",
    sourceLabel: "Red Hat Configuring Device Mapper Multipath",
  ),
  NetworkStudyEntry(
    id: "storage-net-mpio-symmetry-tests",
    title: "Check both directions before calling a storage path redundant",
    titleAr: "تحقق من الاتجاهين قبل اعتبار مسار التخزين احتياطيًا",
    aliases: [
      "iscsi dual network selected source route bidirectional",
      "اختبار مسارات تخزين مزدوجة ومصدر الحزم",
    ],
    english:
        "Different initiator addresses are not proof of different physical paths. Compare the actual route and port for each session, including the return direction where relevant.",
    arabic:
        "لا يثبت اختلاف عناوين المبادرين استقلال المسارات المادية. قارن مسار ومنفذ كل جلسة فعليًا مع اتجاه العودة حين يكون ذلك مناسبًا.",
    sourceLabel: "Red Hat DM Multipath; RFC 7143",
  ),
  NetworkStudyEntry(
    id: "storage-net-iscsi-mtu-headers",
    title: "Jumbo frames change packet count, not logical I/O size",
    titleAr: "الإطارات العملاقة تغير عدد الرزم لا حجم عملية التخزين",
    aliases: [
      "iscsi jumbo frames vs scsi io size",
      "حجم إطار إيثرنت وحجم عملية iSCSI",
    ],
    english:
        "A larger path MTU lets TCP carry more payload per segment if all relevant hops support it. A 128 KiB read remains a 128 KiB storage operation even when divided into fewer packets.",
    arabic:
        "تتيح MTU أكبر لـTCP حمل بيانات أكثر لكل مقطع إذا دعمها المسار كله. تبقى قراءة 128 كيبيبايت عملية تخزين بالحجم نفسه ولو انقسمت إلى رزم أقل.",
    sourceLabel: "RFC 7143; RFC 9293",
  ),
  NetworkStudyEntry(
    id: "storage-net-iscsi-path-counter",
    title: "Why storage path traffic can be uneven while healthy",
    titleAr: "لماذا تتفاوت حركة مسارات التخزين رغم سلامتها؟",
    aliases: [
      "iscsi balanced links but unequal multipath io",
      "تفاوت عمليات الإدخال والإخراج على المسارات",
    ],
    english:
        "An active/optimized path policy, a small number of outstanding I/Os or workload locality can produce uneven counters. Examine host path selection, device access state and workload before blaming an Ethernet hash.",
    arabic:
        "قد تسبب سياسة المسار المحسن أو قلة العمليات المعلقة أو توطين العمل تفاوت العدادات. افحص اختيار المسار وحالة وصول الجهاز ونمط العمل قبل لوم توزيع إيثرنت.",
    sourceLabel: "Red Hat Configuring Device Mapper Multipath",
  ),
  NetworkStudyEntry(
    id: "storage-net-iscsi-completion-time",
    title: "Separate read latency from ping latency in a SAN",
    titleAr: "افصل تأخير القراءة عن زمن ping في شبكة SAN",
    aliases: [
      "iscsi disk latency high ping normal storage diagnosis",
      "ارتفاع تأخير التخزين مع ping طبيعي",
    ],
    english:
        "Ping RTT does not include initiator queuing, storage service time or I/O completion. Compare local and network timing plus the array’s latency before attributing the whole wait to the LAN.",
    arabic:
        "لا يشمل RTT في ping صف انتظار المضيف أو وقت خدمة التخزين أو اكتمال العملية. قارن توقيت الشبكة والطرفين مع زمن المصفوفة قبل نسبة الانتظار كله إلى LAN.",
    sourceLabel:
        "RFC 792; Microsoft Windows Performance Counters documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-iscsi-target-failover",
    title:
        "A target can appear under several addresses without being several arrays",
    titleAr: "قد يظهر هدف واحد عبر عناوين متعددة دون أن يمثل عدة مصفوفات",
    aliases: [
      "iscsi shared target multiple array controller portals",
      "تعدد عناوين الوصول إلى مصفوفة تخزين واحدة",
    ],
    english:
        "An array may expose a shared target through multiple controllers or addresses. Verify persistent logical device identifiers and documented controller ownership; counting IP endpoints cannot tell you how many independent copies exist.",
    arabic:
        "قد تُظهر المصفوفة هدفًا مشتركًا عبر عدة متحكمات أو عناوين. تحقق من معرّفات الوحدات المنطقية وملكية المتحكم الموثقة؛ لا يدل عدد عناوين IP على عدد النسخ المستقلة.",
    sourceLabel: "RFC 7143; Red Hat Configuring Device Mapper Multipath",
  ),
  NetworkStudyEntry(
    id: "storage-net-smb-mc-count",
    title: "One SMB session can use multiple transports",
    titleAr: "قد تستخدم جلسة SMB واحدة عدة اتصالات",
    aliases: [
      "smb multichannel multiple connections one session",
      "تعدد اتصالات جلسة SMB الواحدة",
    ],
    english:
        "SMB Multichannel can associate multiple transport connections with one SMB session. Inspect the selected paths rather than assuming one share open means one channel.",
    arabic:
        "قد يربط SMB Multichannel عدة اتصالات نقل بجلسة SMB واحدة. افحص المسارات المختارة بدل افتراض أن فتح مشاركة واحدة يعني قناة واحدة.",
    sourceLabel: "Microsoft Learn: Manage SMB Multichannel",
  ),
  NetworkStudyEntry(
    id: "storage-net-smb-rss-single",
    title: "Multiple SMB channels can use one network adapter",
    titleAr: "قد تستخدم عدة قنوات SMB بطاقة واحدة",
    aliases: [
      "smb multichannel rss single nic multiple tcp",
      "قنوات SMB متعددة على محول RSS واحد",
    ],
    english:
        "On a supported RSS-capable adapter, SMB can use multiple TCP connections and distribute work across CPU queues. This does not make one physical cable or adapter redundant.",
    arabic:
        "يمكن لـSMB استخدام عدة اتصالات TCP وتوزيع المعالجة بين طوابير المعالج على محول يدعم RSS. لا يجعل ذلك الكبل أو المحول المادي الواحد متكررًا.",
    sourceLabel: "Microsoft Learn: SMB Multichannel",
  ),
  NetworkStudyEntry(
    id: "storage-net-smb-team-shared",
    title: "Distinguish team redundancy from chosen SMB channels",
    titleAr: "تمييز تكرار فريق المحولات عن قنوات SMB المختارة",
    aliases: [
      "smb multichannel nic teaming logical vs selected channels",
      "فريق بطاقات الشبكة لا يثبت تعدد قنوات SMB",
    ],
    english:
        "A team can expose one logical adapter over multiple physical members. SMB channel selection is separate; correlate team member state with SMB’s negotiated connection paths to establish what survives a failure.",
    arabic:
        "قد يظهر فريق البطاقات كمحول منطقي واحد فوق عدة أعضاء ماديين. اختيار قنوات SMB مستقل؛ قارن حالة الفريق بمسارات الجلسة الفعلية لمعرفة ما يصمد عند العطل.",
    sourceLabel: "Microsoft Learn: Manage SMB Multichannel",
  ),
  NetworkStudyEntry(
    id: "storage-net-smb-speed-preference",
    title: "Available SMB interfaces are not always selected",
    titleAr: "واجهات SMB المتاحة لا تُختار بالضرورة",
    aliases: [
      "smb multichannel unused slower interface selected",
      "واجهة SMB بطيئة متاحة غير مستخدمة",
    ],
    english:
        "SMB can prefer interfaces according to reported capabilities and speed rather than using every discovered interface. Compare available, selected and failed connections separately before diagnosing an idle link.",
    arabic:
        "قد يفضل SMB واجهات حسب السرعة والقدرات المعلنة بدل استخدام كل واجهة مكتشفة. ميّز الواجهات المتاحة والمختارة والمتعطلة قبل تشخيص وصلة خاملة.",
    sourceLabel: "Microsoft Learn: Manage SMB Multichannel",
  ),
  NetworkStudyEntry(
    id: "storage-net-smb-direct-evidence",
    title: "How to distinguish SMB Direct from ordinary SMB traffic",
    titleAr: "تمييز SMB Direct من النقل التقليدي",
    aliases: [
      "smb direct verify rdma traffic counters not share open",
      "دليل عدادات RDMA الفعلية في SMB Direct",
    ],
    english:
        "A working share only establishes SMB service. To identify SMB Direct, check negotiated RDMA connectivity and RDMA activity counters; ordinary SMB over TCP may continue when RDMA is unavailable depending on configuration.",
    arabic:
        "عمل المشاركة يثبت خدمة SMB فقط. لإثبات SMB Direct افحص تفاوض RDMA وعدادات نشاطه؛ قد تستمر SMB عبر TCP دون RDMA وفق الإعداد.",
    sourceLabel:
        "Microsoft Learn: Improve performance of a file server with SMB Direct",
  ),
  NetworkStudyEntry(
    id: "storage-net-smb-continuous-availability",
    title: "SMB channel redundancy and application handles differ",
    titleAr: "تكرار قنوات SMB يختلف عن استمرار مقابض التطبيق",
    aliases: [
      "smb durable persistent handles versus multichannel recovery",
      "فرق استمرار المقبض عن SMB Multichannel",
    ],
    english:
        "Transport redundancy can replace a failed channel, while durable or persistent handle behavior governs whether an open file survives particular reconnect and server failures. Verify the feature at the relevant layer.",
    arabic:
        "قد يعوض تكرار النقل قناة متعطلة، بينما يحدد سلوك المقابض الدائمة أو المستمرة بقاء الملف المفتوح عند بعض حالات إعادة الاتصال أو عطل الخادم. تحقق من الميزة في طبقتها.",
    sourceLabel:
        "Microsoft Open Specifications MS-SMB2; Microsoft Learn: SMB Transparent Failover",
  ),
  NetworkStudyEntry(
    id: "storage-net-nfs-read-rsize",
    title: "NFS read size is not the path MTU",
    titleAr: "حجم قراءة NFS ليس MTU للمسار",
    aliases: [
      "nfs rsize compared with network mtu tcp segmentation",
      "حجم قراءة NFS مقارنة بحجم رزمة TCP",
    ],
    english:
        "An NFS read size controls RPC data size, not the size of one Ethernet frame. TCP segments a large RPC into multiple packets; changing MTU alone does not set the allowed NFS read size.",
    arabic:
        "يضبط حجم قراءة NFS كمية بيانات RPC لا حجم إطار إيثرنت واحد. يقسم TCP رسالة RPC الكبيرة إلى عدة رزم؛ تغيير MTU وحده لا يضبط حجم القراءة.",
    sourceLabel: "RFC 8881; RFC 9293; Linux nfs(5)",
  ),
  NetworkStudyEntry(
    id: "storage-net-nfs-mtu-only-large",
    title: "Small NFS operations work but large transfers stall",
    titleAr: "تنجح عمليات NFS الصغيرة وتتوقف الكبيرة",
    aliases: [
      "nfs small metadata works large io stalls path mtu",
      "نجاح بيانات NFS الوصفية وتعطل النقل الكبير",
    ],
    english:
        "Path MTU inconsistency is one possibility, but a larger transfer may expose storage or queue limits too. Compare actual data-plane packet sizes, retransmission timing and server latency instead of assuming a small test validates the whole path.",
    arabic:
        "عدم اتساق MTU احتمال واحد؛ وقد يكشف النقل الأكبر قيود التخزين أو الطوابير أيضًا. قارن أحجام حركة البيانات وتوقيت الإعادات وتأخير الخادم بدل افتراض أن اختبارًا صغيرًا يثبت سلامة المسار كله.",
    sourceLabel: "RFC 8881; RFC 1191; RFC 8201",
  ),
  NetworkStudyEntry(
    id: "storage-net-nfs-trunk-vs-lag",
    title: "NFSv4.1 trunking is not Ethernet link aggregation",
    titleAr: "تجميع جلسات NFSv4.1 ليس تجميع وصلات إيثرنت",
    aliases: [
      "nfs41 session trunking vs link aggregation",
      "تعدد اتصالات NFSv4.1 مقابل LAG",
    ],
    english:
        "NFSv4.1 trunking concerns how connections or addresses identify and bind to the same server or session. Link aggregation operates below IP and does not prove that NFS has recognized common server state.",
    arabic:
        "يتعلق تجميع NFSv4.1 بتحديد اتصالات أو عناوين تابعة للخادم أو الجلسة نفسها. يعمل تجميع الوصلات أسفل IP ولا يثبت تعرف NFS على حالة خادم مشتركة.",
    sourceLabel: "RFC 8881 §2.10",
  ),
  NetworkStudyEntry(
    id: "storage-net-nfs-client-option-identity",
    title: "Two NFS paths can differ only on the client side",
    titleAr: "قد يختلف مسارا NFS في جانب العميل فقط",
    aliases: [
      "nfs alternate client nic same upstream dependency",
      "مسارا NFS عبر بطاقتين مع اعتماد مشترك",
    ],
    english:
        "Two client adapters can still reach one server through a shared switch or uplink. Record both chosen server address and actual dependencies before assigning redundancy credit.",
    arabic:
        "قد تصل بطاقتا عميل إلى خادم واحد عبر مبدّل أو وصلة عليا مشتركة. وثق عنوان الخادم المختار والاعتمادات الفعلية قبل احتساب التكرار.",
    sourceLabel: "RFC 8881; Red Hat Managing File Systems documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-nfs-v4-namespace",
    title: "An NFSv4 mount path is not necessarily a server filesystem path",
    titleAr: "مسار تركيب NFSv4 قد يختلف عن مسار ملفات الخادم",
    aliases: [
      "nfs4 pseudofilesystem exported path differs server",
      "مسار NFSv4 الافتراضي مقابل مسار الخادم المحلي",
    ],
    english:
        "An NFSv4 server can present exports under a pseudo-filesystem namespace. A mount path error can therefore occur on a reachable server, independently of the network path.",
    arabic:
        "يمكن لخادم NFSv4 عرض المشاركات ضمن فضاء أسماء افتراضي. قد يظهر خطأ مسار التركيب على خادم يمكن الوصول إليه، بشكل مستقل عن سلامة الشبكة.",
    sourceLabel: "RFC 8881 §13",
  ),
  NetworkStudyEntry(
    id: "storage-net-nfs-pnfs-paths",
    title: "Metadata reachability does not prove parallel NFS data paths",
    titleAr: "إمكان الوصول للبيانات الوصفية لا يثبت سلامة مسارات بيانات pNFS",
    aliases: [
      "pnfs metadata server reachable data server path issue",
      "خادم البيانات الوصفية متاح ومسار بيانات pNFS مختلف",
    ],
    english:
        "A pNFS design may send metadata requests to one server and data I/O to designated storage devices. Validate reachability and application evidence for both classes before claiming the mount is healthy.",
    arabic:
        "قد يوجّه pNFS طلبات البيانات الوصفية لخادم والقراءة والكتابة لأجهزة تخزين معيّنة. تحقق من الوصول وأدلة التطبيق لكلا الفئتين قبل اعتبار التركيب سليمًا.",
    sourceLabel: "RFC 8881 §12",
  ),
  NetworkStudyEntry(
    id: "storage-net-nfs-timeouts",
    title: "An NFS timeout is not proof of packet loss",
    titleAr: "انتهاء مهلة NFS لا يثبت فقد الحزم",
    aliases: [
      "nfs rpc timeout versus tcp retransmission evidence",
      "تمييز مهلة RPC عن إعادة إرسال TCP في NFS",
    ],
    english:
        "A client can wait for a reply after the request’s TCP bytes were acknowledged. Compare server RPC timing and transport retransmissions; either storage delay or network loss can extend application wait.",
    arabic:
        "قد ينتظر العميل ردًا بعدما أُقِرّت بايتات الطلب في TCP. قارن توقيت RPC على الخادم وإعادات النقل؛ قد يزيد تأخير التخزين أو فقد الشبكة زمن انتظار التطبيق.",
    sourceLabel: "RFC 5531; RFC 8881; RFC 9293",
  ),
  NetworkStudyEntry(
    id: "storage-net-nvme-ip-vs-nqn",
    title: "NVMe/TCP address versus subsystem identity",
    titleAr: "عنوان NVMe/TCP مقابل هوية النظام الفرعي",
    aliases: [
      "nvme tcp host subsystem nqn versus transport ip",
      "الفرق بين NQN وعنوان النقل في NVMe/TCP",
    ],
    english:
        "A transport address selects a network endpoint. An NVMe Qualified Name identifies a host or subsystem; address reuse does not prove the same subsystem is available.",
    arabic:
        "يختار عنوان النقل نقطة وصول شبكية. يعرّف NQN مضيفًا أو نظامًا فرعيًا في NVMe؛ تكرار استخدام عنوان لا يضمن توفر النظام السابق.",
    sourceLabel:
        "NVM Express Base Specification; NVMe/TCP Transport Specification",
  ),
  NetworkStudyEntry(
    id: "storage-net-nvme-discovery-not-ns",
    title: "NVMe discovery is not namespace access",
    titleAr: "اكتشاف NVMe ليس وصولًا إلى مساحة تخزين",
    aliases: [
      "nvme discovery controller vs namespace access",
      "الفرق بين متحكم الاكتشاف ومساحة التخزين NVMe",
    ],
    english:
        "A discovery controller can report subsystem transport information without exposing the requested namespace to the host. Check namespace visibility on the intended subsystem, not discovery success alone.",
    arabic:
        "يمكن لمتحكم الاكتشاف إعلان معلومات نقل الأنظمة دون عرض مساحة التخزين المطلوبة للمضيف. تحقق من ظهور المساحة على النظام المقصود ولا تكتف بنجاح الاكتشاف.",
    sourceLabel: "NVM Express Base Specification",
  ),
  NetworkStudyEntry(
    id: "storage-net-nvme-ana",
    title: "ANA reports path preference, not physical redundancy",
    titleAr: "تصف ANA أفضلية المسار لا تكرار بنيته",
    aliases: [
      "nvme ana optimized non optimized physical fabric",
      "حالة الوصول غير المتماثل ANA مقابل استقلال المسار",
    ],
    english:
        "Asymmetric Namespace Access reports how a namespace is reachable through a controller. Optimized and non-optimized are storage states; compare physical dependencies separately.",
    arabic:
        "تصف ANA وصول متحكم إلى مساحة تخزين. المحسن وغير المحسن حالتان تتعلقان بالتخزين؛ افحص استقلال الوصلات المادية منفصلًا.",
    sourceLabel: "NVM Express Base Specification: Asymmetric Namespace Access",
  ),
  NetworkStudyEntry(
    id: "storage-net-nvme-queues-count",
    title: "NVMe/TCP queue count is not the number of independent paths",
    titleAr: "عدد طوابير NVMe/TCP ليس عدد المسارات المستقلة",
    aliases: [
      "nvme tcp io queues versus multipath connections",
      "طوابير NVMe/TCP مقابل مسارات تخزين مستقلة",
    ],
    english:
        "Queues can be associated with several TCP connections while sharing the same destination, adapter and upstream path. Count independent path relationships, not merely sockets or queues.",
    arabic:
        "قد ترتبط عدة طوابير باتصالات TCP مختلفة تشترك في الوجهة والمحول والمسار العلوي. احسب علاقات المسارات المستقلة، لا المقابس أو الطوابير فقط.",
    sourceLabel:
        "NVMe/TCP Transport Specification; NVM Express Base Specification",
  ),
  NetworkStudyEntry(
    id: "storage-net-nvme-digest-not-auth",
    title: "NVMe/TCP data digests are transport integrity checks",
    titleAr: "ملخصات بيانات NVMe/TCP تتحقق من سلامة النقل",
    aliases: [
      "nvme tcp digest meaning not identity",
      "وظيفة فحص سلامة بيانات NVMe/TCP",
    ],
    english:
        "Optional transport digests detect corrupted headers or data in supported exchanges. They do not identify an authorized subsystem or replace normal access policy and identity checks.",
    arabic:
        "ترصد الملخصات الاختيارية تلف الترويسات أو البيانات في التبادلات المدعومة. لا تثبت هوية نظام فرعي مصرح به ولا تغني عن سياسات الوصول والتحقق من الهوية.",
    sourceLabel: "NVM Express NVMe/TCP Transport Specification",
  ),
  NetworkStudyEntry(
    id: "storage-net-nvme-tcp-lan",
    title: "NVMe/TCP does not require a lossless Ethernet fabric",
    titleAr: "لا يشترط NVMe/TCP نسيج إيثرنت عديم الفقد",
    aliases: [
      "nvme tcp ethernet pfc not a requirement",
      "لا يتطلب NVMe/TCP تحكم الأولوية PFC",
    ],
    english:
        "NVMe/TCP runs over TCP on ordinary IP networking; it does not require RoCE or Ethernet PFC to establish the transport. Loss and queuing can still reduce performance.",
    arabic:
        "يعمل NVMe/TCP فوق TCP عبر شبكات IP العادية ولا يحتاج إلى RoCE أو PFC لإنشاء النقل. قد يبقى للفقد والطوابير أثر على الأداء.",
    sourceLabel: "NVM Express NVMe/TCP Transport Specification; RFC 9293",
  ),
  NetworkStudyEntry(
    id: "storage-net-nvme-media-vs-net",
    title: "Differentiate NVMe media reports from network symptoms",
    titleAr: "ميّز تقرير وسيط NVMe من أعراض الشبكة",
    aliases: [
      "nvme media error versus tcp loss evidence",
      "خطأ وسيط NVMe مقارنة بفقد TCP",
    ],
    english:
        "A device or namespace representation can report storage errors while the TCP path remains healthy. Match status and controller scope to the failing I/O; transport retransmissions are different evidence.",
    arabic:
        "قد يبلغ الجهاز أو مساحة التخزين أخطاء وسائط مع سلامة مسار TCP. طابق الحالة ونطاق المتحكم مع العملية المتعطلة؛ إعادات النقل تمثل دليلًا مختلفًا.",
    sourceLabel: "NVM Express Base Specification; RFC 9293",
  ),
  NetworkStudyEntry(
    id: "storage-net-roce-v1-v2",
    title: "RoCE version affects the forwarding boundary",
    titleAr: "إصدار RoCE يحدد حدود التمرير",
    aliases: [
      "roce v1 ethernet versus v2 routed udp",
      "الفرق بين RoCE v1 وv2 في التوجيه",
    ],
    english:
        "RoCE v1 is carried directly at Ethernet Layer 2; RoCE v2 uses UDP/IP encapsulation and can traverse a supported routed fabric. Check the actual mode and QoS treatment before expecting routed delivery.",
    arabic:
        "ينتقل RoCE v1 مباشرة في طبقة إيثرنت الثانية. يستخدم RoCE v2 تغليف UDP/IP ويمكنه عبور شبكة موجهة تدعمه. افحص الوضع ومعاملة جودة الخدمة الفعلية قبل توقع التوجيه.",
    sourceLabel: "IBTA RoCE and RoCEv2 Annexes; NVIDIA RoCE documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-roce-class-end-to-end",
    title: "A storage priority must map correctly across every hop",
    titleAr: "ينبغي تطابق أولوية التخزين عبر جميع الوصلات",
    aliases: [
      "roce dscp pcp priority mapping mismatch",
      "عدم تطابق DSCP وPCP لفئة RoCE",
    ],
    english:
        "Equipment can map IP DSCP, Ethernet PCP and internal queue numbers differently. Confirm both ingress classification and egress mapping across the intended path before assuming an endpoint marking guarantees priority treatment.",
    arabic:
        "قد تربط الأجهزة DSCP وPCP وأرقام الطوابير الداخلية بطرق مختلفة. تحقق من تصنيف الدخول وتعيين الخروج عبر المسار قبل افتراض أن وسم الطرفية يضمن المعاملة المطلوبة.",
    sourceLabel: "IEEE 802.1Q; NVIDIA RoCE Configuration and QoS documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-pfc-priority",
    title: "Interpret PFC pause counts by exact priority",
    titleAr: "فسّر عدادات توقف PFC بحسب الأولوية المحددة",
    aliases: [
      "pfc counters per priority read storage fabric",
      "عدادات توقف RoCE وفق فئة PFC",
    ],
    english:
        "PFC requests a link peer to pause a selected priority rather than all traffic. A rising receive-pause counter says a peer requested a pause for that priority; it does not itself locate end-to-end congestion.",
    arabic:
        "يطلب PFC من الجار المباشر إيقاف أولوية محددة بدل كل الحركة. ازدياد عداد التوقف المستقبَل يعني أن الجار طلب التوقف لتلك الأولوية، ولا يحدد مصدر ازدحام المسار كاملًا وحده.",
    sourceLabel: "IEEE 802.1Qbb; NVIDIA PFC documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-pfc-headroom",
    title: "Why lossless queue headroom needs wire-time margin",
    titleAr: "لماذا يحتاج هامش طابور PFC إلى وقت عبور إضافي؟",
    aliases: [
      "pfc buffer headroom in flight data pause delay",
      "بيانات قيد النقل وهامش مخزن PFC",
    ],
    english:
        "Frames already in flight can arrive after transmitting a pause request. Buffer headroom absorbs them while the peer acts; required margin depends on link rate and reaction time as well as chip behavior.",
    arabic:
        "قد تصل إطارات قيد النقل بعد إرسال طلب التوقف. يمتصها الهامش ريثما يستجيب الجار؛ يعتمد الحجم اللازم على سرعة الوصلة وزمن الاستجابة وسلوك العتاد.",
    sourceLabel: "IEEE 802.1Qbb; NVIDIA Lossless Fabric documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-roce-ecn-vs-pfc",
    title: "ECN and PFC signals describe different reactions",
    titleAr: "تمثّل إشارتا ECN وPFC استجابتين مختلفتين",
    aliases: [
      "roce ecn marks versus pfc pauses",
      "مقارنة وسوم ECN وتوقفات PFC في RoCE",
    ],
    english:
        "ECN marks indicate a congestion observation to endpoints. PFC asks a directly connected peer to pause a priority. Track marks and pauses separately; their counts and locations are not interchangeable.",
    arabic:
        "تشير وسوم ECN إلى رصد الازدحام للأطراف. أما PFC فيطلب توقف أولوية لدى الجار المباشر. راقب الوسوم والتوقفات منفصلة ولا تخلط بين أعدادها ومواقعها.",
    sourceLabel:
        "RFC 3168; IEEE 802.1Qbb; NVIDIA RoCE Congestion Control documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-pfc-pause-spread",
    title: "How pause can propagate beyond the original queue",
    titleAr: "كيف قد يمتد أثر التوقف إلى ما بعد الطابور الأصلي؟",
    aliases: [
      "pfc pause propagation head of line shared priority",
      "انتشار توقف PFC وتأثر تدفقات أخرى",
    ],
    english:
        "Backpressure can reach upstream links when their queues fill, slowing flows that share the priority without being destined to the original congested hop. Compare pause bursts hop by hop before changing buffers.",
    arabic:
        "قد يمتد الضغط إلى الوصلات السابقة عندما تمتلئ طوابيرها، فيبطئ تدفقات تشترك في الأولوية رغم عدم اتجاهها نحو موضع الازدحام الأول. قارن دفعات التوقف عبر الوصلات قبل تغيير المخازن.",
    sourceLabel: "IEEE 802.1Qbb; NVIDIA Lossless Fabric documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-roce-buffer-port-rate",
    title: "Why pause counts need a timeframe and service-rate context",
    titleAr: "لماذا يلزم سياق زمني وسرعة خدمة لعدادات التوقف؟",
    aliases: [
      "roce pause duration vs count queue occupancy",
      "مدة توقف RoCE مقابل عدده وإشغال الطابور",
    ],
    english:
        "A count of pause frames can rise even when pauses are short. Look at cumulative pause duration where supported, traffic volume, queue occupancy and interval before judging impact.",
    arabic:
        "قد يزداد عدد إطارات التوقف حتى لو كانت فتراتها قصيرة. افحص مدة التوقف التراكمية عند دعمها وحجم الحركة وإشغال الطابور والفترة قبل الحكم على الأثر.",
    sourceLabel:
        "NVIDIA Switch Interface Counters documentation; IEEE 802.1Qbb",
  ),
  NetworkStudyEntry(
    id: "storage-net-rdma-bandwidth-vs-cpu",
    title: "Lower CPU use does not prove RoCE throughput improved",
    titleAr: "انخفاض استخدام المعالج لا يثبت تحسن معدل RoCE",
    aliases: [
      "rdma cpu offload throughput verify independent",
      "تفريغ المعالج في RDMA مقابل معدل النقل",
    ],
    english:
        "RDMA offload can reduce CPU work while the workload stays limited by storage, queue depth or links. Compare I/O latency and goodput alongside CPU rather than assuming a single counter proves faster delivery.",
    arabic:
        "قد يقلل تفريغ RDMA عمل المعالج بينما يبقى الأداء مقيدًا بالتخزين أو عمق الطابور أو الوصلات. قارن التأخير والمعدل المفيد مع المعالج ولا تعتمد على مؤشر واحد.",
    sourceLabel: "Microsoft Learn: SMB Direct; NVIDIA RDMA documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-rdma-verbs-vs-app",
    title: "An available RDMA adapter is not proof a VM uses it",
    titleAr: "توفر بطاقة RDMA لا يثبت استخدامها من الآلة الافتراضية",
    aliases: [
      "vm rdma capable adapter negotiated app data path",
      "قدرة المحول على RDMA لا تعني استخدام التطبيق",
    ],
    english:
        "An adapter feature may be visible at the host even when the VM’s virtual NIC or application uses ordinary networking. Check the guest’s exposed capability and protocol activity together.",
    arabic:
        "قد تظهر ميزة بطاقة للمضيف بينما تستخدم بطاقة الضيف الافتراضية أو تطبيقه شبكات عادية. تحقق من القدرات المعروضة للضيف ومن نشاط البروتوكول معًا.",
    sourceLabel: "Microsoft Learn: SMB Direct and RDMA virtual networking",
  ),
  NetworkStudyEntry(
    id: "storage-net-fc-wwpn-vs-fcid",
    title: "Persistent FC port identity versus fabric-assigned address",
    titleAr: "هوية منفذ FC الدائمة مقابل عنوان النسيج المعين",
    aliases: [
      "fibre channel wwpn versus fcid reattach",
      "فرق WWPN وFCID في نسيج الألياف",
    ],
    english:
        "WWPN identifies a Fibre Channel port; FCID is assigned for forwarding within the fabric. FCID can change after fabric login, so match historical port evidence using persistent identity as well as time.",
    arabic:
        "يعرّف WWPN منفذ Fibre Channel ويعيّن النسيج FCID للتمرير. قد يتغير FCID بعد دخول جديد؛ اربط الأدلة التاريخية بالهوية الدائمة والتوقيت أيضًا.",
    sourceLabel:
        "INCITS Fibre Channel Framing and Signaling; Cisco MDS Fabric Login Guide",
  ),
  NetworkStudyEntry(
    id: "storage-net-fc-flogi",
    title: "A Fibre Channel fabric login does not prove storage presentation",
    titleAr: "دخول نسيج Fibre Channel لا يثبت إظهار التخزين",
    aliases: [
      "fibre channel flogi successful no presented lun",
      "دخول FLOGI ناجح دون وحدة تخزين ظاهرة",
    ],
    english:
        "A fabric login confirms switch-side attachment. Name-server visibility, zoning and storage-side logical-unit presentation remain separate checks; never assume a fabric address proves all are valid.",
    arabic:
        "يؤكد دخول النسيج الاتصال بالمبدّل. يبقى ظهور خدمة الأسماء وتقسيم المناطق وإظهار الوحدة من التخزين فحوصًا مستقلة؛ عنوان النسيج لا يثبت نجاحها كلها.",
    sourceLabel: "Cisco MDS Fabric Login and Name Server Guide",
  ),
  NetworkStudyEntry(
    id: "storage-net-fc-zoning-mask",
    title: "Zoning and storage LUN masking serve different boundaries",
    titleAr: "تقسيم مناطق Fibre Channel وحجب LUN يعملان عند حدين مختلفين",
    aliases: [
      "fibre channel zoning vs lun masking access layers",
      "مناطق FC مقابل إظهار وحدات التخزين المسموحة",
    ],
    english:
        "Zoning determines permitted fabric visibility or exchanges; array-side masking determines which logical units are presented to a host. Both can affect visibility, and one does not replace the other.",
    arabic:
        "يحدد التقسيم إلى مناطق الرؤية أو التبادل المسموح داخل النسيج. يحدد حجب المصفوفة وحدات التخزين المعروضة للمضيف. تؤثر الآليتان في الرؤية ولا تغني إحداهما عن الأخرى.",
    sourceLabel:
        "Cisco MDS Zoning Guide; Red Hat Storage Administration documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-fc-zone-effective",
    title: "Configured Fibre Channel zones are not necessarily effective",
    titleAr: "المناطق المضبوطة في Fibre Channel قد لا تكون فعالة",
    aliases: [
      "fibre channel zone database effective active zoneset",
      "قاعدة المناطق مقابل المجموعة المفعلة",
    ],
    english:
        "A zone database can contain definitions not in the effective active zoneset. Inspect active policy when evaluating present visibility, and preserve intended definitions for change review.",
    arabic:
        "قد تضم قاعدة المناطق تعريفات ليست ضمن المجموعة المفعلة حاليًا. افحص السياسة الفعلية عند تقييم الرؤية الحالية واحتفظ بالتعريفات المقصودة لمراجعة التغيير.",
    sourceLabel: "Cisco MDS 9000 Series Fabric Configuration Guide: Zoning",
  ),
  NetworkStudyEntry(
    id: "storage-net-fc-vsan-fabric",
    title: "A VSAN is a logical Fibre Channel fabric",
    titleAr: "VSAN نسيج منطقي في Fibre Channel",
    aliases: [
      "fc vsan logical fabric not ethernet vlan",
      "مفهوم VSAN كنطاق نسيج Fibre Channel",
    ],
    english:
        "VSANs can separate Fibre Channel fabric services and state on common hardware. The logical separation does not create independent chassis, optics or power domains; evaluate physical dependencies separately.",
    arabic:
        "يمكن لـVSAN فصل خدمات وحالة أنسجة Fibre Channel فوق عتاد مشترك. لا يصنع الفصل المنطقي هياكل أو وحدات ضوئية أو تغذية مستقلة؛ قيّم الاعتماد المادي منفصلًا.",
    sourceLabel: "Cisco MDS 9000 Series Fabric Configuration Guide: VSANs",
  ),
  NetworkStudyEntry(
    id: "storage-net-fc-bbcredit",
    title: "What depleted Fibre Channel buffer credits mean",
    titleAr: "ما معنى نفاد اعتمادات المخزن في Fibre Channel؟",
    aliases: [
      "fibre channel bb credit zero egress slow drain",
      "نفاد رصيد BB على منفذ Fibre Channel",
    ],
    english:
        "A transmitter waits if it lacks buffer-to-buffer credit for that hop. A sustained zero-credit condition points to backpressure; it does not imply frames were corrupted or identify the original slow endpoint.",
    arabic:
        "ينتظر المرسل إذا نفد رصيد المخزن على الوصلة المباشرة. استمرار الصفر يشير إلى ضغط عكسي ولا يثبت تلف الإطارات ولا يحدد الطرف البطيء الأصلي.",
    sourceLabel:
        "Cisco MDS Slow Drain Device Detection documentation; INCITS Fibre Channel standards",
  ),
  NetworkStudyEntry(
    id: "storage-net-fc-slowdrain",
    title: "Why one slow-storage port can degrade other flows",
    titleAr: "لماذا قد يبطئ منفذ تخزين واحد تدفقات أخرى؟",
    aliases: [
      "fc slow drain cross fabric congestion symptoms",
      "انتشار الازدحام بسبب منفذ Fibre Channel بطيء",
    ],
    english:
        "A receiving device that does not return credits promptly can hold traffic in the fabric. Shared resources may then affect unrelated traffic; compare per-hop credit and congestion evidence with the original I/O symptoms.",
    arabic:
        "قد يحجز جهاز استقبال لا يعيد الاعتمادات سريعًا الحركة في النسيج. قد تؤثر الموارد المشتركة لاحقًا في حركة أخرى؛ قارن أدلة الرصيد والازدحام لكل وصلة مع أعراض التخزين الأصلية.",
    sourceLabel: "Cisco MDS Slow Drain Device Detection documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-fc-name-server",
    title: "A Fibre Channel Name Server is not DNS",
    titleAr: "خدمة أسماء Fibre Channel ليست DNS",
    aliases: [
      "fibre channel name server database vs dns",
      "فرق دليل أسماء نسيج الألياف عن DNS",
    ],
    english:
        "The fabric Name Server records Fibre Channel registrations and related identifiers. It is separate from Internet name resolution and its visibility can be filtered by fabric policy.",
    arabic:
        "تسجل خدمة أسماء النسيج معرّفات وتسجيلات Fibre Channel. وهي منفصلة عن تحويل أسماء الإنترنت وقد تخضع رؤيتها لسياسات النسيج.",
    sourceLabel: "Cisco MDS Fabric Login and Name Server Guide",
  ),
  NetworkStudyEntry(
    id: "storage-net-fc-iscsi-logical-equivalence",
    title: "Fibre Channel and iSCSI paths can address the same storage",
    titleAr: "قد تتصل مسارات Fibre Channel وiSCSI بالتخزين نفسه",
    aliases: [
      "block storage fc iscsi transport same array identity",
      "هوية مصفوفة مشتركة عبر FC وiSCSI",
    ],
    english:
        "Both transports can present block storage, but they carry different identities and fabric evidence. Treat correspondence to one logical device as proven only when documented and supported by the platform.",
    arabic:
        "قد يعرض كلا الناقلين تخزينًا كتليًا، لكن لهما معرّفات وأدلة نسيج مختلفة. لا تعتبرهما طريقين إلى وحدة واحدة إلا إذا كان ذلك موثقًا ومدعومًا من المنصة.",
    sourceLabel: "RFC 7143; INCITS Fibre Channel Protocol for SCSI",
  ),
  NetworkStudyEntry(
    id: "storage-net-guest-vs-fabric",
    title: "Guest mount health is different from datastore path health",
    titleAr: "سلامة التركيب داخل الضيف تختلف عن مسار مخزن المضيف",
    aliases: [
      "virtual lab guest nfs mount versus hypervisor datastore",
      "مسار تخزين الضيف مقابل مخزن بيانات المضيف",
    ],
    english:
        "A guest’s NFS or SMB mount can use its own virtual network, while the VM’s virtual disk is accessed by hypervisor storage services. Identify the affected layer before checking the wrong virtual NIC.",
    arabic:
        "قد يستخدم تركيب NFS أو SMB في الضيف شبكته الافتراضية، بينما يقرأ مشرف المحاكاة قرصه الافتراضي عبر خدمات تخزينه. حدّد الطبقة المتأثرة قبل فحص بطاقة افتراضية غير معنية.",
    sourceLabel: "Broadcom vSphere Storage documentation; RFC 8881",
  ),
  NetworkStudyEntry(
    id: "storage-net-storage-vswitch-uplink",
    title: "Separate virtual switches can share an uplink failure",
    titleAr: "قد تشترك مبدّلات افتراضية منفصلة في عطل الوصلة العليا",
    aliases: [
      "virtual storage different v switches same physical uplink",
      "مبدلات افتراضية منفصلة ووصلة تخزين مشتركة",
    ],
    english:
        "Virtual switch or port group names express policy and topology inside the host. Verify the actual physical adapter mapping, aggregation and upstream switching before counting them as independent storage paths.",
    arabic:
        "تمثل أسماء المبدّلات الافتراضية ومجموعات المنافذ سياسة المضيف وطوبولوجياه. تحقق من تعيين البطاقة المادية والتجميع والمبدّل العلوي قبل اعتبارها مسارات مستقلة.",
    sourceLabel: "Broadcom vSphere Networking and Storage documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-storage-vm-ping",
    title: "Guest ping does not verify management or storage vmkernel routes",
    titleAr: "اختبار ping من الضيف لا يتحقق من مسارات تخزين المضيف",
    aliases: [
      "guest ping storage vmkernel network route different",
      "فرق توصيلية الضيف عن مسار vmkernel للتخزين",
    ],
    english:
        "A guest uses its own addressing and routes. A hypervisor storage service can use a different host interface and network stack, so guest connectivity is not direct evidence about datastore paths.",
    arabic:
        "يستخدم الضيف عنونته ومساراته الخاصة. قد تستعمل خدمة تخزين المضيف واجهة ومسارًا شبكيًا مختلفين، فلا يصلح اتصال الضيف دليلًا مباشرًا على مسار مخزن البيانات.",
    sourceLabel: "Broadcom vSphere Networking and Storage documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-backup-vs-io-window",
    title: "Why parallel backups can hurt datastore latency",
    titleAr: "لماذا قد تزيد نسخ احتياطية متزامنة تأخير مخزن البيانات؟",
    aliases: [
      "virtual lab backup storage traffic latency overlap",
      "تداخل حركة النسخ الاحتياطي مع تخزين الآلات الافتراضية",
    ],
    english:
        "Backup streams and interactive VM I/O can share an uplink or array. Compare queue and storage latency during the overlapping window; throughput averaged across an hour can hide a short bottleneck.",
    arabic:
        "قد تشترك تدفقات النسخ الاحتياطي وعمليات الآلات التفاعلية في وصلة أو مصفوفة. قارن تأخير الطوابير والتخزين في فترة التداخل؛ قد يخفي متوسط الساعة اختناقًا قصيرًا.",
    sourceLabel:
        "Broadcom vSphere Performance Monitoring and Storage documentation",
  ),
  NetworkStudyEntry(
    id: "storage-net-vlan-vs-access-storage",
    title: "A dedicated storage VLAN is not a complete access policy",
    titleAr: "VLAN تخزين مخصصة ليست سياسة وصول مكتملة",
    aliases: [
      "storage vlan isolation versus initiator permission",
      "الفرق بين عزل VLAN وتفويض مبادر التخزين",
    ],
    english:
        "A VLAN limits the Layer 2 broadcast domain but does not by itself decide storage presentation or permitted routed access. Document routing policy, endpoint authorization and physical sharing as separate layers.",
    arabic:
        "تحد VLAN نطاق البث في الطبقة الثانية لكنها لا تحدد وحدها إظهار التخزين أو الوصول الموجّه المسموح. وثق سياسة التوجيه وتفويض الأطراف والمشاركة المادية كطبقات منفصلة.",
    sourceLabel:
        "IEEE 802.1Q; NIST SP 800-209 Security Guidelines for Storage Infrastructure",
  ),
  NetworkStudyEntry(
    id: "storage-net-local-cache-lab",
    title: "Why repeated lab reads can overstate network storage speed",
    titleAr: "لماذا تبالغ القراءات المتكررة في تقدير سرعة التخزين الشبكي؟",
    aliases: [
      "storage lab cache warm read network benchmark",
      "قراءة تخزين دافئة تعطي قياسًا مضللًا",
    ],
    english:
        "A repeated read may be served by caches and transfer little storage traffic. Record cache state and verify interface bytes and operation counts before naming the measurement as network goodput.",
    arabic:
        "قد تُخدم القراءة المتكررة من الذاكرة المؤقتة وتنقل قليلًا من البيانات. وثق حالة الذاكرة وتحقق من بايتات الواجهة وعدد العمليات قبل وصف القياس بمعدل النقل الشبكي.",
    sourceLabel: "Microsoft Learn: DiskSpd documentation; RFC 8881",
  ),
  NetworkStudyEntry(
    id: "storage-net-baseline-storage-test",
    title: "Use three independent measures to isolate storage slowness",
    titleAr: "اعزل بطء التخزين بثلاثة مقاييس مستقلة",
    aliases: [
      "network storage telemetry host array interface correlation",
      "ربط قياسات المضيف والمصفوفة والواجهة",
    ],
    english:
        "Record host completion latency, network queue or retransmission counters, and array-side latency over the same interval. Their disagreement narrows where time is being spent without treating one metric as proof.",
    arabic:
        "سجّل زمن إتمام المضيف وعدادات طوابير الشبكة أو إعاداتها وتأخير المصفوفة للفترة نفسها. يساعد اختلافها في تحديد موضع الانتظار دون اعتبار مؤشر واحد دليلًا حاسمًا.",
    sourceLabel:
        "Microsoft Learn: Windows Performance Counters; Red Hat Storage Performance documentation",
  ),
];
