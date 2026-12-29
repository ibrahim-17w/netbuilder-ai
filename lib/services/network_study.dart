import 'network_study_exam_evidence.dart';
import 'network_study_paired_evidence.dart';
import 'net_design_knowledge.dart';
import 'network_study_specialized_evidence.dart';
import 'network_study_diagnostics_followthrough.dart';
import 'network_study_managed_endpoints.dart';
import 'network_study_simulation_reasoning.dart';
import 'network_study_wan_resilience.dart';
import 'network_study_validation.dart';
import 'network_study_switching.dart';
import 'network_study_storage_networks.dart';
import 'network_study_physical.dart';
import 'network_study_observability.dart';
import 'network_study_multicast.dart';
import 'network_study_ipv6_transition.dart';
import 'network_study_industrial.dart';
import 'network_study_home_broadband.dart';
import 'network_study_datacenter.dart';
import 'network_study_boundary.dart';
import 'network_study_applications.dart';
import 'network_study_virtual.dart';
import 'network_study_transport.dart';
import 'network_study_provider.dart';
import 'network_study_campus.dart';
import 'network_study_design.dart';
import 'network_study_entry.dart';
import 'network_study_operational_edges.dart';
import 'network_study_beginner.dart';
import 'network_study_contextual.dart';
import 'network_study_contextual_rules.dart';
import 'network_study_fundamentals.dart';
import 'network_study_routing.dart';
import 'network_study_services.dart';
import 'network_study_operations.dart';
import 'network_study_wireless.dart';

/// Conservative offline lookup. Never changes plans, runs commands or searches
/// live devices. The caller decides whether a turn is an explanatory question.
class NetworkStudy {
  static final List<NetworkStudyEntry> entries =
      List.unmodifiable(<NetworkStudyEntry>[
        ...networkStudyFundamentals,
        ...networkStudyDesign,
        ...networkStudyRouting,
        ...networkStudyServices,
        ...networkStudyOperations,
        ...networkStudyWireless,
        ...networkStudyWanResilience,
        ...networkStudySimulationReasoning,
        ...networkStudyManagedEndpoints,
        ...networkStudyDiagnosticsFollowthrough,
        ...networkStudySpecializedEvidence,
        ...networkStudyExamEvidence,
        ...networkStudyPairedEvidence,
        ...networkStudyValidation,
        ...networkStudySwitching,
        ...networkStudyStorageNetworks,
        ...networkStudyPhysical,
        ...networkStudyObservability,
        ...networkStudyMulticast,
        ...networkStudyIpv6Transition,
        ...networkStudyIndustrial,
        ...networkStudyHomeBroadband,
        ...networkStudyDatacenter,
        ...networkStudyBoundary,
        ...networkStudyApplications,
        ...networkStudyTransport,
        ...networkStudyProvider,
        ...networkStudyCampus,
        ...networkStudyVirtual,
        ...networkStudyOperationalEdges,
        ...networkStudyBeginner,
        ...networkStudyContextual,
        for (final lesson in NetDesignKnowledge.lessons)
          NetworkStudyEntry(
            id: 'design:${lesson.id}',
            title: lesson.title,
            titleAr: lesson.titleAr,
            aliases: List.unmodifiable(lesson.aliases.split(';')),
            english: lesson.advice,
            arabic: lesson.adviceAr,
            sourceLabel: lesson.source,
          ),
      ]);

  // Stable lookup for builders that apply an evidence-backed design decision.
  static final Map<String, NetworkStudyEntry> _byId = {
    for (final entry in entries) entry.id: entry,
  };

  static NetworkStudyEntry? byId(String id) => _byId[id];

  static final _diacritics = RegExp(
    r'[\u0640\u064b-\u065f\u0670\u06d6-\u06ed]',
  );
  static final _word = RegExp(r'[a-z0-9]+|[\u0621-\u063a\u0641-\u064a]+');
  static final _question = RegExp(
    r'(^| )(what|why|how|explain|describe|difference|compare|define|ما|ماذا|ماهو|ماهي|كيف|لماذا|ليش|شو|اشرح|فرق|الفرق|عرف)( |$)',
  );
  static final _excluded = RegExp(
    r'(^| )(hack|exploit|payload|bypass|steal|crack|brute force|malware|phish|recipe|poem|اختراق|استغلال ثغره|تجاوز|سرقة|وصفة|قصيدة)( |$)',
  );

  static String _normalized(String value) {
    const source = 'اأإآٱىة٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    const target = 'ااااايه01234567890123456789';
    final cleaned = value.toLowerCase().replaceAll(_diacritics, '');
    final s = StringBuffer();
    for (var i = 0; i < cleaned.length; i++) {
      final pos = source.indexOf(cleaned[i]);
      s.write(pos < 0 ? cleaned[i] : target[pos]);
    }
    return _word.allMatches(s.toString()).map((m) => m[0]!).join(' ');
  }

