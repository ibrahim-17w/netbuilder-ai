part of 'study_pack.dart';

const _expanded = <StudyQuestion>[
  StudyQuestion(
    id: 'subnet-29-capture',
    topic: 'Subnetting',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 1.3',
    prompt:
        'A client is assigned 192.0.2.39/29. What is wrong with this address?',
    promptAr: 'أُسنِد إلى جهاز العنوان 192.0.2.39/29. ما المشكلة؟',
    choices: [
      'It is the subnet broadcast',
      'It is the subnet address',
      'It belongs to the .40/29 subnet',
      'It is a valid host address',
    ],
    choicesAr: [
      'هو عنوان بث الشبكة الفرعية',
      'هو عنوان الشبكة الفرعية',
      'ينتمي إلى الشبكة ‎.40/29',
      'هو عنوان جهاز صالح',
    ],
    firstDisplayedChoice: 0,
    answer: 0,
    explanation:
        'The subnet runs from .32 to .39. The last address is the broadcast.',
    explanationAr:
        'تمتد الشبكة من ‎.32 إلى ‎.39، وعنوانها الأخير هو عنوان البث.',
  ),
  StudyQuestion(
    id: 'trunk-output-allowed',
    topology: ['SW1 Fa0/24', '802.1Q  ·  allowed 10,30', 'SW2 Fa0/24'],
    topic: 'Switching',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 2.1.b',
    prompt:
        'show interfaces trunk lists Fa0/24 as trunking. Its allowed list is 10,30. Which action adds guest VLAN 20 while keeping existing VLANs?',
    promptAr:
        'يعرض الأمر show interfaces trunk أن Fa0/24 يعمل كترنك، وقائمة السماح 10,30. ما التغيير الذي يضيف VLAN 20 ويحافظ على القيم الحالية؟',
    choices: [
      'switchport trunk allowed vlan add 20',
      'switchport trunk allowed vlan 20',
      'switchport trunk native vlan 20',
      'switchport access vlan 20',
    ],
    choicesAr: [
      'switchport trunk allowed vlan add 20',
      'switchport trunk allowed vlan 20',
      'switchport trunk native vlan 20',
      'switchport access vlan 20',
    ],
    firstDisplayedChoice: 3,
    answer: 0,
    explanation:
        'The add keyword extends the current allow-list. The plain VLAN-list form replaces it.',
    explanationAr:
        'تضيف الكلمة add إلى القائمة الحالية. صيغة القائمة دون add تستبدلها.',
  ),
  StudyQuestion(
    id: 'relay-path',
    topic: 'IP Services',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 1.7',
    prompt:
        'A DHCP server receives relayed requests but discovers that its default gateway is missing. The clients are on another subnet. What should you check first?',
    promptAr:
        'يتلقّى خادم DHCP الطلبات المُرحّلة، لكن لا توجد له بوابة افتراضية. الأجهزة في شبكة أخرى. ما الذي تفحصه أولاً؟',
    choices: [
      'The return route from the server to the relay',
      'The DNS record for the server',
      'The switch’s native VLAN name',
      'The client’s configured DNS suffix',
    ],
    choicesAr: [
      'مسار العودة من الخادم إلى وكيل الترحيل',
      'سجل DNS الخاص بالخادم',
      'اسم VLAN الأصلية على السويتش',
      'لاحقة DNS المهيأة على الجهاز',
    ],
    firstDisplayedChoice: 2,
    answer: 0,
    explanation:
        'The server needs a route back to the relay so a reply can return to the client-facing network.',
    explanationAr:
        'يحتاج الخادم إلى مسار عودة نحو وكيل الترحيل كي يصل الرد إلى شبكة الأجهزة.',
  ),
  StudyQuestion(
    id: 'ospf-hello-mismatch',
    topology: ['R1  ·  Hello 10 s', 'Ethernet  ·  area 0', 'R2  ·  Hello 30 s'],
    topic: 'Routing',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 3.3.a',
    prompt:
        'Two OSPFv2 routers share an Ethernet link in area 0. One sends hellos every 10 seconds; the other every 30. What must you correct?',
    promptAr:
        'يشترك راوتران يعملان بـ OSPFv2 على Ethernet في المنطقة 0. فترة Hello للأول 10 ثوانٍ وللثاني 30 ثانية. ما الذي يجب ضبطه؟',
    choices: [
      'Match the hello and dead intervals',
      'Match their router IDs',
      'Change both to a different area',
      'Give both ports the same address',
    ],
    choicesAr: [
      'طابِق فترتَي Hello وDead',
      'طابِق معرّفي الراوتر',
      'انقل الاثنين إلى منطقة أخرى',
      'أعطِ المنفذين العنوان نفسه',
    ],
    firstDisplayedChoice: 1,
    answer: 0,
    explanation:
        'The hello and dead intervals must match on the shared link. Router IDs need to stay unique.',
    explanationAr:
        'يجب أن تتطابق فترتا Hello وDead على الرابط المشترك، وأن يبقى لكل راوتر معرّف مميز.',
  ),
  StudyQuestion(
    id: 'ipv6-split-60',
    topic: 'Subnetting',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 1.4',
    prompt:
        'You receive 2001:db8:1200::/60. How many /64 LAN prefixes can it supply?',
    promptAr:
        'لديك البادئة 2001:db8:1200::/60. كم بادئة /64 يمكن تخصيصها لشبكات LAN؟',
    choices: ['16', '4', '8', '64'],
    choicesAr: ['16', '4', '8', '64'],
    firstDisplayedChoice: 0,
    answer: 0,
    explanation: 'Four additional prefix bits give 2⁴ = 16 /64s.',
    explanationAr: 'توفّر أربع بتات إضافية للبادئة ‎2⁴ = 16‎ شبكة بحجم /64.',
  ),
  StudyQuestion(
    id: 'portfast-edge',
    topic: 'Switching',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 2.5.c',
    prompt:
        'A single workstation is connected to a switch access port. Which setting lets this edge port enter forwarding immediately?',
    promptAr:
        'يتصل حاسوب واحد بمنفذ Access. ما الإعداد الذي يسمح للمنفذ الطرفي بالانتقال مباشرة إلى حالة التمرير؟',
    choices: [
      'spanning-tree portfast',
      'spanning-tree guard root',
      'switchport mode trunk',
      'shutdown',
    ],
    choicesAr: [
      'spanning-tree portfast',
      'spanning-tree guard root',
      'switchport mode trunk',
      'shutdown',
    ],
    firstDisplayedChoice: 3,
    answer: 0,
    explanation:
        'PortFast is designed for edge ports connected to end devices.',
    explanationAr: 'صُمّم PortFast للمنافذ الطرفية المتصلة بالأجهزة النهائية.',
  ),
  StudyQuestion(
    id: 'lacp-passive-pair',
    topic: 'Switching',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 2.1.c',
    prompt:
        'Both ends of a planned LACP bundle are set to passive. Why does the bundle fail to form?',
    promptAr: 'كلا طرفي تجميع LACP مضبوط على passive. لماذا لا يتشكّل التجميع؟',
    choices: [
      'Neither side initiates LACP',
      'Both sides send incompatible static frames',
      'Passive mode requires different VLANs',
      'Passive mode is only for routed ports',
    ],
    choicesAr: [
      'لا يبدأ أيّ من الطرفين تفاوض LACP',
      'يرسل الطرفان إطارات ثابتة غير متوافقة',
      'يتطلب وضع passive شبكات VLAN مختلفة',
      'وضع passive خاص بمنافذ الطبقة الثالثة',
    ],
    firstDisplayedChoice: 2,
    answer: 0,
    explanation:
        'An active peer initiates LACP. One active plus one passive can negotiate when the remaining settings match.',
    explanationAr:
        'يبدأ طرف active تفاوض LACP. يمكن لطرف active وآخر passive تكوين التجميع عندما تتطابق بقية الإعدادات.',
  ),
  StudyQuestion(
    id: 'pat-translation',
    topic: 'IP Services',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 4.3',
    prompt:
        'Two inside clients appear at a web server with the same public IPv4 address but different TCP source ports. What explains the translations?',
    promptAr:
        'يظهر جهازان داخليان لخادم ويب بعنوان IPv4 عام واحد ومنفذي مصدر TCP مختلفين. ما نوع الترجمة؟',
    choices: [
      'PAT',
      'DNS round robin',
      'One-to-one static NAT',
      'IPv6 neighbor discovery',
    ],
    choicesAr: [
      'PAT',
      'توزيع DNS بالتناوب',
      'NAT ثابت واحد إلى واحد',
      'اكتشاف الجيران في IPv6',
    ],
    firstDisplayedChoice: 1,
    answer: 0,
    explanation:
        'PAT can use one public IPv4 address for multiple flows by tracking translated transport identifiers.',
    explanationAr:
        'يستطيع PAT مشاركة عنوان IPv4 عام لعدة تدفقات عبر تتبّع معرّفات النقل المُترجمة.',
  ),
  StudyQuestion(
    id: 'ipv6-default-route',
    topic: 'Routing',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 3.2.a',
    prompt: 'Which prefix represents the IPv6 default route?',
    promptAr: 'أي بادئة تمثل المسار الافتراضي في IPv6؟',
    choices: ['::/0', '::1/128', 'fe80::/10', 'ff00::/8'],
    choicesAr: ['::/0', '::1/128', 'fe80::/10', 'ff00::/8'],
    firstDisplayedChoice: 0,
    answer: 0,
    explanation:
        'A zero-length prefix matches every IPv6 address and is the least specific route.',
    explanationAr:
        'تطابق البادئة ذات الطول صفر أي عنوان IPv6 وهي المسار الأقل تحديداً.',
  ),
  StudyQuestion(
    id: 'dns-aaaa',
    topic: 'IP Services',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 4.4',
    prompt:
        'An internal application has an IPv6 address but its host name resolves only to IPv4. What record should the DNS administrator check?',
    promptAr:
        'لتطبيق داخلي عنوان IPv6، لكن اسمه يُرجع IPv4 فقط. ما السجل الذي يجب فحصه؟',
    choices: ['AAAA', 'MX', 'PTR', 'NS'],
    choicesAr: ['AAAA', 'MX', 'PTR', 'NS'],
    firstDisplayedChoice: 3,
    answer: 0,
    explanation:
        'AAAA maps a DNS name to an IPv6 address. A maps the name to IPv4.',
    explanationAr: 'يربط سجل AAAA الاسم بعنوان IPv6، ويربطه سجل A بعنوان IPv4.',
  ),
  StudyQuestion(
    id: 'syslog-state',
    topic: 'Operations',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 5.6',
    prompt:
        'A Cisco log is labeled %LINK-3-UPDOWN. What does 3 represent in this identifier?',
    promptAr: 'يحمل سجل Cisco الوسم %LINK-3-UPDOWN. ماذا يمثّل الرقم 3؟',
    choices: [
      'The severity level',
      'The number of affected ports',
      'The local VLAN ID',
      'The facility number',
    ],
    choicesAr: [
      'مستوى الخطورة',
      'عدد المنافذ المتأثرة',
      'رقم VLAN المحلية',
      'رقم فئة السجل',
    ],
    firstDisplayedChoice: 2,
    answer: 0,
    explanation:
        'Cisco’s message label carries facility, severity, and mnemonic. Severity 3 is error.',
    explanationAr:
        'يتضمن وسم رسائل Cisco الفئة والخطورة ومعرّف الرسالة. المستوى 3 يعني خطأ.',
  ),
  StudyQuestion(
    id: 'audit-ai-evidence',
    topic: 'Operations',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 5.1',
    prompt:
        'An assistant says a VLAN is forwarding because it appears in the permitted list. What evidence should you ask for next?',
    promptAr:
        'يقول مساعد إن VLAN تمرّر الإطارات لأنها في قائمة السماح. ما الدليل التالي الذي تطلبه؟',
    choices: [
      'Forwarding state on both ports and a same-VLAN traffic test',
      'A second copy of the same claim',
      'The switch hostname alone',
      'A larger IPv4 subnet',
    ],
    choicesAr: [
      'حالة التمرير عند الطرفين واختبار حركة ضمن نفس VLAN',
      'نسخة ثانية من الادّعاء نفسه',
      'اسم السويتش فقط',
      'شبكة IPv4 فرعية أكبر',
    ],
    firstDisplayedChoice: 1,
    answer: 0,
    explanation:
        'An allow-list is configured intent. Forwarding state and a traffic check give separate evidence.',
    explanationAr:
        'قائمة السماح تُظهر الإعداد. حالة التمرير واختبار الحركة يقدّمان دليلاً مستقلاً.',
  ),
  StudyQuestion(
    id: 'subnet-broadcast-28',
    topic: 'Subnetting',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 1.3',
    prompt: 'A host is 198.51.100.42/28. What is its subnet broadcast address?',
    promptAr: 'عنوان جهاز هو 198.51.100.42/28. ما عنوان بث شبكته الفرعية؟',
    choices: [
      '198.51.100.47',
      '198.51.100.31',
      '198.51.100.32',
      '198.51.100.255',
    ],
    choicesAr: [
      '198.51.100.47',
      '198.51.100.31',
      '198.51.100.32',
      '198.51.100.255',
    ],
    firstDisplayedChoice: 0,
    answer: 0,
    explanation:
        'A /28 advances by 16 in the last octet. This subnet runs from .32 through .47.',
    explanationAr:
        'يبلغ حجم كل شبكة /28 ستة عشر عنواناً. تمتد هذه الشبكة من ‎.32 إلى ‎.47.',
  ),
  StudyQuestion(
    id: 'native-mismatch-output',
    topology: ['SW1  ·  Native 10', '802.1Q', 'SW2  ·  Native 99'],
    topic: 'Switching',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 2.1.b',
    prompt:
        'SW1 lists native VLAN 10 on a trunk. Its peer SW2 lists native VLAN 99. What happens to untagged traffic?',
    promptAr:
        'يعرض SW1 أن VLAN الأصلية على الترنك هي 10، ويعرض SW2 أنها 99. ماذا يحدث للحركة غير الموسومة؟',
    choices: [
      'Each end associates it with a different VLAN',
      'It is converted to IPv6',
      'Both ends associate it with VLAN 1',
      'It disables the physical cable',
    ],
    choicesAr: [
      'يُصنّفها كل طرف في VLAN مختلفة',
      'تتحوّل إلى IPv6',
      'يُصنّفها الطرفان في VLAN 1',
      'تتعطّل وصلة الكبل الفيزيائية',
    ],
    firstDisplayedChoice: 3,
    answer: 0,
    explanation:
        'With ordinary native VLAN behavior, each receiving trunk classifies untagged frames into its own configured native VLAN.',
    explanationAr:
        'في السلوك الافتراضي، يصنّف كل طرف الإطارات الواردة غير الموسومة ضمن VLAN الأصلية المضبوطة لديه.',
  ),
  StudyQuestion(
    id: 'duplicate-ip-case',
    topic: 'Subnetting',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 1.6',
    prompt:
        'On one VLAN, ARP entries for 192.0.2.25 alternate between two different host MAC addresses. Both hosts are configured statically. What should you verify first?',
    promptAr:
        'على VLAN واحدة، يتبدّل إدخال ARP للعنوان 192.0.2.25 بين عنواني MAC لجهازين بإعداد ثابت. ما الفحص الأول؟',
    choices: [
      'Check for a duplicate IPv4 assignment',
      'Change the DNS server',
      'Move the default route to another router',
      'Extend the DHCP lease time',
    ],
    choicesAr: [
      'تحقق من تكرار تعيين عنوان IPv4',
      'غيّر خادم DNS',
      'انقل المسار الافتراضي إلى راوتر آخر',
      'أطِل مدة إيجار DHCP',
    ],
    firstDisplayedChoice: 2,
    answer: 0,
    explanation:
        'Two interfaces claiming the same IPv4 address explain the alternating ARP owner. Verify the assignments on both hosts.',
    explanationAr:
        'تبدّل مالك ARP قد ينتج عن استخدام واجهتين عنوان IPv4 نفسه. افحص تعيين العنوان على الجهازين.',
  ),
  StudyQuestion(
    id: 'ospf-priority-zero',
    topic: 'Routing',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 3.3.c',
    prompt:
        'An OSPFv2 router has interface priority 0 on a broadcast segment. What does that imply?',
    promptAr: 'لواجهة راوتر OSPFv2 أولوية 0 على شبكة بث مشتركة. ماذا يعني ذلك؟',
    choices: [
      'It is ineligible to become DR or BDR on that segment',
      'OSPF is disabled on the interface',
      'It always becomes BDR',
      'Its route metric is zero',
    ],
    choicesAr: [
      'لا يمكن انتخابها DR أو BDR على هذا المقطع',
      'بروتوكول OSPF معطّل على الواجهة',
      'تُنتخب دائماً BDR',
      'مقياس مسارها صفر',
    ],
    firstDisplayedChoice: 1,
    answer: 0,
    explanation:
        'Priority zero removes that interface from DR and BDR eligibility while still allowing OSPF to operate.',
    explanationAr:
        'تمنع الأولوية صفر انتخاب الواجهة DR أو BDR مع بقاء OSPF فعّالاً.',
  ),
  StudyQuestion(
    id: 'specific-host-route',
    topic: 'Routing',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 3.1',
    prompt:
        'An installed /24 route points to R2. An installed /32 for 203.0.113.7 points to R3. Where does the router send packets for 203.0.113.7?',
    promptAr:
        'يوجد مسار /24 عبر R2 ومسار /32 للعنوان 203.0.113.7 عبر R3. إلى أين تمرّر الحزم لهذا العنوان؟',
    choices: [
      'Toward R3',
      'Toward R2',
      'To both routers equally',
      'Toward the default gateway of the sender',
    ],
    choicesAr: [
      'نحو R3',
      'نحو R2',
      'إلى الراوترين بالتساوي',
      'نحو البوابة الافتراضية للمرسل',
    ],
    firstDisplayedChoice: 0,
    answer: 0,
    explanation:
        'The /32 is a host route and is the most specific installed match for that address.',
    explanationAr:
        'البادئة /32 مسار لجهاز واحد وهي أطول مطابقة مُثبَّتة لذلك العنوان.',
  ),
  StudyQuestion(
    id: 'dai-binding',
    topic: 'IP Services',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 4.7.b',
    prompt:
        'For a DHCP client on an untrusted switch port, which local data normally lets Dynamic ARP Inspection validate its ARP messages?',
    promptAr:
        'لجهاز DHCP على منفذ غير موثوق، ما البيانات المحلية التي تستخدمها ميزة Dynamic ARP Inspection عادةً للتحقق من رسائل ARP؟',
    choices: [
      'DHCP snooping bindings',
      'The switch’s DNS cache',
      'The list of OSPF neighbors',
      'The NTP peers',
    ],
    choicesAr: [
      'جدول ارتباطات DHCP snooping',
      'ذاكرة DNS المخبأة في السويتش',
      'قائمة جيران OSPF',
      'نظراء NTP',
    ],
    firstDisplayedChoice: 3,
    answer: 0,
    explanation:
        'The binding table associates the leased IP with client MAC, VLAN and port. DAI can use it to check claims.',
    explanationAr:
        'يربط الجدول عنوان IP المستأجَر بعنوان MAC وVLAN والمنفذ، ويمكن لـ DAI استعماله للتحقق.',
  ),
  StudyQuestion(
    id: 'lldp-vendor',
    topic: 'Operations',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 2.3',
    prompt:
        'You need to confirm the adjacent port on a standards-based switch from another vendor. Which protocol is appropriate?',
    promptAr:
        'تحتاج إلى التحقق من المنفذ المجاور على سويتش قياسي من شركة أخرى. أي بروتوكول مناسب؟',
    choices: ['LLDP', 'NTP', 'VTP', 'OSPF'],
    choicesAr: ['LLDP', 'NTP', 'VTP', 'OSPF'],
    firstDisplayedChoice: 2,
    answer: 0,
    explanation:
        'LLDP advertises link-neighbor information in a vendor-neutral format.',
    explanationAr:
        'يعلن LLDP معلومات الجيران على الرابط بصيغة معيارية مستقلة عن الشركة المصنّعة.',
  ),
  StudyQuestion(
    id: 'dhcp-giaddr',
    topic: 'IP Services',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 1.7',
    prompt:
        'A relay forwards a DHCP request from VLAN 40 to a centralized server. How can the server normally select the client’s subnet pool?',
    promptAr:
        'يمرّر وكيل ترحيل طلب DHCP من VLAN 40 إلى خادم مركزي. كيف يختار الخادم عادةً نطاق شبكة العميل؟',
    choices: [
      'By the relay address in giaddr',
      'By the client’s existing default route',
      'By the Ethernet source of the final hop',
      'By the server’s DNS suffix',
    ],
    choicesAr: [
      'من عنوان وكيل الترحيل في giaddr',
      'من المسار الافتراضي الحالي للعميل',
      'من مصدر Ethernet في القفزة الأخيرة',
      'من لاحقة DNS للخادم',
    ],
    firstDisplayedChoice: 1,
    answer: 0,
    explanation:
        'The relay supplies gateway IP address information for the client-facing network. The server uses it to select the pool in the usual relayed workflow.',
    explanationAr:
        'يضع وكيل الترحيل عنواناً يدل على شبكة العميل. يستعمله الخادم عادةً لاختيار نطاق العناوين المناسب.',
  ),
  StudyQuestion(
    id: 'acl-first-match',
    topic: 'IP Services',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 4.6',
    prompt:
        'An ACL starts with permit ip any any, then lists a deny for the guest subnet. Why does guest traffic still pass?',
    promptAr:
        'تبدأ قائمة ACL بقاعدة permit ip any any ثم منع لشبكة الضيوف. لماذا لا تزال حركة الضيوف تمرّ؟',
    choices: [
      'The first matching permit ends the lookup',
      'Deny entries are always evaluated first',
      'The ACL is sorted by subnet length',
      'A VLAN cannot be matched by an IP ACL',
    ],
    choicesAr: [
      'تنهي قاعدة السماح الأولى المطابقة عملية الفحص',
      'تُفحص قواعد المنع دائماً أولاً',
      'تُرتّب القائمة حسب طول البادئة',
      'لا يمكن لقائمة IP ACL مطابقة شبكة VLAN',
    ],
    firstDisplayedChoice: 0,
    answer: 0,
    explanation:
        'IP ACL entries are evaluated in order. The broad permit matches before the deny is reached.',
    explanationAr:
        'تُفحص قواعد IP ACL بالترتيب. تطابق قاعدة السماح العامة الحزمة قبل الوصول إلى المنع.',
  ),
  StudyQuestion(
    id: 'dns-alias-case',
    topic: 'IP Services',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 4.4',
    prompt:
        'app.lab.example should resolve as an alias of web.lab.example. Which DNS record expresses that relationship?',
    promptAr:
        'يجب أن يكون app.lab.example اسماً مستعاراً لـ web.lab.example. ما سجل DNS المناسب؟',
    choices: ['CNAME', 'MX', 'PTR', 'NS'],
    choicesAr: ['CNAME', 'MX', 'PTR', 'NS'],
    firstDisplayedChoice: 3,
    answer: 0,
    explanation: 'CNAME names the canonical DNS name for an alias.',
    explanationAr: 'يحدّد CNAME اسم DNS الأساسي الذي يشير إليه الاسم المستعار.',
  ),
  StudyQuestion(
    id: 'snmp-counters',
    topic: 'Operations',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 5.4',
    prompt:
        'A monitoring system needs to poll interface octet counters every five minutes. Which protocol is designed for this use?',
    promptAr:
        'يحتاج نظام مراقبة إلى قراءة عدادات وحدات البايت على الواجهات كل خمس دقائق. ما البروتوكول المناسب؟',
    choices: ['SNMP', 'DHCP', 'STP', 'ARP'],
    choicesAr: ['SNMP', 'DHCP', 'STP', 'ARP'],
    firstDisplayedChoice: 2,
    answer: 0,
    explanation:
        'An SNMP management system can poll monitored objects such as interface counters.',
    explanationAr:
        'يمكن لنظام إدارة SNMP قراءة الكائنات المراقبة مثل عدادات الواجهات دورياً.',
  ),
  StudyQuestion(
    id: 'read-only-automation',
    topic: 'Operations',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 5.5',
    prompt:
        'You need a repeatable inventory from 20 switches before a change. What should the first automation run do?',
    promptAr:
        'تحتاج إلى جرد قابل للتكرار من 20 سويتش قبل تعديلها. ماذا يجب أن تفعل أول عملية آلية؟',
    choices: [
      'Collect read-only show output and record results per device',
      'Apply the change immediately to every switch',
      'Reuse the first switch’s output for all devices',
      'Delete configuration backups to avoid older data',
    ],
    choicesAr: [
      'اجمع مخرجات show للقراءة فقط وسجّل نتيجة كل جهاز',
      'طبّق التغيير فوراً على كل السويتشات',
      'استعمل مخرجات السويتش الأول لجميع الأجهزة',
      'احذف نسخ الإعداد تجنباً للبيانات القديمة',
    ],
    firstDisplayedChoice: 1,
    answer: 0,
    explanation:
        'Read-only collection preserves the baseline and surfaces per-device differences before a configuration change.',
    explanationAr:
        'يجمع الفحص للقراءة فقط الحالة المرجعية ويكشف اختلافات الأجهزة قبل تعديل الإعداد.',
  ),
  StudyQuestion(
    id: 'duplex-evidence',
    topic: 'Switching',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 1.1',
    prompt:
        'An Ethernet link shows late collisions on one end and FCS errors on the other. One end is forced half duplex. What should you check next?',
    promptAr:
        'يظهر رابط Ethernet تصادمات متأخرة عند طرف وأخطاء FCS عند الآخر. أحد الطرفين مضبوط يدوياً على half duplex. ما الفحص التالي؟',
    choices: [
      'Compare negotiated speed and duplex at both ends',
      'Change the native VLAN',
      'Change the IP mask',
      'Disable SNMP polling',
    ],
    choicesAr: [
      'قارن السرعة والازدواجية عند الطرفين',
      'غيّر VLAN الأصلية',
      'غيّر قناع IP',
      'أوقف قراءة SNMP',
    ],
    firstDisplayedChoice: 0,
    answer: 0,
    explanation:
        'These observations make a speed or duplex mismatch worth checking before changing unrelated settings.',
    explanationAr:
        'تجعل هذه الأعراض عدم تطابق السرعة أو الازدواجية احتمالاً يستحق الفحص قبل تعديل إعدادات أخرى.',
  ),
  StudyQuestion(
    id: 'fiber-link-budget',
    topic: 'Switching',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 1.1',
    prompt:
        'An optical link stays down after devices are moved farther apart. What should you compare against the installed optics?',
    promptAr:
        'بقي الرابط الضوئي متوقفاً بعد زيادة المسافة بين الأجهزة. ما الذي تقارنه بمواصفات الوحدات الضوئية؟',
    choices: [
      'Fiber type, distance and receive power',
      'DHCP lease time',
      'VLAN names',
      'OSPF router IDs',
    ],
    choicesAr: [
      'نوع الليف والمسافة وقدرة الإشارة المستقبَلة',
      'مدة إيجار DHCP',
      'أسماء VLAN',
      'معرّفات راوتر OSPF',
    ],
    firstDisplayedChoice: 3,
    answer: 0,
    explanation:
        'The installed optics and fiber must fit the link budget and supported distance. Receive power provides evidence about that path.',
    explanationAr:
        'يجب أن تلائم الوحدات والليف ميزانية الإشارة والمسافة المدعومة. توفّر قدرة الاستقبال دليلاً عن الرابط.',
  ),
  StudyQuestion(
    id: 'ipv6-next-hop-linklocal',
    topic: 'Routing',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 3.2',
    prompt:
        'A static IPv6 route uses fe80::2 as its next hop. What else identifies which link to use?',
    promptAr:
        'يستخدم مسار IPv6 ثابت العنوان fe80::2 كقفزة تالية. ما المعلومة الأخرى التي تحدّد الرابط؟',
    choices: [
      'The outgoing interface',
      'A DNS domain',
      'The DHCPv4 pool name',
      'The MAC table aging time',
    ],
    choicesAr: [
      'واجهة الخروج',
      'نطاق DNS',
      'اسم نطاق DHCPv4',
      'مدة تقادم جدول MAC',
    ],
    firstDisplayedChoice: 2,
    answer: 0,
    explanation:
        'A link-local address has link scope and can be reused on separate links. The outgoing interface gives it the needed scope.',
    explanationAr:
        'نطاق عنوان link-local محصور في الرابط ويمكن تكراره على روابط منفصلة. تحدد واجهة الخروج نطاقه المطلوب.',
  ),
  StudyQuestion(
    id: 'floating-backup',
    topic: 'Routing',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 3.2.d',
    prompt:
        'OSPF installs a route for 192.0.2.0/24 with distance 110. What static route distance makes a backup for the exact same prefix?',
    promptAr:
        'ثبّت OSPF مسار 192.0.2.0/24 بمسافة 110. ما المسافة التي تجعل المسار الثابت لنفس البادئة مساراً احتياطياً؟',
    choices: ['200', '1', '90', '100'],
    choicesAr: ['200', '1', '90', '100'],
    firstDisplayedChoice: 1,
    answer: 0,
    explanation:
        'The backup has a higher administrative distance than the OSPF route and becomes usable if the preferred route disappears.',
    explanationAr:
        'المسار الاحتياطي له مسافة إدارية أعلى من OSPF ويصبح متاحاً عند اختفاء المسار المفضّل.',
  ),
  StudyQuestion(
    id: 'hsrp-virtual-address',
    topic: 'Routing',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 3.4',
    prompt:
        'Hosts must keep the same gateway address when the active HSRP router fails. Which address should the hosts use?',
    promptAr:
        'يجب أن تحتفظ الأجهزة بعنوان البوابة نفسه عند تعطل راوتر HSRP النشط. ما العنوان الواجب استعماله؟',
    choices: [
      'The HSRP virtual IP',
      'The active router’s physical interface IP',
      'The standby router’s management IP',
      'The subnet broadcast address',
    ],
    choicesAr: [
      'عنوان HSRP الافتراضي',
      'عنوان الواجهة الفيزيائية للراوتر النشط',
      'عنوان إدارة الراوتر الاحتياطي',
      'عنوان بث الشبكة الفرعية',
    ],
    firstDisplayedChoice: 0,
    answer: 0,
    explanation:
        'The active HSRP member serves the shared virtual gateway, which can move to its peer.',
    explanationAr:
        'يخدم عضو HSRP النشط عنوان البوابة الافتراضي المشترك، ويمكن أن ينتقل الدور إلى نظيره.',
  ),
  StudyQuestion(
    id: 'wifi-channel-overlap',
    topic: 'Operations',
    level: StudyPack.ccna,
    objective: 'CCNA 200-301 v2.0 · 1.5.a',
    prompt:
        'Two adjacent 2.4 GHz access points use 20 MHz channels 1 and 3. What adjustment reduces spectral overlap?',
    promptAr:
        'تعمل نقطتا وصول متجاورتان على 2.4 GHz بعرض 20 MHz وعلى القناتين 1 و3. ما التعديل الذي يقلّل تداخل التردد؟',
    choices: [
      'Use separated channels such as 1 and 6',
      'Give both APs the same management IP',
      'Increase both channel widths',
      'Move both APs to channel 3',
    ],
    choicesAr: [
      'استعمل قناتين متباعدتين مثل 1 و6',
      'أعطِ النقطتين عنوان إدارة IP واحداً',
      'زِد عرض القناة لكلتيهما',
      'انقل النقطتين إلى القناة 3',
    ],
    firstDisplayedChoice: 3,
    answer: 0,
    explanation:
        'Channels 1 and 3 overlap at 20 MHz. Using suitably separated channels reduces that overlap.',
    explanationAr:
        'تتداخل القناتان 1 و3 عند عرض 20 MHz. يقلّل التباعد المناسب بين القنوات هذا التداخل.',
  ),
  StudyQuestion(
    id: 'encor-ospf-abr',
    topology: ['Area 0', 'R1', 'Area 10'],
    topic: 'Routing',
    level: StudyPack.ccnpPilot,
    objective: 'CCNP ENCOR 350-401 v1.2 · 3.2.b',
    prompt:
        'R1 has operational OSPF interfaces in areas 0 and 10 and connects area 10 to the backbone. What role does it perform?',
    promptAr:
        'لدى R1 واجهات OSPF عاملة في المنطقتين 0 و10 ويربط 10 بالعمود الفقري. ما دوره؟',
    choices: [
      'Area border router (ABR)',
      'Designated router (DR) by definition',
      'Autonomous system boundary router (ASBR) by definition',
      'OSPF route reflector',
    ],
    choicesAr: [
      'راوتر حدود المناطق (ABR)',
      'راوتر DR بالضرورة',
      'راوتر ASBR بالضرورة',
      'عاكس مسارات OSPF',
    ],
    firstDisplayedChoice: 2,
    answer: 0,
    explanation:
        'An ABR connects OSPF areas and runs the area boundary function. DR election is per network segment.',
    explanationAr:
        'يربط ABR مناطق OSPF وينفّذ وظيفة حدود المناطق، بينما يكون انتخاب DR على مستوى مقطع الشبكة.',
  ),
  StudyQuestion(
    id: 'encor-ospf-summ',
    topic: 'Routing',
    level: StudyPack.ccnpPilot,
    objective: 'CCNP ENCOR 350-401 v1.2 · 3.2.b',
    prompt:
        'Where should you configure an inter-area summary for contiguous subnets of area 10 that are announced toward area 0?',
    promptAr:
        'أين تضبط تلخيصاً بين المناطق لشبكات فرعية متجاورة ضمن المنطقة 10 تُعلن نحو المنطقة 0؟',
    choices: [
      'On the ABR using an area 10 range',
      'On every end host in area 10',
      'On a random internal router in area 0',
      'On the Ethernet DR only',
    ],
    choicesAr: [
      'على ABR باستعمال نطاق area 10 range',
      'على جميع الأجهزة في المنطقة 10',
      'على راوتر داخلي عشوائي في المنطقة 0',
      'على راوتر DR للرابط فقط',
    ],
    firstDisplayedChoice: 1,
    answer: 0,
    explanation:
        'Inter-area summarization occurs at the boundary. On Cisco IOS an area range on the ABR summarizes that area’s component routes.',
    explanationAr:
        'يحدث التلخيص بين المناطق عند الحدود. في Cisco IOS يُستخدم area range على ABR لتلخيص مسارات المنطقة.',
  ),
  StudyQuestion(
    id: 'encor-rstp-path',
    topic: 'Switching',
    level: StudyPack.ccnpPilot,
    objective: 'CCNP ENCOR 350-401 v1.2 · 3.1.c',
    prompt:
        'A non-root RSTP switch has an alternate port toward the root. When its root port fails, what is the alternate port’s purpose?',
    promptAr:
        'لدى سويتش RSTP غير جذري منفذ Alternate نحو الجذر. ما وظيفة هذا المنفذ عند تعطّل منفذ Root؟',
    choices: [
      'Provide a replacement path toward the root',
      'Advertise a higher bridge priority',
      'Block all traffic in the VLAN permanently',
      'Act as an IP default gateway',
    ],
    choicesAr: [
      'توفير مسار بديل نحو الجذر',
      'إعلان أولوية جسر أعلى',
      'منع جميع حركة VLAN بصورة دائمة',
      'العمل كبوابة IP افتراضية',
    ],
    firstDisplayedChoice: 0,
    answer: 0,
    explanation:
        'An alternate port offers another route toward the root and can take over during RSTP reconvergence.',
    explanationAr:
        'يوفّر منفذ Alternate طريقاً آخر نحو الجذر ويمكنه تولّي الدور عند إعادة استقرار RSTP.',
  ),
];
