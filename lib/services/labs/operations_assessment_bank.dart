// Original practice items written for NetBuilder. The sources explain the
// underlying concepts; these are not vendor exam questions.
const List<Map<String, Object>> operationsAssessmentBank = [
  {
    'id': 'o-trunk-campus-allowlist',
    'domain': 'switching',
    'contextEn':
        'North-Access Gi1/0/48 connects only to Library-Dist Gi1/0/4. Both ports are operational 802.1Q trunks. The spanning-tree check shows no inconsistency. The active VLAN database on both switches contains VLANs 18, 47 and 99. The trunk allows 18,47,99 on North-Access and 18,99 on Library-Dist. Users in VLANs 18 and 99 are working; the approved change is to extend VLAN 47 across just this uplink.',
    'contextAr':
        'يتصل المنفذ Gi1/0/48 على North-Access بالمنفذ Gi1/0/4 على Library-Dist فقط. يعمل المنفذان بوضع الوصلة الجذعية 802.1Q، ولا يظهر فحص STP أي حالة عدم اتساق. قاعدة بيانات VLAN النشطة على كلا المحوّلين تتضمن الشبكات 18 و47 و99. تسمح الوصلة بالشبكات 18 و47 و99 على North-Access، وبالشبكتين 18 و99 على Library-Dist. تعمل الشبكتان 18 و99، والتغيير المعتمد هو تمديد VLAN 47 عبر هذه الوصلة وحدها.',
    'stemEn':
        'Which change corrects the demonstrated omission without interrupting the other VLANs or expanding the approved scope?',
    'stemAr':
        'أي تغيير يعالج النقص الذي أظهره الفحص دون تعطيل الشبكات الأخرى أو تجاوز نطاق التغيير المعتمد؟',
    'optionsEn': [
      'Replace the Library-Dist allowed list with VLAN 47, then verify that the trunk is still up.',
      'Add VLAN 47 to the North-Access allowed list again, then verify the VLAN database on Library-Dist.',
      'Add VLAN 47 to the existing Library-Dist allowed list and verify that 18, 47 and 99 are forwarding.',
      'Change the Library-Dist native VLAN to 47 and leave the current allowed list in place.',
    ],
    'optionsAr': [
      'استبدل قائمة VLAN المسموح بها على Library-Dist لتحتوي على 47 فقط، ثم تحقّق من أن الوصلة ما زالت نشطة.',
      'أضف VLAN 47 مجدداً إلى قائمة السماح على North-Access، ثم تحقّق من قاعدة بيانات VLAN على Library-Dist.',
      'أضف VLAN 47 إلى قائمة السماح الحالية على Library-Dist وتحقّق من أن الشبكات 18 و47 و99 في حالة تمرير.',
      'غيّر الشبكة الأصلية في الوصلة (native VLAN) على Library-Dist إلى 47 واترك قائمة السماح الحالية.',
    ],
    'correct': 2,
    'explanationEn':
        'Creating a VLAN does not add it to a trunk allowed list. The omission is on Library-Dist; a scoped add preserves VLANs 18 and 99. Changing the native VLAN would not repair the allow-list omission.',
    'explanationAr':
        'إنشاء VLAN لا يضيفها إلى قائمة السماح على الوصلة الجذعية. الشبكة الناقصة في قائمة Library-Dist، وإضافتها وحدها تبقي الشبكتين 18 و99. تغيير الـ native VLAN لا يصلح قائمة السماح.',
    'sourceUrl':
        'https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst9300/software/release/17-12/configuration_guide/vlan/b_1712_vlan_9300_cg/configuring_vlan_trunks.html',
  },
  {
    'id': 'o-rapid-pvst-backup',
    'domain': 'switching',
    'contextEn':
        'In a campus lab, an access switch has two independent, up/up trunk paths toward an unchanged Rapid PVST+ root. Both links are allowed, active and unpruned for VLAN 64; link speeds match. For VLAN 64 the access switch reports Gi1/0/49 Root FWD and Gi1/0/50 Altn BLK. The two paths would form a loop if both forwarded.',
    'contextAr':
        'في مختبر شبكة جامعية، يملك محوّل الوصول مسارين مستقلّين ونشطين نحو الجسر الجذري نفسه في Rapid PVST+. ‏VLAN 64 مسموح بها ونشطة وغير مستبعدة بالتقليم على الوصلتين، وسرعتاهما متطابقتان. يعرض محوّل الوصول لـ VLAN 64 أن Gi1/0/49 في حالة Root FWD وأن Gi1/0/50 في حالة Altn BLK. ولو مرّرت الوصلتان الإطارات لأصبح هناك حلقة.',
    'stemEn':
        'What result after an approved lab-only disconnect of Gi1/0/49 demonstrates that VLAN 64 has redundant connectivity?',
    'stemAr':
        'ما النتيجة التي تبرهن على وجود مسار احتياطي لـ VLAN 64 بعد فصل Gi1/0/49 ضمن الاختبار المصرّح به في المختبر فقط؟',
    'optionsEn': [
      'Gi1/0/50 becomes the Root forwarding port for VLAN 64, and a VLAN 64 client reaches its gateway again.',
      'Gi1/0/50 remains Alternate blocking for VLAN 64, while its physical line protocol stays up.',
      'Gi1/0/50 forwards for VLAN 65, while the VLAN 64 gateway still cannot be reached.',
      'The root still identifies itself as root for VLAN 64, while no forwarding uplink appears at the access switch.',
    ],
    'optionsAr': [
      'يصبح Gi1/0/50 المنفذ الجذري في حالة تمرير لـ VLAN 64، ويستعيد عميل ضمنها الوصول إلى بوابته.',
      'يبقى Gi1/0/50 منفذاً احتياطياً في حالة حجب لـ VLAN 64، مع بقاء الوصلة الفيزيائية نشطة.',
      'يمرّر Gi1/0/50 إطارات VLAN 65، بينما تظل بوابة VLAN 64 غير قابلة للوصول.',
      'يظل الجسر الجذري يعرّف نفسه بوصفه جذر VLAN 64، دون ظهور وصلة صاعدة في حالة تمرير على محوّل الوصول.',
    ],
    'correct': 0,
    'explanationEn':
        'With Rapid PVST+ the alternate is selected for a specific VLAN. A physical link light or forwarding in another VLAN does not prove failover for VLAN 64; the changed port role and client traffic together do.',
    'explanationAr':
        'يُنتخَب المنفذ الاحتياطي في Rapid PVST+ لكل VLAN على حدة. ضوء الوصلة أو التمرير لشبكة أخرى لا يثبت عمل المسار الاحتياطي لـ VLAN 64؛ اجتماع دور المنفذ الجديد ونجاح اتصال العميل يثبت ذلك.',
    'sourceUrl':
        'https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst9300/software/release/17-12/configuration_guide/lyr2/b_1712_lyr2_9300_cg/configuring_optional_spanning_tree_features.html',
  },
  {
    'id': 'o-lacp-initiation',
    'domain': 'switching',
    'contextEn':
        'Two direct member links were installed for a new lab port channel. Both physical interfaces come up on both switches. Speed, duplex, Layer 2 trunk mode, native VLAN, and allowed VLANs agree on all four ends. The interface configurations show LACP passive on all member ports; neither switch has learned an LACP partner. The design requires LACP, not forced aggregation.',
    'contextAr':
        'رُكّبت وصلتان مباشرتان لتجميعهما في قناة منافذ جديدة ضمن المختبر. الواجهات الفيزيائية نشطة على كلا المحوّلين. تتطابق السرعة ووضع الازدواج ونمط الوصلة الجذعية للطبقة الثانية والـ native VLAN وقائمة السماح على الأطراف الأربعة. تُظهر إعدادات الواجهات أن جميع المنافذ الأعضاء في وضع LACP passive، ولم يتعرّف أي من المحوّلين على شريك LACP. يتطلب التصميم LACP لا التجميع الإجباري.',
    'stemEn':
        'Which is the smallest change that meets the design and provides evidence of a working bundle?',
    'stemAr': 'ما أقل تغيير يطابق التصميم ويتيح التحقّق من عمل الحزمة؟',
    'optionsEn': [
      'Keep both switches passive and verify that their numerical channel-group IDs are identical.',
      'Keep both switches passive, change their LACP timers to fast, and record the link speeds again.',
      'Switch both ends of both links to static aggregation and verify the port channel is up.',
      'Set both member interfaces on one switch to LACP active, keep the peer passive, and verify both members are bundled.',
    ],
    'optionsAr': [
      'أبقِ كلا المحوّلين في وضع passive وتحقّق من تطابق رقم مجموعة القناة بينهما.',
      'أبقِ كلا المحوّلين في وضع passive واضبط مؤقّتات LACP إلى fast، ثم سجّل سرعات الوصلات مرة أخرى.',
      'اضبط طرفي الوصلتين على التجميع الثابت وتحقّق من أن قناة المنافذ نشطة.',
      'اضبط الواجهتين العضوين على محوّل واحد إلى LACP active، واترك المحوّل المقابل في وضع passive، ثم تحقّق من انضمام الوصلتين إلى الحزمة.',
    ],
    'correct': 3,
    'explanationEn':
        'Passive interfaces answer negotiations but do not initiate them. An active end can initiate without changing the peer or abandoning LACP. Link up alone does not prove that both members joined the bundle.',
    'explanationAr':
        'ترد الواجهات في وضع passive على التفاوض لكنها لا تبدأه. يستطيع الطرف active بدء التفاوض دون تعديل الطرف المقابل أو الاستغناء عن LACP. بقاء الوصلة نشطة لا يثبت انضمام المنفذين إلى الحزمة.',
    'sourceUrl':
        'https://www.cisco.com/c/en/us/support/docs/switches/catalyst-9300-series-switches/220367-troubleshoot-etherchannels-on-catalyst-9.html',
  },
  {
    'id': 'o-native-vlan-mismatch',
    'domain': 'switching',
    'contextEn':
        'An isolated training trunk connects West to East. Both ends allow VLANs 15, 25 and 90, and neither end is configured to tag native VLAN traffic. New tagged traffic in VLAN 15 travels normally. The approved plan uses VLAN 90 for untagged frames on this trunk. Current status shows native VLAN 90 on West and 25 on East.',
    'contextAr':
        'تربط وصلة جذعية معزولة للتدريب بين West وEast. يسمح الطرفان بالشبكات 15 و25 و90، ولم يُضبط أي منهما لوسم إطارات الـ native VLAN. تمرّ الإطارات الموسومة الجديدة في VLAN 15 بصورة طبيعية. يخصّص المخطط المعتمد VLAN 90 للإطارات غير الموسومة على هذه الوصلة. تُظهر الحالة الحالية أن الشبكة الأصلية هي 90 على West و25 على East.',
    'stemEn': 'Which finding and correction follow from the evidence?',
    'stemAr': 'ما النتيجة والإجراء التصحيحي اللذان يتفقان مع هذه الأدلة؟',
    'optionsEn': [
      'A VLAN 90 frame must be tagged on West. Remove VLAN 25 from the East allowed list.',
      'If an untagged VLAN 90 frame from West reaches East\'s ingress classifier, East assigns it to VLAN 25; set East\'s native VLAN to 90.',
      'Since tagged VLAN 15 works, both ends are treating untagged frames as VLAN 90; review IP routing first.',
      'An untagged frame West sends for VLAN 90 is always discarded by East; recreate VLAN 90 in the East VLAN database.',
    ],
    'optionsAr': [
      'يجب أن يغادر إطار VLAN 90 من West موسوماً. احذف VLAN 25 من قائمة السماح على East.',
      'إذا وصل إطار VLAN 90 غير الموسوم من West إلى مرحلة التصنيف عند دخول East، يصنّفه East ضمن VLAN 25؛ اضبط الشبكة الأصلية على East إلى 90.',
      'بما أن VLAN 15 الموسومة تعمل، يصنّف الطرفان الإطارات غير الموسومة ضمن VLAN 90؛ راجع توجيه IP أولاً.',
      'يسقط East دائماً الإطار غير الموسوم المرسل من West لشبكة VLAN 90؛ أعد إنشاء VLAN 90 في قاعدة بيانات East.',
    ],
    'correct': 1,
    'explanationEn':
        'On this untagged-native trunk, a receiving port classifies untagged input using its local native VLAN. Match the configured native VLAN to the approved value on both ends; the functioning tagged VLAN does not certify their agreement.',
    'explanationAr':
        'في هذه الوصلة، يصنّف منفذ الاستقبال الإطار غير الموسوم وفق الشبكة الأصلية المضبوطة عنده. طابِق إعداد الطرفين مع القيمة المعتمدة؛ نجاح شبكة موسومة لا يثبت تطابق إعداد الشبكة الأصلية.',
    'sourceUrl':
        'https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst9300/software/release/17-12/configuration_guide/vlan/b_1712_vlan_9300_cg/configuring_vlan_trunks.html',
  },
  {
    'id': 'o-snooping-drop-evidence',
    'domain': 'operations',
    'contextEn':
        'Campus lab clients lost new leases after a switch was replaced. The approved DHCP server is directly connected to Gi1/0/24 in the affected VLAN; the patch schedule and server identity were verified. A paired capture shows the server receiving the client Discover and sending an Offer. The switch records that same legitimate Offer dropped on Gi1/0/24 as an untrusted server message. Client-edge ports must stay untrusted.',
    'contextAr':
        'توقّف عملاء المختبر عن الحصول على عقود DHCP جديدة بعد استبدال محوّل. يتصل خادم DHCP المعتمد مباشرة بالمنفذ Gi1/0/24 ضمن VLAN المتأثّرة، وقد جرى التحقّق من سجل التوصيلات وهوية الخادم. يُظهر التقاط متزامن أن الخادم استلم Discover وأرسل Offer. يسجّل المحوّل إسقاط رسالة Offer الشرعية نفسها على Gi1/0/24 بوصفها رسالة خادم وردت من منفذ غير موثوق. يجب إبقاء منافذ العملاء غير موثوقة.',
    'stemEn':
        'Which recovery preserves the security intent and tests the whole exchange?',
    'stemAr':
        'أي إجراء يستعيد الخدمة مع الحفاظ على سياسة الحماية والتحقّق من اكتمال تبادل DHCP؟',
    'optionsEn': [
      'Increase the DHCP lease time and verify the server still transmits an Offer.',
      'Move the client-facing ports to a different VLAN and renew any existing leases.',
      'Restore trust only on the verified server-facing Gi1/0/24 and confirm that a new client gets a lease and a binding appears.',
      'Add a DHCP relay on the switch uplink and keep the verified server-facing port untrusted.',
    ],
    'optionsAr': [
      'زِد مدة عقد DHCP وتحقّق من استمرار الخادم في إرسال Offer.',
      'انقل منافذ العملاء إلى VLAN مختلفة وجدّد عقودهم الحالية.',
      'أعِد ضبط الثقة على Gi1/0/24 المتصل بالخادم المتحقَّق منه وحده، وتأكّد من حصول عميل جديد على عقد وظهور قيد ربط له.',
      'أضف وكيل ترحيل DHCP عند الوصلة الصاعدة واترك منفذ الخادم المتحقَّق منه غير موثوق.',
    ],
    'correct': 2,
    'explanationEn':
        'The Offer proves the server responded; the drop reason identifies a trust-boundary mismatch. A verified server-facing interface may be trusted while client-facing ports remain untrusted. A completed lease plus its binding is stronger evidence than seeing an Offer leave the server.',
    'explanationAr':
        'إرسال Offer يثبت استجابة الخادم، وسبب الإسقاط يحدّد خللاً في إعداد حدّ الثقة. يمكن الوثوق بمنفذ الخادم بعد التحقّق منه مع إبقاء منافذ العملاء غير موثوقة. اكتمال العقد وظهور قيد ربطه دليل أقوى من مجرد خروج Offer من الخادم.',
    'sourceUrl':
        'https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst9300/software/release/17-12/configuration_guide/ip/b_1712_ip_9300_cg.pdf#page=51',
  },
  {
    'id': 'o-bpdu-guard-followthrough',
    'domain': 'operations',
    'contextEn':
        'Room 14\'s approved setup is one workstation directly on Gi1/0/14, a PortFast edge port with BPDU Guard. After furniture was moved, the port became err-disabled. The switch log reports a BPDU on that exact interface just before it was disabled. The other room ports and the uplink stayed up.',
    'contextAr':
        'الإعداد المعتمد للغرفة 14 هو محطة عمل واحدة موصولة مباشرة إلى Gi1/0/14، وهو منفذ حافة يستخدم PortFast وBPDU Guard. بعد نقل الأثاث دخل المنفذ حالة err-disabled. يسجّل المحوّل استلام BPDU على الواجهة نفسها مباشرة قبل تعطيلها. ظلّت منافذ الغرف الأخرى والوصلة الصاعدة نشطة.',
    'stemEn': 'What is the safest next step before returning service?',
    'stemAr': 'ما الخطوة التالية الأكثر أماناً قبل إعادة الخدمة؟',
    'optionsEn': [
      'Move the affected workstation to a spare port and restore Gi1/0/14 before checking the original patch.',
      'Trace the patch to identify the BPDU source; restore the approved connection, then recover Gi1/0/14 and confirm it stays up with the guard enabled.',
      'Enable timed err-disable recovery first and treat the next successful link-up as proof that the cabling is correct.',
      'Move Gi1/0/14 to an unused access VLAN and treat any new BPDU as unrelated to the outage.',
    ],
    'optionsAr': [
      'انقل محطة العمل إلى منفذ احتياطي وأعِد تشغيل Gi1/0/14 قبل فحص التوصيلة الأصلية.',
      'تتبّع التوصيلة لتحديد مصدر BPDU؛ أعِد التوصيل المعتمد، ثم استعد تشغيل Gi1/0/14 وتأكّد من بقائه نشطاً مع استمرار الحماية.',
      'فعّل الاستعادة التلقائية بعد مهلة أولاً، واعتبر عودة الوصلة التالية دليلاً على صحة التوصيلات.',
      'انقل Gi1/0/14 إلى VLAN وصول غير مستخدمة واعتبر أي BPDU جديدة غير مرتبطة بالعطل.',
    ],
    'correct': 1,
    'explanationEn':
        'BPDU Guard disables a protected edge port on receipt of a BPDU. Identify and correct the topology change before recovery. A successful link-up or changed access VLAN does not establish that the unintended BPDU source is gone.',
    'explanationAr':
        'تعطّل حماية BPDU Guard منفذ الحافة المحمي عند تلقّيه BPDU. حدّد التغيير في التوصيل وصحّحه قبل إعادة تفعيل المنفذ. عودة الوصلة أو تغيير VLAN الوصول لا يثبت زوال مصدر BPDU غير المقصود.',
    'sourceUrl':
        'https://www.cisco.com/c/en/us/td/docs/switches/lan/catalyst9300/software/release/17-12/configuration_guide/lyr2/b_1712_lyr2_9300_cg/configuring_optional_spanning_tree_features.html',
  },
  {
    'id': 'o-client-dns-server-choice',
    'domain': 'services',
    'contextEn':
        'A Windows lab laptop is using Ethernet only. It reaches its default gateway, the internal web server by IP, and both candidate DNS servers by IP. ipconfig /all lists only 192.0.2.53 for DNS. Explicit nslookup queries for inventory.lab.example. return NXDOMAIN from 192.0.2.53 and the correct A record from 192.0.2.54. The Ethernet DHCP scope is intended to supply 192.0.2.54.',
    'contextAr':
        'يستخدم حاسوب محمول بنظام Windows في المختبر اتصال Ethernet فقط. يمكنه الوصول إلى بوابته الافتراضية وخادم الويب الداخلي وخادمي DNS بعنوان IP. يسرد ipconfig /all العنوان 192.0.2.53 وحده لخدمة DNS. يعيد استعلام nslookup الصريح عن inventory.lab.example. النتيجة NXDOMAIN من 192.0.2.53، ويعيد سجل A الصحيح من 192.0.2.54. وفق التصميم، يُفترض أن يوزّع نطاق DHCP الخاص بشبكة Ethernet العنوان 192.0.2.54.',
    'stemEn':
        'Which next step fixes the discrepancy at its source rather than masking it on one application?',
    'stemAr':
        'ما الخطوة التالية التي تعالج سبب التباين بدلاً من إخفائه في تطبيق واحد؟',
    'optionsEn': [
      'Flush the client\'s DNS cache and retain 192.0.2.53 as the only resolver.',
      'Adjust the client\'s default gateway to move name lookups toward 192.0.2.54.',
      'Add a per-client hosts-file mapping for the web server and leave its resolver settings unchanged.',
      'Check the Ethernet lease and any adapter override, restore the approved resolver assignment, and retest name resolution with the default resolver.',
    ],
    'optionsAr': [
      'امسح ذاكرة DNS المؤقتة على العميل وأبقِ 192.0.2.53 محلّل الأسماء الوحيد.',
      'عدّل البوابة الافتراضية للعميل لتوجيه استعلامات الأسماء نحو 192.0.2.54.',
      'أضف تعييناً لاسم خادم الويب في ملف hosts على العميل وأبقِ إعدادات محلّل الأسماء كما هي.',
      'افحص عقد Ethernet وأي تجاوز يدوي في إعدادات المحوّل، وأعد تعيين محلّل الأسماء المعتمد، ثم أعد اختبار تحليل الاسم بالمحلّل الافتراضي.',
    ],
    'correct': 3,
    'explanationEn':
        'NXDOMAIN is a DNS reply, not a gateway failure. The explicit queries isolate the difference between resolvers, but do not say whether the wrong address came from DHCP or a local override. Check both before restoring the intended assignment.',
    'explanationAr':
        '‏NXDOMAIN استجابة من DNS وليست إخفاقاً في البوابة. تحدّد الاستعلامات الصريحة الفرق بين المحلّلين لكنها لا تحدّد هل جاء العنوان الخاطئ من DHCP أم من إعداد محلّي؛ افحص المصدرين ثم أعِد التعيين المقصود.',
    'sourceUrl':
        'https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/nslookup',
  },
  {
    'id': 'o-crc-rate-evidence',
    'domain': 'operations',
    'contextEn':
        'A single desk in a lab has intermittent packet loss. Its switch port stays up/up, with both ends reporting 1 Gbps full duplex. During two comparable one-minute wired transfers, the port\'s receive CRC counter goes 8→94 and then 94→187. Adjacent client ports stay stable, and no output queue drops increase. No cable, port or NIC has been swapped yet.',
    'contextAr':
        'يعاني مكتب واحد في المختبر فقداناً متقطّعاً للحزم. يظل منفذ المحوّل نشطاً، ويعلن طرفا الوصلة سرعة 1 غيغابت/ث مع ازدواج كامل. في فترتي نقل سلكي متماثلتين مدة كل منهما دقيقة، ارتفع عدّاد CRC للاستقبال على المنفذ من 8 إلى 94 ثم من 94 إلى 187. لم تتغيّر عدّادات منافذ العملاء المجاورة ولم تزد إسقاطات طابور الإرسال. لم يُستبدل الكبل أو المنفذ أو بطاقة الشبكة بعد.',
    'stemEn':
        'Which controlled test best narrows the cause without claiming the counters identify a failed part?',
    'stemAr':
        'أي اختبار مضبوط يضيّق نطاق البحث دون الادعاء بأن العدّادات حددت القطعة المعطّلة؟',
    'optionsEn': [
      'Swap just the patch cable for a known-good one and compare fresh CRC deltas under the same transfer; if they still rise, isolate the port and NIC separately.',
      'Replace the switch module because receive CRC proves the switch receiver, rather than the link or NIC, has failed.',
      'Measure queue utilization at the default gateway and adjust its QoS before making a link-layer comparison.',
      'Move both the workstation and cable to a new switch and use a single small ping to conclude that the old cable was faulty if it succeeds.',
    ],
    'optionsAr': [
      'استبدل كبل التوصيل وحده بكبل موثوق، وقارن الزيادة الجديدة في CRC تحت حمل مماثل. إذا استمر الارتفاع فاختبر المنفذ وبطاقة الشبكة كلّاً على حدة.',
      'استبدل وحدة المحوّل لأن أخطاء CRC الواردة تثبت عطل مستقبِل المحوّل، لا الوصلة أو بطاقة الشبكة.',
      'قِس انشغال الطابور عند البوابة الافتراضية وعدّل جودة الخدمة قبل إجراء مقارنة على مستوى الوصلة.',
      'انقل محطة العمل والكبل معاً إلى محوّل آخر، واعتبر نجاح اختبار ping قصير دليلاً على عطل الكبل القديم.',
    ],
    'correct': 0,
    'explanationEn':
        'Repeated CRC growth on the affected interface points to a link-layer problem, but not to one component. Swap one variable and measure a comparable interval; a lifetime total or one ping cannot distinguish cable, port and NIC.',
    'explanationAr':
        'الزيادة المتكرّرة في CRC على الواجهة المتأثّرة تشير إلى خلل في طبقة الوصلة ولا تعيّن مكوّناً بعينه. غيّر عاملاً واحداً وقِس خلال مدة قابلة للمقارنة؛ العدد التراكمي أو اختبار ping واحد لا يميّز بين الكبل والمنفذ وبطاقة الشبكة.',
    'sourceUrl':
        'https://www.cisco.com/c/en/us/support/docs/switches/catalyst-9500-series-switches/218397-troubleshoot-port-flaps-on-catalyst-9000.html',
  },
  {
    'id': 'o-ai-stale-uplink',
    'domain': 'operations',
    'contextEn':
        'At 10:15 UTC a lab technician moves Floor-A to a different distribution uplink. A client reports new drops at 10:25. An AI note recommends changing the Floor-A trunk based on a 09:55 interface snapshot from the old uplink. A dashboard tile confirms only that the new physical link has carrier; no current per-VLAN forwarding or client data was captured.',
    'contextAr':
        'عند 10:15 بالتوقيت العالمي UTC، نقل فني المختبر Floor-A إلى وصلة صاعدة مختلفة على محوّل التوزيع. أبلغ عميل عن إسقاطات جديدة عند 10:25. يوصي تقرير ولّده الذكاء الاصطناعي بتعديل وصلة Floor-A الجذعية استناداً إلى لقطة للواجهة القديمة التُقطت عند 09:55. تؤكّد لوحة المراقبة وجود إشارة فيزيائية على الوصلة الجديدة فقط، ولم تُجمع بيانات حديثة عن التمرير لكل VLAN أو عن العميل.',
    'stemEn':
        'Which action produces the strongest evidence for or against the recommendation before any change?',
    'stemAr':
        'أي إجراء ينتج أقوى دليل يؤيد التوصية أو ينفيها قبل إجراء أي تغيير؟',
    'optionsEn': [
      'Treat the 09:55 snapshot as sufficient because it comes from the same switch role and contains more fields than the dashboard tile.',
      'Close the incident as a transient because the new port has carrier and the old port is no longer in use.',
      'Collect timestamped VLAN and STP state at both ends of the active uplink, and reproduce the reported path from the affected client.',
      'Poll the old uplink again, compare its latest configuration with the 09:55 snapshot, and ask the model for a confidence value.',
    ],
    'optionsAr': [
      'اعتمد لقطة 09:55 لأنها تخص محوّلاً بالدور نفسه وتحتوي حقولاً أكثر من لوحة المراقبة.',
      'أغلق البلاغ بوصفه عطلاً عابراً لأن المنفذ الجديد يستقبل إشارة والقديم لم يعد مستخدماً.',
      'اجمع حالة VLAN وSTP مختومة زمنياً من طرفَي الوصلة النشطة، وأعد تجربة المسار الذي أبلغ عنه العميل المتأثّر.',
      'افحص الوصلة القديمة مجدداً وقارن إعدادها الحالي بلقطة 09:55 واطلب من النموذج درجة ثقته.',
    ],
    'correct': 2,
    'explanationEn':
        'The recommendation relates to a port that was no longer carrying the reported traffic at 10:25. Carrier proves neither membership nor forwarding. Fresh evidence from the active path plus reproduction tests the recommendation without treating AI confidence as telemetry.',
    'explanationAr':
        'تتعلق التوصية بمنفذ لم يعد يحمل الحركة المُبلّغ عنها عند 10:25. وجود الإشارة الفيزيائية لا يثبت عضوية VLAN ولا تمرير الإطارات. البيانات الحالية من المسار الفعّال مع إعادة تجربة العطل تختبر التوصية دون اعتبار ثقة النموذج قياساً من الشبكة.',
    'sourceUrl': 'https://nvlpubs.nist.gov/nistpubs/ai/NIST.AI.600-1.pdf',
  },
  {
    'id': 'o-ai-data-minimization',
    'domain': 'operations',
    'contextEn':
        'A maintenance team can send only approved de-identified evidence to an external AI assistant. Policy allows relative timestamps, consistent pseudonyms, protocol states and port roles. It prohibits device sites, real addresses, credentials and raw captures. The team wants help explaining a campus VLAN outage, not permission to change configuration.',
    'contextAr':
        'يسمح لفريق الصيانة بإرسال الأدلة المعتمدة والمنزوعة الهوية فقط إلى مساعد خارجي للذكاء الاصطناعي. تتيح السياسة استخدام التوقيتات النسبية والمعرّفات البديلة المتّسقة وحالات البروتوكولات وأدوار المنافذ، وتحظر مواقع الأجهزة والعناوين الفعلية وبيانات الاعتماد وملفات الالتقاط الخام. يريد الفريق مساعدة في تفسير انقطاع VLAN في الحرم، لا إذناً بتعديل الإعدادات.',
    'stemEn':
        'Which prompt gives useful troubleshooting context and keeps both the input and output within the stated boundary?',
    'stemAr':
        'أي مطالبة توفّر سياقاً مفيداً لاستكشاف العطل وتُبقي المدخلات والمخرجات ضمن الحدود المذكورة؟',
    'optionsEn': [
      'Use pseudonyms but replace each occurrence with a different identifier; ask which single interface should have its configuration changed.',
      'Use stable aliases, relative times and relevant port states; ask for evidence-linked hypotheses, uncertainties and read-only checks.',
      'Remove captured fields from the case and ask for a ranked list of likely causes based solely on the fact that there was an outage.',
      'Use stable aliases and include the raw packet capture separately; ask the assistant to discard any fields it does not need.',
    ],
    'optionsAr': [
      'استخدم أسماء بديلة، لكن امنح كل ظهور للجهاز معرّفاً مختلفاً؛ واطلب تحديد واجهة واحدة لتعديل إعدادها.',
      'استخدم معرّفات بديلة ثابتة وتوقيتات نسبية وحالات المنافذ المعنية؛ واطلب فرضيات مرتبطة بالأدلة وما لم يُحسم وفحوصاً للقراءة فقط.',
      'احذف الحقول الملتقطة من الحالة واطلب قائمة مرتّبة بالأسباب المحتملة بناءً على وقوع الانقطاع وحده.',
      'استخدم معرّفات بديلة ثابتة وأرفق ملف الالتقاط الخام منفصلاً؛ واطلب من المساعد تجاهل الحقول التي لا يحتاجها.',
    ],
    'correct': 1,
    'explanationEn':
        'Stable pseudonyms preserve relationships without identifying the devices; the chosen fields are allowed. Asking for supported hypotheses and read-only checks avoids treating output as verified configuration advice. Redaction must happen before sharing, not after the assistant receives data.',
    'explanationAr':
        'تحافظ المعرّفات البديلة الثابتة على العلاقات دون كشف هويات الأجهزة، والحقول المختارة مسموحة. طلب فرضيات مدعومة وفحوص للقراءة فقط يمنع التعامل مع المخرجات بوصفها تعليمات تعديل موثوقة. يجب إخفاء البيانات قبل المشاركة، لا بعد استلام المساعد لها.',
    'sourceUrl': 'https://learningnetwork.cisco.com/s/ccna-v2-exam-topics',
  },
];