  static final _catalog = [
    for (final entry in entries)
      (
        entry: entry,
        phrases: {
          for (final alias in [...entry.aliases, entry.title, entry.titleAr])
            _normalized(alias),
        }.where((phrase) => phrase.contains(' ')).toList(growable: false),
      ),
  ];

  // Only inspect aliases beginning with a token pair present in the query.
  // Keeping the exact phrase/ranking rules makes the larger list cheaper
  // without treating near matches as facts.
  static final _byPrefix = _makePrefixIndex();

  static Map<String, List<(String, NetworkStudyEntry, int)>>
  _makePrefixIndex() {
    final index = <String, List<(String, NetworkStudyEntry, int)>>{};
    for (final item in _catalog) {
      for (final phrase in item.phrases) {
        final tokens = phrase.split(' ');
        final prefix = tokens.take(2).join(' ');
        final score = tokens.length * 100 + phrase.length;
        index.putIfAbsent(prefix, () => []).add((phrase, item.entry, score));
      }
    }
    return index;
  }

  // Only an explicit explanation whose entire topic is a unique catalog alias
  // can take precedence over the general conversational heuristics.
  static final _exactPhrases = <String, NetworkStudyEntry?>{
    for (final item in _catalog)
      for (final phrase in item.phrases) phrase: item.entry,
  };
  static final _ambiguousPhrases = <String>{
    for (final item in _catalog)
      for (final phrase in item.phrases)
        if (_exactPhrases[phrase]?.id != item.entry.id) phrase,
  };
  static final _explicitExplain = RegExp(
    r'^(?:please )?(?:explain|describe|define|\u0627\u0634\u0631\u062d|\u0648\u0636\u062d) (.+)$',
  );

  static String? explainExact(String raw, {required bool arabic}) {
    final entry = exactEntry(raw);
    return arabic ? entry?.arabic : entry?.english;
  }

  static NetworkStudyEntry? exactEntry(String raw) {
    if (raw.length > 330 || raw.contains('\n')) return null;
    final query = _normalized(raw);
    if (_excluded.hasMatch(query)) return null;
    final phrase = _explicitExplain.firstMatch(query)?[1];
    if (phrase != null) {
      return _ambiguousPhrases.contains(phrase) ? null : _exactPhrases[phrase];
    }
    // A question that is itself a whole alias owns the turn as much as
    // "explain <alias>" does. The keyword rules would otherwise answer it:
    // "Why does an IPv6 delegated prefix rotate ...?" met a three-word rule
    // for the generic prefix-delegation entry.
    if (!_question.hasMatch(query) || _ambiguousPhrases.contains(query)) {
      return null;
    }
    return _exactPhrases[query];
  }

