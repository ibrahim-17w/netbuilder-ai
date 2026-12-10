/// Native Arabic networking & troubleshooting renderer.
///
/// Covers the 65+ most-asked networking protocols, operations, and fault
/// scenarios in clear native Arabic prose paired with LTR English CLI blocks,
/// while letting computed arithmetic calculators return exact numbers under an
/// Arabic header.
class _ArabicEntry {
  final String id;
  final List<String> topicIds;
  final List<String> keywords;
  final String title;
  final String explanation;
  final List<String> steps;
  final String? cli;
  final String? verify;

  const _ArabicEntry({
    required this.id,
    this.topicIds = const [],
    required this.keywords,
    required this.title,
    required this.explanation,
    required this.steps,
    this.cli,
    this.verify,
  });
}

class ArabicKnowledgeRenderer {
  const ArabicKnowledgeRenderer._();

  static const Set<String> _computedTopics = {
    'subnet-split',
    'vlsm',
    'wildcard',
    'route-choice',
    'rate-units',
    'prefix-for-hosts',
    'hosts-in-prefix',
    'mask-for-prefix',
    'transfer-time',
    'bandwidth-delay',
    'mss',
    'scope',
    'summarize',
    'range-to-cidrs',
    'igp-metric',
    'stp-cost',
    'tunnel-mtu',
    'poe-budget',
    'prefixes-inside',
    'subnet-bounds',
    'shared-subnet',
    'acl-match',
  };

  /// True when [topicId] is an arithmetic calculator whose computed output
  /// should stay intact with an Arabic framing line above it.
  static bool isComputedTopic(String topicId) =>
      _computedTopics.contains(topicId.trim().toLowerCase());

  /// Wraps a deterministic numeric/subnet calculation with a concise Arabic lead.
  static String wrapComputedArabic(String computedText) =>
      'نتيجة الحساب الشبكي الدقيقة:\n\n$computedText';

  static int get entryCount => _entries.length;

  /// Returns native Arabic technical guidance for [topicId] or matched cues in
  /// [understood] / [rawText], or `null` when no dedicated Arabic entry fits.
  static String? renderFor({
    String? topicId,
    String? understood,
    String? rawText,
  }) {
    final tid = (topicId ?? '').trim().toLowerCase();
    final hay = '${understood ?? ''} ${rawText ?? ''}'.toLowerCase().trim();
    if (tid == 'amber-link') {
      final isExplicitAmber =
          (hay.contains('amber') ||
              hay.contains('orange') ||
              hay.contains('برتقالي') ||
              hay.contains('برتقالية') ||
              hay.contains('stp')) &&
          !hay.contains('أحمر') &&
          !hay.contains('احمر') &&
          !hay.contains('red');
      final resolvedId = isExplicitAmber ? 'stp' : 'red-link';
      for (final e in _entries) {
        if (e.id == resolvedId) return _format(e);
      }
    }
    if (tid.isNotEmpty) {
      for (final e in _entries) {
        if (e.id == tid || e.topicIds.contains(tid)) {
          return _format(e);
        }
      }
    }

    if (hay.isEmpty) return null;

    _ArabicEntry? best;
    var bestScore = 0;
    for (final e in _entries) {
      var score = 0;
      for (final kw in e.keywords) {
        final matched = _matchesKeyword(hay, kw.toLowerCase());
        if (matched) {
          score += kw.contains(' ') ? kw.length * 2 : kw.length;
        }
      }
      if (score > bestScore) {
        bestScore = score;
        best = e;
      }
    }
    if (best == null || bestScore < 3) return null;
    return _format(best);
  }

  static final RegExp _asciiWord = RegExp(r'^[a-z0-9]+$');

  static bool _matchesKeyword(String hay, String kw) {
    if (kw.contains(' ') || kw.length > 4) {
      return hay.contains(kw);
    }
    if (_asciiWord.hasMatch(kw)) {
      return RegExp(
        '(?:^|[^a-z0-9])${RegExp.escape(kw)}(?:[^a-z0-9]|\$)',
      ).hasMatch(hay);
    }
    return RegExp(
      '(?:^|[\\s،؟?!.,و])(?:ال)?${RegExp.escape(kw)}(?:\$|[\\s،؟?!.,])',
    ).hasMatch(hay);
  }

  static String _format(_ArabicEntry e) {
    final b = StringBuffer()
      ..writeln('**${e.title}**')
      ..writeln()
      ..writeln(e.explanation)
      ..writeln()
      ..writeln('**أهم النقاط والخطوات:**');
    for (final step in e.steps) {
      b.writeln('- $step');
    }
    if (e.cli != null && e.cli!.trim().isNotEmpty) {
      b
        ..writeln()
        ..writeln('```cisco')
        ..writeln(e.cli!.trim())
        ..writeln('```');
    }
    if (e.verify != null && e.verify!.trim().isNotEmpty) {
      b
        ..writeln()
        ..writeln('**أمر التحقق:** `${e.verify!.trim()}`');
    }
    return b.toString().trimRight();
  }

