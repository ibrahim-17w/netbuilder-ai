import 'network_study_entry.dart';

// Read-only lessons about infrastructure and evidence, not plant operation.
const networkStudyIndustrial = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "industrial-dc-feed-pair",
    title: "Dual DC inputs are not always independent feeds",
    titleAr: "مدخلا تيار مستمر لا يعنيان مصدرين مستقلين",
    aliases: [
      "industrial switch dual dc feed independent upstream",
      "استقلال مصدرَي التغذية لمبدّل صناعي",
    ],
    english:
        "Trace both inputs back to breakers, supplies and UPS units. Two terminal blocks connected to one supply still share its failure domain.",
    arabic:
        "تتبّع المدخلين إلى القواطع والمزوّدات ووحدات UPS؛ وجود كتلتَي توصيل على مزوّد واحد يبقيهما ضمن نطاق العطل نفسه.",
    sourceLabel: "Cisco Industrial Ethernet Hardware Installation Guides",
  ),
  NetworkStudyEntry(
    id: "industrial-dc-status-partial",
    title: "One lost DC feed can leave the switch forwarding",
    titleAr: "قد يستمر المبدّل في التمرير عند فقد مدخل تغذية",
    aliases: [
      "industrial switch one dc feed alarm still passing traffic",
      "إنذار فقد مصدر تغذية مع استمرار التمرير",
    ],
    english:
        "Traffic surviving a feed failure shows the remaining feed is currently carrying the switch, not that redundancy remains. Keep a distinct degraded-power state in monitoring.",
    arabic:
        "استمرار الحركة بعد تعطل مدخل يدل على أن المدخل الباقي يغذي المبدّل حاليًا، لا على بقاء التكرار. خصّص حالة مراقبة مستقلة لتدهور التغذية.",
    sourceLabel: "Cisco Industrial Ethernet Hardware Installation Guides",
  ),
  NetworkStudyEntry(
    id: "industrial-alarm-relay-state",
    title: "Dry-contact alarm state versus alarm meaning",
    titleAr: "حالة تلامس الإنذار الجاف مقابل معنى الإنذار",
    aliases: [
      "industrial network switch dry contact alarm normal state",
      "الحالة الطبيعية لمرحل إنذار المبدّل",
    ],
    english:
        "A dry contact reports a relay’s state without supplying its own signal voltage. Whether open or closed means alarm depends on the terminal pair, configuration and external wiring.",
    arabic:
        "يبلّغ التلامس الجاف عن حالة المرحّل دون توفير جهد للإشارة. يعتمد معنى الفتح أو الإغلاق على زوج الأطراف والإعداد والتوصيل الخارجي.",
    sourceLabel:
        "Cisco Industrial Ethernet Hardware Installation Guides: Alarm Relay",
  ),
  NetworkStudyEntry(
    id: "industrial-alarm-contact-failsafe",
    title: "Identify a cabinet alarm that signals loss of power",
    titleAr: "فهم إنذار خزانة يشير إلى فقد التغذية",
    aliases: [
      "dry contact alarm loss of switch power fail safe",
      "تلامس إنذار عند انقطاع تغذية المبدّل",
    ],
    english:
        "A relay may default to an alarm state when power is absent. Compare the documented unpowered contact state with the monitor’s independent power and interpretation before assuming an alarm proves a particular network fault.",
    arabic:
        "قد يعود المرحّل إلى حالة إنذار عند انقطاع التغذية. قارن حالة التلامس دون تغذية بما يقرأه جهاز المراقبة المستقل عنها قبل افتراض عطل شبكي محدد.",
    sourceLabel:
        "Cisco Industrial Ethernet Hardware Installation Guides: Alarm Relay",
  ),
  NetworkStudyEntry(
    id: "industrial-input-vs-endpoint-power",
    title: "Cabinet switch power and sensor-network power can fail separately",
    titleAr: "قد تنفصل أعطال طاقة المبدّل عن طاقة شبكة المجسات",
    aliases: [
      "industrial switch online endpoint power domain loss",
      "المبدّل متصل لكن الأجهزة الطرفية فقدت التغذية",
    ],
    english:
        "A reachable switch only proves it is powered and its own management path works. A group of unreachable endpoints can share a separate distribution branch; correlate the affected ports and endpoint power records.",
    arabic:
        "إمكان الوصول إلى المبدّل يثبت تغذيته وعمل مسار إدارته فقط. قد تتشارك الأجهزة الطرفية المنقطعة فرع تغذية آخر؛ اربط المنافذ المتأثرة بسجل طاقة الطرفيات.",
    sourceLabel: "NIST SP 800-82 Rev. 3: OT Architecture and Availability",
  ),
  NetworkStudyEntry(
    id: "industrial-power-led-scope",
    title: "LED labels can distinguish power, alarm and link",
    titleAr: "تفرق مؤشرات الجهاز بين التغذية والإنذار والوصلة",
    aliases: [
      "industrial switch led pwr alarm link meaning",
      "دلالة مؤشرات الطاقة والإنذار والوصلة",
    ],
    english:
        "A healthy power LED does not indicate an active Ethernet link, and an alarm LED need not indicate loss of traffic. Use the exact model’s legend or event report rather than relying on color alone.",
    arabic:
        "لا يعني مؤشر التغذية السليم وجود وصلة إيثرنت فعّالة، ولا يعني مؤشر الإنذار بالضرورة انقطاع الحركة. استخدم دليل الطراز أو تقرير الحدث بدل الاعتماد على اللون وحده.",
    sourceLabel: "Cisco Industrial Ethernet Hardware Installation Guides: LEDs",
  ),
  NetworkStudyEntry(
    id: "industrial-thermal-trend",
    title: "Read cabinet temperature separately from link counters",
    titleAr: "قراءة حرارة الخزانة بمعزل عن عدادات الوصلات",
    aliases: [
      "industrial ethernet cabinet temperature interface error correlation",
      "ارتباط حرارة خزانة الشبكة بأخطاء المنافذ",
    ],
    english:
        "A rising temperature trend can precede device alarms, but it does not prove that a particular error burst was thermal. Compare environmental and link timestamps and the equipment’s stated operating range.",
    arabic:
        "قد يسبق ارتفاع الحرارة إنذار الجهاز لكنه لا يثبت أن دفعة أخطاء محددة كانت حرارية. قارن توقيت البيئة وأخطاء الوصلة وحدود التشغيل المعلنة للجهاز.",
    sourceLabel:
        "Cisco Industrial Ethernet Hardware Installation Guides: Operating Environment",
  ),
  NetworkStudyEntry(
    id: "industrial-derate-rating",
    title: "Why a cabinet’s temperature rating is not the switch’s rating",
    titleAr: "لماذا لا يساوي تصنيف حرارة الخزانة تصنيف المبدّل؟",
    aliases: [
      "industrial switch temperature derating cabinet environment",
      "خفض حدود تشغيل المبدّل حسب الخزانة",
    ],
    english:
        "Ratings can depend on airflow, orientation and installed accessories. Evaluate the switch at its actual cabinet location and compare against applicable installation requirements rather than the cabinet’s external rating.",
    arabic:
        "قد تتأثر الحدود بالتهوية واتجاه التركيب والملحقات. قيّم المبدّل في موقعه الفعلي داخل الخزانة وقارن بشروط تركيبه، لا بتصنيف الخزانة الخارجي وحده.",
    sourceLabel: "Cisco Industrial Ethernet Hardware Installation Guides",
  ),
  NetworkStudyEntry(
    id: "industrial-connector-lock",
    title: "Mechanical connector retention versus frame delivery",
    titleAr: "تثبيت الموصل ماديًا مقابل تمرير الإطار",
    aliases: [
      "industrial ethernet rugged connector retention vibration",
      "تثبيت موصل إيثرنت الصناعي مع الاهتزاز",
    ],
    english:
        "A locking connector reduces accidental unplugging but does not prove the link meets its electrical and environmental requirements. Correlate intermittent link events with approved inspection records rather than trusting visual fit.",
    arabic:
        "يخفف الموصل القابل للقفل الانفصال العرضي لكنه لا يثبت توافق الوصلة كهربائيًا وبيئيًا. اربط الانقطاعات المؤقتة بسجلات الفحص المعتمد بدل الاكتفاء بالمظهر.",
    sourceLabel: "ODVA EtherNet/IP Media Planning and Installation Manual",
  ),
  NetworkStudyEntry(
    id: "industrial-coding-m12",
    title: "Why two M12 connectors may not be interchangeable",
    titleAr: "لماذا لا يمكن تبديل أي موصلين من نوع M12؟",
    aliases: [
      "m12 ethernet connector coding not interchangeable",
      "اختلاف ترميز موصل M12 لإيثرنت",
    ],
    english:
        "M12 describes a family; coding and supported pairs depend on the variant. Choose the connector from the documented interface and cabling design rather than assuming mechanical resemblance is sufficient.",
    arabic:
        "يشير M12 إلى عائلة موصلات؛ يعتمد الترميز وأزواج الأسلاك المدعومة على النسخة. اختر الموصل حسب واجهة الجهاز وتصميم الكابل الموثق، لا حسب تشابه الشكل.",
    sourceLabel:
        "IEC 61076-2 connector standards; ODVA EtherNet/IP media guidance",
  ),
  NetworkStudyEntry(
    id: "industrial-separation-route",
    title: "The cable route matters to fault isolation",
    titleAr: "مسار الكبل مهم لعزل سبب الأعطال",
    aliases: [
      "industrial network cable route cabinet fault isolation",
      "تحديد مسار كبل الشبكة الصناعي لعزل الأعطال",
    ],
    english:
        "A physical path record helps distinguish links sharing cabinet routes and environmental exposure. Multiple errors on the same route suggest a common cause to investigate, not proof that all switch ports are defective.",
    arabic:
        "يساعد سجل المسار المادي في معرفة الوصلات المشتركة في مسارات الخزانة والظروف البيئية. أخطاء عدة في مسار واحد ترجح سببًا مشتركًا للفحص ولا تثبت عطل كل منافذ المبدّل.",
    sourceLabel: "ODVA EtherNet/IP Media Planning and Installation Manual",
  ),
  NetworkStudyEntry(
    id: "industrial-console-vs-inband",
    title: "Console access and Ethernet management are independent",
    titleAr: "وصول الكونسول مستقل عن إدارة إيثرنت",
    aliases: [
      "serial console up management ip unreachable",
      "وحدة التحكم تعمل وعنوان الإدارة لا يستجيب",
    ],
    english:
        "A live local console shows the device control plane is accessible through that path. It does not confirm that the management VLAN, default route or remote access policy is working.",
    arabic:
        "يثبت عمل وحدة التحكم المحلية إمكان الوصول إلى جهاز التحكم في المبدّل عبرها، لكنه لا يثبت سلامة VLAN الإدارة أو المسار الافتراضي أو سياسة الوصول البعيد.",
    sourceLabel:
        "Cisco Industrial Ethernet Hardware Installation Guides: Console Port",
  ),
  NetworkStudyEntry(
    id: "industrial-spare-paper-record",
    title: "Use inventory evidence before judging a swap",
    titleAr: "راجع سجلات الجرد قبل تقييم استبدال الجهاز",
    aliases: [
      "industrial network switch spare hardware inventory swap",
      "جرد جهاز الشبكة البديل قبل الاستبدال",
    ],
    english:
        "Match the hardware family, firmware compatibility and physical interfaces in the asset record. A device with a similar faceplate is not necessarily an equivalent spare.",
    arabic:
        "طابق عائلة العتاد وتوافق البرمجيات الثابتة والواجهات المادية مع سجل الأصل. تشابه واجهة الجهاز الخارجية لا يجعله بالضرورة بديلًا مكافئًا.",
    sourceLabel: "NIST SP 800-82 Rev. 3: Asset Management",
  ),
  NetworkStudyEntry(
    id: "industrial-boot-stages",
    title: "Separate power-on, boot and management readiness",
    titleAr: "افصل تشغيل التغذية عن الإقلاع وجاهزية الإدارة",
    aliases: [
      "industrial switch power on ready boot phases timestamps",
      "مراحل إقلاع المبدّل واستعادة إدارته",
    ],
    english:
        "Record physical power indication, Ethernet link establishment and management readiness separately. After an outage, the first reachable management response can lag behind link-up without proving a persistent fault.",
    arabic:
        "وثّق ظهور التغذية وإنشاء الوصلة وجاهزية الإدارة كلًا على حدة. بعد الانقطاع قد تتأخر أول استجابة إدارية عن صعود الوصلة من دون أن يثبت ذلك وجود عطل مستمر.",
    sourceLabel:
        "Cisco Industrial Ethernet Hardware Installation Guides: Status LEDs",
  ),
  NetworkStudyEntry(
    id: "industrial-dual-ups-cabinet",
    title: "Separate UPS labels can conceal shared dependencies",
    titleAr: "قد تخفي تسميتا UPS مختلفتان اعتمادات مشتركة",
    aliases: [
      "industrial redundant ups upstream common dependence",
      "اعتماد مشترك لمصدرَي UPS في خزانة",
    ],
    english:
        "Trace power from each network device through its power strip and other dependencies to the upstream distribution panel. Two differently labelled UPS units may still depend on the same room or feeder.",
    arabic:
        "تتبّع تغذية كل جهاز حتى نقطة التوزيع النهائية بما في ذلك اللوحات العليا. قد تشترك وحدتا UPS مختلفتا الاسم في الغرفة أو خط التغذية نفسه.",
    sourceLabel: "NIST SP 800-82 Rev. 3: Physical and Environmental Protection",
  ),
  NetworkStudyEntry(
    id: "industrial-serial-to-ip",
    title: "Serial bus addressing differs from IP gateway addressing",
    titleAr: "عنونة الناقل التسلسلي تختلف عن عنونة بوابة IP",
    aliases: [
      "modbus tcp gateway ip unit identifier difference",
      "الفرق بين عنوان IP البوابة ومعرف الوحدة التسلسلية",
    ],
    english:
        "The IP endpoint identifies the TCP gateway; a Unit Identifier can identify the downstream serial endpoint in gateway designs. A reachable gateway does not prove that the downstream target is reachable.",
    arabic:
        "يحدد عنوان IP بوابة TCP، وقد يحدد معرّف الوحدة طرفًا تسلسليًا خلفها. الوصول إلى البوابة لا يثبت الوصول إلى الطرف الموجود بعدها.",
    sourceLabel: "Modbus Messaging on TCP/IP Implementation Guide",
  ),
  NetworkStudyEntry(
    id: "industrial-mbap-transaction",
    title: "Correlate Modbus TCP request and response",
    titleAr: "مطابقة طلب Modbus TCP واستجابته",
    aliases: [
      "modbus transaction id request response mbap passive",
      "معرف معاملة Modbus في تسجيل سلبي",
    ],
    english:
        "The transaction identifier in the MBAP header correlates a response with a request on the TCP connection. It is not the device’s address; compare it alongside connection identity when reading an authorized capture.",
    arabic:
        "يربط معرّف المعاملة في ترويسة MBAP استجابة بطلب على اتصال TCP. ليس عنوان الجهاز؛ قارنه مع هوية الاتصال عند قراءة تسجيل مسموح.",
    sourceLabel: "Modbus Messaging on TCP/IP Implementation Guide",
  ),
  NetworkStudyEntry(
    id: "industrial-gateway-exception",
    title: "Distinguish network delivery from a downstream gateway exception",
    titleAr: "تمييز تسليم الشبكة من استثناء خلف البوابة",
    aliases: [
      "modbus gateway target failed to respond exception meaning",
      "استثناء البوابة لعدم رد الطرف المقصود",
    ],
    english:
        "A gateway exception received in a normal TCP exchange proves that the gateway sent an application response. It does not prove that the serial target received a request or identify why that target did not respond.",
    arabic:
        "يثبت وصول استثناء من البوابة ضمن تبادل TCP طبيعي أن البوابة أرسلت استجابة تطبيقية. لكنه لا يثبت استلام الطرف التسلسلي ولا يحدد سبب غياب رده.",
    sourceLabel: "Modbus Application Protocol Specification v1.1b3",
  ),
  NetworkStudyEntry(
    id: "industrial-serial-gateway-queue",
    title: "An Ethernet link upgrade may not shorten serial queueing",
    titleAr: "ترقية إيثرنت قد لا تقلل الانتظار في الناقل التسلسلي",
    aliases: [
      "industrial ethernet gateway serial bottleneck passive timing",
      "عنق اختناق بوابة النقل إلى ناقل تسلسلي",
    ],
    english:
        "A gateway can accept IP-side traffic faster than the downstream bus can service it. Correlate accepted request rate and downstream turnaround; a faster Ethernet link cannot remove serial service time.",
    arabic:
        "قد تقبل البوابة حركة IP أسرع مما يقدر الناقل خلفها على خدمته. اربط معدل الطلبات بزمن الرد خلف البوابة؛ زيادة سرعة إيثرنت لا تزيل وقت الخدمة التسلسلية.",
    sourceLabel:
        "Modbus Messaging on TCP/IP Implementation Guide; Modbus Serial Line Specification",
  ),
  NetworkStudyEntry(
    id: "industrial-target-fanout",
    title: "One gateway can serve multiple downstream identities",
    titleAr: "قد تخدم بوابة واحدة هويات خلفية متعددة",
    aliases: [
      "modbus gateway one ip multiple downstream identities",
      "تعدد الأجهزة التسلسلية خلف عنوان IP واحد",
    ],
    english:
        "In a serial gateway design, inventory may show one IP address but multiple downstream endpoint IDs. Keep the mapping with gateway identity; the same downstream number can mean a different endpoint behind another gateway.",
    arabic:
        "في تصميم البوابة التسلسلية قد يظهر عنوان IP واحد مع عدة معرّفات لأجهزة خلفية. سجّل التعيين مع هوية البوابة؛ قد يرمز الرقم نفسه إلى جهاز آخر وراء بوابة ثانية.",
    sourceLabel: "Modbus Messaging on TCP/IP Implementation Guide",
  ),
  NetworkStudyEntry(
    id: "industrial-configured-line-rate",
    title: "Configured serial rate is not completed transaction rate",
    titleAr: "سرعة الناقل التسلسلي لا تساوي معدل المعاملات المكتملة",
    aliases: [
      "serial line rate overhead turnaround transactions",
      "فرق معدل البت التسلسلي ومعدل المعاملات",
    ],
    english:
        "Line speed counts transmitted bits, not transactions per second. Framing, request and response length, mandated idle intervals and endpoint turnaround all reduce the completed transaction rate.",
    arabic:
        "تحسب سرعة الخط عدد البتات المرسلة لا المعاملات في الثانية. يخفض الحمل الإطاري وطول الطلب والرد والفواصل المطلوبة وزمن استجابة الطرف معدل المعاملات المكتملة.",
    sourceLabel: "Modbus Serial Line Protocol and Implementation Guide",
  ),
  NetworkStudyEntry(
    id: "industrial-serial-traffic-no-l2",
    title: "Why an ordinary mirror cannot capture downstream serial traffic",
    titleAr: "لماذا لا تلتقط مرآة إيثرنت حركة الناقل التسلسلي؟",
    aliases: [
      "ethernet mirror cannot see gateway serial line",
      "رصد جانب IP لا يلتقط الناقل التسلسلي",
    ],
    english:
        "A mirror on the Ethernet side observes Ethernet frames, not the downstream electrical serial exchange. Gateway diagnostics or authorized separate evidence are needed to locate failures across that boundary.",
    arabic:
        "ترصد مرآة إيثرنت الإطارات على جانبها، لا التبادل الكهربائي على الناقل التسلسلي. يلزم سجل البوابة أو دليل مستقل مسموح لتحديد جهة العطل عبر الحد.",
    sourceLabel:
        "Modbus Messaging on TCP/IP Implementation Guide; NIST SP 800-82 Rev. 3",
  ),
  NetworkStudyEntry(
    id: "industrial-gateway-opaque-counters",
    title: "Gateway byte counters do not prove endpoint freshness",
    titleAr: "عدادات البوابة لا تثبت حداثة بيانات الطرفيات",
    aliases: [
      "industrial gateway counters data freshness stale values",
      "حداثة البيانات خلف البوابة مع حركة مستمرة",
    ],
    english:
        "Traffic can continue while a particular collection point is stale. Compare the endpoint-specific success indicator and timestamps, not bytes or sessions alone.",
    arabic:
        "قد تستمر الحركة رغم أن بيانات نقطة جمع بعينها قديمة. قارن مؤشر نجاح الطرف المعني والطوابع الزمنية، لا البايتات أو الجلسات وحدها.",
    sourceLabel: "NIST SP 800-82 Rev. 3: Monitoring",
  ),
  NetworkStudyEntry(
    id: "industrial-application-status-vs-tcp",
    title: "TCP receives bytes even when the application declines a request",
    titleAr: "يستقبل TCP البيانات حتى عند رفض الطلب تطبيقيًا",
    aliases: [
      "industrial protocol exception versus tcp reset",
      "استثناء تطبيق صناعي مقابل إعادة ضبط TCP",
    ],
    english:
        "Transport delivery and application results are different evidence. A normal exchange containing a protocol exception should be classified differently from a TCP reset or lost IP path.",
    arabic:
        "التسليم في طبقة النقل ونتيجة التطبيق دليلان مختلفان. صنّف التبادل السليم الذي يحمل استثناءً تطبيقيًا بمعزل عن إعادة ضبط TCP أو فقد مسار IP.",
    sourceLabel: "RFC 9293; Modbus Application Protocol Specification",
  ),
  NetworkStudyEntry(
    id: "industrial-io-link-boundary",
    title: "IO-Link is not the Ethernet network above its master",
    titleAr: "IO-Link ليس شبكة إيثرنت فوق وحدته الرئيسية",
    aliases: [
      "io link master gateway point to point ethernet boundary",
      "حد الشبكة العليا عند وحدة IO-Link",
    ],
    english:
        "The IO-Link connection is a short point-to-point interface between a master port and device, while the master can expose an upper-level network. Separate master reachability from individual port evidence.",
    arabic:
        "IO-Link واجهة قصيرة بين نقطتين تربط منفذ الوحدة الرئيسية بالجهاز؛ ويمكن للوحدة تقديم واجهة لشبكة عليا. افصل إمكان الوصول إلى الوحدة عن أدلة المنافذ المفردة.",
    sourceLabel: "IO-Link System Description, IO-Link Community",
  ),
  NetworkStudyEntry(
    id: "industrial-profinet-name-address",
    title: "PROFINET station identity and IP address are distinct",
    titleAr: "اسم محطة PROFINET وعنوان IP شيئان مختلفان",
    aliases: [
      "profinet device station name vs ip asset evidence",
      "اسم محطة PROFINET مقارنة بعنوان IP",
    ],
    english:
        "Asset records should preserve station name as well as IP and physical attachment. A valid address alone does not prove the network identity matches the approved system design.",
    arabic:
        "ينبغي أن يحفظ السجل اسم المحطة إلى جانب عنوان IP وموضع الاتصال المادي. لا يثبت عنوان صالح وحده تطابق هوية الشبكة مع التصميم المعتمد.",
    sourceLabel: "PI PROFINET System Description",
  ),
  NetworkStudyEntry(
    id: "industrial-profinet-lldp-map",
    title: "A topology record based on immediate neighbors",
    titleAr: "سجل طوبولوجيا من الجيران المباشرين",
    aliases: [
      "profinet lldp neighboring port topology evidence",
      "تحديد الجار المباشر في PROFINET عبر LLDP",
    ],
    english:
        "LLDP evidence identifies a directly connected neighboring port; it does not map all transit switches or prove application reachability. Compare physical and advertised neighbor data when validating inventory.",
    arabic:
        "يحدد دليل LLDP منفذ الجار المباشر ولا يرسم كامل مسار المبدّلات ولا يثبت وصول التطبيق. قارن بيانات الجار المعلنة بالسجل المادي عند تدقيق الجرد.",
    sourceLabel: "IEEE 802.1AB; PI PROFINET System Description",
  ),
  NetworkStudyEntry(
    id: "industrial-cip-implicit-vs-explicit",
    title: "EtherNet/IP can show two different traffic patterns",
    titleAr: "قد تظهر في EtherNet/IP نافذتان مختلفتان للحركة",
    aliases: [
      "ethernet ip cyclic implicit explicit evidence read only",
      "تمييز الحركة الدورية والصريحة في EtherNet/IP",
    ],
    english:
        "Cyclic implicit traffic and explicit request-response exchanges have different timing patterns. Seeing occasional explicit messages does not establish health of the expected cyclic exchanges.",
    arabic:
        "تختلف حركة EtherNet/IP الدورية الضمنية وتبادلات الطلب والرد الصريحة في التوقيت. ظهور رسائل صريحة متفرقة لا يثبت سلامة التبادل الدوري المتوقع.",
    sourceLabel: "ODVA EtherNet/IP Technology Overview",
  ),
  NetworkStudyEntry(
    id: "industrial-edge-vs-ip",
    title: "Industrial Ethernet Layer 2 presence is not IP reachability",
    titleAr: "الحضور في الطبقة الثانية الصناعية لا يثبت الوصول عبر IP",
    aliases: [
      "industrial layer 2 protocol visible ip ping different",
      "أدلة الطبقة الثانية الصناعية مقابل وصول IP",
    ],
    english:
        "A passive capture can show frames tied to a link that are not IP packets. Their presence can confirm attachment while routed IP checks remain unavailable or inappropriate for that device.",
    arabic:
        "قد يُظهر الالتقاط السلبي إطارات محلية للوصلة لا تحمل IP. يؤكد وجودها الاتصال المحلي بينما قد تبقى اختبارات IP الموجّهة غير متاحة أو غير مناسبة للجهاز.",
    sourceLabel: "IEEE 802.1AB; PI PROFINET System Description",
  ),
  NetworkStudyEntry(
    id: "industrial-filter-baseline",
    title: "Avoid classifying an entire cabinet by one protocol",
    titleAr: "لا تصنّف حركة الخزانة كلها ببروتوكول واحد",
    aliases: [
      "industrial network mixed protocols evidence baseline",
      "خط أساس متعدد البروتوكولات لشبكة صناعية",
    ],
    english:
        "A cabinet can carry management, discovery and application exchanges with different cadences. Document expected classes and compare changes by class rather than treating a total packet count as direct evidence of service.",
    arabic:
        "قد تنقل الخزانة حركة إدارة واكتشاف وتطبيق تختلف في تكرارها. دوّن الفئات المتوقعة وقارن كل فئة بدل استعمال العدد الإجمالي دليلًا مباشرًا على سلامة الخدمة.",
    sourceLabel: "NIST SP 800-82 Rev. 3: Network Monitoring",
  ),
  NetworkStudyEntry(
    id: "industrial-ring-closed",
    title: "Healthy ring does not mean every link forwards",
    titleAr: "سلامة الحلقة لا تعني أن كل الوصلات تمرر",
    aliases: [
      "industrial media redundancy ring healthy blocked link",
      "حلقة تكرار صناعية سليمة مع وصلة محجوبة",
    ],
    english:
        "Ring protocols can deliberately prevent ordinary forwarding on one path to keep the topology loop-free. Distinguish expected standby state from a broken member by comparing the actual ring state and peer evidence.",
    arabic:
        "قد تحجب بروتوكولات الحلقات التمرير العادي على مسار لمنع الحلقة المنطقية. ميّز الاحتياط المتوقع من الوصلة التالفة بمقارنة حالة الحلقة ودليل الجار.",
    sourceLabel: "IEC 62439-2; PI PROFINET Media Redundancy Guideline",
  ),
  NetworkStudyEntry(
    id: "industrial-ring-open-reserve",
    title: "An open ring can still serve but has lost redundancy",
    titleAr: "قد تعمل الحلقة المفتوحة مع فقد المسار الاحتياطي",
    aliases: [
      "industrial ring open still connected loss of reserve path",
      "حلقة صناعية مفتوحة مع استمرار التوصيل",
    ],
    english:
        "A ring operating as a line after one break may still serve all devices. A second break can isolate nodes; a reachable application should not clear the degraded topology alarm.",
    arabic:
        "قد تستمر الحلقة المفتوحة بعد عطل واحد بالعمل كخط وتخدم كل الأجهزة. قد يعزل عطل ثانٍ بعض العقد؛ لا تُسقط إنذار التدهور لمجرد أن التطبيق قابل للوصول.",
    sourceLabel: "IEC 62439-2; PI PROFINET Media Redundancy Guideline",
  ),
  NetworkStudyEntry(
    id: "industrial-mrp-checks",
    title: "Ring manager status is different from client health",
    titleAr: "حالة مدير الحلقة مختلفة عن سلامة عملائها",
    aliases: [
      "mrp ring manager healthy client missing evidence",
      "حالة مدير MRP مع غياب جهاز عميل",
    ],
    english:
        "The manager’s ring status describes the monitored ring paths, not every endpoint’s application status. Correlate member and port evidence with the missing endpoint rather than assuming one healthy ring indicator covers all services.",
    arabic:
        "تصف حالة مدير الحلقة المسارات المراقبة لا سلامة تطبيق كل طرفية. اربط أدلة العضوية والمنافذ بالطرف الغائب ولا تعمم مؤشر الحلقة على كل الخدمات.",
    sourceLabel: "IEC 62439-2; PI PROFINET Media Redundancy Guideline",
  ),
  NetworkStudyEntry(
    id: "industrial-prp-duplicate",
    title: "Why two PRP copies may be seen in a capture",
    titleAr: "لماذا قد يظهر نسختان من PRP في التسجيل؟",
    aliases: [
      "prp duplicate frames lan a lan b expected",
      "نسختان متوقعتان من إطار PRP على شبكتين",
    ],
    english:
        "PRP transmits equivalent traffic over two independent LANs and removes duplicate deliveries at the receiving end. Seeing both copies at a combined observation point is expected and is not alone evidence of a loop.",
    arabic:
        "يرسل PRP حركة متكافئة عبر شبكتين محليتين مستقلتين ويزيل التكرار عند جهة الاستقبال. ظهور النسختين في نقطة مراقبة مشتركة متوقع ولا يثبت وجود حلقة.",
    sourceLabel: "IEC 62439-3; Cisco PRP Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "industrial-prp-one-lan",
    title: "PRP application survives the loss of one LAN",
    titleAr: "قد يعمل التطبيق رغم فقد شبكة PRP واحدة",
    aliases: [
      "prp one lan lost healthy data redundancy degraded",
      "فقد شبكة PRP واحدة دون فقد البيانات",
    ],
    english:
        "One healthy LAN can continue carrying the workload while redundancy is degraded. Monitor both LAN paths and supervision records; success of application checks is not proof of dual-path availability.",
    arabic:
        "قد تواصل شبكة واحدة سليمة حمل العمل رغم تدهور التكرار. راقب الشبكتين وسجلات الإشراف؛ نجاح فحص التطبيق لا يثبت توفر المسارين.",
    sourceLabel: "IEC 62439-3; Cisco PRP Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "industrial-prp-common-path",
    title: "PRP LAN labels do not prove path independence",
    titleAr: "تسميتا شبكتي PRP لا تضمنان استقلال المسار",
    aliases: [
      "prp separate lans common cabinet failure domain",
      "اعتماد مشترك لشبكتي PRP",
    ],
    english:
        "Review whether the two LANs share power, cabinets, equipment or media paths that defeat independence. Redundant transmissions cannot overcome a common outage that cuts both LANs.",
    arabic:
        "تحقق من عدم اشتراك الشبكتين في تغذية أو خزانة أو جهاز أو مسار يكسر استقلالهما. لا يعالج تكرار إرسال الإطار انقطاعًا مشتركًا يقطع الشبكتين.",
    sourceLabel: "IEC 62439-3; NIST SP 800-82 Rev. 3",
  ),
  NetworkStudyEntry(
    id: "industrial-hsr-two-directions",
    title: "HSR uses two directions around a ring",
    titleAr: "يستخدم HSR اتجاهين حول الحلقة",
    aliases: [
      "hsr ring bidirectional duplicate delivery",
      "الإرسال المكرر في اتجاهي حلقة HSR",
    ],
    english:
        "HSR duplicates the frame into both ring directions and accepts a copy without waiting for a path to reconverge. The protected path design does not make a nonredundant endpoint itself redundant.",
    arabic:
        "يكرر HSR الإطار في اتجاهي الحلقة ويستقبل نسخة دون انتظار إعادة تقارب المسار. لا يجعل التصميم الطرفية غير المتكررة متكررة تلقائيًا.",
    sourceLabel: "IEC 62439-3; Cisco HSR documentation",
  ),
  NetworkStudyEntry(
    id: "industrial-prp-redbox",
    title: "A singly attached device does not gain two local ports",
    titleAr: "الجهاز أحادي الاتصال لا يكتسب منفذين محليين",
    aliases: [
      "prp redbox singly attached device protection boundary",
      "حد حماية الجهاز أحادي الارتباط خلف RedBox",
    ],
    english:
        "A redundancy box can connect a singly attached endpoint to a redundant network. The endpoint’s lone cable remains a separate single point of failure unless the overall design provides another supported attachment.",
    arabic:
        "يمكن لصندوق التكرار وصل جهاز أحادي الارتباط بشبكة متكررة. يبقى كبل الجهاز الوحيد نقطة عطل مستقلة ما لم يوفّر التصميم ارتباطًا آخر مدعومًا.",
    sourceLabel: "IEC 62439-3; Cisco PRP Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "industrial-span-time-correlation",
    title: "Do not compare capture timestamps before checking clocks",
    titleAr: "تحقق من الساعات قبل مقارنة أوقات الالتقاط",
    aliases: [
      "industrial capture timestamps different clock source lead lag",
      "فارق ساعات التسجيل بين نقطتين صناعيتين",
    ],
    english:
        "Independent capture timestamps can disagree because clocks differ, not because a frame travelled backward. Identify each timestamp source and its uncertainty before deriving one-way transit time.",
    arabic:
        "قد تختلف أزمنة تسجيلين بسبب اختلاف الساعات لا لأن الإطار تحرك عكسيًا. حدّد مصدر كل توقيت وعدم يقينه قبل حساب زمن العبور باتجاه واحد.",
    sourceLabel: "IEEE 1588; NIST SP 800-82 Rev. 3",
  ),
  NetworkStudyEntry(
    id: "industrial-ptp-profile",
    title: "Same clock protocol does not guarantee compatible settings",
    titleAr: "الاتفاق على بروتوكول الساعة لا يكفي لتوافق الإعدادات",
    aliases: [
      "ptp profile transport domain mismatch timing",
      "اختلاف ملف ومجال PTP",
    ],
    english:
        "Compare the active PTP profile, domain and transport before concluding clocks should synchronize. Participation in the same Ethernet segment is not enough if the timing configurations are incompatible.",
    arabic:
        "قارن ملف PTP والمجال وناقل الرسائل الفعلي قبل افتراض التزامن. الاشتراك في مقطع إيثرنت واحد غير كافٍ إذا اختلفت إعدادات التوقيت.",
    sourceLabel: "IEEE 1588",
  ),
  NetworkStudyEntry(
    id: "industrial-ptp-boundary-transparent",
    title: "Boundary clock versus transparent clock",
    titleAr: "ساعة حدّية مقابل ساعة شفافة",
    aliases: [
      "ptp boundary transparent clock distinction evidence",
      "الفرق بين الساعة الحدية والشفافة في PTP",
    ],
    english:
        "A boundary clock synchronizes as a participant and distributes timing to other segments. A transparent clock accounts for forwarding residence time. Do not expect identical clock-role evidence from the two designs.",
    arabic:
        "تتزامن الساعة الحدّية بوصفها مشاركًا وتوزع التوقيت إلى مقاطع أخرى. أما الساعة الشفافة فتحسب زمن بقاء الرسالة أثناء تمريرها. لا تتوقع أدلة أدوار متماثلة من التصميمين.",
    sourceLabel: "IEEE 1588",
  ),
  NetworkStudyEntry(
    id: "industrial-timing-offset-vs-delay",
    title: "Clock offset is not the same as path delay",
    titleAr: "إزاحة الساعة ليست تأخير المسار",
    aliases: [
      "ptp offset versus path delay network evidence",
      "الفرق بين إزاحة الساعة وتأخير المسار في PTP",
    ],
    english:
        "Clock offset describes disagreement between timebases after an estimate of path delay. Variation or asymmetry in path delay can bias that estimate; inspect both metrics and avoid treating them as interchangeable.",
    arabic:
        "تصف إزاحة الساعة اختلاف المرجعين بعد تقدير تأخير المسار. قد يسهم تغير التأخير أو عدم تماثله في انحياز التقدير؛ افحص المؤشرين ولا تعتبرهما متطابقين.",
    sourceLabel: "IEEE 1588",
  ),
  NetworkStudyEntry(
    id: "industrial-clock-holdover",
    title: "A clock can serve time after losing its reference",
    titleAr: "قد توزع الساعة الوقت بعد فقد مرجعها",
    aliases: [
      "grandmaster timing holdover no reference stale clock",
      "استمرار توزيع وقت الساعة بعد فقد المرجع",
    ],
    english:
        "Holdover uses the local oscillator and past observations to continue serving time temporarily. It does not promise continued accuracy; monitor clock state and estimated drift separately from message reachability.",
    arabic:
        "يستخدم نمط الاحتفاظ المذبذب المحلي والقياسات السابقة لمواصلة تقديم الوقت مؤقتًا. لا يضمن استمرار الدقة؛ راقب حالة الساعة والانحراف المقدّر مستقلة عن وصول الرسائل.",
    sourceLabel: "IEEE 1588; ITU-T G.810",
  ),
  NetworkStudyEntry(
    id: "industrial-timing-switch-priority",
    title: "A reported clock-role change can explain a timing jump",
    titleAr: "تبدّل دور الساعة يُفسر قفزة التوقيت المحتملة",
    aliases: [
      "ptp grandmaster changed offset jump event correlation",
      "ارتباط تبدل الساعة الرئيسية بقفزة الإزاحة",
    ],
    english:
        "Correlate a grandmaster identity change with an offset change and path events. A new identity may be expected after failover, but time continuity still needs separate verification.",
    arabic:
        "اربط تغير هوية الساعة الرئيسية مع تغير الإزاحة وأحداث المسار. قد تكون الهوية الجديدة متوقعة بعد التحويل الاحتياطي لكن استمرارية الوقت تحتاج إلى تحقق مستقل.",
    sourceLabel: "IEEE 1588",
  ),
  NetworkStudyEntry(
    id: "industrial-ptp-domain-coexist",
    title: "Two independent timing domains can share a link",
    titleAr: "يمكن لمجالي توقيت مستقلين مشاركة الوصلة",
    aliases: [
      "ptp different domains shared ethernet segment",
      "مجالات مستقلة لتوقيت PTP على مقطع مشترك",
    ],
    english:
        "Devices in different timing domains can exchange packets on the same Ethernet infrastructure without selecting the same clock. Include the domain number when correlating a clock identity and its monitored consumers.",
    arabic:
        "قد تتواجد أجهزة من مجالات توقيت مختلفة على بنية إيثرنت مشتركة دون اختيار الساعة نفسها. دوّن رقم المجال عند ربط هوية الساعة بالأجهزة التي تعتمد عليها.",
    sourceLabel: "IEEE 1588",
  ),
  NetworkStudyEntry(
    id: "industrial-tap-clock-source",
    title: "Capture interface and timestamp source should be recorded",
    titleAr: "دوّن واجهة الالتقاط ومصدر الطابع الزمني",
    aliases: [
      "industrial packet evidence capture source timestamps hardware software",
      "توثيق مصدر توقيت الالتقاط الصناعي",
    ],
    english:
        "Hardware timestamps taken at the adapter differ from timestamps assigned by the operating system after buffering. Record the mode so timing comparisons do not imply more precision than the evidence supports.",
    arabic:
        "يختلف طابع العتاد عند البطاقة عن الطابع الذي يضعه النظام بعد التخزين المؤقت. سجّل النمط حتى لا توحي مقارنة التوقيت بدقة تتجاوز الأدلة.",
    sourceLabel: "Linux kernel documentation: Timestamping; IEEE 1588",
  ),
  NetworkStudyEntry(
    id: "industrial-network-tap-v-span",
    title: "A shared mirror can drop copies while traffic succeeds",
    titleAr: "قد تُسقط المرآة نسخ الالتقاط رغم نجاح الحركة",
    aliases: [
      "span drops copies mirror oversubscription industrial monitoring",
      "تجاوز سعة منفذ المراقبة وسقوط نسخ SPAN",
    ],
    english:
        "When multiple directions feed a slower mirror destination, copies can be lost even if original port delivery is healthy. Review mirror capacity and capture loss metadata before interpreting missing frames.",
    arabic:
        "قد تضيع نسخ الالتقاط إذا تجمعت اتجاهات متعددة على وجهة مرآة أبطأ مع سلامة الحركة الأصلية. افحص سعة المرآة وسجلات فقد الالتقاط قبل تفسير الإطارات الغائبة.",
    sourceLabel: "Cisco Catalyst SPAN Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "industrial-evidence-delta-count",
    title: "How to compare counter changes across devices safely",
    titleAr: "مقارنة تغير العدادات بين أجهزة مختلفة بطريقة سليمة",
    aliases: [
      "industrial passive monitor reconcile counter interval units",
      "مطابقة فترة ووحدة عدادات المراقبة الصناعية",
    ],
    english:
        "Two counters are comparable only if they measure equivalent events and time intervals. Record rollover and reset, ingress versus egress, and whether the count includes accepted, discarded or copied frames.",
    arabic:
        "لا يُقارن عدادان إلا إذا قاسا أحداثًا وفترات متكافئة. دوّن الالتفاف وإعادة الضبط والدخول مقابل الخروج وما إذا شمل العد الإطارات المقبولة أو المسقطة أو المنسوخة.",
    sourceLabel: "RFC 2863: Interfaces Group MIB",
  ),
  NetworkStudyEntry(
    id: "industrial-status-probe-scope",
    title: "An upstream heartbeat does not prove downstream service",
    titleAr: "نبض الوصلة العليا لا يثبت سلامة الخدمة خلفها",
    aliases: [
      "industrial heartbeat scope monitor upstream versus downstream",
      "نطاق نبض المراقبة في الشبكة الصناعية",
    ],
    english:
        "A heartbeat speaks only for the endpoint and path it traverses. A healthy upstream heartbeat does not establish the state of a downstream adapter or isolated segment; map evidence to the actual service dependency.",
    arabic:
        "يصف النبض الطرف والمسار اللذين اجتازهما فقط. لا تثبت سلامتُه حالة مُهايئ خلفي أو مقطع معزول؛ اربط الدليل بالاعتماد الفعلي للخدمة.",
    sourceLabel: "NIST SP 800-82 Rev. 3: Monitoring and Situational Awareness",
  ),
  NetworkStudyEntry(
    id: "industrial-quiet-expected-window",
    title: "Why quiet traffic is not automatically a fault",
    titleAr: "لماذا لا يعد صمت الحركة عطلًا تلقائيًا؟",
    aliases: [
      "industrial event driven traffic quiet baseline",
      "خط أساس الحركة الصناعية المعتمدة على الأحداث",
    ],
    english:
        "Periodic, event-triggered and maintenance-only traffic have different expected windows. Identify the expected cadence and whether the observer sees that segment before declaring a quiet device offline.",
    arabic:
        "تختلف الفترات المتوقعة بين الحركة الدورية وحركة الأحداث وحركة الصيانة فقط. حدّد التكرار المتوقع ومدى رؤية المراقب للمقطع قبل إعلان انقطاع جهاز صامت.",
    sourceLabel: "NIST SP 800-82 Rev. 3: OT Network Monitoring",
  ),
  NetworkStudyEntry(
    id: "industrial-incident-sequence",
    title: "Order cabinet network events before drawing conclusions",
    titleAr: "رتّب أحداث شبكة الخزانة قبل استنتاج السبب",
    aliases: [
      "industrial network incident timeline alarms links counters",
      "خط زمني لإنذار الطاقة وأحداث الوصلات",
    ],
    english:
        "Keep the first known power alarm, link event, timing change and application symptom separately timestamped. The earliest recorded event is a lead, not proof, because log coverage and timestamp sources can differ.",
    arabic:
        "سجّل أول إنذار طاقة وأول حدث وصلة وتغير توقيت وعارض تطبيقي بأزمنة منفصلة. الحدث المسجل الأسبق دليل أولي لا إثبات لأن نطاق التسجيل ومصدر التوقيت قد يختلفان.",
    sourceLabel: "NIST SP 800-82 Rev. 3: Logging and Incident Response",
  ),
  NetworkStudyEntry(
    id: "industrial-offline-asset-map",
    title: "Record an unobserved endpoint without marking it absent",
    titleAr: "وثّق الطرف غير المرصود دون اعتباره غير موجود",
    aliases: [
      "industrial network asset discovered versus documented unknown",
      "الفرق بين أصل موثق وآخر مرصود في الشبكة",
    ],
    english:
        "An inventory can distinguish documented, passively observed and unverified endpoints. A device not seen during the capture window may be silent or on a different switch domain; keep “unknown” separate from confirmed absent.",
    arabic:
        "يمكن للجرد التمييز بين الطرف الموثق والمرصود سلبيًا وغير المتحقق منه. قد يكون الجهاز غير الظاهر صامتًا أو في نطاق مبدّل آخر؛ افصل «غير معلوم» عن «ثبت غيابه».",
    sourceLabel: "NIST SP 800-82 Rev. 3: Asset Management",
  ),
  NetworkStudyEntry(
    id: "industrial-service-class-direction",
    title: "A one-way observation cannot prove bidirectional health",
    titleAr: "مراقبة اتجاه واحد لا تثبت سلامة الاتجاهين",
    aliases: [
      "industrial read only evidence monitor one direction",
      "حدود مراقبة اتجاه واحد للحركة الصناعية",
    ],
    english:
        "Received traffic on a monitoring point is evidence of the observed direction only. To evaluate bidirectional service, use already authorized evidence from both directions; no inference should substitute for the missing path.",
    arabic:
        "الحركة المسجلة في نقطة مراقبة دليل على الاتجاه المرصود فقط. لتقييم الخدمة في الاتجاهين استخدم الأدلة المتاحة والمسموح بها لكليهما ولا تعوّض غياب المسار بافتراض.",
    sourceLabel: "NIST SP 800-82 Rev. 3: Monitoring",
  ),
  NetworkStudyEntry(
    id: "industrial-industrial-jitter-interval",
    title: "Why average interarrival hides long cyclic gaps",
    titleAr: "لماذا يخفي متوسط الفواصل ثغرات دورية طويلة؟",
    aliases: [
      "industrial cyclic traffic mean interarrival misses gaps",
      "متوسط فواصل وصول الحركة الصناعية الدورية",
    ],
    english:
        "An average interarrival can look normal when many short gaps offset one long pause. Inspect maximum and percentile gaps against the expected cadence, and account for loss at the observer.",
    arabic:
        "قد يبدو متوسط الفواصل طبيعيًا إذا عوّضت فواصل قصيرة عديدة توقفًا طويلًا واحدًا. افحص الحد الأقصى والرتب المئوية مقارنة بالتكرار المتوقع مع احتساب فقد نقطة المراقبة.",
    sourceLabel: "IPPM RFC 3393; NIST SP 800-82 Rev. 3",
  ),
  NetworkStudyEntry(
    id: "industrial-change-window-evidence",
    title: "A post-change record should name the observed boundary",
    titleAr: "سمِّ الحد المرصود في تقرير ما بعد تغيير الشبكة",
    aliases: [
      "industrial network change verification scope offline evidence",
      "نطاق تحقق ما بعد تغيير الشبكة الصناعية",
    ],
    english:
        "Write which switch segment, management interface and observation period were actually checked. “Network healthy” is wider than a successful management response, so report unexamined domains explicitly.",
    arabic:
        "اذكر المقاطع وواجهات الإدارة وفترة الرصد التي فُحصت فعلًا. عبارة «الشبكة سليمة» أوسع من نجاح استجابة إدارية واحدة؛ اذكر النطاقات غير المفحوصة صراحة.",
    sourceLabel: "NIST SP 800-82 Rev. 3: Configuration Management",
  ),
];