  // Narrow question-only triggers for phrases users naturally put apart.
  // They reference reviewed entries; they neither score a planning request
  // nor infer the actual state of devices from the wording alone.
  static final _operationalQuestion = RegExp(
    r'^(why|what|how|can|could|does|do|is|are|should|which|who|will|explain|define|ليش|كيف|شو|هل|ماذا|لماذا|من|اي|ما|اشرح)( |$)',
  );
  static final _operationalAction = RegExp(
    r'^(?:(?:please|(?:can|could|would) you|i want you to) )?(?:build|create|make|configure|deploy|export|install|set|change|repair|fix|delete|apply|enable|disable|add|remove|connect|reboot|unplug|move|اعمل|اعمللي|اصنع|ابني|ابن|انشئ|جهز|اضبط|ثبت|غير|حذف|صلح|احذف|فعل|عطل|اضف)( |$)',
  );
  static const _operationalQuestions = <(String, List<List<String>>)>[
    (
      'begin-hidden-ssid-not-security',
      [
        ['hiding', 'hide', 'hidden', 'اخفاء'],
        ['wifi name', 'wi fi name', 'ssid', 'اسم الشبكة'],
        ['wpa', 'wpa2', 'wpa3', 'safe', 'security', 'secure', 'حماية'],
      ],
    ),
    (
      'begin-router-admin-is-not-for-guests',
      [
        ['router', 'راوتر', 'الراوتر'],
        ['settings page', 'admin page', 'management'],
        ['who', 'who should', 'who can', 'allowed', 'مين'],
      ],
    ),
    (
      'begin-isp-outage-before-changing-router',
      [
        ['isp', 'provider', 'مزود'],
        ['internet light', 'wan light', 'internet indicator', 'لمبة الانترنت'],
        ['status', 'report', 'tell', 'off', 'انطفات'],
      ],
    ),
    (
      'begin-desktop-to-switch-copper-lab',
      [
        ['packet tracer', 'lab', 'مختبر'],
        ['pc', 'desktop', 'حاسوب'],
        ['switch', 'سويتش'],
        ['cable', 'straight through', 'كيبل', 'كابل'],
      ],
    ),
    (
      'begin-test-backup-link-before-relying',
      [
        [
          'backup internet',
          'backup link',
          'second isp',
          'خط احتياطي',
          'الخط الاحتياطي',
        ],
        ['test', 'verify', 'depend', 'rely', 'جربته', 'اتأكد', 'اعتمد'],
      ],
    ),
    (
      'begin-switch-does-not-usually-lease-ip',
      [
        ['switch', 'swich', 'سويتش', 'السويتش'],
        ['dhcp', 'lease ip', 'leases ip', 'عناوين dhcp'],
        ['by itself', 'on its own', 'give out', 'router', 'الراوتر', 'لحاله'],
      ],
    ),
    (
      'begin-switch-ports-not-isp-speed',
      [
        ['switch', 'ethernet', 'lan sockets'],
        [
          'number five',
          'out of ports',
          'out of lan sockets',
          'no more lan sockets',
          'more ports',
          'increase the speed',
          'internet plan',
          'extra socket',
        ],
        ['router', 'internet', 'isp'],
      ],
    ),
    (
      'begin-beginner-switch-loop',
      [
        ['switch'],
        ['back into itself', 'its own port', 'same switch'],
        ['cable', 'wire', 'ethernet'],
      ],
    ),
    (
      'begin-printer-reservation-not-random',
      [
        ['printer', 'printers', 'الطابعة'],
        [
          'address',
          'same ip',
          'manual ip',
          'static ip',
          'reservation',
          'عنوان ثابت',
        ],
        ['keep', 'set aside', 'reserved', 'dhcp', 'random', 'محجوز'],
      ],
    ),
    (
      'begin-same-network-no-gateway',
      [
        ['default gateway', 'البوابة الافتراضية'],
        ['same local subnet', 'same subnet', 'same lan', 'نفس الشبكة'],
        ['talking', 'communicate', 'what does', 'talk', 'اتصال'],
      ],
    ),
    (
      'begin-vlan-vs-subnet-basics',
      [
        ['vlan', 'vlans'],
        ['ip ranges', 'ip subnet', 'subnets', 'مدى ip', 'شبكات فرعية'],
        ['difference', 'different', 'فرق', 'الفرق'],
      ],
    ),
    (
      'begin-interruptions-payment-start-safe',
      [
        ['router', 'gateway', 'الراوتر'],
        ['unplug', 'reboot', 'restart', 'افصل'],
        ['payment', 'tills', 'cash register', 'pos', 'كاشير', 'الدفع'],
      ],
    ),
    (
      'begin-wired-down-wifi-still-working',
      [
        [
          'wired desktops',
          'wired pcs',
          'wired devices',
          'الأجهزة السلكية',
          'الاجهزة السلكية',
        ],
        ['wifi', 'wi fi', 'واي فاي', 'الواي فاي', 'والواي فاي'],
        ['down', 'still work', 'still works', 'فصلت', 'شغال'],
      ],
    ),
    (
      'begin-one-site-isnt-whole-network',
      [
        ['one website', 'one site', 'one page', 'موقع واحد'],
        [
          'other sites',
          'everything else',
          'others work',
          'الباقي طبيعي',
          'والباقي طبيعي',
          'باقي المواقع',
        ],
        ['reset', 'factory reset', 'إعادة ضبط', 'اعادة ضبط'],
      ],
    ),
    (
      'begin-before-moving-network-meter',
      [
        ['moving', 'move', 'new office', 'rack', 'نقل المكتب'],
        [
          'record',
          'diagram',
          'photos',
          'take photos',
          'label',
          'document',
          'مخطط',
        ],
        ['before', 'what can', 'give', 'cables', 'business', 'قبل'],
      ],
    ),
    (
      'begin-dhcp-laptop-lease-basics',
      [
        ['dhcp'],
        [
          'new laptops',
          'new computers',
          'after adding',
          'a practice lab',
          'عنوان تلقائي',
        ],
        [
          'what does',
          'what s',
          'what should',
          'wat does',
          'one simple test',
          'ليش',
          'شو',
        ],
      ],
    ),
    (
      'begin-first-office-gear',
      [
        [
          'office',
          'company',
          'business',
          'employes',
          'employees',
          'مكتب',
          'شركة',
        ],
        [
          'network stuff',
          'network equipment',
          'gear',
          'معدات',
          'separate router',
          'need a separate',
          'isp box',
          'swich',
          'need equipment',
        ],
        [
          'move in',
          'before',
          'employees',
          'employes',
          'staff',
          'people',
          'laptops',
          'لابتوبات',
          'موظف',
          'موظفين',
        ],
      ],
    ),
    (
      'begin-ont-wan-edge-lan',
      [
        ['ont', 'wan socket', 'wan port', 'modem', 'wan', 'modm'],
        [
          'plug',
          'socket',
          'lan',
          'router',
          'isp box',
          'what do',
          'فرق',
          'منفذ',
        ],
      ],
    ),
    (
      'begin-office-wall-jack-patch-to-switch',
      [
        [
          'patch panel',
          'wall jack',
          'wall socket',
          'ethernet jacks',
          'wall outlet',
          'مقبس الحائط',
        ],
        [
          'switch',
          'other end',
          'what is the purpose',
          'what do i connect',
          'patch',
          'purpose',
          'evidence',
          'work',
          'مقابل',
        ],
      ],
    ),
    (
      'begin-poe-injector-basic-path',
      [
        ['poe injector', 'حاقن poe'],
        ['what', 'how', 'data', 'power', 'access point', 'شرح'],
      ],
    ),
    (
      'begin-guest-internet-not-office-devices',
      [
        [
          'guest',
          'visitors',
          'customers',
          'زباين',
          'الزباين',
          'للزباين',
          'الضيف',
          'الضيوف',
        ],
        [
          'wifi',
          'wi fi',
          'internet',
          'network',
          'vlan',
          'واي فاي',
          'شبكة',
          'الشبكة',
          'شبكتين',
          'انترنت',
          'وشبكة',
        ],
        [
          'staff',
          'printer',
          'payment',
          'tills',
          'pos',
          'different',
          'isolate',
          'separate',
          'routers',
          'password',
          'الطابعة',
          'كاشير',
          'الموظفين',
          'نفصلهم',
        ],
      ],
    ),
    (
      'begin-managed-unmanaged-switch-roles',
      [
        ['managed switch', 'unmanaged', 'السويتش المدار'],
        ['unmanaged', 'difference', 'what can', 'different', 'الفرق'],
      ],
    ),
    (
      'begin-multi-floor-access-point-placement',
      [
        [
          'coverage',
          'weak wifi',
          'closet',
          'cupboard',
          'two floors',
          'through two walls',
          'garden',
          'إشارة',
          'اشارة',
          'الإشارة',
          'الاشارة',
          'الغرفة',
          'mesh',
        ],
        ['wifi', 'wi fi', 'access point', 'mesh', 'wireless', 'نقطة', 'مقوي'],
        [
          'floor',
          'floors',
          'signal',
          'walls',
          'isp',
          'ethernet',
          'cable',
          'speed',
          'router',
          'mesh',
          'الراوتر',
          'مقوي',
          'wired',
        ],
      ],
    ),
    (
      'begin-wifi-associated-wan-missing',
      [
        ['wifi', 'wi fi', 'واي فاي', 'اللاسلكية'],
        [
          'connected without internet',
          'no internet',
          'full bars',
          'full siggnal',
          'power problem',
          'الإنترنت نفسه',
          'الانترنت نفسه',
        ],
        [
          'phone',
          'laptop',
          'internet',
          'power',
          'upstream',
          'الإنترنت',
          'الانترنت',
          'الجهاز',
        ],
      ],
    ),
    (
      'begin-office-upload-vs-latency',
      [
        [
          'upload',
          'upstream',
          'send big videos',
          'backup',
          'ترتفع',
          'رفع',
          'نسخة احتياطية',
        ],
        ['calls', 'call', 'video', 'videos', 'backup', 'مكالمات', 'المكالمات'],
        [
          'plan',
          '300',
          'during',
          'day',
          'slow',
          'sending',
          'آداء',
          'قيس',
          'بتخرب',
        ],
      ],
    ),
    (
      'begin-throughput-vs-response-delay',
      [
        ['how fast', 'bandwidth', 'throughput', 'سرعة'],
        ['respond', 'latency', 'delay', 'video call', 'تأخير'],
        ['different', 'difference', 'versus', 'what', 'فرق', 'الفرق'],
      ],
    ),
    (
      'begin-ip-and-mac-beginners',
      [
        ['mac address', 'mac', 'عنوان mac'],
        ['ip address', 'management ip', 'ip'],
        ['difference', 'different', 'printed', 'sticker', 'فرق'],
      ],
    ),
    (
      'begin-real-vs-lab-evidence-for-beginners',
      [
        ['packet tracer', 'simulator', 'محاكاة'],
        [
          'real switch',
          'real network',
          'real cabl',
          'file opened',
          'file opens',
          'ملف',
          'انفتح',
        ],
        ['prove', 'ping', 'behave', 'same', 'إعدادات', 'اعدادات', 'انفتح'],
      ],
    ),
    (
      'begin-first-local-switch-lab',
      [
        ['packet tracer', 'practice lab', 'للتعلم', 'باللاب', 'مختبر'],
        ['switch', 'بسويتش', 'سويتش'],
        ['two pcs', 'two computers', 'كمبيوترين', 'حاسوبين'],
        ['no router', 'without a router', 'بلا راوتر', 'بدون راوتر'],
      ],
    ),
    (
      'home-bb-business-ups-inventory',
      [
        ['ups', 'backup power', 'طاقة احتياطية'],
        [
          'power cut',
          'power outage',
          'battery',
          'what should i put',
          'backup internet',
          'الكهرباء',
          'الكهربا',
          'الكهرباء قطعت',
        ],
        [
          'keep connected',
          'what should',
          'router',
          'internet',
          'staff',
          'السويتش',
          'النت',
        ],
      ],
    ),
    (
      'design:site-overlap-merger',
      [
        ['vpn'],
        ['same', 'both', 'home', 'office'],
        ['192 168', 'cidr', 'subnet', 'overlap'],
      ],
    ),
    (
      'fund-private-not-public',
      [
        [
          'public internet address',
          'public ip',
          '192 168 1 x',
          'private ip',
          'عنوان ip خاص',
          'ip عام',
        ],
        ['office', 'provider', 'street', 'computer', 'محل', 'الأجهزة', 'اجهزة'],
      ],
    ),
    (
      'rf-ssid',
      [
        ['access point', 'ap'],
        ['upstairs', 'downstairs'],
        ['name', 'same'],
      ],
    ),
    (
      'simulation-reasoning-step-v-packet',
      [
        ['simulation mode'],
        ['ping summary', 'step', 'packet', 'event'],
      ],
    ),
    (
      'simulation-reasoning-reopen-startup',
      [
        ['packet tracer', 'lab file'],
        ['save my router configuration', 'saved', 'save'],
        ['reboot', 'startup config'],
      ],
    ),

    (
      'op-edge-ipv4-lan-broadcast-not-host',
      [
        ['last ip', 'last address', 'highest address', 'اخر عنوان'],
        ['subnet', 'ipv4 lan', 'شبكة فرعية'],
        ['use', 'assign', 'host', 'computer', 'pc', 'مضيف', 'استعمل'],
      ],
    ),
    (
      'op-edge-dns-when-only-ip-works',
      [
        ['ping', 'icmp'],
        ['ip', 'عنوان'],
        [
          'hostname',
          'host name',
          'name resolution',
          'server name',
          'اسم السيرفر',
          'اسم الخادم',
        ],
        [
          'fails',
          'fail',
          'does not',
          'doesn t',
          'won t',
          'works by ip',
          'not resolve',
          'ما بيفتح',
          'ما بيشتغل',
          'لا يرد',
        ],
      ],
    ),
    (
      'design:icmp-source-selection',
      [
        ['router', 'gateway', 'الراوتر', 'الموجه'],
        [
          'ping outbound',
          'router can ping',
          'router ping',
          'gateway can ping',
          'بينغ من الموجه',
        ],
        [
          'clients cannot',
          'clients can t',
          'pcs cannot',
          'laptop times out',
          'host fails',
          'الحاسوب يفشل',
          'العميل لا يصل',
        ],
      ],
    ),
    (
      'op-edge-wifi-ssid-band-client-support',
      [
        ['ssid'],
        ['bands', 'both bands', '2 4 ghz', '5 ghz', '6 ghz', 'نطاقين'],
        ['client', 'phone', 'clients', 'phones', 'laptop', 'جهاز', 'الموبايل'],
      ],
    ),
    (
      'rf-width',
      [
        ['20 mhz', '80 mhz', 'عرض القناة', 'عرض قناة'],
        ['channel', 'wifi', 'wi fi', 'قناة', 'القناة'],
        [
          'better',
          'wider',
          'choose',
          'width',
          'selection',
          'احسن',
          'افضل',
          'اختار',
        ],
      ],
    ),
    (
      'op-edge-spare-port-vs-failover',
      [
        ['spare port', 'unused port', 'open port', 'منفذ احتياطي'],
        [
          'redundancy',
          'failover',
          'redundant',
          'backup uplink',
          'مسار بديل',
          'تكرار احتياطي',
        ],
      ],
    ),
    (
      'op-edge-vlan-access-vs-trunk',
      [
        ['access port'],
        ['trunk port'],
        ['difference', 'vs', 'فرق', 'الفرق'],
      ],
    ),
    (
      'op-edge-copper-gigabit-falls-to-100',
      [
        ['gigabit', '1000', 'جيجابت'],
        ['100 megabit', '100 mbps', '100'],
        ['ports', 'cable', 'link', 'الكابل', 'سرعة'],
      ],
    ),
    (
      'op-edge-ipv6-slaac-and-dhcpv6-comparison',
      [
        ['slaac'],
        ['dhcpv6'],
        ['different', 'difference', 'versus', 'vs', 'فرق', 'الفرق'],
      ],
    ),
    (
      'op-edge-evidence-lldp-vs-ip-hop',
      [
        ['lldp'],
        ['traceroute', 'tracert'],
      ],
    ),
    (
      'op-edge-vlan-trunk-same-id-different-switches',
      [
        ['different switches', 'two switches', 'محولين'],
        ['both ports', 'same vlan', 'vlan'],
        ['ping', 'connect', 'اتصال'],
      ],
    ),
    (
      'op-edge-vlan-inter-vlan-local-gateway-only',
      [
        ['vlan'],
        ['gateway', 'بوابة'],
        ['their own', 'local gateway', 'but not vlan', 'لكن لا يصل'],
      ],
    ),
    (
      'op-edge-ospf-router-id-not-hop-address',
      [
        ['ospf'],
        ['router id', 'معرف الموجه'],
        ['interface ip', 'interface address', 'عنوان واجهة'],
      ],
    ),
    (
      'op-edge-ipv6-link-local-only',
      [
        ['ipv6', 'fe80'],
        ['link local', 'fe80', 'محلي'],
        ['global address', 'internet', 'fully working', 'انترنت'],
      ],
    ),
    (
      'op-edge-firewall-icmp-vs-web-policy',
      [
        ['acl', 'access list'],
        ['ping', 'icmp'],
        ['web', 'http', 'website'],
      ],
    ),
    (
      'ops-fiber-rx-low',
      [
        ['fiber', 'strand', 'optical', 'ليف'],
        ['receive', 'receiver', 'rx'],
        ['direction', 'one way', 'طرف'],
      ],
    ),
    (
      'switch-monitor-counters-reset',
      [
        ['counter', 'counters', 'عداد'],
        ['reset', 'resetting', 'clear counters', 'اعادة ضبط'],
        ['outage', 'rate', 'restarted', 'وقت', 'تاريخ'],
      ],
    ),
    (
      'apps-ntp-reach',
      [
        ['ntp'],
        ['ping', 'icmp'],
        ['sync', 'syncing', 'clock', 'وقت'],
      ],
    ),
    (
      'design:field-e-minlinks',
      [
        ['lacp', 'etherchannel'],
        ['bundle', 'aggregate'],
        ['went down', 'link down', 'still up', 'one link'],
      ],
    ),
    (
      'switch-native-direction',
      [
        ['native vlan'],
        ['mismatch', 'different', 'untagged', 'اختلاف'],
      ],
    ),
    (
      'svc-dns-nodata',
      [
        ['nxdomain'],
        ['nodata'],
      ],
    ),
    (
      'op-edge-dns-ixfr-full-fallback',
      [
        ['ixfr'],
        [
          'full zone',
          'full transfer',
          'delta',
          'changed records',
          'كل المنطقة',
        ],
      ],
    ),
    (
      'op-edge-dns-cname-http-host',
      [
        ['cname'],
        ['browser', 'http host', 'host header', 'متصفح'],
      ],
    ),
    (
      'svc-dns-views',
      [
        ['dns', 'resolver'],
        [
          'internal host',
          'private name',
          'public resolver',
          'split horizon',
          'اسم داخلي',
        ],
        ['internal', 'private', 'external', 'public', 'داخلي', 'خارجي'],
      ],
    ),
    (
      'fund-dns-tcp-fallback',
      [
        ['dns'],
        ['tcp'],
        ['large', 'truncated', 'truncation', 'رد كبير', 'استجابة كبيرة'],
      ],
    ),
    (
      'ospf-passive-advertised',
      [
        ['ospf'],
        ['passive', 'passive interface', 'passive interfaces', 'واجهة سلبية'],
      ],
    ),
    (
      'design:prefix-specificity',
      [
        ['more specific', 'longest prefix', 'same destination'],
        ['route', 'routes', 'مسار'],
      ],
    ),
    (
      'op-edge-net-bgp-gr-forwarding-preserved',
      [
        ['bgp'],
        ['restart', 'restarted', 'إعادة تشغيل'],
        ['stale', 'retained', 'مسارات قديمة'],
      ],
    ),
    (
      'fund-dhcpv6-gateway',
      [
        ['dhcpv6', 'dhcp v6'],
        ['gateway', 'بوابة'],
      ],
    ),
    (
      'op-edge-ipv6-rio-no-default',
      [
        ['rio', 'route information option'],
        ['router lifetime', 'default route', 'بوابة افتراضية'],
      ],
    ),
    (
      'op-edge-ipv6-ra-mtu-separate-from-path-mtu',
      [
        ['ipv6', 'icmpv6'],
        ['mtu', 'packet too big'],
        [
          'ra',
          'router advertisement',
          'link mtu',
          'path mtu',
          'packet too big',
          'packet too big',
        ],
      ],
    ),
    (
      'rf-ssid',
      [
        ['bssid'],
        ['what is', 'meaning', 'difference', 'network name', 'اسم', 'فرق'],
      ],
    ),
    (
      'op-edge-wifi-ssid-independent-channel',
      [
        ['ssid'],
        ['same ssid', 'different ssid', 'two ssids'],
        ['channel', 'channels', 'قناة'],
      ],
    ),
    (
      'rf-rssi-snr',
      [
        ['snr', 'signal strength', 'signal bar', 'signal bars'],
        ['noise', 'interference', 'strong', 'full', 'bar', 'bars', 'قياس'],
      ],
    ),
    (
      'sim-saved-path-vs-runtime-icmp',
      [
        ['netbuilder', 'offline', 'saved'],
        ['packet tracer', 'simulator'],
        ['ping', 'packets', 'icmp'],
      ],
    ),
    (
      'op-edge-net-vrrp-virtual-ip-ping-accept-mode',
      [
        ['vrrp'],
        ['virtual ip', 'vip', 'عنوان افتراضي'],
        ['ping', 'accept mode'],
      ],
    ),
    (
      'virtual-linux-overlay-mtu-different',
      [
        ['vpn', 'tunnel'],
        ['mtu', 'big packet', 'large packet', 'large packets', 'big packets'],
        ['mtu', 'stall', 'stalls', 'fail', 'small', 'تعطلت'],
      ],
    ),
    (
      'op-edge-dhcp-duplicate-static-vs-lease',
      [
        [
          'same address',
          'same ip',
          'duplicate ip',
          'duplicate address',
          'نفس العنوان',
        ],
        ['static ip', 'manual static', 'manually assigned', 'عنوان ثابت'],
      ],
    ),
    (
      'op-edge-dhcp-ack-vs-ping',
      [
        ['dhcpv4', 'dhcp'],
        ['ack', 'dhcpack'],
      ],
    ),
    (
      'op-edge-ftp-passive-client-data',
      [
        ['ftp'],
        ['passive mode', 'passive ftp', 'passive', 'وضع سلبي'],
        ['data connection', 'data port', 'connection', 'اتصال'],
      ],
    ),
    (
      'op-edge-dns-vs-gateway-role',
      [
        ['dns'],
        ['gateway', 'بوابة', 'same thing as'],
        ['difference', 'same thing', 'same as', 'فرق', 'الفرق'],
      ],
    ),
    (
      'op-edge-ping-first-frame-neighbor',
      [
        [
          'first ping',
          'first icmp',
          'first ipv4 ping',
          'ping 1',
          'اول ping',
          'اول بنغ',
        ],
        [
          'fails',
          'failed',
          'lose',
          'lost',
          'times out',
          'timeout',
          'fail',
          'بيفشل',
          'ما بيرد',
        ],
      ],
    ),
    (
      'op-edge-tcp-refused-vs-timeout',
      [
        ['refused', 'refuses', 'connection refused', 'رفض الاتصال'],
        ['tcp', 'port 443', 'https', '443'],
      ],
    ),
    (
      'op-edge-snmp-poll-vs-trap',
      [
        ['snmp'],
        ['poll', 'polling', 'استطلاع'],
        ['trap', 'traps', 'تنبيه'],
      ],
    ),
  ];

