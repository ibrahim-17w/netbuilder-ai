import 'network_study_entry.dart';

/// Bilingual offline operational diagnostics and measurement interpretation.
const List<NetworkStudyEntry> networkStudyOperations = [
  NetworkStudyEntry(
    id: "ops-crc-rate",
    title: "CRC counters rise only while transferring",
    titleAr: "عداد CRC يرتفع فقط أثناء النقل",
    aliases: [
      "crc increases under load",
      "ethernet fcs counter rising",
      "عداد crc يرتفع أثناء نقل البيانات",
    ],
    english:
        "Compare the change in receive CRC/FCS errors over a known interval, not just the total. An increase means corrupted frames arrived at that receiver; compare both ends and a known-good cable or optics in a lab. The counter alone does not identify which component failed.",
    arabic:
        "قارن زيادة أخطاء CRC أو FCS في الاستقبال خلال فترة محددة بدل قراءة الإجمالي فقط. الزيادة تعني وصول إطارات تالفة إلى ذلك الطرف؛ قارن الطرفين وكابلًا أو وحدة ضوئية معروفة السلامة في المختبر. العداد وحده لا يحدد العنصر المعطّل.",
    sourceLabel: "Cisco Ethernet interface error troubleshooting",
  ),
  NetworkStudyEntry(
    id: "ops-duplex-late-collisions",
    title: "Late collisions point to a link-mode check",
    titleAr: "التصادمات المتأخرة تستدعي فحص نمط الرابط",
    aliases: [
      "late collisions one end half duplex",
      "ethernet duplex mismatch crc late collision",
      "تصادمات متأخرة واختلاف الدوبلكس",
    ],
    english:
        "Confirm the negotiated speed and duplex on both ends. Duplex mismatch can produce late collisions on the half-duplex side and frame errors on the other. An incrementing late-collision counter is not normal for a full-duplex link. Keep both ends on compatible settings.",
    arabic:
        "تحقق من السرعة ونمط الازدواج المتفاوض عليهما عند الطرفين. قد تظهر تصادمات متأخرة عند طرف نصف الازدواج وأخطاء إطارات عند الطرف الآخر. زيادة عداد التصادمات المتأخرة ليست طبيعية لرابط كامل الازدواج. اجعل إعداد الطرفين متوافقًا.",
    sourceLabel: "Cisco Ethernet Auto-Negotiation guide",
  ),
  NetworkStudyEntry(
    id: "ops-link-up-lower-speed",
    title: "A gigabit copper link comes up at only 100 Mbps",
    titleAr: "رابط نحاسي جيجابت يعمل بسرعة 100 ميجابت فقط",
    aliases: [
      "gigabit link negotiates only 100 mbps cable pairs",
      "link up 100 instead of 1000",
      "الرابط يعمل مئة بدل ألف ميجابت",
    ],
    english:
        "First confirm both ends advertise gigabit. Then test the patch lead and permanent run one at a time in a practice setup: 1000BASE-T needs four working pairs, while 100BASE-TX uses two. Link-up at 100 Mbps does not certify all four pairs.",
    arabic:
        "تأكد أولًا من أن كلا الطرفين يعرض سرعة جيجابت. بعد ذلك جرّب سلك التوصيل والمسار الثابت كلًا على حدة في المختبر: يحتاج ‎1000BASE-T‎ أربعة أزواج سليمة بينما يستخدم ‎100BASE-TX‎ زوجين. عمل الرابط عند 100 ميجابت لا يثبت سلامة الأزواج الأربعة.",
    sourceLabel: "Cisco Ethernet Auto-Negotiation guide; IEEE 802.3",
  ),
  NetworkStudyEntry(
    id: "ops-fiber-rx-low",
    title: "One optical receiver reports low light",
    titleAr: "أحد المستقبلين الضوئيين يسجل قدرة استقبال منخفضة",
    aliases: [
      "fiber dom receive power low one side",
      "sfp rx low tx normal attenuation",
      "قدرة استقبال الألياف منخفضة عند طرف واحد",
    ],
    english:
        "Compare the alarming receiver’s optical level with its module thresholds and the remote transmitter reading. The reverse strand can still work; a dirty connector, bend, excessive loss or weak transmitter is plausible. Do not compare dBm against another module’s limits or infer the fault from one reading.",
    arabic:
        "قارن مستوى الاستقبال الذي أعطى الإنذار بحدود وحدته وبقراءة المرسل المقابل. قد يبقى الليف في الاتجاه العكسي سليمًا؛ الاحتمالات تشمل موصلًا غير نظيف أو انحناء أو فقدًا كبيرًا أو مرسلًا ضعيفًا. لا تقارن dBm بحدود وحدة أخرى ولا تجزم بسبب واحد من قراءة منفردة.",
    sourceLabel: "Cisco optical transceiver DOM documentation",
  ),
  NetworkStudyEntry(
    id: "ops-fiber-no-link",
    title: "Two fiber ports stay down after patching",
    titleAr: "منفذا ألياف يظلان متوقفين بعد التوصيل",
    aliases: [
      "fiber no link verify tx rx polarity optics match",
      "fiber lc cable no link after patch",
      "الألياف لا تعمل تحقق من قطبية الإرسال والاستقبال",
    ],
    english:
        "For a conventional two-strand link, verify each transmitter reaches the opposite receiver and both transceivers are compatible in speed, wavelength, fiber type and reach. BiDi uses a matching wavelength pair on one strand, not identical two-strand assumptions. Check the module datasheets; avoid looking into fiber ends.",
    arabic:
        "في وصلة تقليدية بليفين تحقق أن كل مرسل يصل إلى المستقبل المقابل وأن الوحدتين متوافقتان في السرعة والطول الموجي ونوع الليف والمدى. تستخدم BiDi زوج أطوال موجية متكامل على ليف واحد، فلا تطبّق عليها افتراضات الليفين. راجع مواصفات الوحدات ولا تنظر في أطراف الألياف.",
    sourceLabel: "Cisco Transceiver Modules Compatibility Information",
  ),
  NetworkStudyEntry(
    id: "ops-poe-budget-full",
    title: "A data port works but a PoE device will not power up",
    titleAr: "منفذ البيانات يعمل لكن جهاز PoE لا يحصل على الطاقة",
    aliases: [
      "poe port data works no power",
      "poe budget exhausted access point off",
      "منفذ poe ينقل بيانات ولا يشغل الجهاز",
    ],
    english:
        "Data link and PoE allocation are separate. Check that the port supports PoE, that the powered device is detected, and that the switch has budget and a compatible power class. Unused data ports do not imply spare PoE watts; compare per-port allocation with aggregate available power.",
    arabic:
        "رابط البيانات وتخصيص طاقة PoE عمليتان منفصلتان. تحقق من دعم المنفذ للطاقة واكتشاف الجهاز ومن وجود ميزانية طاقة وفئة متوافقة. وجود منافذ بيانات فارغة لا يعني وجود واطات متاحة؛ قارن تخصيص المنفذ بقدرة المحوّل المتبقية.",
    sourceLabel: "Cisco Catalyst PoE configuration guide",
  ),
  NetworkStudyEntry(
    id: "ops-poe-low-power-mode",
    title: "An access point boots but operates with reduced features",
    titleAr: "نقطة الوصول تقلع لكن بعض وظائفها معطلة",
    aliases: [
      "poe access point reduced power mode radios disabled",
      "ap boots lower poe class power feature reduced",
      "نقطة الوصول تعمل بقدرة منخفضة وبعض الميزات متوقفة",
    ],
    english:
        "Some access points can start on a lower negotiated supply and disable features. Check the device-specific power mode and supported features for that wattage; do not assume a successful boot proves full operation. Compare both allocated power and the vendor’s requirements.",
    arabic:
        "يمكن لبعض نقاط الوصول أن تقلع بطاقة متفاوض عليها أقل وتعطّل وظائف معينة. تحقق من وضع الطاقة الخاص بالجهاز والوظائف المتاحة عند تلك القدرة؛ نجاح الإقلاع لا يثبت التشغيل الكامل. قارن الطاقة المخصصة بمتطلبات الشركة المصنّعة.",
    sourceLabel: "Cisco Catalyst access point power requirements",
  ),
  NetworkStudyEntry(
    id: "ops-link-flaps",
    title: "A physical link flips between up and down",
    titleAr: "الرابط الفيزيائي يتكرر صعوده وهبوطه",
    aliases: [
      "physical link flaps link up down counter",
      "link transitions timestamps isolate physical flap",
      "الرابط يتكرر صعوده وهبوطه كيف أميز العطل",
    ],
    english:
        "Compare timestamped transitions at both ends and note whether errors increase before the link drops. Repeated transitions can indicate a physical or negotiation problem but are not themselves its cause. A stable carrier with only a protocol state change is a different diagnosis.",
    arabic:
        "قارن أوقات تغير حالة الرابط عند الطرفين ولاحظ هل تزداد الأخطاء قبل الانقطاع. تكرار التغير قد يدل على مشكلة فيزيائية أو تفاوضية لكنه ليس سببًا بحد ذاته. ثبات الرابط الفيزيائي مع تغير البروتوكول وحده حالة تشخيصية أخرى.",
    sourceLabel: "Cisco Troubleshoot Switch Port and Interface Problems",
  ),
  NetworkStudyEntry(
    id: "ops-output-drops-clean-crc",
    title: "Output drops rise without CRC errors",
    titleAr: "تزداد إسقاطات الإرسال دون أخطاء CRC",
    aliases: [
      "output drops no crc errors congestion queue",
      "egress drops clean physical counters",
      "إسقاطات إخراج ترتفع دون أخطاء crc",
    ],
    english:
        "Output queue drops and CRC errors describe different boundaries. Drops on a clean link can result from more traffic arriving at an egress queue than it can send or buffer. Compare queue drops, utilization and the time window; long averages can hide bursts.",
    arabic:
        "إسقاطات طابور الإرسال وأخطاء CRC تصف مرحلتين مختلفتين. قد تُسقط وصلة سليمة حزمًا لأن طابور الإرسال يستقبل أكثر مما يستطيع إرساله أو تخزينه. قارن عدادات الطابور والاستغلال والفترة الزمنية؛ المتوسط الطويل قد يخفي الدفقات.",
    sourceLabel: "Cisco Catalyst QoS queue troubleshooting",
  ),
  NetworkStudyEntry(
    id: "ops-ingress-discards-clean",
    title: "Input discards rise but receive errors stay flat",
    titleAr: "إسقاطات الإدخال ترتفع وأخطاء الاستقبال ثابتة",
    aliases: [
      "input discards not input errors difference",
      "ifindiscards without crc errors",
      "ما الفرق بين إسقاطات الإدخال وأخطاء الاستقبال",
    ],
    english:
        "An input discard can mean a frame was deliberately not delivered despite having no detectable frame error, for example because buffers were unavailable. An input error prevents delivery because of an error. Check how the device maps its hardware counters before interpreting a single number.",
    arabic:
        "قد يعني إسقاط الإدخال أن الإطار لم يُسلّم رغم عدم وجود خطأ قابل للكشف فيه، مثل عدم توفر ذاكرة التخزين المؤقت. أما خطأ الإدخال فيمنع التسليم بسبب وجود خطأ. تحقق من طريقة ربط الجهاز لعداداته قبل تفسير رقم واحد.",
    sourceLabel: "RFC 2863 IF-MIB",
  ),
  NetworkStudyEntry(
    id: "ops-counter-restart",
    title: "A negative traffic rate appears after an interface restart",
    titleAr: "يظهر معدل حركة سالب بعد إعادة تشغيل واجهة",
    aliases: [
      "negative counter rate after interface restart",
      "ifcounterdiscontinuitytime counter reset snmp",
      "معدل حركة سالب بعد تصفير العداد",
    ],
    english:
        "A decreasing cumulative counter may be a reset, wrap or changed interface identity. Check its discontinuity timestamp and identify the same interface before calculating a delta. Discard the affected interval if continuity is lost; prefer high-capacity counters where available.",
    arabic:
        "انخفاض عداد تراكمي قد ينجم عن تصفير أو التفاف العداد أو تغير هوية الواجهة. تحقق من وقت انقطاع استمرارية العداد ومن تطابق الواجهة قبل حساب الفرق. استبعد الفترة المتأثرة إذا انقطعت الاستمرارية واستخدم العدادات عالية السعة عند توفرها.",
    sourceLabel: "RFC 2863 IF-MIB",
  ),
  NetworkStudyEntry(
    id: "ops-counter-utilization",
    title: "Convert octet deltas to separate link utilization rates",
    titleAr: "تحويل فرق عدادات البايتات إلى استغلال منفصل لكل اتجاه",
    aliases: [
      "calculate interface utilization ifhcin octets delta",
      "octet counters bits per second full duplex",
      "حساب استغلال رابط مزدوج من عدادات البايتات",
    ],
    english:
        "Subtract the earlier counter from the later one on the same interface and direction, multiply octets by eight, then divide by elapsed seconds. Use negotiated link rate to estimate utilization; report transmit and receive separately on full duplex. IF-MIB counters may not include all wire overhead.",
    arabic:
        "اطرح قراءة العداد الأقدم من الأحدث للواجهة والاتجاه نفسيهما، واضرب عدد البايتات في ثمانية ثم اقسم على الثواني المنقضية. استخدم سرعة الرابط المتفاوض عليها لتقدير الاستغلال، واذكر الإرسال والاستقبال منفصلين في الازدواج الكامل. قد لا تشمل عدادات IF-MIB كل حمل الطبقة الفيزيائية.",
    sourceLabel: "RFC 2863 IF-MIB",
  ),
  NetworkStudyEntry(
    id: "ops-latency-jitter-compare",
    title: "Stable average latency can hide jitter",
    titleAr: "متوسط تأخير ثابت قد يخفي تذبذبًا كبيرًا",
    aliases: [
      "low average rtt big jitter interpretation",
      "delay variation intermittent voice quality",
      "متوسط تأخير منخفض لكن التذبذب مرتفع",
    ],
    english:
        "Average RTT summarizes a round trip, not its variability or one-way delay. Compare distributions or successive delay differences over the same interval. Without synchronized clocks and directional measurement, do not present an RTT change as proof of which direction is slow.",
    arabic:
        "يلخص متوسط RTT زمن الذهاب والعودة لا تذبذبه أو تأخير اتجاه واحد. قارن التوزيع أو فروق التأخير المتعاقبة ضمن الفترة نفسها. لا تعتبر تغير RTT دليلًا على بطء اتجاه بعينه من دون ساعات متزامنة وقياس اتجاهي.",
    sourceLabel: "RFC 3393 IP Packet Delay Variation",
  ),
  NetworkStudyEntry(
    id: "ops-loss-timeout-window",
    title: "Late packets and lost packets depend on the observation window",
    titleAr: "تمييز الحزم المتأخرة والمفقودة يعتمد على نافذة الرصد",
    aliases: [
      "packet loss measurement timeout threshold late arrivals",
      "delayed packet counted lost observation window",
      "الحزمة المتأخرة تُحسب مفقودة حسب مهلة القياس",
    ],
    english:
        "Report probe size, sampling interval and the waiting threshold alongside loss. A probe arriving after the threshold may be classified as lost by that test even though it arrived eventually. Compare matching measurement settings before concluding that two designs differ.",
    arabic:
        "اذكر حجم الحزمة وفاصل أخذ العينات ومهلة الانتظار مع نسبة الفقد. قد يحسب الاختبار حزمةً وصلت بعد المهلة ضمن المفقود رغم وصولها لاحقًا. قارن القياسات ذات الإعدادات نفسها قبل الحكم بوجود فرق بين التصميمين.",
    sourceLabel: "RFC 7680 One-Way Loss Metric",
  ),
  NetworkStudyEntry(
    id: "ops-bufferbloat-queue-delay",
    title:
        "Latency increases during bulk transfers while throughput stays high",
    titleAr: "التأخير يرتفع مع النقل الكبير رغم بقاء الإنتاجية عالية",
    aliases: [
      "loaded latency high throughput bufferbloat queue",
      "ping gets slow during bulk transfer high speed",
      "ارتفاع التأخير عند امتلاء الطوابير أثناء النقل",
    ],
    english:
        "A persistent queue can add delay even when the link delivers close to its capacity and loses few packets. Compare idle and loaded measurements. In an offline scenario, try changing only load or the modeled queue policy to see which affects delay; deeper buffers are not automatically better.",
    arabic:
        "قد يضيف الطابور المستمر تأخيرًا رغم أن الوصلة تعمل قرب سعتها ولا تفقد إلا قليلًا من الحزم. قارن القياس في الخمول وتحت الحمل. في المختبر غيّر الحمل وحده أو سياسة الطابور وحدها لتعرف تأثير كل منهما؛ زيادة عمق الذاكرة ليست أفضل دائمًا.",
    sourceLabel: "RFC 7567 Active Queue Management recommendations",
  ),
  NetworkStudyEntry(
    id: "ops-dscp-marking-queue",
    title: "DSCP is present but does not prove priority treatment",
    titleAr: "وجود DSCP لا يثبت حصول الحزمة على الأولوية",
    aliases: [
      "dscp marked but still delayed qos queue",
      "dscp marking does not guarantee priority",
      "علامة dscp موجودة لكن الحزمة لا تأخذ أولوية",
    ],
    english:
        "A DSCP label requests treatment under a network’s policy; it does not guarantee a queue assignment end to end. Review classification, trust or remarking, and the actual queue used at each modeled bottleneck. A mark in a capture proves only the observed header value.",
    arabic:
        "تعبّر علامة DSCP عن معاملة مطلوبة حسب سياسة الشبكة، لكنها لا تضمن طابورًا محددًا على كامل المسار. افحص التصنيف واعتماد العلامة أو إعادة كتابتها والطابور المستخدم عند مواضع الاختناق. ظهور العلامة في الالتقاط يثبت قيمة الحقل فقط.",
    sourceLabel: "RFC 2474 Differentiated Services field",
  ),
  NetworkStudyEntry(
    id: "ops-pause-frames-congestion",
    title: "Pause counters rise with no packet corruption",
    titleAr: "عداد إطارات التوقف يرتفع دون تلف الحزم",
    aliases: [
      "ethernet pause counter increases no errors",
      "flow control pause frames congestion queue",
      "عداد pause يرتفع دون أخطاء إطارات",
    ],
    english:
        "Ethernet PAUSE is link-local flow control: it asks the peer to wait, rather than reporting corrupt frames. Read transmit and receive PAUSE separately and compare them with load and queue signals. Pausing may shift congestion upstream; it does not create link capacity.",
    arabic:
        "إطار Ethernet PAUSE يتحكم بالتدفق على الرابط نفسه؛ يطلب من الطرف المقابل الانتظار ولا يعني تلف الإطارات. افصل عدادات الإرسال والاستقبال وقارنها بالحمل والطوابير. قد ينقل التوقف الاختناق إلى الوصلة السابقة لكنه لا يزيد السعة.",
    sourceLabel: "IEEE 802.3 MAC Control; Cisco Ethernet flow control",
  ),
  NetworkStudyEntry(
    id: "ops-guest-ssid-vlan-placement",
    title: "A guest SSID needs an explicit network mapping",
    titleAr: "شبكة الضيوف اللاسلكية تحتاج ربطًا صريحًا بشبكة منفصلة",
    aliases: [
      "guest ssid mapped to wrong vlan policy profile",
      "guest wifi ssid name alone not isolation",
      "اسم شبكة الضيوف لا يعزلها ربط vlan",
    ],
    english:
        "An SSID is a wireless label, not a security boundary. Verify the SSID’s policy or VLAN mapping and whether traffic is bridged or tunneled at the modeled point. Then verify the separate guest gateway and intentional reachability policy; renaming the SSID changes neither.",
    arabic:
        "اسم SSID علامة تعريف لاسلكية وليس حدًا أمنيًا. افحص ربط SSID بالسياسة أو VLAN وحدد أين تُجسر الحركة أو تُنقل عبر نفق في النموذج. ثم تحقق من بوابة الضيوف المنفصلة وسياسة الوصول المقصودة؛ تغيير اسم الشبكة لا يغيّر ذلك.",
    sourceLabel: "Cisco Catalyst 9800 wireless policy profiles",
  ),
  NetworkStudyEntry(
    id: "ops-guest-client-isolation-vlan",
    title: "Guest VLAN separation and guest-to-guest isolation differ",
    titleAr: "فصل VLAN للضيوف يختلف عن العزل بين الضيوف",
    aliases: [
      "same guest vlan can clients talk client isolation",
      "guest vlan separation versus peer to peer blocking",
      "الفرق بين فصل vlan وعزل الأجهزة داخل شبكة الضيوف",
    ],
    english:
        "A guest VLAN separates guests from other Layer 2 segments. It does not inherently stop guests in the same segment from reaching one another. Evaluate the supported peer-blocking or isolation scope, and test same-segment and guest-to-staff reachability as separate modeled cases.",
    arabic:
        "تفصل VLAN الضيوف عن نطاقات الطبقة الثانية الأخرى، لكنها لا تمنع تلقائيًا اتصال ضيف بآخر ضمن النطاق نفسه. افحص نطاق ميزة عزل النظراء التي تدعمها المنصة، واختبر الاتصال بين الضيوف والاتصال من الضيوف إلى الموظفين كحالتين منفصلتين في النموذج.",
    sourceLabel: "Cisco Catalyst 9800 Peer-to-Peer Blocking",
  ),
  NetworkStudyEntry(
    id: "ops-gns3-link-control-scope",
    title: "GNS3 simulated delay and loss do not measure hardware",
    titleAr: "التأخير والفقد في GNS3 لا يقيسان أداء الأجهزة",
    aliases: [
      "gns3 link control delay jitter loss simulated limitation",
      "gns3 filter not physical cable diagnostics",
      "تأخير وفقد gns3 محاكاة وليسا قياس كابل حقيقي",
    ],
    english:
        "GNS3 Link Control can introduce configured delay, jitter or loss on an emulated link. Those effects are controlled lab inputs, not measurements of optical power, copper quality or physical switch forwarding capacity. Record the chosen settings and distinguish them from outcomes the endpoints observe.",
    arabic:
        "تستطيع ميزة Link Control في GNS3 إضافة تأخير أو تذبذب أو فقد مضبوط إلى رابط محاكى. هذه مؤثرات مُدخلة في المختبر وليست قياسات للضوء أو جودة النحاس أو قدرة محوّل فعلي. سجّل الإعدادات المستخدمة وافصلها عما ترصده نقاط النهاية.",
    sourceLabel: "GNS3 Documentation: Link Control",
  ),
];