  static const List<_ArabicEntry> _entries = [
    // 1. OSPF basics
    _ArabicEntry(
      id: 'ospf',
      topicIds: ['ospf', 'ospf-basics'],
      keywords: ['ospf', 'او اس بي اف'],
      title: 'بروتوكول OSPF للتوجيه الديناميكي',
      explanation:
          'بروتوكول OSPF هو بروتوكول توجيه داخلي (Link-State) يبني خريطة كاملة للشبكة عبر رسائل LSA ويحسب أقصر مسار باستخدام خوارزمية Dijkstra دون الاعتماد على عدد القفزات.',
      steps: [
        'ينظّم الشبكات في مناطق تبدأ بالمنطقة الأساسية `area 0`.',
        'يفحص الجيران كل 10 ثوانٍ افتراضياً (Dead 40 ثانية) ولا يعتمد المسار إلا عند تطابق Area وSubnet وTimers وMTU.',
        'فعّل الواجهات الطرفية كـ `passive-interface` لمنع إرسال رسائل Hello غير ضرورية.',
      ],
      cli: '''router ospf 1
 router-id 1.1.1.1
 network 10.0.0.0 0.0.0.3 area 0
 network 192.168.10.0 0.0.0.255 area 0
 passive-interface GigabitEthernet0/1''',
      verify: 'show ip ospf neighbor ; show ip route ospf',
    ),
    // 2. OSPF neighbor down / stuck
    _ArabicEntry(
      id: 'ospf-neighbor-down',
      topicIds: ['ospf-adjacency', 'ospf-exstart'],
      keywords: [
        'ospf neighbor',
        'ospf not forming',
        'exstart',
        'تجاور ospf',
        'جيران ospf',
      ],
      title: 'تشخيص عدم اكتمال تجاور OSPF',
      explanation:
          'إذا لم يصل الجار إلى حالة `FULL`، فغالباً يوجد عدم تطابق في إعدادات الواجهة أو قناع الشبكة أو MTU.',
      steps: [
        'تأكد من أن طرفي الوصلة في نفس `area` ونفس الشبكة الفرعية وأن `network` يشمل العنوان الصحيح.',
        'توقف الحالة عند `EXSTART/EXCHANGE` يعني غالباً اختلاف `ip mtu` بين الطرفين.',
        'توقف الحالة عند `INIT` يعني وصول Hello من طرف واحد فقط (تحقق من ACL أو كابل أحادي الاتجاه).',
        'تحقق من عدم وجود `passive-interface` على رابط الترانزيت بين الراوترات.',
      ],
      cli: '''show ip ospf interface brief
show ip ospf neighbor
show running-config | section router ospf''',
      verify: 'show ip ospf neighbor',
    ),
    // 3. VLAN
    _ArabicEntry(
      id: 'vlan',
      topicIds: ['vlan', 'vlans'],
      keywords: ['vlan', 'فيلان', 'في لان', 'شبكة افتراضية'],
      title: 'الشبكات الافتراضية (VLAN)',
      explanation:
          'تقسم تقنية VLAN السويتش الواحد إلى نطاقات بث (Broadcast Domains) مستقلة لعزل الأقسام وتحسين الأمان والأداء.',
      steps: [
        'أنشئ الـ VLAN برقم واسم واضح (مثل VLAN 10 للموظفين وVLAN 20 للضيوف).',
        'اضبط منافذ الأجهزة الطرفية كـ `switchport mode access` ثم عيّن الـ VLAN المطلوبة.',
        'تجنب وضع المستخدمين على VLAN 1 الافتراضية.',
      ],
      cli: '''vlan 10
 name Staff
interface range FastEthernet0/1 - 12
 switchport mode access
 switchport access vlan 10
 spanning-tree portfast''',
      verify: 'show vlan brief',
    ),
    // 4. Trunk 802.1Q
    _ArabicEntry(
      id: 'trunk',
      topicIds: ['trunk', 'trunking', '802.1q'],
      keywords: ['trunk', 'ترانك', '802.1q', 'allowed vlan'],
      title: 'وصلات الترانك (802.1Q Trunk)',
      explanation:
          'ينقل منفذ الترانك عدة شبكات VLAN عبر كابل واحد بين سويتشين أو بين سويتش وراوتر عبر إضافة وسم 802.1Q لكل إطار.',
      steps: [
        'ثبّت الطرفين على `switchport mode trunk` وتجنب التفاوض العشوائي (DTP).',
        'تأكد من تطابق `native vlan` ووجود كل الشبكات المطلوبة في `allowed vlan`.',
        'على السويتشات متعددة الطبقات (L3) شغّل `switchport trunk encapsulation dot1q` قبل التحويل إلى trunk.',
      ],
      cli: '''interface GigabitEthernet0/1
 switchport trunk encapsulation dot1q
 switchport mode trunk
 switchport trunk native vlan 99
 switchport trunk allowed vlan 10,20,99''',
      verify: 'show interfaces trunk',
    ),
    // 5. Trunk mismatch / VLAN not crossing
    _ArabicEntry(
      id: 'trunk-not-passing-vlan',
      topicIds: ['trunk-mismatch', 'native-vlan-mismatch'],
      keywords: ['trunk not passing', 'vlan not working', 'لا يمر على الترانك'],
      title: 'فشل مرور VLAN عبر وصلة الترانك',
      explanation:
          'عندما تتواصل الأجهزة على سويتش واحد ولا تتواصل مع السويتش الثاني، يكون السبب غالباً قائمة `allowed vlan` أو نسيان إنشاء الـ VLAN على أحد السويتشين.',
      steps: [
        'نفّذ `show vlan brief` للتأكد من وجود رقم الـ VLAN في قاعدة بيانات السويتشين.',
        'نفّذ `show interfaces trunk` وتحقق من ظهور الـ VLAN في عمودي Allowed وForwarding.',
        'عالج أي تنبيه `Native VLAN mismatch` بتوحيد Native VLAN على الطرفين.',
      ],
      verify: 'show interfaces trunk ; show spanning-tree vlan 20',
    ),
    // 6. Inter-VLAN Routing (Router-on-a-Stick)
    _ArabicEntry(
      id: 'inter-vlan-roas',
      topicIds: ['inter-vlan', 'router-on-a-stick'],
      keywords: ['router-on-a-stick', 'roas', 'inter-vlan', 'توجيه بين vlan'],
      title: 'التوجيه بين VLANs عبر Router-on-a-Stick',
      explanation:
          'يتيح تقسيم منفذ الراوتر إلى واجهات فرعية (Subinterfaces) توجيه الحركة بين شبكات VLAN مختلفة عبر وصلة ترانك واحدة.',
      steps: [
        'ارفع المنفذ الفيزيائي على الراوتر بأمر `no shutdown` بدون عنوان IP عليه.',
        'أنشئ واجهة فرعية لكل VLAN واضبط `encapsulation dot1Q <vlan_id>` ثم IP البوابة الافتراضية.',
        'تأكد أن منفذ السويتش المقابل مضبوط كـ `trunk` ويسمح بتلك الشبكات.',
      ],
      cli: '''interface GigabitEthernet0/0
 no shutdown
interface GigabitEthernet0/0.10
 encapsulation dot1Q 10
 ip address 192.168.10.1 255.255.255.0
interface GigabitEthernet0/0.20
 encapsulation dot1Q 20
 ip address 192.168.20.1 255.255.255.0''',
      verify: 'show ip interface brief ; show interfaces trunk',
    ),
    // 7. L3 Switch SVI
    _ArabicEntry(
      id: 'svi',
      topicIds: ['svi', 'l3-switch'],
      keywords: ['svi', 'interface vlan', 'ip routing', 'سويتش طبقة ثالثة'],
      title: 'التوجيه بين VLANs باستخدام SVI على L3 Switch',
      explanation:
          'تعمل واجهات `interface Vlan` كبوابات افتراضية بسرعات العتاد داخل السويتش متعدد الطبقات دون اختناق منفذ راوتر خارجي.',
      steps: [
        'فعّل التوجيه بالأمر `ip routing` في وضع الإعداد العام.',
        'أنشئ الـ VLAN في قاعدة البيانات ثم أنشئ واجهة `interface Vlan <id>` وأعطها IP البوابة.',
        'تبقى واجهة SVI في حالة Down إذا لم يكن هناك منفذ Access أو Trunk فعّال يحمل نفس الـ VLAN.',
      ],
      cli: '''ip routing
vlan 10
 name Staff
interface Vlan10
 ip address 192.168.10.1 255.255.255.0
 no shutdown''',
      verify: 'show ip interface brief ; show ip route',
    ),
    // 8. DHCP Basics
    _ArabicEntry(
      id: 'dhcp',
      topicIds: ['dhcp', 'dhcp-pool'],
      keywords: ['dhcp', 'دي اتش سي بي', 'توزيع عناوين'],
      title: 'بروتوكول DHCP لتوزيع العناوين تلقائياً',
      explanation:
          'يوزع خادم DHCP عناوين IP وقناع الشبكة والبوابة الافتراضية وخادم DNS تلقائياً عبر عملية DORA (Discover, Offer, Request, Ack).',
      steps: [
        'استثنِ عناوين البوابات والخوادم بأمر `ip dhcp excluded-address` قبل توزيع النطاق.',
        'حدد `network` و`default-router` و`dns-server` داخل الـ Pool.',
        'تأكد من وصول رسائل البث من العميل للخادم أو استخدام Relay عند اختلاف الشبكة الفرعية.',
      ],
      cli: '''ip dhcp excluded-address 192.168.10.1 192.168.10.10
ip dhcp pool STAFF
 network 192.168.10.0 255.255.255.0
 default-router 192.168.10.1
 dns-server 8.8.8.8''',
      verify: 'show ip dhcp binding ; show ip dhcp pool',
    ),
    // 9. DHCP client no IP / APIPA
    _ArabicEntry(
      id: 'dhcp-client-no-ip',
      topicIds: ['dhcp-no-ip', 'apipa', '169.254'],
      keywords: [
        '169.254',
        'apipa',
        'no ip',
        'no dhcp',
        'ما ياخذ اي بي',
        'ما يأخذ آي بي',
        'لا يحصل على عنوان',
      ],
      title: 'العميل لا يحصل على عنوان DHCP (ظهور 169.254 / APIPA)',
      explanation:
          'حصول الجهاز على عنوان `169.254.x.x` يعني أن خادم DHCP لم يرد (DHCP never answered)، إما لأن الطلب لم يصل أو أن الرد حُجب قبل وصوله للعميل.',
      steps: [
        'تأكد أن منفذ السويتش فعال وفي الـ VLAN الصحيحة، وأن PortFast مفعّل حتى لا تسقط الطلبات أثناء تأخر Spanning Tree.',
        'إذا كان خادم DHCP في شبكة أخرى، تحقق من وجود `ip helper-address` على واجهة البوابة.',
        'افحص `show ip dhcp pool` للتأكد من عدم نفاد العناوين أو تطابق الشبكة.',
        'إذا كان DHCP Snooping مفعّلاً، تأكد من وضع `ip dhcp snooping trust` على منفذ الترانك/الخادم.',
      ],
      verify: 'ipconfig /all ; show ip dhcp binding ; show ip dhcp snooping',
    ),
    // 10. DHCP Relay
    _ArabicEntry(
      id: 'dhcp-relay',
      topicIds: ['ip-helper', 'dhcp-relay'],
      keywords: ['relay', 'helper', 'helper-address', 'ترحيل dhcp'],
      title: 'ترحيل طلبات DHCP عبر الشبكات (ip helper-address)',
      explanation:
          'بما أن طلبات DHCP تبدأ برسائل بث (Broadcast) لا تعبر الراوتر، يحوّل أمر `ip helper-address` الطلب إلى رسالة Unicast موجّهة نحو خادم DHCP المركزي.',
      steps: [
        'ضع الأمر على الواجهة المواجهة للعملاء (الـ SVI أو Subinterface) وليس على جهة الخادم.',
        'تأكد من وجود مسار توجيه ثنائي الاتجاه بين بوابة العملاء وخادم DHCP.',
        'تأكد أن لدى الخادم Pool يطابق شبكة العملاء تماماً.',
      ],
      cli: '''interface Vlan20
 ip address 192.168.20.1 255.255.255.0
 ip helper-address 10.0.100.10''',
      verify: 'show ip interface Vlan20 | include helper',
    ),
    // 11. DHCP Snooping
    _ArabicEntry(
      id: 'dhcp-snooping',
      topicIds: ['dhcp-snooping', 'rogue-dhcp'],
      keywords: ['dhcp snooping', 'rogue dhcp', 'snooping'],
      title: 'حماية DHCP Snooping ومنع خوادم DHCP المزيفة',
      explanation:
          'يمنع DHCP Snooping استلام عروض DHCP (Offer/Ack) من المنافذ غير الموثوقة ويحفظ جدول الارتباط (Binding Table) المستخدم لاحقاً في فحص ARP.',
      steps: [
        'فعّل الميزة عالمياً وعلى كل VLAN مستخدمين مطلوبة.',
        'اجعل منافذ الصعود نحو الخادم أو الكور موثوقة (`trust`)، واترك منافذ المستخدمين غير موثوقة مع تحديد معدل الطلبات.',
      ],
      cli: '''ip dhcp snooping
ip dhcp snooping vlan 10,20
interface GigabitEthernet0/1
 ip dhcp snooping trust
interface range FastEthernet0/1 - 24
 ip dhcp snooping limit rate 15''',
      verify: 'show ip dhcp snooping ; show ip dhcp snooping binding',
    ),
    // 12. NAT & PAT
    _ArabicEntry(
      id: 'nat',
      topicIds: ['nat', 'pat', 'nat-overload'],
      keywords: ['nat', 'pat', 'overload', 'نات', 'بات', 'ترجمة العناوين'],
      title: 'ترجمة العناوين NAT و PAT (Overload)',
      explanation:
          'تسمح تقنية PAT بترجمة عدة عناوين داخلية خاصة (Private IPs) إلى عنوان عام واحد باستخدام أرقام المنافذ (Ports) للوصول للإنترنت.',
      steps: [
        'حدّد واجهة الشبكة الداخلية `ip nat inside` والواجهة الخارجية `ip nat outside`.',
        'أنشئ ACL يطابق الشبكة الداخلية فقط، ثم اربطه بأمر `overload` على الواجهة الخارجية.',
        'تحقق من وجود Default Route (`0.0.0.0/0`) نحو مزود الخدمة.',
      ],
      cli: '''access-list 10 permit 192.168.10.0 0.0.0.255
interface GigabitEthernet0/1
 ip nat inside
interface GigabitEthernet0/0
 ip nat outside
ip nat inside source list 10 interface GigabitEthernet0/0 overload''',
      verify: 'show ip nat translations ; show ip nat statistics',
    ),
    // 13. ACL
    _ArabicEntry(
      id: 'acl',
      topicIds: ['acl', 'access-list'],
      keywords: ['acl', 'access-list', 'اي سي ال', 'قائمة وصول'],
      title: 'قوائم التحكم بالوصول (ACLs)',
      explanation:
          'تُفلتر قوائم ACL حزم الشبكة حسب العناوين والبروتوكولات والمنافذ، وتُنفَّذ القواعد من الأعلى للأسفل مع وجود قاعدة رفض ضمنية (`deny any`) في النهاية.',
      steps: [
        'استخدم Standard ACL (1-99) قريباً من الوجهة، وExtended ACL (100-199) قريباً من المصدر.',
        'تذكّر إضافة `permit ip any any` في نهاية القائمة إذا أردت حجب خدمة معينة دون قطع باقي الشبكة.',
        'تأكد من تطبيق القائمة في الاتجاه الصحيح (`in` أو `out`) على الواجهة.',
      ],
      cli: '''ip access-list extended GUEST-ISOLATE
 deny ip 192.168.20.0 0.0.0.255 192.168.10.0 0.0.0.255
 permit ip any any
interface GigabitEthernet0/0.20
 ip access-group GUEST-ISOLATE in''',
      verify: 'show access-lists',
    ),
    // 14. Static routing
    _ArabicEntry(
      id: 'static-routing',
      topicIds: ['static', 'static-route', 'default-route'],
      keywords: ['static route', 'default route', 'مسار ثابت', 'مسار افتراضي'],
      title: 'التوجيه الثابت والافتراضي (Static & Default Routing)',
      explanation:
          'يُستخدم التوجيه الثابت في الشبكات الصغيرة أو الروابط الطرفية (Stub) حيث تعرف الوجهة أو القفزة التالية مباشرة دون استهلاك معالج أو نطاق ترددي لبروتوكول ديناميكي.',
      steps: [
        'استخدم عنوان القفزة التالية (Next-Hop IP) أو حدد الواجهة مع القفزة لتجنب بعث ARP على كل وجهة.',
        'أضف المسار الافتراضي `0.0.0.0 0.0.0.0` نحو مزود الخدمة أو الجدار الناري، وتأكد من مسارات العودة على الطرفين.',
      ],
      cli: '''ip route 192.168.20.0 255.255.255.0 10.0.0.2
ip route 0.0.0.0 0.0.0.0 203.0.113.1''',
      verify: 'show ip route static',
    ),
    // 15. BGP
    _ArabicEntry(
      id: 'bgp',
      topicIds: ['bgp', 'bgp-active', 'ebgp', 'ibgp'],
      keywords: ['bgp', 'بي جي بي'],
      title: 'بروتوكول BGP للتوجيه بين الأنظمة المستقلة',
      explanation:
          'يربط BGP الأنظمة المستقلة (AS) عبر TCP المنفذ 179، ويُختار المسار فيه عبر السياسات والسمات مثل Weight وLocal Preference وAS-Path.',
      steps: [
        'تأكد من إمكانية الوصول IP إلى الجار (`neighbor`) وعدم حجب المنفذ TCP 179.',
        'يجب أن تتطابق الشبكة المعلنة بأمر `network` تماماً (بالقناع) مع مسار موجود في جدول التوجيه.',
        'لجيران iBGP عبر Loopback فعّل `update-source Loopback0`، ولـ eBGP فعّل `ebgp-multihop`.',
      ],
      cli: '''router bgp 65001
 neighbor 198.51.100.2 remote-as 65002
 network 203.0.113.0 mask 255.255.255.0''',
      verify: 'show ip bgp summary ; show ip bgp',
    ),
    // 16. EIGRP
    _ArabicEntry(
      id: 'eigrp',
      topicIds: ['eigrp'],
      keywords: ['eigrp', 'اي اي جي ار بي'],
      title: 'بروتوكول EIGRP للتوجيه الداخلي المتقدم',
      explanation:
          'يجمع EIGRP بين سرعة التقارب عبر خوارزمية DUAL ووجود مسار احتياطي جاهز (`Feasible Successor`) دون انتظار إعادة الحساب.',
      steps: [
        'أطفئ التلخيص التلقائي بأمر `no auto-summary` لتجنب تقاطع الشبكات الفرعية.',
        'طابق رقم AS وقيم K-values بين الجيران لقيام الجيرة.',
      ],
      cli: '''router eigrp 100
 no auto-summary
 network 10.0.0.0 0.0.0.3
 network 192.168.10.0 0.0.0.255''',
      verify: 'show ip eigrp neighbors ; show ip eigrp topology',
    ),
    // 17. STP / RSTP
    _ArabicEntry(
      id: 'stp',
      topicIds: ['stp', 'rstp', 'spanning-tree', 'broadcast-storm'],
      keywords: [
        'stp',
        'rstp',
        'spanning',
        'اس تي بي',
        'لمبة برتقالية',
        'برتقالية',
        'برتقالي',
        'عاصفة بث',
      ],
      title: 'بروتوكول Spanning Tree (STP / RSTP) ومنع حلقات Layer 2',
      explanation:
          'يمنع STP حلقات البث في الطبقة الثانية بوضع أحد المنافذ الاحتياطية في حالة Blocking (تظهر لمبة برتقالية)، ويسرّع RSTP التقارب من ~30 ثانية إلى أجزاء من الثانية.',
      steps: [
        'فعّل `spanning-tree mode rapid-pvst` وحدّد السويتش الرئيسي يدوياً بـ `root primary`.',
        'فعّل `portfast` و`bpduguard` على منافذ المستخدمين فقط (لا تفعّل PortFast بين السويتشات).',
        'اللمبة البرتقالية على وصلة احتياطية سلوك سليم يمنع Broadcast Storm.',
      ],
      cli: '''spanning-tree mode rapid-pvst
spanning-tree vlan 10,20 root primary
interface range FastEthernet0/1 - 24
 spanning-tree portfast
 spanning-tree bpduguard enable''',
      verify: 'show spanning-tree ; show spanning-tree summary',
    ),
    // 18. PortFast & BPDU Guard
    _ArabicEntry(
      id: 'bpduguard',
      topicIds: ['portfast', 'bpduguard', 'err-disable'],
      keywords: ['portfast', 'bpduguard', 'bpdu', 'err-disable'],
      title: 'PortFast و BPDU Guard ومعالجة حالة Err-Disable',
      explanation:
          'ينقل PortFast منفذ العميل إلى Forwarding فوراً (لحماية DHCP)، بينما يغلق BPDU Guard المنفذ فوراً لحماية الشبكة إذا ربط أحدهم سويتشاً غير مصرح به.',
      steps: [
        'افحص سبب إغلاق المنفذ بالأمر `show interface status err-disabled`.',
        'بعد إزالة الحلقة أو السويتش الدخيل، أعد تشغيل المنفذ بـ `shutdown` ثم `no shutdown`.',
      ],
      verify: 'show interfaces status err-disabled ; show spanning-tree detail',
    ),
    // 19. EtherChannel / LACP
    _ArabicEntry(
      id: 'etherchannel',
      topicIds: ['etherchannel', 'lacp', 'port-channel'],
      keywords: ['etherchannel', 'lacp', 'port-channel', 'ايثر تشانل'],
      title: 'تجميع الوصلات EtherChannel / LACP',
      explanation:
          'يدمج EtherChannel من 2 إلى 8 وصلات متماثلة في واجهة منطقية واحدة (`Port-channel`) لزيادة السعة الترددية وتوفير حماية فورية من تعطل أحد الكابلات.',
      steps: [
        'استخدم البروتوكول القياسي LACP (`mode active` على الطرفين أو `active`/`passive`).',
        'يجب تطابق السرعة وDuplex ونوع المنفذ (Access VLAN أو Trunk allowed/native) على كل الأعضاء قبل التجميع.',
        'نفّذ أي تغيير لاحق على `interface Port-channel` وليس على المنافذ الفردية.',
      ],
      cli: '''interface range GigabitEthernet0/1 - 2
 channel-group 1 mode active
interface Port-channel1
 switchport mode trunk
 switchport trunk allowed vlan 10,20''',
      verify: 'show etherchannel summary',
    ),
    // 20. HSRP / VRRP
    _ArabicEntry(
      id: 'hsrp',
      topicIds: ['hsrp', 'vrrp', 'fhrp', 'gateway-redundancy'],
      keywords: ['hsrp', 'vrrp', 'glbp', 'standby', 'تكرار البوابة'],
      title: 'توفير البوابة الافتراضية الاحتياطية (HSRP / VRRP)',
      explanation:
          'يشارك راوتران عنوان VIP موحّداً كبوابة للمستخدمين؛ إذا تعطل الراوتر النشط (`Active`) يتولى الاحتياطي (`Standby`) المرور تلقائياً.',
      steps: [
        'اضبط الأولوية الأعلى على الراوتر الأساسي مع `preempt` ليعود نشطاً بعد الإصلاح.',
        'استخدم HSRP لبيئات Cisco وVRRP القياسي للبيئات متعددة المصنّعين.',
        'اضبط الأجهزة الطرفية لاستخدام عنوان VIP وليس العنوان الحقيقي لأحد الراوترين.',
      ],
      cli: '''interface GigabitEthernet0/1
 ip address 192.168.10.2 255.255.255.0
 standby 10 ip 192.168.10.1
 standby 10 priority 110
 standby 10 preempt''',
      verify: 'show standby brief',
    ),
    // 21. SSH & Device Hardening
    _ArabicEntry(
      id: 'ssh',
      topicIds: ['ssh', 'telnet', 'device-hardening'],
      keywords: ['ssh', 'telnet', 'اس اس اتش', 'تشفير الإدارة'],
      title: 'تفعيل الإدارة المشفرة عبر SSH وإيقاف Telnet',
      explanation:
          'يرسل Telnet كلمات المرور والأوامر كنص مكشوف، بينما يشفر SSHv2 الجلسة بالكامل ويحمي بيانات الإدارة.',
      steps: [
        'عيّن `hostname` و`ip domain-name` قبل توليد مفتاح RSA (2048 بت على الأقل).',
        'أنشئ مستخدماً محلياً بصلاحية وأمر `ip ssh version 2`، ثم حصر خطوط VTY بـ `transport input ssh`.',
      ],
      cli: '''hostname R1
ip domain-name lab.local
username admin secret StrongPass123
crypto key generate rsa modulus 2048
ip ssh version 2
line vty 0 4
 login local
 transport input ssh''',
      verify: 'show ip ssh ; show running-config | section line vty',
    ),
    // 22. Port Security & MAC Spoofing
    _ArabicEntry(
      id: 'port-security',
      topicIds: ['port-security', 'mac-spoofing'],
      keywords: [
        'port security',
        'port-security',
        'mac spoofing',
        'بورت سكيورتي',
        'انتحال mac',
      ],
      title: 'أمان المنافذ (Port Security) ومنع انتحال MAC',
      explanation:
          'يقيّد Port Security عدد أو عناوين MAC المسموح بها على منفذ الوصول، مما يوقف انتحال العناوين أو ربط سويتشات وموزعات غير مصرح بها.',
      steps: [
        'اضبط المنفذ على `mode access` أولاً (لا يعمل على المنافذ الديناميكية).',
        'حدد `maximum` المنافذ المطلوبة (مثل 1 للحاسوب أو 2 لهاتف VoIP + حاسوب) واختر وضع الانتهاك المناسب (`restrict` أو `shutdown`).',
      ],
      cli: '''interface FastEthernet0/1
 switchport mode access
 switchport access vlan 10
 switchport port-security
 switchport port-security maximum 2
 switchport port-security mac-address sticky
 switchport port-security violation restrict''',
      verify: 'show port-security interface FastEthernet0/1',
    ),
    // 23. Dynamic ARP Inspection (DAI) & ARP Spoofing
    _ArabicEntry(
      id: 'dai',
      topicIds: ['dai', 'arp-inspection', 'arp-spoofing'],
      keywords: ['arp spoofing', 'arp inspection', 'dai', 'انتحال arp'],
      title: 'فحص ARP الديناميكي (DAI) ومنع انتحال ARP',
      explanation:
          'يتحقق DAI من صحة حزم ARP مقابل جدول DHCP Snooping، ويرفض أي رد ARP يدّعي ملكية IP لا يطابق المنفذ والـ MAC المسجلين.',
      steps: [
        'فعّل DHCP Snooping أولاً لأن DAI يعتمد على جدول الارتباط الخاص به.',
        'اجعل وصلات الصعود `ip arp inspection trust` وأضف `arp access-list` للأجهزة ذات العناوين الثابتة.',
      ],
      cli: '''ip arp inspection vlan 10,20
interface GigabitEthernet0/1
 ip arp inspection trust''',
      verify:
          'show ip arp inspection statistics ; show ip dhcp snooping binding',
    ),
    // 24. ARP basics
    _ArabicEntry(
      id: 'arp',
      topicIds: ['arp', 'arp-resolution'],
      keywords: ['arp', 'mac mapping', 'title arp'],
      title: 'بروتوكول ARP لربط IP بعناوين MAC',
      explanation:
          'يرسل ARP بثاً داخل الشبكة المحلية ("من يملك IP كذا؟") ليحصل على عنوان MAC اللازم لتغليف الإطار في الطبقة الثانية.',
      steps: [
        'لا تعبر طلبات ARP الراوترات؛ عند التواصل مع شبكة بعيدة يطلب الجهاز MAC البوابة الافتراضية.',
        'غياب مدخل ARP للبوابة يدل على فصل في L1/L2 أو اختلاف VLAN.',
      ],
      verify: 'arp -a ; show ip arp',
    ),
    // 25. DNS
    _ArabicEntry(
      id: 'dns',
      topicIds: ['dns'],
      keywords: [
        'dns',
        'دي ان اس',
        'اسم النطاق',
        'حل الأسماء',
        'المواقع ما تفتح',
      ],
      title: 'نظام أسماء النطاقات (DNS)',
      explanation:
          'يترجم DNS أسماء النطاقات مثل `example.com` إلى عناوين IP عبر سجلات A وAAAA وCNAME وMX.',
      steps: [
        'إذا نجح `ping 8.8.8.8` وفشل التصفح بالأسماء، فالمشكلة غالباً في إعدادات DNS أو المنفذ UDP/TCP 53.',
        'تحقق من الخادم الموزّع عبر DHCP في العميل قبل تعديل الجدار الناري.',
      ],
      verify: 'nslookup example.com ; ipconfig /all',
    ),
    // 26. Subnetting & VLSM
    _ArabicEntry(
      id: 'subnetting',
      topicIds: ['subnetting', 'cidr', 'vlsm-guide'],
      keywords: ['subnet', 'subnetting', 'cidr', 'تقسيم الشبكة', 'سبنت'],
      title: 'تقسيم الشبكات الفرعية (Subnetting / CIDR)',
      explanation:
          'تقسم الشبكات الفرعية نطاق IP الكبير إلى شبكات أصغر متوافقة مع عدد الأجهزة المطلوب لتقليل البث وتحسين التوجيه.',
      steps: [
        'عدد العناوين الصالحة لكل شبكة هو `2^(32 - prefix) - 2` (باستثناء /31 لنقاط الربط المباشرة).',
        'يُنصح باستخدام `/30` أو `/31` لوصلات الراوترات، و`/24` أو `/25` لشبكات المستخدمين.',
        'رتّب احتياجات VLSM من الشبكة الأكبر إلى الأصغر لتجنب تداخل النطاقات.',
      ],
      verify: 'show ip interface brief',
    ),
    // 27. TCP vs UDP
    _ArabicEntry(
      id: 'tcp-vs-udp',
      topicIds: ['tcp', 'udp', 'tcp-udp'],
      keywords: ['tcp', 'udp'],
      title: 'الفرق بين TCP و UDP',
      explanation:
          'يضمن TCP تسليم البيانات بترتيب صحيح مع تأكيد الاستلام وإعادة الإرسال (مثل HTTP/SSH)، بينما يرسل UDP بسرعة وزمن تأخير أقل بدون مصافحة (مثل DNS/VoIP/BGP vs NTP/RTP).',
      steps: [
        'يعتمد TCP على Three-Way Handshake (`SYN`, `SYN-ACK`, `ACK`) وتعديل نافذة الإرسال عند الازدحام.',
        'تظهر مشاكل TCP على شكل بطء وRetransmissions، بينما تظهر مشاكل UDP على شكل تقطع أو فقد صوت.',
      ],
      verify: 'netstat -an ; ss -tulnp',
    ),
    // 28. ICMP & Ping troubleshooting ladder
    _ArabicEntry(
      id: 'ping-troubleshoot',
      topicIds: ['icmp', 'connectivity-ladder', 'cannot-ping'],
      keywords: [
        'cannot ping',
        'unreachable',
        'timed out',
        'لا يبنق',
        'فشل البينج',
        'انقطع الاتصال',
        'لا يوجد نت',
        'فصل النت',
      ],
      title: 'سلم تشخيص انقطاع الاتصال وفشل Ping',
      explanation:
          'عندما يفشل الوصول بالـ Ping، اختبر الطبقات بالتسلسل لتحديد نقطة التوقف بدقة بدلاً من التخمين:',
      steps: [
        '**الطبقة 1 و2:** تحقق من كابل الـ Link (`up/up`) وعضوية VLAN على السويتش وقائمة الترانك.',
        '**العميل نفسه:** اختبر `ipconfig` وتأكد أن الـ IP والقناع والبوابة ليست `169.254.x.x`.',
        '**البوابة المحلية:** نفّذ `ping` إلى عنوان البوابة الافتراضية ثم تحقق من جدول ARP.',
        '**التوجيه والسياسات:** اختبر `tracert` ثم افحص `show ip route` وقوائم ACL وNAT على الراوتر والجدار الناري، ولا تنسَ مسار العودة.',
      ],
      verify: 'ping <gateway> ; tracert <target> ; show ip route',
    ),
    // 29. Duplicate IP
    _ArabicEntry(
      id: 'duplicate-ip',
      topicIds: ['duplicate-ip'],
      keywords: ['duplicate ip', 'تعارض اي بي', 'تعارض العناوين'],
      title: 'حل تعارض عناوين IP (Duplicate IP)',
      explanation:
          'يحدث تعارض IP عندما يستخدم جهازان العنوان نفسه على نفس الـ VLAN، فتتأرجح استجابة الشبكة بين جهازي MAC مختلفين.',
      steps: [
        'استبعد العناوين الثابتة من نطاق DHCP (`ip dhcp excluded-address`).',
        'افحص `show ip arp` أو سجل التنبيهات لمعرفة عناوين MAC المتنازعة ثم تتبعها عبر `show mac address-table`.',
      ],
      verify: 'show ip arp ; show mac address-table address <mac>',
    ),
    // 30. Red link / L1 cable issue
    _ArabicEntry(
      id: 'red-link',
      topicIds: ['red-link', 'link-down', 'crossover', 'cable'],
      keywords: [
        'red link',
        'link down',
        'crossover',
        'مثلث أحمر',
        'كروس اوفر',
        'مفصول',
      ],
      title: 'علاج انقطاع الرابط الفيزيائي (Link Down / مثلث أحمر)',
      explanation:
          'يدل الرابط المغلق على وجود واجهة مطفأة إدارياً، أو كابل غير مطابق (مثل ربط راوترين أو سويتشين قديمين بكابل Straight-Through بدل Crossover)، أو عدم تفعيل `clock rate` على وصلة Serial.',
      steps: [
        'شغّل واجهات الراوتر بأمر `no shutdown` (واجهات الراوترات مغلقة افتراضياً).',
        'استخدم كابل Crossover بين جهازين متشابهين (أو فعّل Auto-MDIX في العتاد الحديث).',
        'تأكد من تطابق السرعة وDuplex ونوع وحدة الألياف (SFP) على الطرفين.',
      ],
      cli: '''interface GigabitEthernet0/0
 no shutdown''',
      verify: 'show ip interface brief ; show interfaces status',
    ),
    // 31. MTU & MSS / PMTUD
    _ArabicEntry(
      id: 'mtu',
      topicIds: ['mtu', 'mss', 'pmtud', 'fragmentation'],
      keywords: ['mtu', 'mss', 'pmtud', 'تجزئة الحزم'],
      title: 'MTU و TCP MSS وتشخيص تعليق الصفحات الكبيرة',
      explanation:
          'إذا كانت حزم Ping الصغيرة تنجح بينما تتوقف اتصالات HTTPS أو نقل الملفات، فغالباً يوجد نفق (GRE/IPsec/PPPoE) يقلّص MTU الفعلي مع حجب رسائل ICMP Fragmentation Needed.',
      steps: [
        'اضبط `ip tcp adjust-mss 1360` أو `1400` داخل واجهات الأنفاق ليقلّ حجم المقطع من المنبع.',
        'تأكد من السماح برسائل ICMP Type 3 Code 4 عبر الجدران النارية لعمل PMTUD.',
      ],
      cli: '''interface Tunnel0
 ip mtu 1400
 ip tcp adjust-mss 1360''',
      verify: 'ping <target> size 1472 df-bit',
    ),
    // 32. QoS
    _ArabicEntry(
      id: 'qos',
      topicIds: ['qos', 'dscp', 'llq', 'bufferbloat'],
      keywords: ['qos', 'dscp', 'llq', 'جودة الخدمة', 'الازدحام'],
      title: 'جودة الخدمة (QoS) وحماية الصوت والفيديو عند الازدحام',
      explanation:
          'لا يصنع QoS سعة ترددية جديدة، بل يمنع تقطّع المكالمات وتطبيقات العمل الحرجة أثناء تشبّع الوصلة عبر تحديد الأولويات (LLQ) وتشكيل السرعة (Shaping).',
      steps: [
        'صنّف حركة الصوت إلى DSCP `EF (46)` واجعلها في صف الأولوية (`priority percent`).',
        'طبّق Traffic Shaping عند حدود خط ISP الأبطأ من سرعة المنفذ الفيزيائي حتى تدير طوابيرك بنفسك.',
      ],
      verify: 'show policy-map interface',
    ),
    // 33. Latency, Jitter & Slow network
    _ArabicEntry(
      id: 'latency-jitter',
      topicIds: ['slow-network', 'jitter', 'latency', 'iperf3'],
      keywords: [
        'jitter',
        'latency',
        'iperf',
        'slow',
        'بنج عالي',
        'تأخير',
        'بطء الشبكة',
        'بطيء',
      ],
      title: 'قياس وتشخيص التأخير والـ Jitter وبطء الشبكة',
      explanation:
          'التأخير المتذبذب (Jitter) وفقد الحزم ناتجان غالباً عن تشبع الـ Uplink، أو اختلاف Duplex (Half/Full)، أو أخطاء كابلات CRC، أو تداخل لاسلكي.',
      steps: [
        'قس العرض الترددي والـ Jitter فعلياً بين نقطتين بأداة `iperf3` (مع `-u` لاختبار UDP).',
        'افحص `show interfaces` للبحث عن ارتفاع عدادات CRC أو Input/Output Drops.',
        'نفّذ `mtr` أو `tracert` لتحديد القفزة التي يقفز عندها زمن الاستجابة.',
      ],
      verify:
          'iperf3 -c <server> -u -b 10M ; show interfaces | include errors|duplex',
    ),
    // 34. IPv6 Basics & Addressing
    _ArabicEntry(
      id: 'ipv6',
      topicIds: ['ipv6', 'eui-64', 'ndp'],
      keywords: ['ipv6', 'ndp', 'link-local'],
      title: 'أساسيات العنونة والتوجيه في IPv6',
      explanation:
          'يستخدم IPv6 عناوين بطول 128 بت مع ترويسة مبسطة، ويعتمد على ICMPv6/NDP بدلاً من ARP، وعلى عناوين Link-Local (`fe80::/10`) لبناء الجيران والمسارات.',
      steps: [
        'فعّل التوجيه بالأمر `ipv6 unicast-routing` قبل إعداد بروتوكولات IPv6.',
        'تأكد من مرور ICMPv6 (RS/RA/NS/NA) لأنه أساس اكتشاف الجيران والبوابة.',
      ],
      cli: '''ipv6 unicast-routing
interface GigabitEthernet0/0
 ipv6 address 2001:db8:10::1/64
 no shutdown''',
      verify: 'show ipv6 interface brief ; show ipv6 neighbors',
    ),
    // 35. SLAAC & DHCPv6
    _ArabicEntry(
      id: 'dhcpv6',
      topicIds: ['slaac', 'dhcpv6'],
      keywords: ['slaac', 'dhcpv6'],
      title: 'توزيع IPv6 التلقائي: SLAAC و DHCPv6',
      explanation:
          'يمكّن SLAAC الجهاز من توليد عنوانه عبر إعلانات الراوتر (RA)، بينما يُضاف Stateless DHCPv6 (`O flag`) لتمرير عنوان DNS أو Stateful DHCPv6 (`M flag`) للتحكم الكامل بالعناوين.',
      steps: [
        'اضبط `ipv6 nd other-config-flag` مع SLAAC إذا أردت تمرير DNS عبر DHCPv6 فقط.',
        'ملاحظة عملية: أجهزة Android تعتمد على SLAAC + RDNSS ولا تدعم Stateful DHCPv6.',
      ],
      cli: '''interface GigabitEthernet0/0
 ipv6 nd other-config-flag
 ipv6 dhcp server LAN-V6''',
      verify: 'show ipv6 interface ; show ipv6 dhcp pool',
    ),
    // 36. OSPFv3
    _ArabicEntry(
      id: 'ospfv3',
      topicIds: ['ospfv3'],
      keywords: ['ospfv3'],
      title: 'بروتوكول OSPFv3 لتوجيه IPv6',
      explanation:
          'يعمل OSPFv3 مباشرة فوق IPv6 ويفعَّل على مستوى كل واجهة (`ipv6 ospf <pid> area <id>`) مع بقاء `router-id` بصيغة 32 بت.',
      steps: [
        'شغّل `ipv6 unicast-routing` واضبط `router-id` يدوياً إذا لم توجد عناوين IPv4 على الراوتر.',
        'فعّل OSPFv3 تحت كل واجهة مشاركة بنفس رقم المنطقة.',
      ],
      cli: '''ipv6 unicast-routing
ipv6 router ospf 1
 router-id 1.1.1.1
interface GigabitEthernet0/0
 ipv6 ospf 1 area 0''',
      verify: 'show ipv6 ospf neighbor ; show ipv6 route ospf',
    ),
    // 37. IPsec Site-to-Site VPN
    _ArabicEntry(
      id: 'ipsec-vpn',
      topicIds: ['vpn', 'ipsec', 'site-to-site-vpn'],
      keywords: ['ipsec', 'vpn', 'ike', 'site-to-site'],
      title: 'ربط الفروع عبر IPsec Site-to-Site VPN',
      explanation:
          'يؤمّن نفق IPsec حركة البيانات بين فرعين عبر الإنترنت في مرحلتين: Phase 1 (IKE للمصادقة وتبادل المفاتيح) وPhase 2 (IPsec لتشفير الحزم).',
      steps: [
        'طابق إعدادات التشفير والـ Hash والـ DH Group والـ Pre-Shared Key تماماً على الطرفين.',
        'استثنِ حركة النفق من NAT (`NAT Exempt`) حتى لا تُترجم العناوين قبل دخولها للـ Crypto Map.',
      ],
      verify: 'show crypto isakmp sa ; show crypto ipsec sa',
    ),
    // 38. GRE Tunnel
    _ArabicEntry(
      id: 'gre',
      topicIds: ['gre', 'gre-over-ipsec'],
      keywords: ['gre'],
      title: 'أنفاق GRE لنقل البروتوكولات الديناميكية',
      explanation:
          'يغلّف نفق GRE حزم IP ورسائل Multicast مما يتيح تشغيل OSPF/EIGRP بين فروع متباعدة، لكنه غير مشفر ما لم يُغلف داخل IPsec.',
      steps: [
        'اضبط `tunnel source` و`tunnel destination` وعنوان النفق، مع خفض `ip mtu 1400` و`adjust-mss`.',
        'تجنب الإعلان عن عنوان الـ Tunnel destination نفسه عبر النفق لمنع التكرار (Recursive Routing).',
      ],
      cli: '''interface Tunnel0
 ip address 172.16.0.1 255.255.255.252
 tunnel source GigabitEthernet0/0
 tunnel destination 203.0.113.2
 ip mtu 1400''',
      verify: 'show interface Tunnel0 ; show ip route',
    ),
    // 39. WireGuard
    _ArabicEntry(
      id: 'wireguard',
      topicIds: ['wireguard'],
      keywords: ['wireguard', 'واير جارد'],
      title: 'شبكة WireGuard VPN الحديثة',
      explanation:
          'يقدم WireGuard نفق VPN فائق الخفة والسرعة عبر UDP باستخدام مفاتيح عامة/خاصة واضحة، ويعتمد على `AllowedIPs` لتحديد التوجيه والتحكم بالوصول.',
      steps: [
        'افتح منفذ UDP (افتراضياً 51820) على الجدار الناري في جهة الخادم.',
        'حدد الشبكات المسموحة بدقة في `AllowedIPs` وفعّل `PersistentKeepalive = 25` عند العمل خلف NAT.',
      ],
      verify: 'wg show',
    ),
    // 40. Firewall & DMZ
    _ArabicEntry(
      id: 'firewall-dmz',
      topicIds: ['firewall', 'dmz', 'asa'],
      keywords: ['firewall', 'dmz', 'asa', 'جدار ناري', 'فايروول'],
      title: 'الجدران النارية وتصميم منطقة DMZ',
      explanation:
          'يفصل الجدار الناري الشبكة الموثوقة (Inside) عن الإنترنت (Outside) وعن منطقة الخوادم المعرّضة (DMZ) عبر فحص الحالة (Stateful Inspection).',
      steps: [
        'تُوضع خوادم الويب والبريد العامة في DMZ مع منع بدئها لأي اتصال نحو شبكة الموظفين الداخلية.',
        'أغلق الإدارة من الخارج واقتصر الوصول عليها عبر VPN أو شبكة إدارة معزولة.',
      ],
      verify: 'show xlate ; show access-list ; show conn',
    ),
    // 41. ZTNA & 802.1X NAC
    _ArabicEntry(
      id: 'ztna-8021x',
      topicIds: ['ztna', '802.1x', 'nac', 'radius'],
      keywords: ['ztna', '802.1x', 'nac', 'radius', 'tacacs', 'ise'],
      title: 'التحكم بالوصول للشبكة (802.1X / NAC و ZTNA)',
      explanation:
          'يتحقق 802.1X من هوية الجهاز أو المستخدم عبر خادم RADIUS قبل فتح منفذ السويتش أو الواي فاي، بينما يطبق ZTNA مبدأ عدم الثقة التلقائية لكل تطبيق وجلسة.',
      steps: [
        'اختبر 802.1X أولاً في وضع المراقبة (`monitor mode`) قبل المنع لتفادي عزل الطابعات والأجهزة الطبية.',
        'استخدم TACACS+ لإدارة صلاحيات الأوامر على أجهزة الشبكة وRADIUS لمصادقة المستخدمين والواي فاي.',
      ],
      verify: 'show authentication sessions',
    ),
    // 42. Wi-Fi, WPA2/WPA3, Roaming & RF
    _ArabicEntry(
      id: 'wifi',
      topicIds: ['wifi', 'wlan', 'wpa2', 'wpa3', 'roaming'],
      keywords: ['wifi', 'wlan', 'ssid', 'wpa2', 'wpa3', 'واي فاي', 'لاسلكي'],
      title: 'تصميم وتأمين الشبكات اللاسلكية (Wi-Fi)',
      explanation:
          'يعتمد استقرار الواي فاي على التوزيع المدروس للقنوات غير المتداخلة (1، 6، 11 في 2.4GHz و5GHz بقنوات 20/40MHz)، مع خفض قدرة البث عند تعدد نقاط الوصول لتحسين التجوال.',
      steps: [
        'استخدم WPA2-AES أو WPA3 وتجنب WEP/TKIP تماماً.',
        'اعزل شبكة الضيوف (`Guest Wi-Fi`) في VLAN منفصلة مع Client Isolation.',
        'عند التغطية الكبيرة اضبط 802.11r/k/v لتحسين انتقال الأجهزة أثناء الحركة.',
      ],
      verify: 'show wireless client summary',
    ),
    // 43. SNMP
    _ArabicEntry(
      id: 'snmp',
      topicIds: ['snmp'],
      keywords: ['snmp'],
      title: 'المراقبة الشبكية عبر SNMP',
      explanation:
          'يسمح SNMP لأنظمة المراقبة بقراءة عدادات الواجهات والمعالج واستقبال تنبيهات الأعطال (Traps).',
      steps: [
        'اعتمد SNMPv3 المشفر والمصادق عليه، أو قيد SNMPv2c بمجتمع للقراءة فقط مع ACL لإدارة الشبكة.',
        'غيّر القيم الافتراضية مثل `public` و`private` فوراً.',
      ],
      cli: '''access-list 99 permit 10.0.50.10
snmp-server group MONGRP v3 priv
snmp-server user monuser MONGRP v3 auth sha AuthPass1 priv aes 128 PrivPass1 access 99''',
      verify: 'show snmp',
    ),
    // 44. Syslog
    _ArabicEntry(
      id: 'syslog',
      topicIds: ['syslog', 'logging'],
      keywords: ['syslog', 'logging', 'سيسلوج'],
      title: 'جمع السجلات المركزية عبر Syslog',
      explanation:
          'يرسل Syslog تنبيهات تغير الحالة والأخطاء والأمان إلى خادم مركزي عبر UDP 514 لكي لا تضيع عند إعادة تشغيل الجهاز.',
      steps: [
        'فعّل الطوابع الزمنية بالأمر `service timestamps log datetime msec` ووجّه السجلات عبر واجهة ثابتة (Loopback).',
        'اضبط مستوى التسجيل المناسب مثل `informational` أو `warnings` لتفادي الإغراق.',
      ],
      cli: '''service timestamps log datetime msec
logging host 10.0.50.10
logging trap informational
logging source-interface Loopback0''',
      verify: 'show logging',
    ),
    // 45. NTP
    _ArabicEntry(
      id: 'ntp',
      topicIds: ['ntp'],
      keywords: ['ntp', 'تزامن الوقت'],
      title: 'مزامنة الوقت بالشبكة عبر NTP',
      explanation:
          'توحيد الوقت عبر NTP ضروري لقراءة سجلات Syslog وصلاحية شهادات TLS/IPsec والمقارنة الزمنية أثناء الحوادث.',
      steps: [
        'وجّه الأجهزة إلى مصدرين موثوقين داخل الشبكة، واضبط المنطقة الزمنية الصحيحة.',
        'تحقق من تزامن الساعة (`stratum`) وعدم انحرافها عن المرجع.',
      ],
      cli: '''ntp server 10.0.50.5
clock timezone AST 3 0''',
      verify: 'show ntp status ; show ntp associations',
    ),
    // 46. CDP & LLDP
    _ArabicEntry(
      id: 'cdp-lldp',
      topicIds: ['cdp', 'lldp'],
      keywords: ['cdp', 'lldp', 'الجيران بالطبقة الثانية'],
      title: 'اكتشاف الأجهزة المتجاورة عبر CDP و LLDP',
      explanation:
          'تكتشف بروتوكولات CDP (لأجهزة Cisco) وLLDP (القياسي متعدد المصنّعين) اسم الجهاز المجاور ورقم المنفذ المتصل مباشرة في الطبقة الثانية دون الحاجة لعناوين IP.',
      steps: [
        'استفد منها داخل الشبكة الداخلية لرسم المخطط والتأكد من الكابلات.',
        'أوقفها على المنافذ الخارجية المتصلة بالإنترنت أو بأطراف غير موثوقة (`no cdp enable`).',
      ],
      cli: '''lldp run''',
      verify: 'show cdp neighbors detail ; show lldp neighbors',
    ),
    // 47. VXLAN & EVPN
    _ArabicEntry(
      id: 'vxlan-evpn',
      topicIds: ['vxlan', 'evpn', 'anycast-gateway'],
      keywords: ['vxlan', 'evpn', 'anycast gateway'],
      title: 'بنية مراكز البيانات: VXLAN و BGP EVPN',
      explanation:
          'تغلّف تقنية VXLAN إطارات Layer 2 داخل UDP لنقل الشبكات الافتراضية فوق شبكة Layer 3 مرنة (Spine-Leaf)، بينما يوزع EVPN عناوين MAC وIP عبر BGP بدون إغراق غير ضروري.',
      steps: [
        'تُستخدم VNI بطول 24 بت لتخطي حدود 4094 VLAN التقليدية.',
        'تعتمد البنية على Underlay سريع بـ OSPF/eBGP مع MTU مرتفع (Jumbo Frames 9216).',
      ],
      verify: 'show nve peers ; show bgp l2vpn evpn summary',
    ),
    // 48. MPLS & VRF
    _ArabicEntry(
      id: 'mpls-vrf',
      topicIds: ['mpls', 'vrf', 'l3vpn'],
      keywords: ['mpls', 'vrf', 'l3vpn'],
      title: 'تقنية MPLS و VRF لعزل المسارات',
      explanation:
          'تُعزل الجداول التوجيهية لنفس الراوتر عبر VRF (مثل فصل شبكة الضيوف والإدارة والعملاء)، بينما ينقل MPLS الحزم عبر تبديل الوسوم (Labels) بسرعة وجودة عالية.',
      steps: [
        'تأكد من تطابق VRF المعرّفة على الواجهات وإضافة `vrf` داخل أوامر `ping` و`show ip route`.',
        'فعّل LDP وتطابق مسارات `/32` Loopback لنجاح MPLS LSP.',
      ],
      verify: 'show ip route vrf <name> ; show mpls ldp neighbor',
    ),
    // 49. SD-WAN
    _ArabicEntry(
      id: 'sd-wan',
      topicIds: ['sd-wan', 'sdwan'],
      keywords: ['sd-wan', 'sdwan'],
      title: 'الشبكات الواسعة المعرّفة برمجياً (SD-WAN)',
      explanation:
          'تفصل SD-WAN لوحة التحكم المركزية عن وصلات النقل (MPLS + فايبر + 5G)، وتوجّه كل تطبيق آلياً على المسار الأفضل حسب التأخير وفقد الحزم.',
      steps: [
        'اجمع بين وصلتي إنترنت/MPLS مختلفتي المسار الفيزيائي لتحقيق High Availability حقيقي.',
        'قِس SLA باستمرار بدلاً من الاعتماد فقط على حالة Link Up/Down.',
      ],
    ),
    // 50. Wireshark & tcpdump
    _ArabicEntry(
      id: 'packet-capture',
      topicIds: ['wireshark', 'tcpdump', 'pcap', 'span'],
      keywords: ['wireshark', 'tcpdump', 'pcap', 'وايرشارك', 'التقاط الحزم'],
      title: 'تحليل الحزم عبر Wireshark و tcpdump و SPAN',
      explanation:
          'يحسم التقاط الحزم الخلاف بين مشكلة الشبكة ومشكلة التطبيق بإظهار ما أُرسل ووصل فعلياً على السلك.',
      steps: [
        'على السويتش انسخ حركة المنفذ نحو جهاز التحليل عبر `monitor session` (SPAN).',
        'استخدم فلاتر دقيقة مثل `tcp.analysis.retransmission` أو `tls.handshake` في Wireshark، أو `-ni any port 443` في `tcpdump`.',
      ],
      cli: '''monitor session 1 source interface FastEthernet0/1
monitor session 1 destination interface FastEthernet0/24''',
      verify: 'tcpdump -ni eth0 host <ip> and port 443',
    ),
    // 51. Kubernetes CNI & Linux Networking
    _ArabicEntry(
      id: 'cni-linux',
      topicIds: ['cni', 'netplan', 'iptables', 'nftables'],
      keywords: ['cni', 'kubernetes', 'netplan', 'iptables', 'nftables'],
      title: 'شبكات Linux و Kubernetes CNI',
      explanation:
          'تدير إضافات CNI (مثل Calico/Cilium/Flannel) عنونة الحاويات (Pods) وتوجيهها عبر veth وbridges أو BGP/eBPF، بينما يدير `netplan` و`nftables`/`iptables` الواجهات والجدران النارية في Linux.',
      steps: [
        'تحقق دائماً من عدم تداخل Pod CIDR وService CIDR مع شبكة المضيفين الفعلية.',
        'راجع `ip route` و`ip rule` و`nft list ruleset` عند فقد الاتصال من حاوية أو خادم Linux.',
      ],
      verify: 'ip addr ; ip route ; nft list ruleset',
    ),
    // 52. Loopback interfaces
    _ArabicEntry(
      id: 'loopback',
      topicIds: ['loopback'],
      keywords: ['loopback', 'loopback0'],
      title: 'واجهات Loopback الافتراضية واستقرار التوجيه',
      explanation:
          'واجهة Loopback هي واجهة برمجية تبقى Up طالما الجهاز يعمل، ما يجعلها المثالية لـ Router-ID في OSPF/BGP وإدارة الجهاز وعنوان Syslog/iBGP.',
      steps: [
        'استخدم قناع `/32` (`255.255.255.255`) وأعلن عنها في التوجيه الداخلي.',
      ],
      cli: '''interface Loopback0
 ip address 10.255.255.1 255.255.255.255''',
      verify: 'show ip interface brief Loopback0',
    ),
    // 53. Network Documentation & IPAM / Rack
    _ArabicEntry(
      id: 'documentation',
      topicIds: ['network-documentation', 'ipam', 'rack-elevation'],
      keywords: ['document', 'ipam', 'rack', 'توثيق', 'توثيق الشبكة'],
      title: 'توثيق الشبكة وخطة العناوين (IPAM / Rack Elevation)',
      explanation:
          'يقلل التوثيق الواضح زمن حل الأعطال والأخطاء البشرية، ويقوم على ثلاث ركائز: جدول IP/VLAN، مصفوفة الكابلات والمنافذ، ومخطط الترتيب داخل الخزانة (Rack).',
      steps: [
        'سجّل لكل VLAN: الرقم، الاسم، النطاق (CIDR)، البوابة، ونطاق الاستثناء في DHCP.',
        'وثّق كل وصلة بالطرفين والمنافذ والسرعة/الكابل والـ Native/Allowed VLANs.',
        'حدّث التوثيق مباشرة بعد كل تغيير كجزء أساسي من خطة الصيانة.',
      ],
    ),
    // 54. Backup & Rollback
    _ArabicEntry(
      id: 'backup-rollback',
      topicIds: ['backup-config', 'rollback', 'maintenance'],
      keywords: [
        'rollback',
        'backup',
        'startup-config',
        'نسخ احتياطي',
        'تراجع',
      ],
      title: 'النسخ الاحتياطي والتراجع الآمن قبل التعديلات',
      explanation:
          'لا تبدأ أي تعديل حرج دون نسخة من `running-config` ومخرجات الحالة الأساسية، مع آلية تراجع زمنية تحميك من فقد الاتصال عن بُعد.',
      steps: [
        'احفظ التغييرات في الذاكرة غير المتطايرة بـ `copy running-config startup-config`.',
        'عند العمل عن بُعد جدوِل `reload in 10` قبل تجربة تغييرات حرجة ثم ألغِها بـ `reload cancel` بعد التحقق.',
      ],
      verify: 'show archive ; copy running-config startup-config',
    ),
    // 55. VoIP & One-Way Audio
    _ArabicEntry(
      id: 'voip-one-way',
      topicIds: ['voip', 'one-way-audio', 'sip', 'rtp'],
      keywords: ['voip', 'one way', 'one-way', 'sip', 'صوت باتجاه واحد'],
      title: 'تشخيص انقطاع الصوت في اتجاه واحد (VoIP One-Way Audio)',
      explanation:
          'ينجح تأسيس المكالمة عبر SIP بينما يفشل صوت RTP في اتجاه واحد غالباً بسبب NAT أو عدم تطابق Routing/ACL للعودة على منافذ UDP العالية.',
      steps: [
        'تأكد من مرور حزم UDP في نطاق منافذ RTP بين الشبكتين دون حجب ACL أحادي الاتجاه.',
        'تحقق من وجود Voice VLAN منفصلة وأولوية QoS على منافذ الهواتف.',
      ],
      verify: 'show policy-map interface ; show ip nat translations',
    ),
    // 56. PoE Budget & AP/Camera Sizing
    _ArabicEntry(
      id: 'poe',
      topicIds: ['poe', 'poe-switches'],
      keywords: ['poe', 'power inline', 'كاميرات', 'طاقة عبر الإيثرنت'],
      title: 'تخطيط طاقة PoE ونقاط الوصول والكاميرات',
      explanation:
          'تستهلك كل نقطة وصول أو كاميرا قدراً محدداً من الطاقة (15.4W لـ 802.3af، و30W لـ PoE+ 802.3at)، ويجب ألا يتجاوز مجموع الاستهلاك الفعلي 80% من ميزانية السويتش.',
      steps: [
        'تحقق من ميزانية السويتش الإجمالية (Total PoE Budget) وليس فقط عدد المنافذ الداعمة لـ PoE.',
        'اعزل كاميرات المراقبة وجهاز NVR في VLAN مستقلة محمية بـ ACL.',
      ],
      verify: 'show power inline',
    ),
    // 57. Router vs Switch vs Hub
    _ArabicEntry(
      id: 'devices-comparison',
      topicIds: ['router-vs-switch', 'hub-vs-switch'],
      keywords: ['hub', 'موزع', 'الفرق بين راوتر وسويتش'],
      title: 'الفرق بين Hub و Switch و Router',
      explanation:
          'يبث Hub الإشارة لكل المنافذ (الطبقة الأولى)، ويوجه Switch الإطارات بالـ MAC داخل نفس الشبكة (الطبقة الثانية)، بينما يوجّه Router الحزم بالـ IP بين شبكات مختلفة (الطبقة الثالثة).',
      steps: [
        'استخدم Switch لربط أجهزة الشبكة الواحدة وبناء VLANs.',
        'استخدم Router لربط الشبكات الفرعية ببعضها وبالإنترنت وتطبيق التوجيه والـ NAT.',
      ],
    ),
    // 58. PPP & CHAP
    _ArabicEntry(
      id: 'ppp',
      topicIds: ['ppp', 'pppoe', 'chap'],
      keywords: ['ppp', 'pppoe', 'chap'],
      title: 'إعداد تغليف PPP والمصادقة عبر CHAP',
      explanation:
          'يُستخدم PPP (وPPPoE لدى مزودي الخدمة) على الوصلات التسلسلية والمودم لتوفير مصادقة آمنة عبر CHAP وضغط وفحص جودة الوصلة.',
      steps: [
        'تأكد من تطابق `username <remote_hostname> password <same_secret>` بين الطرفين.',
      ],
      cli: '''username R2 password SecretKey
interface Serial0/0/0
 encapsulation ppp
 ppp authentication chap''',
      verify: 'show interfaces Serial0/0/0',
    ),
    // 59. Reverse DNS & SMTP / HTTPS server services
    _ArabicEntry(
      id: 'server-services',
      topicIds: ['server-panels', 'http', 'https', 'ftp', 'tftp'],
      keywords: ['http', 'https', 'ftp', 'tftp', 'smtp'],
      title: 'ضبط خدمات الخوادم (HTTP/HTTPS/DNS/FTP/TFTP)',
      explanation:
          'في Packet Tracer تُفعّل خدمات الخوادم من تبويب Services داخل Server-PT مع التأكد من ضبط IP وقناع الشبكة والبوابة الافتراضية للخادم نفسه.',
      steps: [
        'تحقق من تشغيل الخدمة المطلوبة (On) وإضافة السجلات أو الحسابات اللازمة.',
        'تأكد من فتح المنفذ المطلوب إذا كان الخادم خلف Firewall أو ACL.',
      ],
    ),
    // 60. DDoS / uRPF / Control Plane Protection (CoPP)
    _ArabicEntry(
      id: 'copp-urpf',
      topicIds: ['ddos', 'copp', 'urpf'],
      keywords: [
        'ddos',
        'copp',
        'urpf',
        'control plane',
        'حماية معالج الراوتر',
      ],
      title: 'حماية مستوى التحكم (CoPP) و uRPF ومقاومة DDoS',
      explanation:
          'يحد CoPP معدل الحزم الموجهة لمعالج الراوتر (مثل SSH وOSPF وICMP) حتى لا ينهار التوجيه أثناء الفيضانات، بينما يرفض uRPF الحزم ذات المصدر المزور.',
      steps: [
        'اعطِ الأولوية القصوى لحزم البروتوكولات (BGP/OSPF) قبل خفض حد حركة ICMP المجهولة.',
        'استخدم uRPF Strict على الحواف ذات المسار الواحد، وLoose على الشبكات متعددة المسارات.',
      ],
      verify: 'show policy-map control-plane',
    ),
    // 61. BGP Route Selection & Administrative Distance
    _ArabicEntry(
      id: 'route-selection',
      topicIds: ['administrative-distance', 'longest-prefix'],
      keywords: ['administrative distance', 'المسافة الإدارية', 'أطول بادئة'],
      title: 'اختيار المسار: أطول بادئة ثم المسافة الإدارية',
      explanation:
          'يختار الراوتر أولاً القيد صاحب أطول قناع (Longest Prefix Match مثل /26 قبل /24) بغض النظر عن البروتوكول، وعند التساوي فقط يختار المسافة الإدارية الأقل.',
      steps: [
        'قيم المسافة الإدارية الافتراضية: Connected `0`، Static `1`، eBGP `20`، EIGRP `90`، OSPF `110`، RIP `120`، iBGP `200`.',
      ],
      verify: 'show ip route',
    ),
    // 62. Multicast / IGMP / PIM
    _ArabicEntry(
      id: 'multicast',
      topicIds: ['multicast', 'igmp', 'pim'],
      keywords: ['multicast', 'igmp', 'pim'],
      title: 'البث المتعدد (Multicast / IGMP / PIM)',
      explanation:
          'يوصل البث المتعدد (`224.0.0.0/4`) دفق الفيديو أو البيانات للمشتركين فقط بدلاً من إغراق الشبكة عبر IGMP عند السويتشات وPIM بين الراوترات.',
      steps: [
        'فعّل `ip multicast-routing` و`ip pim sparse-mode` على كل واجهة ترانزيت ومستخدمين، وحدد نقطة الالتقاء RP.',
        'تأكد من تفعيل IGMP Snooping مع وجود Querier داخل الـ VLAN.',
      ],
      verify: 'show ip mroute ; show ip pim neighbor',
    ),
    // 63. BFD & Fast Convergence
    _ArabicEntry(
      id: 'bfd',
      topicIds: ['bfd', 'fast-convergence'],
      keywords: ['bfd', 'التقارب السريع'],
      title: 'اكتشاف الأعطال السريع عبر BFD',
      explanation:
          'يكشف BFD تعطل المسار خلال أجزاء من الثانية (مثل 150ms) ويشعر OSPF وBGP فوراً دون استهلاك معالج الراوتر بتقليص مؤقتات Hello للبروتوكولات.',
      steps: ['فعّل BFD على وصلات الطرفين واربطه بتوجيه OSPF أو BGP.'],
      verify: 'show bfd neighbors',
    ),
    // 64. Config Audit & Hardening
    _ArabicEntry(
      id: 'config-audit',
      topicIds: ['audit', 'security-audit', 'تدقيق'],
      keywords: ['audit', 'hardening', 'تدقيق الإعدادات', 'فحص الأمان'],
      title: 'تدقيق أمان وإعدادات أجهزة الشبكة',
      explanation:
          'يرصد تدقيق الإعدادات الثغرات الشائعة قبل وقوع الحوادث: استخدام Telnet أو كلمات مرور غير مشفرة، ومنافذ غير محمية بـ BPDU Guard أو Port Security، وSNMP افتراضي.',
      steps: [
        'تأكد من `service password-encryption` و`enable secret` وإغلاق Telnet على VTY.',
        'فعّل SSHv2 وSyslog وNTP وDHCP Snooping وPort Security.',
        'تحقق من عدم ترك منافذ غير مستخدمة فعّالة أو ضمن VLAN 1.',
      ],
      verify: 'show running-config ; show interfaces status',
    ),
  ];
}