  static final _normalizedOperationalQuestions = [
    for (final (id, groups) in _operationalQuestions)
      (
        id,
        [
          for (final g in groups)
            [for (final phrase in g) ' ${_normalized(phrase)} '],
        ],
      ),
  ];

  static final _learningCue = RegExp(
    r'(?:^| )(?:i want to understand|i would like to understand|i don t know which|بدي افهم|بدي اعرف)(?: |$)',
  );

  static String? _operationalText(String raw, {int maxLength = 280}) {
    if (raw.length > maxLength || raw.contains('\n')) return null;
    final text = _normalized(raw);
    if (_excluded.hasMatch(text) || _operationalAction.hasMatch(text)) {
      return null;
    }
    final asksToLearn = _learningCue.hasMatch(text);
    if (!_operationalQuestion.hasMatch(text) &&
        !asksToLearn &&
        !raw.contains('?') &&
        !raw.contains('\u061f')) {
      return null;
    }
    return text;
  }

  static bool isOperationalInquiry(String raw) => _operationalText(raw) != null;

  static final _contextualQuestionIndex = _indexContextualQuestions();

  static Map<String, List<(String, List<List<String>>)>>
  _indexContextualQuestions() {
    final index = <String, List<(String, List<List<String>>)>>{};
    for (final (id, groups) in const [
      ...contextualOperationalRules,
      ...pairedEvidenceRules,
    ]) {
      final phrases = [
        for (final group in groups)
          [for (final alternative in group) _normalized(alternative)],
      ];
      final seeds = {
        for (final phrase in phrases.first) phrase.split(' ').first,
      };
      final rule = (
        id,
        [
          for (final group in phrases)
            [for (final phrase in group) ' $phrase '],
        ],
      );
      for (final seed in seeds) {
        index.putIfAbsent(seed, () => []).add(rule);
      }
    }
    return index;
  }

