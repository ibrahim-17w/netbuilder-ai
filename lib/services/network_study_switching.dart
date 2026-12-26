import 'network_study_entry.dart';

const networkStudySwitching = <NetworkStudyEntry>[
  NetworkStudyEntry(
    id: "switch-tagged-access",
    title: "Tagged frames on an access port",
    titleAr: "الإطارات الموسومة على منفذ وصول",
    aliases: [
      "tagged packet on ordinary access port ingress",
      "إطار موسوم يصل لمنفذ وصول عادي",
    ],
    english:
        "An ordinary access port assigns untagged data to its configured access VLAN. Acceptance of tagged frames is platform and feature dependent, especially for voice VLANs; inspect the actual port policy before concluding every tagged input is dropped.",
    arabic:
        "يضع منفذ الوصول العادي البيانات غير الموسومة في VLAN المعيّنة له. قبول الإطارات الموسومة يعتمد على المنصة والميزات مثل VLAN الصوت؛ راجع سياسة المنفذ قبل الجزم بأنها تُسقط كلها.",
    sourceLabel: "Cisco Catalyst VLAN Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-native-direction",
    title: "Recognize a native VLAN mismatch from both directions",
    titleAr: "رصد اختلاف VLAN الأصلية في الاتجاهين",
    aliases: [
      "untagged native vlan mismatch ingress mapping",
      "اختلاف VLAN الأصلية وتعيين الإطارات الداخلة",
    ],
    english:
        "If one trunk end sends VLAN 20 untagged but its peer classifies untagged ingress into VLAN 30, identical wire frames enter different VLAN contexts. Check operational native VLAN and native-tagging behavior at both ends.",
    arabic:
        "إذا أرسل طرف الوصلة VLAN 20 بلا وسم وصنّف الطرف الآخر الإطارات غير الموسومة ضمن VLAN 30، تدخل الإطارات نفسها إلى سياقين مختلفين. افحص VLAN الأصلية الفعلية وسلوك وسمها على الطرفين.",
    sourceLabel: "IEEE 802.1Q; Cisco Catalyst Trunking Guide",
  ),
  NetworkStudyEntry(
    id: "switch-vlan-branch-state",
    title: "Allowed does not mean forwarding",
    titleAr: "السماح بوسم VLAN لا يعني تمريرها",
    aliases: [
      "trunk vlan allowed active forwarding distinction",
      "الفرق بين VLAN المسموح بها وفعاليتها وتمريرها",
    ],
    english:
        "A VLAN can be on a trunk’s allowed list yet fail because it does not exist locally or STP is discarding on that path. Read the allowed, locally active and forwarding sets separately.",
    arabic:
        "يمكن أن تكون VLAN في قائمة السماح دون مرورها إذا لم تكن موجودة محليًا أو إذا كان STP يمنع التمرير على المسار. افحص قوائم السماح والنشاط المحلي والتمرير منفصلة.",
    sourceLabel: "Cisco Catalyst VLAN Trunking Guide",
  ),
  NetworkStudyEntry(
    id: "switch-voice-untagged-data",
    title: "One wall jack carries phone and PC traffic",
    titleAr: "مقبس واحد لحركة الهاتف والحاسوب",
    aliases: [
      "voice vlan phone pc tagged untagged same port",
      "هاتف وحاسوب على منفذ واحد مع VLAN صوت",
    ],
    english:
        "A common topology puts untagged PC data into the access VLAN and tags the phone’s traffic into an advertised voice VLAN. Confirm both the phone’s tagging behavior and the switch’s operational voice VLAN.",
    arabic:
        "في تصميم شائع تدخل بيانات الحاسوب غير الموسومة إلى VLAN البيانات ويَسِم الهاتف حركته ضمن VLAN الصوت المعلنة. تحقق من وسم الهاتف ومن VLAN الصوت الفعلية على المبدّل.",
    sourceLabel: "Cisco Catalyst Voice VLAN Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-voice-discovery",
    title: "A phone receives power but chooses the wrong VLAN",
    titleAr: "الهاتف يتلقى الطاقة لكنه يختار VLAN خاطئة",
    aliases: [
      "phone powered wrong voice vlan lldp med cdp",
      "الهاتف لا يكتشف VLAN الصوت رغم الطاقة",
    ],
    english:
        "Power negotiation and the voice network policy are different. Check whether the phone receives a compatible LLDP-MED or CDP policy and whether a manual VLAN override takes precedence on that model.",
    arabic:
        "التفاوض على الطاقة مختلف عن إعلان سياسة شبكة الصوت. تحقق من تلقي الهاتف سياسة متوافقة عبر LLDP-MED أو CDP، ومن وجود إعداد VLAN يدوي قد تكون له الأولوية على ذلك الطراز.",
    sourceLabel: "Cisco Catalyst LLDP and LLDP-MED Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-dynamic-vlan-authority",
    title: "Assigned VLAN differs after authentication",
    titleAr: "تختلف VLAN الفعلية بعد المصادقة",
    aliases: [
      "dot1x radius dynamic vlan override port data vlan",
      "تغيير VLAN بعد مصادقة المنفذ",
    ],
    english:
        "A successful 802.1X session can receive an authorized VLAN different from the static port default. Check the live session and authorized VLAN before tracing DHCP or changing the configured access VLAN.",
    arabic:
        "قد تتلقى جلسة 802.1X الناجحة VLAN مصرحًا بها تختلف عن الإعداد الثابت للمنفذ. افحص الجلسة الفعلية والتعيين المصرح به قبل تتبع DHCP أو تغيير الإعداد الثابت.",
    sourceLabel: "RFC 3580 §3.31; Cisco Catalyst 802.1X Guide",
  ),
  NetworkStudyEntry(
    id: "switch-vlan-lockout",
    title: "Why a management VLAN disappears after a trunk edit",
    titleAr: "لماذا تختفي VLAN الإدارة بعد تعديل الوصلة؟",
    aliases: [
      "management vlan lost after trunk allowed list change",
      "انقطاع VLAN الإدارة بعد تعديل قائمة السماح",
    ],
    english:
        "A switch may stay up while the only Layer 2 path to its management VLAN is removed. Before changing that path, verify an independent management route and compare intended and operational VLAN membership.",
    arabic:
        "قد يبقى المبدّل قيد العمل بينما يُزال مسار الطبقة الثانية الوحيد إلى VLAN الإدارة. قبل تعديل المسار تحقق من طريق إدارة مستقل وقارن العضوية المقصودة بالفعلية.",
    sourceLabel: "Cisco Catalyst VLAN Trunking Guide",
  ),
  NetworkStudyEntry(
    id: "switch-svi-autostate",
    title: "SVI stays down while the switch is up",
    titleAr: "بقاء واجهة SVI متوقفة مع تشغيل المبدّل",
    aliases: [
      "catalyst svi line protocol autostate active port",
      "اعتماد حالة SVI على منافذ VLAN",
    ],
    english:
        "On typical Catalyst configurations, a VLAN interface needs an active VLAN and an eligible Layer 2 forwarding port for its line protocol to come up. Exceptions such as autostate exclusions matter; do not diagnose it as an address issue first.",
    arabic:
        "تحتاج واجهة VLAN في إعدادات Catalyst الشائعة إلى VLAN فعّالة ومنفذ طبقة ثانية مؤهل في حالة تمرير. راعِ استثناءات autostate قبل اعتبار المشكلة عنوان IP.",
    sourceLabel: "Cisco Catalyst Understanding SVI Autostate",
  ),
  NetworkStudyEntry(
    id: "switch-monitor-missing-vlan",
    title: "Why a mirrored capture can hide VLAN tags",
    titleAr: "لماذا قد يُخفي تسجيل المرآة وسوم VLAN؟",
    aliases: [
      "span mirrored ports missing vlan tags encapsulation",
      "وسوم VLAN لا تظهر في SPAN",
    ],
    english:
        "Mirroring behavior can rewrite encapsulation, and a capture NIC may also strip tags before the application sees frames. Lack of a tag in a capture is not proof the original trunk frame was untagged.",
    arabic:
        "قد تغيّر المرآة تغليف الإطار وقد تزيل بطاقة الالتقاط الوسم قبل وصوله للتطبيق. غياب الوسم في التسجيل ليس دليلًا على غيابه من إطار الوصلة الأصلي.",
    sourceLabel: "Cisco Catalyst SPAN Configuration Guide; Linux vlan(8)",
  ),
  NetworkStudyEntry(
    id: "switch-private-vlan-local",
    title: "Why two same-subnet hosts cannot talk directly",
    titleAr: "لماذا يعجز مضيفان ضمن الشبكة الفرعية نفسها عن التواصل؟",
    aliases: [
      "private vlan isolated port same subnet gateway",
      "عزل منافذ private VLAN مع بوابة مشتركة",
    ],
    english:
        "Private VLAN isolation can let hosts reach a common promiscuous gateway while blocking direct traffic between isolated ports. Same addressing subnet alone does not establish peer-to-peer Layer 2 reachability.",
    arabic:
        "قد يسمح عزل Private VLAN للمضيفين بالوصول إلى بوابة مشتركة من منفذ promiscuous مع منع الحركة المباشرة بين المنافذ المعزولة. اشتراك العناوين في شبكة فرعية لا يثبت إمكانية التواصل في الطبقة الثانية.",
    sourceLabel: "Cisco Catalyst Private VLAN Guide",
  ),
  NetworkStudyEntry(
    id: "switch-qinq-mtu",
    title: "Why provider tagging adds frame overhead",
    titleAr: "لماذا يضيف وسم مقدم الخدمة حملًا للإطار؟",
    aliases: [
      "qinq second dot1q tag frame overhead mtu",
      "حمل وسم VLAN المزدوج وحجم الإطار",
    ],
    english:
        "Adding an outer VLAN tag to a customer-tagged frame adds another four bytes. Check the frame budget through the service path; support for a normal single-tagged frame does not automatically guarantee double-tagged forwarding at the same payload size.",
    arabic:
        "يضيف الوسم الخارجي أربعة بايت أخرى إلى الإطار الموسوم للعميل. تحقق من الحد المتاح للإطار عبر مسار الخدمة؛ دعم الوسم المفرد لا يضمن تمرير الوسم المزدوج مع الحِمل نفسه.",
    sourceLabel: "IEEE 802.1Q; Cisco 802.1Q Tunneling Guide",
  ),
  NetworkStudyEntry(
    id: "switch-leaving-vlan",
    title: "Does a switch keep learned addresses after an access VLAN change?",
    titleAr: "هل يحتفظ المبدّل بالعناوين عند تغيير VLAN المنفذ؟",
    aliases: [
      "mac learning per vlan after changing access vlan",
      "تعلم عناوين MAC بعد تغيير VLAN المنفذ",
    ],
    english:
        "Forwarding-table context includes the VLAN for ordinary VLAN-aware switching. After a port moves, verify the host is learned in the new VLAN and refresh host addressing; an entry in the old VLAN is not valid evidence of new placement.",
    arabic:
        "يتضمن سياق جدول التمرير VLAN في التبديل المعتاد. بعد نقل المنفذ تحقق من تعلم المضيف في VLAN الجديدة وحدّث عنونته؛ وجود عنوان في VLAN القديمة لا يؤكد دخوله الجديدة.",
    sourceLabel: "IEEE 802.1Q; Cisco Catalyst MAC Address Table Guide",
  ),
  NetworkStudyEntry(
    id: "switch-moving-mac",
    title: "One MAC moves among several switch ports",
    titleAr: "تنقّل عنوان MAC بين عدة منافذ",
    aliases: [
      "mac flapping same vlan loop teaming vm",
      "تبدل منفذ عنوان MAC في VLAN واحدة",
    ],
    english:
        "Rapid movement of one dynamic MAC between ports in the same VLAN can come from a loop, misconfigured teaming or an intended move. Track the VLAN, port pair and timing, and correlate with actual topology changes.",
    arabic:
        "قد ينتج الانتقال السريع لعنوان MAC بين منفذين في VLAN واحدة عن حلقة أو إعداد تجميع مضيف غير مناسب أو انتقال مقصود. سجّل VLAN والمنفذين والتوقيت واربطها بتغييرات المسار الفعلية.",
    sourceLabel: "Cisco Catalyst Troubleshoot MAC Flaps",
  ),
  NetworkStudyEntry(
    id: "switch-unknown-unicast",
    title: "When an unknown unicast first appears on multiple ports",
    titleAr: "متى يظهر الإطار الأحادي غير المعروف على منافذ عدة؟",
    aliases: [
      "unknown unicast after cam aging flooding evidence",
      "تمرير أحادي مجهول بعد انتهاء صلاحية MAC",
    ],
    english:
        "After a destination entry ages out, a switch can flood unknown unicast within the VLAN until learning resumes. Check the table and source traffic before treating a brief flood as a broadcast or a loop.",
    arabic:
        "بعد انتهاء صلاحية مدخل الوجهة قد ينسخ المبدّل الإطار الأحادي المجهول داخل VLAN إلى حين استئناف التعلم. افحص الجدول وحركة المصدر قبل وصف الانتشار المؤقت بالبث العام أو الحلقة.",
    sourceLabel: "IEEE 802.1Q; Cisco Catalyst MAC Address Table Guide",
  ),
  NetworkStudyEntry(
    id: "switch-aging-tradeoff",
    title: "Too-short MAC aging versus mobility recovery",
    titleAr: "تقصير مدة تعلم MAC مقابل سرعة تعافي الانتقال",
    aliases: [
      "mac address aging timer silent endpoint flooding",
      "مقايضة مؤقت تقادم MAC للمضيفات الصامتة",
    ],
    english:
        "A shorter aging timer clears stale forwarding sooner but can cause more unknown-unicast flooding for quiet endpoints. Do not globally shorten it to fix an isolated mobility case without measuring both effects.",
    arabic:
        "يزيل مؤقت التقادم الأقصر المدخلات القديمة أسرع، لكنه قد يزيد انتشار الإطارات الأحادية المجهولة للمضيفات الهادئة. لا تقصّره على مستوى الشبكة لمعالجة حالة تنقل واحدة دون قياس الأثرين.",
    sourceLabel: "Cisco Catalyst MAC Address Table Guide",
  ),
  NetworkStudyEntry(
    id: "switch-lacp-passive-pair",
    title: "Why two passive LACP ports never form a bundle",
    titleAr: "لماذا لا يتشكل تجميع بين منفذي LACP سلبيين؟",
    aliases: [
      "lacp passive passive bundle not forming",
      "طرفا LACP سلبيان ولا يبدأ التجميع",
    ],
    english:
        "Passive ports respond to LACP exchanges but do not initiate them. With both ends passive, neither starts the exchange. Inspect the operational mode at both ends before blaming the physical links.",
    arabic:
        "تستجيب المنافذ السلبية لتبادل LACP لكنها لا تبدأه. عندما يكون الطرفان سلبيين لا يبدأ أي منهما التبادل. تحقق من الوضع الفعلي قبل لوم الوصلات المادية.",
    sourceLabel: "IEEE 802.1AX; Cisco Catalyst EtherChannel Guide",
  ),
  NetworkStudyEntry(
    id: "switch-lacp-on-mode",
    title: "Static aggregate versus LACP mismatch",
    titleAr: "عدم توافق تجميع ثابت مع LACP",
    aliases: [
      "static on versus lacp active channel mismatch",
      "تجميع ثابت مقابل تجميع LACP تفاوضي",
    ],
    english:
        "Static mode does not exchange LACP packets. If the peer expects LACP agreement, link-up alone will not make a working coordinated bundle. Match the aggregation method in the approved design.",
    arabic:
        "لا يرسل الوضع الثابت رسائل LACP. إذا توقع الطرف الآخر التفاوض فلن تكفي حالة الوصلة المادية لتكوين تجميع متناسق. طابق أسلوب التجميع وفق التصميم المعتمد.",
    sourceLabel: "Cisco Catalyst EtherChannel Guide",
  ),
  NetworkStudyEntry(
    id: "switch-lacp-minlinks",
    title: "Bundle is down even with good members",
    titleAr: "التجميع متوقف رغم سلامة وصلات منفردة",
    aliases: [
      "lacp minimum links aggregate operational down",
      "حد أدنى للوصلات في تجميع LACP",
    ],
    english:
        "A minimum-links threshold can intentionally keep an aggregate down when too few active members remain. A 3-link pool with a threshold of 2 stays available with 2, not with 1, even if the remaining member is healthy.",
    arabic:
        "قد يمنع شرط الحد الأدنى التجميعَ من العمل إذا قلّ عدد الأعضاء النشطين. تجميع من ثلاث وصلات بحد أدنى اثنتين يبقى متاحًا باثنتين، لا بواحدة حتى إذا كانت سليمة.",
    sourceLabel: "Cisco Catalyst EtherChannel Guide: minimum-links",
  ),
  NetworkStudyEntry(
    id: "switch-lacp-standby-member",
    title: "An LACP hot standby is not a failed cable",
    titleAr: "عضو LACP الاحتياطي الجاهز ليس وصلة معطّلة",
    aliases: [
      "lacp hot standby not selected max bundle",
      "عضو احتياطي في تجميع LACP",
    ],
    english:
        "An otherwise eligible member can sit in standby when the configured or supported number of active members is already reached. Check member disposition and aggregator constraints before replacing hardware.",
    arabic:
        "قد يبقى العضو المؤهل احتياطيًا عند بلوغ الحد المعتمد للأعضاء النشطين. افحص حالة العضوية وقيود التجميع قبل استبدال المكونات.",
    sourceLabel: "IEEE 802.1AX; Cisco Catalyst EtherChannel Guide",
  ),
  NetworkStudyEntry(
    id: "switch-lacp-timer-rate",
    title: "Slow and fast LACP supervision",
    titleAr: "الإشراف البطيء والسريع في LACP",
    aliases: [
      "lacp fast slow periodic timing failure detection",
      "مؤقتات LACP السريعة والبطيئة",
    ],
    english:
        "Fast supervision requests more frequent LACP control traffic and detects missed exchanges sooner than slow supervision. It is not a promise of application recovery time; link events, routing and endpoint retry are separate.",
    arabic:
        "يطلب الإشراف السريع رسائل تحكم LACP أكثر تكرارًا ويرصد انقطاعها أسرع من البطيء. لا يعني ذلك ضمان زمن تعافي التطبيق؛ أحداث الوصلة والتوجيه وإعادة محاولة الطرفيات عناصر مستقلة.",
    sourceLabel: "IEEE 802.1AX; Cisco Catalyst EtherChannel Guide",
  ),
  NetworkStudyEntry(
    id: "switch-lacp-partner-id",
    title: "Why members to different switches do not join one bundle",
    titleAr: "لماذا لا تتجمع وصلات إلى مبدّلين مختلفين؟",
    aliases: [
      "lacp partner system id two switches same aggregate",
      "معرّف الطرف المقابل لتجميع بين مبدّلين",
    ],
    english:
        "For traditional aggregation, member ports must see a compatible partner identity. Two independent switches normally advertise different identities; use a supported multi-chassis architecture or distinct bundles, not an assumed single peer.",
    arabic:
        "في التجميع التقليدي يجب أن ترى الأعضاء هوية طرف مقابل متوافقة. يعلن مبدّلان مستقلان عادة هويتين مختلفتين؛ استخدم تصميمًا متعدد الهيكل مدعومًا أو تجميعين مستقلين بدل افتراض طرف موحد.",
    sourceLabel: "IEEE 802.1AX; Cisco Multichassis EtherChannel Guide",
  ),
  NetworkStudyEntry(
    id: "switch-lacp-hash-churn",
    title: "Why a member change may move existing flows",
    titleAr: "لماذا قد يغيّر خروج عضو مسار تدفقات قائمة؟",
    aliases: [
      "etherchannel member failure hash redistribution existing flows",
      "إعادة توزيع التدفقات عند فقد عضو EtherChannel",
    ],
    english:
        "Removing one member can rebalance existing hash assignments, not merely move traffic previously on that member; exact disruption depends on the platform’s hashing method. Check per-member counters before and after a planned change.",
    arabic:
        "قد تعيد إزالة عضو توزيع تدفقات كانت تستخدم أعضاء آخرين أيضًا؛ مقدار الأثر يعتمد على دالة التوزيع في المنصة. قارن عدادات الأعضاء قبل التغيير المخطط وبعده.",
    sourceLabel: "Cisco Catalyst EtherChannel Load-Balancing Guide",
  ),
  NetworkStudyEntry(
    id: "switch-lacp-duplex",
    title: "Why mixed link characteristics reject aggregation",
    titleAr: "لماذا يرفض التجميع خصائص وصلات متباينة؟",
    aliases: [
      "etherchannel inconsistent speed duplex member suspended",
      "عدم توافق السرعة والازدواجية في التجميع",
    ],
    english:
        "A platform can suspend a member whose operational speed or duplex does not meet bundle requirements. Compare the effective values rather than only intended configuration, especially after replacing optics or changing negotiation.",
    arabic:
        "قد تعلق المنصة عضوًا لا تتوافق سرعته أو ازدواجيته الفعلية مع شروط التجميع. قارن القيم الفعلية لا الإعدادات المقصودة فقط، خصوصًا بعد تغيير الوحدة الضوئية أو التفاوض.",
    sourceLabel: "Cisco Catalyst EtherChannel Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-channel-stp-view",
    title: "Why STP describes the port channel rather than members",
    titleAr: "لماذا يرى STP منفذ التجميع لا الوصلات الأعضاء؟",
    aliases: [
      "stp etherchannel logical port vs physical members",
      "منفذ منطقي للتجميع في الشجرة الممتدة",
    ],
    english:
        "An operational bundle acts as one logical port to STP. Use STP state on the channel to evaluate forwarding and member status separately to diagnose capacity or cabling; the two views answer different questions.",
    arabic:
        "يمثّل التجميع العامل منفذًا منطقيًا واحدًا أمام STP. افحص حالة STP على القناة لمعرفة التمرير، وحالة الأعضاء بشكل مستقل لتشخيص السعة أو الكابلات.",
    sourceLabel: "Cisco Catalyst EtherChannel Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-one-member-errors",
    title: "Single bad bundle member causes selective loss",
    titleAr: "عضو تالف في التجميع يسبب فقدًا انتقائيًا",
    aliases: [
      "etherchannel one member crc failures subset flows",
      "عضو واحد بأخطاء CRC وبعض التدفقات تتأثر",
    ],
    english:
        "Some flows can fail while others work if the hash sends only certain flows over a degraded member. Compare each member’s errors under matching traffic; the logical interface summary can conceal the affected link.",
    arabic:
        "قد تفشل تدفقات محددة إذا أرسلها التوزيع عبر عضو متدهور بينما تعمل تدفقات أخرى. قارن أخطاء كل عضو تحت حركة مماثلة؛ قد يخفي ملخص القناة المنطقية الوصلة المتأثرة.",
    sourceLabel:
        "Cisco Catalyst EtherChannel Load-Balancing Guide; Interface Counter Guide",
  ),
  NetworkStudyEntry(
    id: "switch-lag-hash-fields",
    title: "Choosing a hash across streams with similar addresses",
    titleAr: "اختيار حقول التوزيع لتدفقات بعناوين متشابهة",
    aliases: [
      "etherchannel hash source destination port diversity",
      "تنوع حقول دالة توزيع EtherChannel",
    ],
    english:
        "If many flows share the same address pair, an address-only hash can cluster them. Where supported, using transport ports can add diversity; compare supported keys and measured balance before changing policy.",
    arabic:
        "إذا اشتركت تدفقات كثيرة في زوج العناوين نفسه فقد تتكدس مع دالة تعتمد على العناوين وحدها. قد تزيد منافذ النقل التنوع عند دعمها؛ قارن الحقول المتاحة والتوزيع المقاس قبل تعديل السياسة.",
    sourceLabel: "Cisco Catalyst EtherChannel Load-Balancing Guide",
  ),
  NetworkStudyEntry(
    id: "switch-monitor-counters-reset",
    title: "Compare interface errors as a rate",
    titleAr: "مقارنة أخطاء الواجهة حسب معدلها",
    aliases: [
      "interface error counter delta per interval reset",
      "فرق عدادات أخطاء المنافذ بين قياسين",
    ],
    english:
        "A lifetime total is not the current rate. Take two samples and compare the increase against elapsed time or frame count, accounting for counter wrap, device restart and counter reset.",
    arabic:
        "لا يمثل المجموع التراكمي المعدل الحالي. خذ عينتين وقارن الزيادة مع الزمن أو عدد الإطارات، مع مراعاة التفاف العداد وإعادة تشغيل الجهاز أو تصفير العدادات.",
    sourceLabel: "RFC 2863 §3.1; Cisco Catalyst Interface Counters",
  ),
  NetworkStudyEntry(
    id: "switch-crc-unidirectional",
    title: "CRC growth on only one end of a link",
    titleAr: "ازدياد CRC على طرف واحد من الوصلة",
    aliases: [
      "one side receives crc errors asymmetric physical link",
      "أخطاء CRC في اتجاه واحد",
    ],
    english:
        "Each endpoint counts corrupted frames it receives. A growing CRC count on one side directs attention to that receive direction and its peer’s transmit path; it does not by itself identify which component is faulty.",
    arabic:
        "يعد كل طرف الإطارات التالفة التي يستقبلها. ازدياد CRC على طرف واحد يوجّه الفحص نحو اتجاه استقباله ومسار إرسال الطرف الآخر، ولا يحدد القطعة العاطلة وحده.",
    sourceLabel: "Cisco Catalyst Interface Error Counters",
  ),
  NetworkStudyEntry(
    id: "switch-queue-vs-crc",
    title: "Output drops versus CRC errors",
    titleAr: "إسقاطات الإرسال مقابل أخطاء CRC",
    aliases: [
      "output discards vs crc fcs receive error",
      "تمييز إسقاطات الطوابير وأخطاء CRC",
    ],
    english:
        "Output discards can reflect queue pressure without corrupt frames. CRC errors report damaged received frames. Compare the correct direction and simultaneous queue or traffic data before diagnosing a physical fault.",
    arabic:
        "قد تعكس إسقاطات الإرسال ضغط الطوابير دون تلف الإطارات. أخطاء CRC تسجل تلف الإطارات المستقبلة. قارن الاتجاه الصحيح وبيانات الطابور أو الحركة بالتوقيت نفسه قبل تشخيص عطل مادي.",
    sourceLabel: "RFC 2863; Cisco Catalyst Interface Error Counters",
  ),
  NetworkStudyEntry(
    id: "switch-dom-margin",
    title: "Read optical levels as a link margin",
    titleAr: "قراءة مستويات الإشارة الضوئية كهامش للوصلة",
    aliases: [
      "optical dom rx power threshold margin",
      "هامش القدرة الضوئية لشدة الاستقبال",
    ],
    english:
        "Compare receive power to the installed optic’s documented limits, not to zero dBm. For example, measured −15 dBm against a −18 dBm low threshold leaves 3 dB of margin at that instant; trends can reveal further degradation.",
    arabic:
        "قارن قدرة الاستقبال بحدود الوحدة الضوئية المركبة، لا بالصفر dBm. قراءة ‎−15 dBm مع حد منخفض ‎−18 dBm تعني هامش 3 dB في تلك اللحظة؛ يساعد تتبع الاتجاه في كشف التدهور.",
    sourceLabel: "Cisco Transceiver Modules Guide: Digital Optical Monitoring",
  ),
  NetworkStudyEntry(
    id: "switch-late-collision",
    title: "Late versus ordinary Ethernet collisions",
    titleAr: "الفرق بين تصادم إيثرنت العادي والمتأخر",
    aliases: [
      "late collisions duplex mismatch ethernet counters",
      "التصادمات المتأخرة وعدم توافق الازدواجية",
    ],
    english:
        "Collisions are part of legacy half-duplex operation, but late collisions are not normal and can point to duplex mismatch or out-of-spec physical timing. A true full-duplex point-to-point link does not use collision detection.",
    arabic:
        "تظهر التصادمات في النمط القديم نصف المزدوج، لكن التصادمات المتأخرة غير طبيعية وقد تعكس عدم توافق الازدواجية أو توقيتًا خارج المواصفات. الوصلة المزدوجة الكاملة بين نقطتين لا تستخدم كشف التصادم.",
    sourceLabel: "IEEE 802.3; Cisco Catalyst Interface Error Counters",
  ),
  NetworkStudyEntry(
    id: "switch-giant-vs-valid",
    title: "A giant counter depends on the interface’s accepted size",
    titleAr: "عداد الإطارات العملاقة يعتمد على الحجم المقبول",
    aliases: [
      "ethernet giant frames counter versus configured jumbo mtu",
      "عداد الإطارات العملاقة وإعداد jumbo",
    ],
    english:
        "Vendor counting rules vary: an oversized frame might be valid on a jumbo-enabled interface and rejected elsewhere. Compare accepted Layer 2 frame size, tag overhead and both ends before treating every giant count as corruption.",
    arabic:
        "تختلف طريقة العد حسب المنصة؛ قد يقبل منفذ يدعم jumbo إطارًا كبيرًا يرفضه منفذ آخر. قارن الحجم المقبول في الطبقة الثانية وحمل الوسوم والطرفين قبل وصف كل إطار عملاق بالتالف.",
    sourceLabel: "IEEE 802.3; Cisco Catalyst Jumbo Frame Configuration",
  ),
  NetworkStudyEntry(
    id: "switch-pause-frame",
    title: "Why pause frames may coexist with low average utilization",
    titleAr: "لماذا تظهر إطارات PAUSE مع متوسط استعمال منخفض؟",
    aliases: [
      "ethernet pause frames microbursts low utilization",
      "إطارات التوقف المؤقت مع دفعات حمولة",
    ],
    english:
        "Link-level flow control can pause a peer during short buffer pressure that is invisible in averaged utilization. Check the counter direction and short-interval queue metrics; PAUSE is not proof of end-to-end congestion.",
    arabic:
        "قد يوقف ضبط الجريان على مستوى الوصلة الطرف الآخر أثناء ضغط قصير لا يظهر في متوسط الاستعمال. افحص اتجاه عداد PAUSE ومؤشرات الطوابير بفواصل قصيرة؛ لا يثبت ذلك ازدحام المسار كله.",
    sourceLabel: "IEEE 802.3 MAC Control; Cisco Catalyst Flow Control",
  ),
  NetworkStudyEntry(
    id: "switch-speed-fec",
    title: "Optical link down despite apparently correct power",
    titleAr: "وصلة ضوئية متوقفة رغم قدرة إشارة مناسبة",
    aliases: [
      "optical link fec speed mode mismatch good light",
      "قدرة ضوئية جيدة مع اختلاف FEC أو السرعة",
    ],
    english:
        "Receive light alone does not establish a usable link. Confirm both ends agree on speed, breakout lane arrangement and supported FEC mode where applicable. Use platform documentation because auto-negotiation differs by media.",
    arabic:
        "لا يكفي وصول الضوء لإثبات سلامة الوصلة. تحقق من تطابق السرعة وتوزيع المسارات المتفرعة ووضع FEC المدعوم حيث ينطبق؛ تختلف قواعد التفاوض حسب الوسيط والمنصة.",
    sourceLabel: "IEEE 802.3; Cisco Catalyst Interface Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-flap-timing",
    title: "Whole switch restart or one unstable physical port?",
    titleAr: "إعادة تشغيل المبدّل أم عدم استقرار منفذ منفرد؟",
    aliases: [
      "port flap timestamps switch uptime physical link",
      "تمييز تقلب منفذ من إعادة تشغيل المبدل",
    ],
    english:
        "Compare port link-up/down timestamps with device uptime and neighbor events. Many simultaneous transitions near a reboot suggest a shared event; one recurring transition with stable uptime narrows focus to that path.",
    arabic:
        "قارن أوقات صعود وهبوط الوصلة مع مدة تشغيل الجهاز وأحداث الجار. تشير انتقالات عديدة ومتزامنة قرب إعادة التشغيل إلى حدث مشترك؛ ويرشد تكرار انتقال منفذ واحد مع استقرار التشغيل إلى فحص مساره.",
    sourceLabel: "Cisco Catalyst Troubleshoot Port Flaps",
  ),
  NetworkStudyEntry(
    id: "switch-optic-fiber-class",
    title: "Why matching connectors do not establish optical compatibility",
    titleAr: "لماذا لا يكفي تطابق الموصلات لضمان توافق الألياف؟",
    aliases: [
      "matching fiber connector optic compatibility wavelength mode",
      "توافق نمط الألياف والطول الموجي",
    ],
    english:
        "Two LC connectors can belong to incompatible optical systems. Check transceiver wavelength, supported fiber mode, reach and budget; for paired single-fiber optics, each side must match the other’s complementary wavelength.",
    arabic:
        "قد ينتمي موصلا LC المتطابقان إلى نظامين غير متوافقين. افحص طول الموجة ونمط الألياف والمدى والميزانية الضوئية؛ تتطلب الوحدات على ليف مفرد طولين موجيين متكاملين.",
    sourceLabel: "Cisco Transceiver Modules Hardware Guide",
  ),
  NetworkStudyEntry(
    id: "switch-poe-class-vs-watts",
    title: "Power allocation versus measured PoE draw",
    titleAr: "القدرة المحجوزة مقابل استهلاك PoE المقاس",
    aliases: [
      "poe class allocated power actual draw",
      "فئة PoE والطاقة المحجوزة والفعلية",
    ],
    english:
        "A controller may reserve a class- or negotiation-based amount even if the device currently draws less. Check the remaining allocatable budget rather than deriving it only from measured consumption.",
    arabic:
        "قد يحجز المتحكم قدرة وفق الفئة أو التفاوض رغم أن الجهاز يستهلك حاليًا أقل منها. افحص القدرة المتبقية القابلة للتخصيص بدل استنتاجها من الاستهلاك الفعلي وحده.",
    sourceLabel: "IEEE 802.3 PoE; Cisco Catalyst PoE Configuration",
  ),
  NetworkStudyEntry(
    id: "switch-poe-brownout",
    title: "Why PoE can drop after a power supply failure",
    titleAr: "لماذا قد تنقطع PoE بعد تعطل مصدر طاقة؟",
    aliases: [
      "poe budget shrinks power supply failure priority",
      "انخفاض ميزانية PoE بعد تعطل التغذية",
    ],
    english:
        "The switch may keep forwarding data while its PoE budget shrinks after losing a supply. Depending on its platform policies, lower-priority powered devices may be denied or lose power; compare allocation events and supply status.",
    arabic:
        "قد يواصل المبدّل تمرير البيانات بينما تنخفض ميزانية PoE بعد فقد مصدر طاقة. قد تفقد أجهزة أقل أولوية تغذيتها حسب سياسة المنصة؛ قارن أحداث تخصيص الطاقة بحالة المزوّدات.",
    sourceLabel: "Cisco Catalyst PoE Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-autoneg-mixed",
    title: "Forced speed on one end does not prove matching duplex",
    titleAr: "فرض السرعة على طرف لا يثبت تطابق الازدواجية",
    aliases: [
      "forced speed autoneg duplicate duplex mismatch copper",
      "سرعة يدوية وتفاوض تلقائي واختلاف الازدواجية",
    ],
    english:
        "Some legacy copper links can resolve speed through parallel detection without learning the partner’s forced duplex. Compare both operational speed and duplex; align settings per platform guidance rather than forcing only one end.",
    arabic:
        "قد تحدد بعض وصلات النحاس القديمة السرعة بالكشف الموازي دون معرفة ازدواجية الطرف المضبوطة يدويًا. قارن السرعة والازدواجية الفعليتين ونسّق الإعداد وفق توجيه المنصة.",
    sourceLabel:
        "IEEE 802.3 Auto-Negotiation; Cisco Catalyst Interface Troubleshooting",
  ),
  NetworkStudyEntry(
    id: "switch-stp-portfast-bpdus",
    title: "An edge port should not silently become an inter-switch link",
    titleAr: "لا تجعل منفذ الأجهزة الطرفية وصلة بين مبدّلين بلا مراجعة",
    aliases: [
      "portfast edge uplink receives bpdu",
      "منفذ PortFast يستقبل BPDU من مبدّل",
    ],
    english:
        "An edge or PortFast setting speeds endpoint convergence; it does not mean STP is absent. A BPDU on an expected edge port warrants checking the connected device and protection behavior before enabling anything further.",
    arabic:
        "يسرّع إعداد Edge أو PortFast بدء تمرير الطرفيات لكنه لا يعني غياب STP. وصول BPDU إلى منفذ طرفي متوقع يستدعي معرفة الجهاز الموصول وسلوك الحماية قبل أي تغيير آخر.",
    sourceLabel: "IEEE 802.1Q; Cisco PortFast and BPDU Guard Guide",
  ),
  NetworkStudyEntry(
    id: "switch-bpdu-guard-recovery",
    title: "Recover an edge port after a BPDU guard event",
    titleAr: "استعادة منفذ طرفي بعد حدث BPDU Guard",
    aliases: [
      "bpdu guard err disabled verify before recovery",
      "استرجاع منفذ أوقفته حماية BPDU",
    ],
    english:
        "BPDU Guard can disable a protected edge port on receipt of a BPDU. Identify whether an unintended downstream switch or loop caused the event and correct it before restoring the port; timer recovery alone may repeat the outage.",
    arabic:
        "قد توقف BPDU Guard منفذًا طرفيًا محميًا عند وصول BPDU. حدّد وجود مبدّل غير مقصود أو حلقة وعالجها قبل إعادة المنفذ؛ الاستعادة بالمؤقت وحده قد تكرر الانقطاع.",
    sourceLabel: "Cisco Catalyst PortFast and BPDU Guard Configuration",
  ),
  NetworkStudyEntry(
    id: "switch-root-guard-event",
    title: "Root-inconsistent indicates a superior BPDU",
    titleAr: "حالة root-inconsistent تشير إلى BPDU متفوقة",
    aliases: [
      "root guard root inconsistent port stp event",
      "حالة عدم اتساق الجذر في STP",
    ],
    english:
        "Root Guard can block a port after receiving superior BPDUs that would otherwise change the root direction. Check the announced bridge identity and configured boundary; the physical link can remain up.",
    arabic:
        "قد تمنع Root Guard التمرير بعد استقبال BPDUs متفوقة كانت ستغير اتجاه الجذر. افحص هوية الجسر المعلنة وحدود الحماية المضبوطة؛ قد تبقى الوصلة المادية عاملة.",
    sourceLabel: "Cisco Catalyst Spanning Tree Root Guard Guide",
  ),
  NetworkStudyEntry(
    id: "switch-loop-guard-silence",
    title: "Loop Guard reacts to missing expected BPDUs",
    titleAr: "تستجيب Loop Guard لغياب رسائل BPDU المتوقعة",
    aliases: [
      "loop guard loop inconsistent missing bpdus",
      "حالة عدم اتساق الحلقة بسبب غياب BPDU",
    ],
    english:
        "Loop Guard can keep a non-designated port from transitioning to forwarding when expected BPDUs disappear. Unlike Root Guard, the signal is absence of expected control traffic, not receipt of a superior root advertisement.",
    arabic:
        "قد تمنع Loop Guard منفذًا غير معيّن من الانتقال إلى التمرير إذا انقطعت BPDUs المتوقعة. بخلاف Root Guard، الإشارة هي غياب حركة التحكم المتوقعة لا وصول إعلان جذر متفوق.",
    sourceLabel: "Cisco Catalyst Spanning Tree Loop Guard Guide",
  ),
  NetworkStudyEntry(
    id: "switch-udld-vs-loopguard",
    title: "UDLD and Loop Guard answer different questions",
    titleAr: "يختلف هدف UDLD عن هدف Loop Guard",
    aliases: [
      "udld versus loop guard one way fiber stp",
      "مقارنة كشف الاتجاه الواحد وحماية الحلقة",
    ],
    english:
        "UDLD checks for bidirectional communication with its link peer where supported. Loop Guard uses STP behavior to avoid unsafe forwarding when BPDUs stop. A healthy result from one does not establish that the other should be removed.",
    arabic:
        "يفحص UDLD الاتصال ثنائي الاتجاه مع الجار المباشر عند دعمه. تستخدم Loop Guard سلوك STP لمنع التمرير غير الآمن عند انقطاع BPDU. نجاح أحد الفحصين لا يعني الاستغناء عن الآخر.",
    sourceLabel:
        "Cisco Catalyst UDLD Configuration; Spanning Tree Loop Guard Guide",
  ),
  NetworkStudyEntry(
    id: "switch-stp-proposal-edge",
    title: "Why rapid STP convergence depends on the link role",
    titleAr: "لماذا يعتمد تقارب RSTP السريع على نوع الوصلة؟",
    aliases: [
      "rstp proposal agreement point to point shared link",
      "تفاوض RSTP على وصلة بين نقطتين",
    ],
    english:
        "RSTP rapid agreement relies on a point-to-point link for that handshake or on verified edge status for immediate endpoint forwarding. Shared segments use different transition behavior; inspect port type when convergence is unexpectedly slow.",
    arabic:
        "يعتمد اتفاق RSTP السريع على وصلة بين نقطتين أثناء التفاوض، أو على حالة طرفية موثوقة لبدء تمرير المضيف مباشرة. تتصرف المقاطع المشتركة بصورة مختلفة؛ افحص نوع المنفذ عند بطء التقارب.",
    sourceLabel: "IEEE 802.1Q; Cisco Rapid PVST+ Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-mst-boundary",
    title: "Same MST name can still mean separate regions",
    titleAr: "الاسم نفسه لا يضمن منطقة MST واحدة",
    aliases: [
      "mst configuration digest region name revision vlan mapping",
      "اختلاف منطقة MST رغم الاسم نفسه",
    ],
    english:
        "Region matching depends on name, revision and VLAN-to-instance mapping. Correct names on both switches are not enough; compare the full effective region configuration and boundary state before assuming shared instance topology.",
    arabic:
        "تتطلب مطابقة منطقة MST تطابق الاسم والمراجعة وتعيين VLAN إلى المثيلات. الاسم وحده لا يكفي؛ قارن الإعداد الفعلي الكامل وحالة المنفذ الحدودي قبل افتراض طوبولوجيا مشتركة.",
    sourceLabel: "IEEE 802.1Q; Cisco Catalyst MST Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-mst-shared-state",
    title: "Two VLANs in one MST instance share tree state",
    titleAr: "تشارك شبكتا VLAN ضمن مثيل MST حالة الشجرة",
    aliases: [
      "mst two vlans same instance cannot independently block",
      "حالة مشتركة لشبكتي VLAN في مثيل MST",
    ],
    english:
        "VLANs mapped to the same MST instance share that instance’s spanning-tree decisions within the region. If only one of them fails on an internal link that forwards for the instance, look at VLAN policy separately.",
    arabic:
        "تشترك شبكات VLAN المعيّنة إلى مثيل MST نفسه في قرارات الشجرة داخل المنطقة. إذا تعطلت إحداها فقط على وصلة داخلية تمرر لذلك المثيل، فافحص سياسة VLAN مستقلة.",
    sourceLabel: "IEEE 802.1Q; Cisco Catalyst MST Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-stp-election-tie",
    title: "A root priority tie is not random",
    titleAr: "تعادل أولوية الجذر ليس اختيارًا عشوائيًا",
    aliases: [
      "stp same bridge priority tie lowest bridge id",
      "حسم تعادل أولوية الجذر في STP",
    ],
    english:
        "Root election selects the lowest bridge identifier, which includes priority and a bridge address. When effective priorities tie in the same instance, the lower bridge address breaks the tie. Verify effective instance values rather than physical placement.",
    arabic:
        "ينتخب STP أقل معرّف جسر يضم الأولوية وعنوان الجسر. عند تعادل الأولوية الفعلية ضمن المثيل نفسه يحسم العنوان الأصغر. افحص القيم الفعلية للمثيل بدل الاعتماد على موقع المبدّل.",
    sourceLabel: "IEEE 802.1Q; Cisco Catalyst Spanning Tree Guide",
  ),
  NetworkStudyEntry(
    id: "switch-stp-path-cost",
    title: "Why root port can take the longer physical route",
    titleAr: "لماذا قد يسلك منفذ الجذر مسارًا أطول ماديًا؟",
    aliases: [
      "stp root path cost cumulative not hop count",
      "تكلفة المسار التراكمية في STP",
    ],
    english:
        "STP root path selection uses advertised cumulative costs and local port costs, not building distance or hop count. A two-hop route with lower combined cost can win over a slower one-hop path.",
    arabic:
        "يختار STP المسار بناء على التكاليف التراكمية المعلنة وتكلفة المنفذ المحلي، لا المسافة الجغرافية ولا عدد القفزات. قد يفوز مسار ذو قفزتين بتكلفة أقل من وصلة مباشرة أبطأ.",
    sourceLabel: "IEEE 802.1Q; Cisco Catalyst Spanning Tree Guide",
  ),
  NetworkStudyEntry(
    id: "switch-stp-changes-source",
    title: "Use topology-change evidence before guessing about loops",
    titleAr: "تتبّع تغيّر الطوبولوجيا قبل افتراض حلقة",
    aliases: [
      "stp topology changes counters source flapping port",
      "مصدر عداد تغييرات الطوبولوجيا في STP",
    ],
    english:
        "A rising topology-change counter says the tree is seeing changes, not where a loop exists. Correlate the last reported source, instance and timestamps across neighboring switches with link or bridge events.",
    arabic:
        "يدل عداد متزايد لتغييرات الطوبولوجيا على رصد تغيرات في الشجرة، لا على موضع حلقة. قارن آخر مصدر مُبلغ عنه والمثيل والتوقيت عبر المبدّلات مع أحداث الوصلات أو الجسور.",
    sourceLabel: "Cisco Catalyst Spanning Tree Troubleshooting Guide",
  ),
  NetworkStudyEntry(
    id: "switch-stp-inconsistency-log",
    title: "Why a spanning-tree inconsistency can affect selected VLANs",
    titleAr: "لماذا قد يؤثر عدم اتساق STP في VLAN محددة؟",
    aliases: [
      "pvst inconsistent port only some vlans stp",
      "حجب بعض شبكات VLAN بسبب عدم اتساق PVST",
    ],
    english:
        "Platforms with a per-VLAN spanning tree can mark a port inconsistent only for affected VLANs. Compare per-VLAN state and the reported reason instead of concluding the entire physical trunk is administratively down.",
    arabic:
        "يمكن للأنظمة ذات شجرة ممتدة لكل VLAN أن تضع المنفذ في حالة عدم اتساق للشبكات المتأثرة فقط. افحص الحالة لكل VLAN والسبب المسجّل بدل اعتبار الوصلة كلها مغلقة إداريًا.",
    sourceLabel:
        "Cisco Catalyst Rapid PVST+ and Inconsistent Ports documentation",
  ),
  NetworkStudyEntry(
    id: "switch-storm-limits",
    title: "Storm control is not the same as loop prevention",
    titleAr: "التحكم بعاصفة الإطارات ليس منع الحلقة",
    aliases: [
      "switch storm control vs prevention stp",
      "مقارنة التحكم بعاصفة البث ومنع الحلقات",
    ],
    english:
        "Storm control limits selected traffic types as implemented by the platform. It can reduce impact but does not establish a loop-free topology. Use STP or an approved equivalent for topology protection and treat storm records as diagnostic evidence.",
    arabic:
        "يحد التحكم بالعاصفة أنواعًا محددة من الحركة وفق المنصة. قد يخفف الأثر لكنه لا يضمن غياب الحلقات. استخدم STP أو بديلًا معتمدًا لحماية الطوبولوجيا واعتبر السجلات دليلًا تشخيصيًا.",
    sourceLabel: "Cisco Catalyst Storm Control Guide",
  ),
  NetworkStudyEntry(
    id: "switch-mst-move",
    title: "MST instance migration can change traffic paths at once",
    titleAr: "قد يغير نقل VLAN بين مثيلات MST المسارات فورًا",
    aliases: [
      "mst vlan remap changes path maintenance",
      "تعديل تعيين VLAN قبل صيانة MST",
    ],
    english:
        "Moving a VLAN to a different instance changes the tree it follows. Partial mapping rollout may also create a region boundary. Plan the change around a tested migration and check both the region identity and forwarding afterward.",
    arabic:
        "يغيّر نقل VLAN إلى مثيل آخر الشجرة التي تتبعها. قد يسبب تطبيق التعيين جزئيًا ظهور حدود منطقة. خطط للتغيير وفق انتقال مجرّب وتحقق من هوية المنطقة والتمرير بعده.",
    sourceLabel: "IEEE 802.1Q; Cisco Catalyst MST Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-routed-access",
    title: "What changes when the access uplink routes?",
    titleAr: "ما الذي يتغير عندما تصبح وصلة الوصول موجّهة؟",
    aliases: [
      "routed access uplink layer 3 failure domain",
      "عزل أعطال الوصول الموجّه في الحرم",
    ],
    english:
        "A routed uplink terminates the access VLAN rather than extending it to distribution. This can limit Layer 2 failures but means endpoints on different access switches do not share that broadcast domain by default.",
    arabic:
        "تنهي الوصلة الموجهة VLAN الوصول بدل مدّها إلى التوزيع. قد يحد ذلك أعطال الطبقة الثانية، لكنه يعني أن الطرفيات على مبدّلات وصول مختلفة لا تشترك افتراضيًا في نطاق البث.",
    sourceLabel: "Cisco Campus LAN Design Guide: Routed Access",
  ),
  NetworkStudyEntry(
    id: "switch-mec-peer-path",
    title: "Why a multi-chassis peer link needs separate monitoring",
    titleAr: "لماذا تحتاج وصلة ربط الهيكلين إلى مراقبة مستقلة؟",
    aliases: [
      "multichassis lacp peer link monitor downstream stable",
      "مراقبة وصلة الأقران في التجميع متعدد الهيكل",
    ],
    english:
        "A healthy downstream aggregate does not prove the two chassis can exchange synchronization traffic. Track the platform’s peer/keepalive states and documented split behavior before declaring the standby path healthy.",
    arabic:
        "سلامة التجميع النازل لا تثبت تبادل التزامن بين الهيكلين. راقب حالات وصلة الأقران والنبضات الدورية وسلوك الانقسام الموثق قبل اعتبار المسار الاحتياطي سليمًا.",
    sourceLabel: "Cisco Nexus vPC Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-stack-member-vs-unit",
    title: "Stack member failure versus shared control failure",
    titleAr: "تعطل عضو في المكدس مقابل فشل التحكم المشترك",
    aliases: [
      "switch stack member failure shared control distinction",
      "عطل عضو مكدس ووحدة تحكم مشتركة",
    ],
    english:
        "Ports attached to a failed stack member go away, even if the surviving stack is operational. Stacking can simplify centralized control but is not identical to two independently administered devices. Map actual attachment and control failure domains separately.",
    arabic:
        "تختفي منافذ العضو المتعطل ولو استمر عمل بقية المكدس. يبسط التكديس الإدارة المركزية لكنه لا يساوي جهازين مستقلين. حدّد نطاقات الاتصال المادي والتحكم منفصلة.",
    sourceLabel: "Cisco Catalyst StackWise Configuration Guide",
  ),
  NetworkStudyEntry(
    id: "switch-snoop-aging",
    title: "Why multicast works briefly and then stops",
    titleAr: "لماذا يعمل بث IP المتعدد مؤقتًا ثم يتوقف؟",
    aliases: [
      "igmp snooping membership timeout no querier",
      "انتهاء عضوية IGMP Snooping دون مستعلِم",
    ],
    english:
        "With IGMP snooping, forwarding decisions depend on membership observations. If query refresh is missing in that VLAN, entries can expire; check membership timestamps and whether a querier is present before blaming the publisher.",
    arabic:
        "مع IGMP Snooping تعتمد قرارات التمرير على عضويات مرصودة. إذا غابت استعلامات التجديد في VLAN قد تنتهي المدخلات؛ افحص توقيتها ووجود مستعلِم قبل لوم مصدر البث.",
    sourceLabel: "RFC 4541 §2.1; Cisco IGMP Snooping Configuration",
  ),
  NetworkStudyEntry(
    id: "switch-mab-vs-dot1x",
    title: "MAC-based admission is not equivalent to 802.1X identity",
    titleAr: "القبول حسب MAC لا يعادل هوية 802.1X",
    aliases: [
      "mab versus 8021x endpoint identity assurance",
      "مقارنة هوية المصادقة بين MAB و802.1X",
    ],
    english:
        "MAC Authentication Bypass uses an observed MAC as admission data for devices without a supplicant; it does not provide the same credential-based identity as a configured 802.1X method. Document the lower assurance and limit the assigned access appropriately.",
    arabic:
        "يستخدم MAB عنوان MAC المرصود لقبول أجهزة لا تدعم برنامج المصادقة؛ ولا يقدم إثبات الهوية ببيانات الاعتماد مثل طريقة 802.1X مضبوطة. وثق انخفاض مستوى الثقة وحدد الوصول الممنوح بما يناسبه.",
    sourceLabel: "Cisco Catalyst MAC Authentication Bypass Guide; IEEE 802.1X",
  ),
  NetworkStudyEntry(
    id: "switch-routed-vlan-change",
    title: "Why changing port mode breaks an otherwise healthy link",
    titleAr: "لماذا يقطع تغيير وضع المنفذ خدمة عبر وصلة سليمة؟",
    aliases: [
      "switchport to routed port line remains up no vlan",
      "تغيير منفذ طبقة ثانية إلى منفذ موجّه",
    ],
    english:
        "On a platform supporting both modes, a routed port is no longer an access or trunk member. Physical link-up may remain but the old VLAN forwarding disappears; confirm the new Layer 3 addressing and neighbor expectation.",
    arabic:
        "على منصة تدعم الوضعين، لا يعود المنفذ الموجّه عضوًا في VLAN وصول أو في وصلة جذعية. قد تبقى الوصلة المادية عاملة بينما يختفي تمرير VLAN القديم؛ تحقق من عنونة الطبقة الثالثة وتوقعات الجار.",
    sourceLabel: "Cisco Catalyst Layer 3 Interfaces Configuration",
  ),
  NetworkStudyEntry(
    id: "switch-isolated-uplink-test",
    title: "A redundant path should be tested one failure at a time",
    titleAr: "اختبر المسار الاحتياطي بعطل واحد في كل مرة",
    aliases: [
      "campus redundant uplink controlled failover verification",
      "التحقق من تحويل المسار الاحتياطي في الحرم",
    ],
    english:
        "Before a planned redundancy test, record baseline member state and an application check, then change one approved component and measure the result. Link-up alone is not proof of application recovery and removing both paths cannot isolate the effect.",
    arabic:
        "قبل اختبار التكرار المخطط وثّق الحالة الأساسية للأعضاء واختبارًا للتطبيق، ثم غيّر مكونًا معتمدًا واحدًا وقِس الأثر. حالة link-up لا تثبت استعادة التطبيق، وإزالة المسارين معًا لا تعزل العامل المؤثر.",
    sourceLabel: "Cisco Campus LAN Design Guide: High Availability",
  ),
];