  /// Separate high-signal contextual cases from plain vocabulary matching.
  /// Describing an incident is not permission to change a network.
  static NetworkStudyEntry? specificContextualQuestion(String raw) {
    if (raw.length < 64 || raw.length > 480 || raw.contains('\n')) return null;
    final text = _operationalText(raw, maxLength: 480);
    if (text == null) return null;
    final haystack = ' $text ';
    final candidates = <(String, List<List<String>>)>{};
    for (final token in text.split(' ').toSet()) {
      for (final (id, groups)
          in _contextualQuestionIndex[token] ??
              const <(String, List<List<String>>)>[]) {
        candidates.add((id, groups));
      }
    }
    final scores = <String, int>{};
    for (final (id, groups) in candidates) {
      if (!groups.every((g) => g.any(haystack.contains))) continue;
      // A rule requiring more independent evidence beats a vague category
      // match. Equally specific different subjects remain unclaimed.
      final previous = scores[id] ?? 0;
      if (groups.length > previous) scores[id] = groups.length;
    }
    var score = 0;
    String? best;
    for (final entry in scores.entries) {
      if (entry.value > score) {
        score = entry.value;
        best = entry.key;
      } else if (entry.value == score) {
        best = null;
      }
    }
    return best == null ? null : byId(best);
  }

  static NetworkStudyEntry? specificOperationalQuestion(String raw) {
    final text = _operationalText(raw);
    if (text == null) return null;
    final padded = ' $text ';
    final matches = <String>{};
    for (final (id, groups) in _normalizedOperationalQuestions) {
      if (groups.every((g) => g.any((phrase) => padded.contains(phrase)))) {
        matches.add(id);
      }
    }
    return matches.length == 1 ? byId(matches.single) : null;
  }

  static NetworkStudyEntry? find(String raw, {String? canonical}) {
    if (raw.length > 400 || (canonical?.length ?? 0) > 600) return null;
    final query = _normalized(raw);
    if (query.length > 330 || _excluded.hasMatch(query)) return null;
    if (!_question.hasMatch(query) &&
        !raw.contains('?') &&
        !raw.contains('؟')) {
      return null;
    }
    final alternate = canonical == null ? '' : _normalized(canonical);
    if (_excluded.hasMatch(alternate)) return null;
    final scores = <NetworkStudyEntry, int>{};
    for (final sentence in {query, alternate}) {
      final tokens = sentence.split(' ');
      final haystack = ' $sentence ';
      final visited = <String>{};
      for (var i = 0; i + 1 < tokens.length; i++) {
        final prefix = '${tokens[i]} ${tokens[i + 1]}';
        if (!visited.add(prefix)) continue;
        for (final (phrase, entry, score)
            in _byPrefix[prefix] ??
                const <(String, NetworkStudyEntry, int)>[]) {
          if (score <= (scores[entry] ?? 0)) continue;
          if (haystack.contains(' $phrase ')) scores[entry] = score;
        }
      }
    }
    NetworkStudyEntry? found;
    int best = 0;
    int second = 0;
    for (final MapEntry(key: entry, value: score) in scores.entries) {
      if (score > best) {
        second = best;
        best = score;
        found = entry;
      } else if (score > second) {
        second = score;
      }
    }
    return best == 0 || (second > 0 && best - second < 40) ? null : found;
  }

  static String? answer(String raw, {String? canonical, required bool arabic}) {
    final entry = find(raw, canonical: canonical);
    if (entry == null) return null;
    return arabic ? entry.arabic : entry.english;
  }
}
