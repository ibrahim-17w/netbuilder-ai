import 'arabic_social_words.dart';
import 'concept_knowledge.dart';
import 'fuzzy_match.dart';
import 'knowledge_index.dart';
import 'networking_catalog.dart';
import 'nlu/parser.dart' show bridgeBrief;
import 'phrase_match.dart';

/// The networking-only scope gate.
///
/// NetBuilder answers networking questions and builds networks - nothing
/// else. This gate is what says "no" to a coding request, a homework
/// question or general chit-chat, deterministically and offline.
///
/// It is deliberately CONSERVATIVE in one direction only: anything that
/// mentions networking is in scope, always. A false decline (refusing a real
/// network question) is far worse than a false accept (answering something
/// vague), so a message is declined only when it matches a clear out-of-topic
/// pattern AND carries no networking vocabulary at all. When unsure, the gate
/// stays open and the assistant's own vague/howto handling takes over.
class ScopeGate {
  const ScopeGate._();

  /// Single-word networking vocabulary. Matched as whole tokens, never as
  /// substrings: `lan` must not match `plan`, and `cli` must not match
  /// `client`.
  static const Set<String> networkingWords = {
    // devices and hardware
    'router', 'routers', 'switch', 'switches', 'firewall', 'firewalls',
    'modem', 'modems', 'bridge', 'bridges', 'repeater', 'server', 'servers',
    'workstation', 'workstations', 'endpoint', 'endpoints',
    'patch', 'panel',
    // topologies and media
    'network', 'networks', 'topology', 'topologies', 'lan', 'lans', 'wan',
    'wans', 'vlan', 'vlans', 'trunk', 'trunks', 'ethernet', 'cable',
    'cables', 'cabling', 'crossover', 'fiber', 'fibre', 'wireless', 'wifi',
    'wlan', 'ssid', 'ssids',
    // addressing and services
    'subnet', 'subnets', 'cidr', 'addressing', 'gateway', 'gateways',
    'dhcp', 'dhcpv6', 'dns', 'nat', 'acl', 'acls', 'vpn', 'vpns', 'radius',
    'tacacs', 'aaa', 'loopback', 'mtu', 'qos', 'packet', 'packets', 'ssh',
    'telnet', 'ipsec', 'hsrp', 'vrrp', 'ftp', 'tftp', 'ntp', 'syslog',
    'smtp',
    'frame', 'frames', 'arp', 'ping', 'traceroute', 'bandwidth', 'proxy',
    // routing and switching protocols
    'ospf', 'eigrp', 'bgp', 'stp', 'routing', 'route', 'routes', 'lacp',
    'etherchannel', 'port-channel',
    // vendors, labs and tools
    'cisco', 'gns3', 'mikrotik', 'ubiquiti', 'juniper', 'aruba', 'fortinet',
    'asa', 'cli', 'pkt', 'lab', 'labs', 'simulator', 'simulators',
    // real-world gear and terminology the advisor answers questions about,
    // so "should I use PPPoE or DHCP?" is in scope before it is declined
    // for looking like general advice.
    'unifi', 'omada', 'pfsense', 'opnsense', 'fortigate', 'sonicwall',
    'netgear', 'tplink', 'eero', 'deco', 'starlink',
    'isp', 'pppoe', 'cgnat', 'ont', 'onu', 'vdsl', 'adsl', 'poe', 'cctv',
    'nvr', 'voip', 'mesh', 'sfp',
    // broader
    'ipv6', 'slaac', 'balancer',
    // protocols & transport
    'tcp', 'udp', 'icmp', 'icmpv6', 'tls', 'ssl', 'quic', 'http', 'https',
    'sip', 'rtp', 'isis', 'rip', 'ospfv3', 'eui-64', 'ndp', 'bfd', 'ecmp',
    'pbr', 'sla', 'gre', 'dmvpn', 'l2tp', 'pptp', 'wireguard', 'openvpn',
    'tailscale', 'zerotier', 'vrf', 'mpls', 'l3vpn', 'l2vpn', 'vxlan', 'evpn',
    'srv6', 'sd-wan', 'sdwan', 'sd-access', 'sdn', 'multicast', 'igmp', 'pim',
    'unicast', 'anycast', 'broadcast', 'rstp', 'mstp', 'pvst', 'bpdu',
    'portfast', 'rootguard', 'dtp', 'vtp', 'pagp', 'glbp', 'svi', 'roas',
    'pat', 'snat', 'dnat', 'dscp', 'cos', 'ttl', 'mss', 'ecn', 'pfc', 'wred',
    'cbwfq', 'llq', 'cdp', 'lldp', 'snmp', 'netflow', 'sflow', 'mdns', 'upnp',
    'pxe', 'stun', 'turn',
    // security & operations
    'ddos', 'ids', 'ips', 'waf', 'nac', 'ztna', 'sase', 'rpki', 'urpf',
    'copp', 'dmz', 'airgap', 'microsegmentation', 'ise', 'clearpass',
    'freeradius', 'dai', 'ipsg', 'dhcp-snooping', 'failover', 'brownfield',
    'greenfield', 'sot', 'ipam', 'netbox', 'nautobot', 'netmiko', 'napalm',
    'yang', 'netconf', 'restconf', 'gnmi', 'telemetry', 'cni',
    // tools & media
    'wireshark', 'tcpdump', 'pcap', 'pcapng', 'iperf', 'iperf3', 'mtr', 'dig',
    'nslookup', 'netstat', 'ipconfig', 'ifconfig', 'tracert', 'whois',
    'netplan', 'iptables', 'nftables', 'ufw', 'jitter', 'latency',
    'throughput', 'duplex', 'transceiver', 'qsfp', 'dac', 'om3', 'om4', 'os2',
    'cat6', 'cat6a', 'rj45', 'pon', 'gpon', 'pol', 'olt', 'asn', 'rfc', 'osi',
    'l2', 'l3', 'l4', 'l7', 'rack', 'elevation', 'ansible',
  };

  /// Multi-word phrases (and punctuation-bearing terms), matched as
  /// substrings after lowercasing - a phrase cannot accidentally hit inside
  /// one unrelated word.
  static const List<String> networkingPhrases = [
    'access point',
    'access points',
    'wireless router',
    'patch panel',
    'ip address',
    'mac address',
    'static route',
    'inter-vlan',
    'router-on-a-stick',
    'spanning tree',
    'port forwarding',
    'port forward',
    'packet tracer',
    'running-config',
    'startup-config',
    'show run',
    'palo alto',
    'tp-link',
    'wi-fi',
    '802.11',
    'load balancer',
    'intrusion detection',
    '.pkt',
    '802.1x',
    'power over ethernet',
    'client isolation',
    'guest wifi',
    'guest wi-fi',
    'guest network',
    'captive portal',
    'site-to-site',
    'fixed wireless',
    'fibre to the home',
    'fiber to the home',
    'rack elevation',
    'digital twin',
    'source of truth',
    'optical lan',
    'intent-based networking',
    'port security',
    'video calls',
    'voice calls',
    'bufferbloat',
    '169.254',
  ];

  /// Ultra-generic English words or programming/off-topic tokens that must
  /// never qualify as networking vocabulary on their own even if they appear
  /// inside a catalog alias or phrase.
  static const Set<String> _excludedDerivedWords = {
    'plan',
    'code',
    'email',
    'book',
    'weather',
    'song',
    'movie',
    'capital',
    'france',
    'recipe',
    'cake',
    'essay',
    'homework',
    'python',
    'java',
    'javascript',
    'typescript',
    'rust',
    'flutter',
    'excel',
    'marketing',
    'campaign',
    'function',
    'class',
    'algorithm',
    'website',
    'webpage',
    'game',
    'query',
    'regex',
    'time',
    'rate',
    'work',
    'make',
    'help',
    'test',
    'check',
    'show',
    'list',
    'name',
    'size',
    'area',
    'zone',
    'tree',
    'root',
    'ring',
    'star',
    'drop',
    'loss',
    'hash',
    'sign',
    'lock',
    'pair',
    'peer',
    'load',
    'wait',
    'dead',
    'down',
    'side',
    'back',
    'home',
    'edge',
    'core',
    'site',
    'band',
    'cell',
    'node',
    'base',
    'page',
    'file',
    'data',
    'view',
    'cost',
    'role',
    'flag',
    'mark',
    'pool',
    'rule',
    'group',
    'stack',
    'table',
    'entry',
    'chain',
    'match',
    'limit',
    'split',
    'merge',
    'audit',
    'probe',
    'watch',
    'alert',
    'event',
    'error',
    'fault',
    'issue',
    'state',
    'reset',
    'clean',
    'clear',
    'flush',
    'retry',
    'delay',
    'queue',
    'burst',
    'shape',
    'storm',
    'flood',
    'block',
    'allow',
    'deny',
    'permit',
    'reject',
    'accept',
    'filter',
    'range',
    'scope',
    'level',
    'layer',
    'model',
    'label',
    'value',
    'count',
    'total',
    'share',
    'voice',
    'video',
    'audio',
    'image',
    'print',
    'local',
    'remote',
    'public',
    'private',
    'static',
    'dynamic',
    'manual',
    'active',
    'passive',
    'backup',
    'master',
    'primary',
    'secondary',
    'virtual',
    'physical',
    'logical',
    'direct',
    'single',
    'double',
    'hybrid',
    'smart',
    'short',
    'small',
    'large',
    'major',
    'minor',
    'wrong',
    'right',
    'empty',
    'stuck',
    'broken',
    'failed',
    'offline',
    'online',
    'status',
    'change',
    'update',
    'create',
    'delete',
    'remove',
    'enable',
    'disable',
    'verify',
    'repair',
    'manage',
    'system',
    'window',
    'session',
    'stream',
    'socket',
    'source',
    'target',
    'metric',
    'weight',
    'offset',
    'buffer',
    'format',
    'export',
    'import',
    'upgrade',
    'install',
    'power',
    'light',
    'amber',
    'green',
    'orange',
    'yellow',
    'default',
    'auto',
    'high',
    'slow',
    'fast',
    'long',
    'full',
    'half',
    'open',
    'close',
    'read',
    'write',
    'user',
    'line',
    'path',
    'type',
    'mode',
    'host',
    'port',
    'link',
    'script',
    'program',
    'app',
    'sql',
    'bash',
    'css',
    'html',
    'php',
    'ruby',
    'swift',
    'kotlin',
    'vue',
    'angular',
    'django',
    'flask',
    'npm',
    'github',
    'kubernetes',
    'pandas',
    'numpy',
    'matlab',
    'recursion',
    'leetcode',
    'hello',
    'who',
    'are',
    'you',
    'rename',
    'photo',
    'photos',
    'history',
    'cloud',
    'docker',
    'container',
    'containers',
    'linux',
    'windows',
    'automation',
    'compliance',
    'capacity',
    'design',
    'budget',
    'migration',
    'recovery',
    'policy',
    'policies',
    'access',
    'control',
    'monitor',
    'monitoring',
    'logging',
    'security',
    'traffic',
    'server',
    'client',
    'service',
    'services',
    'greeting',
    'greetings',
    'thanks',
    'thank',
    'please',
    'sorry',
    'okay',
    'cool',
    'great',
    'nice',
    'sure',
    'yeah',
    'nope',
    'bye',
    'goodbye',
    'morning',
    'afternoon',
    'evening',
    'night',
    'welcome',
    'going',
    'doing',
    'writing',
    'reading',
    'working',
  };

  static final RegExp _singleTokenPattern = RegExp(r'^[a-z0-9][a-z0-9.-]{2,}$');
  static final RegExp _phrasePattern = RegExp(r'^[a-z0-9\s.-]+$');

  /// Lazily derived single-word networking vocabulary from the local corpora,
  /// ensuring `ScopeGate` stays automatically in sync with new topics/aliases
  /// without polluting greetings or off-topic everyday words.
  static final Set<String> _derivedWords = _buildDerivedWords();

  static Set<String> _buildDerivedWords() {
    final words = <String>{};
    void considerSingle(String raw) {
      final token = raw.trim().toLowerCase();
      if (token.isEmpty || token.contains(' ')) return;
      if (!_singleTokenPattern.hasMatch(token)) return;
      if (_excludedDerivedWords.contains(token) ||
          KnowledgeIndex.isStopWord(token)) {
        return;
      }
      if (FuzzyMatch.isRealWord(token) && !networkingWords.contains(token)) {
        return;
      }
      words.add(token);
    }

    for (final tech in networkCatalog) {
      considerSingle(tech.name);
      for (final alias in tech.aliases) {
        considerSingle(alias);
      }
    }
    for (final spec in ConceptKnowledge.specs.values) {
      for (final alias in spec.aliases) {
        considerSingle(alias);
      }
    }
    return Set.unmodifiable(words);
  }

  /// Lazily derived multi-word networking phrases not already covered by
  /// single-word networking tokens.
  static final List<String> _derivedPhrases = _buildDerivedPhrases();

  static List<String> _buildDerivedPhrases() {
    final seen = <String>{};
    final phrases = <String>[];
    final knownSingle = {...networkingWords, ..._derivedWords};
    final existingPhrases = {...networkingPhrases};

    void considerPhrase(String raw) {
      final trimmed = raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      if (!trimmed.contains(' ') || trimmed.length < 6) return;
      if (!_phrasePattern.hasMatch(trimmed)) return;
      if (existingPhrases.contains(trimmed) || seen.contains(trimmed)) return;
      final parts = trimmed
          .split(RegExp(r'[\s-]+'))
          .where((w) => w.isNotEmpty)
          .toList();
      if (parts.any(knownSingle.contains)) return;
      final hasDomainWord = parts.any(
        (w) =>
            w.length >= 3 &&
            !_excludedDerivedWords.contains(w) &&
            !KnowledgeIndex.isStopWord(w),
      );
      if (!hasDomainWord) return;
      seen.add(trimmed);
      phrases.add(trimmed);
    }

    for (final tech in networkCatalog) {
      considerPhrase(tech.name);
      for (final alias in tech.aliases) {
        considerPhrase(alias);
      }
    }
    for (final spec in ConceptKnowledge.specs.values) {
      for (final alias in spec.aliases) {
        considerPhrase(alias);
      }
    }
    return List.unmodifiable(phrases);
  }

  /// Arabic networking terms/stems so Arabic networking questions pass
  /// [isNetworking] and qualify for local guidance and approved web lookup.
  static const List<String> _arabicNetworkingTerms = [
    'شبكة',
    'شبكات',
    'راوتر',
    'موجه',
    'سويتش',
    'مبدل',
    'فيلان',
    'توجيه',
    'جدار ناري',
    'واي فاي',
    'لاسلكي',
    'آي بي',
    'اي بي',
    'بوابة',
    'قناع',
    'كابل',
    'بنق',
    'بينج',
    'بورت',
    'منفذ',
    'سيرفر',
    'خادم',
    'ترانك',
    'مستشفى',
    'مكتب',
    'اتصال',
    'توثيق الشبكة',
    'إنترنت',
    'انترنت',
    'النت',
    'بنج',
    'ترنك',
    'سبنت',
    'في لان',
    'او اس بي اف',
    'بي جي بي',
    'اي سي ال',
    'بورت سكيورتي',
    'كروس اوفر',
    'راوتنج',
    'فيلانات',
    'سويتشين',
    'وايرشارك',
    'ايثر تشانل',
    'تقطيع في المكالمات',
  ];

  /// True when the message carries networking vocabulary (or looks like a
  /// networking brief: device counts, labels, CIDR, IP addresses).
  static bool isNetworking(String text) {
    final t = bridgeBrief(text).toLowerCase().trim();
    if (t.isEmpty) return true; // nothing to decline

    // Whole-token word hits.
    final tokens = t
        .split(RegExp(r'[^a-z0-9+#./-]+'))
        .where((w) => w.isNotEmpty)
        .toSet();
    for (final word in tokens) {
      if (networkingWords.contains(word) || _derivedWords.contains(word)) {
        return true;
      }
    }
    // Phrase hits.
    for (final phrase in networkingPhrases) {
      if (t.contains(phrase)) return true;
    }
    for (final phrase in _derivedPhrases) {
      if (PhraseMatch.has(t, phrase)) return true;
    }
    // Arabic networking terms.
    for (final ar in _arabicNetworkingTerms) {
      if (text.contains(ar)) return true;
    }
    // A head count with no device: "5 users", "10 employees". People type
    // a scale instead of a device list, and this used to be answered as
    // unclear even though the app's own example starts that way.
    if (RegExp(
      r'\b\d{1,3}\s*(users?|employees?|staff|people|students?|seats?|'
      r'hosts|computers?|workstations?)\b',
    ).hasMatch(t)) {
      return true;
    }
    // Brief shapes: "2 routers", "R1", "192.168.1.0/24", "g0/0".
    if (RegExp(
      r'\b\d{1,3}\s*(routers?|switch(?:es)?|pcs?|servers?|aps?|firewalls?|'
      r'vlans?|laptops?|printers?|phones?)\b',
    ).hasMatch(t)) {
      return true;
    }
    if (RegExp(r'\b(?:r|sw|pc|srv|fw|ap|ph)\d{1,3}\b').hasMatch(t)) {
      return true;
    }
    if (RegExp(r'\b\d{1,3}(?:\.\d{1,3}){3}(?:/\d{1,2})?\b').hasMatch(t)) {
      return true;
    }
    if (RegExp(r'(?:^|\s)/(?:[12]?\d|3[0-2])(?=\s|$|[؟?.!,])').hasMatch(t)) {
      return true;
    }
    if (RegExp(r'\b[a-z]\d(?:/\d+|\d)\b').hasMatch(t)) {
      return true; // interface names: g0/0, s0/0/0, fa0/1
    }
    return false;
  }

  // --- out-of-topic patterns ---------------------------------------------

  /// Asking for code, a script or a program.
  static final RegExp _codeAsk = RegExp(
    r'\b(write|create|make|give|build|deploy|debug|fix|review|refactor|'
    r'explain|teach|show|help)\b[^.?!]{0,60}\b(code|script|program|'
    r'function|class|algorithm|website|webpage|web page|api|bot|game|'
    r'query|regex)\b',
  );

  /// Programming languages and general tooling, named outright.
  static final RegExp _codeTools = RegExp(
    r'\b(python|javascript|java script|typescript|golang|c\+\+|c#|html|'
    r'css|sql|bash|powershell|shell script|php|ruby|rust|swift|kotlin|'
    r'flutter|vue|angular|django|flask|node\.js|npm|github|dockerfile|'
    r'kubernetes|pandas|numpy|recursion|big o|time complexity|leetcode|'
    r'stackoverflow|excel|vba|spreadsheet|matlab)\b',
  );

  /// Arabic code asks: a writing/programming verb followed within ~60
  /// chars by a code-only object. The object list deliberately contains no
  /// networking term (شبكة، راوتر، سويتش), so "اعمل لي شبكة..." cannot match on
  /// the verb alone; [isOffTopic]'s isNetworking early-return is the second
  /// line of defence when a message also names a device or topic. `\b` is
  /// ASCII-only, so the verb is anchored by a non-Arabic-letter boundary.
  static final RegExp _arabicCodeAsk = RegExp(
    r'(?:^|[^\u0621-\u064a])'
    r'(اكتب|اعمل|عملي|سوّي|سوي|سّوي|برمج)'
    r'[^\n.?!\u061F]{0,60}'
    r'(بايثون|جافا|كود|سكريبت|اسكربت|برمجة|برمجه|تابع|دالة|داله|دوال)'
    r'(?:$|[^\u0621-\u064a])',
  );

  /// Writing and schoolwork.
  static final RegExp _writingAsk = RegExp(
    r'\b(essay|homework|coursework|assignment|thesis|dissertation|'
    r'literature review|summar(?:y|ize|ise)|paraphrase|translate|'
    r'translation|poem|poetry|short story|novel|recipe|cover letter|'
    r'resume|letter of recommendation|book report)\b',
  );

  /// General knowledge, jokes and small talk about the world.
  static final RegExp _generalAsk = RegExp(
    r'\b(tell me (a|another|some) joke|horoscope|who won|world cup|'
    r"celebrity|gossip|what(?:'s| is| are) the (weather|capital|"
    r'population|price)|how many (grams|calories)|best (restaurant|hotel|'
    r'movie|song|book)|recommend a (book|movie|show)|weather today|'
    r'news today|stock (price|market)|exchange rate|write me an? '
    r'(email|letter|text message|caption|bio))\b',
  );

  /// Roleplay and "act as" asks that carry no networking word.
  static final RegExp _roleplay = RegExp(
    r'\b(act as|pretend (you are|to be)|you are (now )?an? '
    r'(ai|assistant|teacher|chef|poet|therapist))\b',
  );

  /// A question about what this app can produce as a FILE, rather than an
  /// order to produce one.
  ///
  /// "can you make packet tracer files?" used to fall through the identity
  /// guard (it names Packet Tracer) into the planner, which answered a
  /// different question: "I have noted 1 router and 1 switch, how many PCs?".
  /// The shape is the whole point - "build the .pkt" stays a build request,
  /// while "can you make .pkt files?" is answered as a capability.
  static final RegExp _fileAskShape = RegExp(
    r'^(?:(?:so|and|ok|okay|but)\s+)?(?:can|could|do|does|would|will)\s+'
    r'(?:you|it|this\s+(?:app|tool)|netbuilder)\s+'
    r'(?:make|create|build|generate|produce|export|write|save|open)\b|'
    r'^(?:(?:and|so|but|ok|okay)\s+)?what\s+(?:about|of)\s*'
    r'(?:the\s+)?(?:packet\s*tracer|pkt|gns3|ios|terraform)\b|'
    r'^how\s+(?:do|can)\s+i\s+(?:make|create|build|get|export|generate)\b|'
    r'^(?:do|does)\s+(?:you|it|this\s+app)\s+(?:support|handle|export)\b',
  );
  static final RegExp _fileFormatWords = RegExp(
    r'\b(?:packet\s*tracer|pkt|gns3|ios|terraform|files?)\b|\.pkt\b',
  );

  /// A counted inventory makes a message a build brief, whatever its opening
  /// verb: "can you make a .pkt file with 2 routers and 4 PCs" is a request to
  /// build, not a question about the format.
  static final RegExp _countedDevice = RegExp(
    r'\b\d{1,3}\s*(?:routers?|switches?|switch|pcs?|servers?|laptops?|'
    r'printers?|phones?|firewalls?|tablets?|access\s+points?|aps?)\b',
  );

  /// Arabic asks about output files, in the dialects people type.
  static const List<String> _arabicFileAsks = [
    'هل يمكنك عمل ملفات',
    'هل تستطيع عمل ملفات',
    'هل يمكنك إنشاء ملفات',
    'هل تستطيع إنشاء ملفات',
    'هل يمكنك انشاء ملفات',
    'هل تستطيع انشاء ملفات',
    'هل تصنع ملفات',
    'هل تنشئ ملفات',
    'هل تدعم ملفات',
    'شو عن ملفات',
    'ماذا عن ملفات',
    'وش عن ملفات',
    'ايش عن ملفات',
    'إيش عن ملفات',
  ];

  /// What kind of file question [text] is, or null when it is not one.
  static String? capabilityKind(String text) {
    final t = text.trim().toLowerCase();
    if (t.isEmpty) return null;
    final arabic = RegExp(r'[\u0621-\u064a]').hasMatch(text);
    final shaped = arabic
        ? _arabicFileAsks.any(t.contains)
        : _fileAskShape.hasMatch(t);
    if (!shaped) return null;
    if (!arabic && !_fileFormatWords.hasMatch(t)) return null;
    if (!arabic && _countedDevice.hasMatch(t)) return null;
    if (RegExp(r'\bgns3\b').hasMatch(t)) return 'files-gns3';
    if (RegExp(r'(packet\s*tracer|\bpkt\b|\.pkt\b|باكيت)').hasMatch(t)) {
      return 'files-pkt';
    }
    return 'files-all';
  }

  static bool isFileCapabilityAsk(String text) => capabilityKind(text) != null;

  /// Frustration aimed AT the assistant ("are you stupid?", "this app is
  /// useless"). Answered calmly and usefully, never with the scope decline:
  /// a person who writes this is telling you the last answer failed, not
  /// asking for a product description.
  static final RegExp _frustration = RegExp(
    r'\b(?:are|r)\s+(?:you|u)\s+(?:stupid|dumb|an?\s+idiot|brainless|'
    r'useless|broken|retarded)\b|'
    r"\b(?:you|u)(?:'?re|\s+are)\s+(?:stupid|dumb|useless|broken|wrong|an?\s+idiot)\b|"
    r'\bthis\s+(?:app|thing|assistant|bot)\s+(?:sucks|is\s+(?:stupid|useless|garbage|trash|broken))\b|'
    r'\bwhat\s+the\s+(?:hell|heck)\b|'
    r'\bwtf\b',
  );

  static bool isFrustration(String text) {
    final t = text.trim().toLowerCase();
    if (t.isEmpty) return false;
    if (isNetworking(t)) return false;
    return _frustration.hasMatch(t) ||
        RegExp(r'(غبي|غبية|ما تفهم|ما بتفهم|ما تنفع|فاشل)').hasMatch(text);
  }

  static String frustrationFor(String text) =>
      RegExp(r'[\u0621-\u064a]').hasMatch(text)
      ? 'سؤال عادل - إذا كان جوابي الأخير بعيداً عما قصدته فالتقصير مني.\n\n'
            'أنا مساعد الشبكات في NetBuilder AI: أخطط المعامل من وصف بسيط، '
            'وأبني ملف .pkt على جهازك، وأحسب الشبكات الفرعية، وأجيب عن أسئلة '
            'إعداد Cisco. أعمل بالقواعد دون اتصال، فإذا أخطأت فالخطأ في قاعدة '
            'يمكن إصلاحها.\n\n'
            'قل لي الشبكة التي تريدها، أو اقتبس الجواب الذي كان خطأً وسأصححه.'
      : "Fair reaction - if my last answer missed what you meant, that's on "
            'me.\n\n'
            'I\'m the networking assistant in NetBuilder AI: I plan labs from '
            'plain words, build the .pkt on this device, do subnet math, and '
            'answer Cisco configuration questions. I run on rules, not a '
            'model, so when an answer is wrong it is a rule that can be '
            'fixed.\n\n'
            'Tell me the network you want, or quote the answer that was wrong '
            'and I\'ll correct it.';

  /// Greetings, thanks and questions about the assistant itself.
  ///
  /// These are not off-topic - refusing "hello" would be rude - but they
  /// describe NO network. That distinction matters: a message that names no
  /// devices used to be parsed anyway, which invented a default 1-router
  /// lab, and the reply then confidently announced "here is the lab I
  /// understand" to someone who had only said hello. Small talk is answered
  /// as conversation and never becomes a plan.
  static final RegExp _smallTalk = RegExp(
    r'^\s*(hi|hey|hello|yo|hiya|howdy|heyo|sup|gm|morning|evening|'
    r'afternoon|good\s+(morning|afternoon|evening|day)|greetings|thanks?|'
    r'thank\s+you|thx|ty|cheers|ok|okay|'
    r'k|cool|nice|awesome|great|perfect|yes|yeah|yep|yup|no|nope|nah|'
    r'sure|alright|bye|goodbye|see\s+ya|later|good\s+night|welcome)\b',
  );

  /// Typos users type for greetings and thanks. Only whole short words are
  /// replaced, so a real word is never rewritten into a greeting. "helo"
  /// and "thnaks" used to be answered with "I did not understand".
  static const Map<String, String> _socialTypoRepairs = {
    'helo': 'hello',
    'hii': 'hi',
    'hiii': 'hi',
    'hiy': 'hi',
    'helloo': 'hello',
    'hellooo': 'hello',
    'heyy': 'hey',
    'heyyy': 'hey',
    'hiiya': 'hiya',
    'thnaks': 'thanks',
    'thanx': 'thanks',
    'thnx': 'thanks',
    'thnks': 'thanks',
    'thankss': 'thanks',
    'tyvm': 'thanks',
    'gday': 'good day',
    'gm': 'good morning',
    'moning': 'morning',
    'moring': 'morning',
  };

  /// Repairs whole social words ("helo!" -> "hello!") and leaves every
  /// other word alone. Public so the offline answer recognises the same
  /// typos the router does.
  static String repairSocialTypos(String text) {
    final words = text.split(RegExp(r'\s+'));
    final fixed = <String>[];
    for (final word in words) {
      final bare = word.replaceAll(RegExp(r'[^a-z]'), '');
      final repair = _socialTypoRepairs[bare];
      fixed.add(repair == null ? word : word.replaceFirst(bare, repair));
    }
    return fixed.join(' ');
  }

  /// Questions about what this assistant is or can do. "how are you" and
  /// "how's it going" belong here too: they are conversation about the
  /// assistant, and parsing them as a brief would invent a lab the same
  /// way "hello" once did.
  static final RegExp _identityAsk = RegExp(
    r'\b(who\s+(are|r)\s+you|what\s+(are|r)\s+you|what\s+can\s+you\s+do|'
    r'what\s+do\s+you\s+do|what\s+are\s+you\s+for|help\s+me|'
    r'how\s+(do|can)\s+(you|this)\s+(work|help)|are\s+you\s+(an?\s+)?'
    r'(ai|bot|human|robot)|how\s+(are|r)\s+you|how.?s\s+it\s+going)\b',
  );

  /// Arabic questions about the assistant itself, matched by substring for
  /// the same reason the offline identity lists are: `\b` is ASCII-only. They
  /// are conversation, never a brief - "شو فيك تعمل؟" used to invent a
  /// default 1-router lab because only English identity asks were recognised
  /// at the routing layer.
  static const List<String> _arabicAssistantAsks = [
    'من أنت',
    'من انت',
    'مين انت',
    'مين أنت',
    'ما اسمك',
    'شو اسمك',
    'من صنعك',
    'ماذا تفعل',
    'ماذا تستطيع',
    'ما الذي تستطيع',
    'شو فيك تعمل',
    'ضو فيك تعمل',
    'شو بتعمل',
    'شو تعمل',
    'شو تقدر تعمل',
    'شو تقدر',
    'ايش تقدر',
    'إيش تقدر',
    'وش تقدر',
    'ايش بتعمل',
    'إيش بتعمل',
    'وش بتعمل',
    'بماذا تساعد',
    'بشو تساعد',
    'شو وظيفتك',
    'شو شغلك',
    'كيف حالك',
    'كيف الحال',
    'كيفك',
    'شخبارك',
    'هل تعمل دون اتصال',
    'هل تحتاج انترنت',
    'هل تحتاج إنترنت',
  ];

  /// True for a question about the assistant itself, in either language.
  static bool isAssistantAsk(String text) {
    final t = text.trim().toLowerCase();
    if (t.isEmpty) return false;
    if (_identityAsk.hasMatch(t)) return true;
    return _arabicAssistantAsks.any(t.contains);
  }

  /// True when the message is conversation rather than a network request.
  ///
  /// Always false for anything carrying networking vocabulary: "hi, build me
  /// a lab" is a build request wearing a greeting, and treating it as
  /// small talk would lose the build.
  static bool isSmallTalk(String text) {
    final t = repairSocialTypos(text.trim().toLowerCase());
    if (t.isEmpty) return false;
    if (isNetworking(t)) return false;
    if (isOffTopic(t)) return false;
    // Arabic greetings with a typo ("مرجبا" for "مرحبا") are conversation,
    // not a brief. The planner used to invent a default lab from them.
    if (ArabicSocialWords.isSocialOnly(t)) return true;
    if (RegExp(
      r'^(?:مرحبا|مرحباً|اهلا|أهلا|أهلاً|السلام عليكم|شكرا|شكراً|شكراً لك|تمام)[.!؟\s]*$',
    ).hasMatch(t)) {
      return true;
    }
    if (isAssistantAsk(t)) return true;
    // A greeting is only small talk when it is ONLY a greeting: "thanks,
    // now add a server" carries the request and must not be swallowed.
    if (!_smallTalk.hasMatch(t)) return false;
    final withoutOpener = t.replaceFirst(_smallTalk, '').trim();
    return withoutOpener.isEmpty ||
        RegExp(
          r'^[\s,.!?:;-]*(there|you|netbuilder|again|all|everyone|'
          r'ok|okay|sure|thanks?|thank you|cheers|yo|then|guys|team|'
          r'people|morning)?'
          r'([\s,.!?:;-]*(there|you|netbuilder|again|all|everyone|'
          r'ok|okay|sure|thanks?|thank you|cheers|yo|then|guys|team|'
          r'people|morning))?'
          r'[\s,.!?:;-]*$',
        ).hasMatch(withoutOpener);
  }

  /// True when the message is clearly NOT about networking and must be
  /// declined. False for anything carrying networking vocabulary - unless it
  /// asks for a program, see [isProgramAsk].
  static bool isOffTopic(String text) {
    final t = text.trim().toLowerCase();
    if (t.isEmpty) return false;
    if (isNetworking(t) && !isProgramAsk(t)) return false;
    return _codeAsk.hasMatch(t) ||
        _codeTools.hasMatch(t) ||
        _arabicCodeAsk.hasMatch(t) ||
        _writingAsk.hasMatch(t) ||
        _generalAsk.hasMatch(t) ||
        _roleplay.hasMatch(t);
  }

  /// A request for a program, in a named language or as a bare "script". It
  /// stays off-topic even when its subject is a network: "write me a python
  /// script to ping a host" is a coding request whose networking words only
  /// say what the program would do. Routed as networking, such a request
  /// reached the planner or came back as a generic connectivity lesson.
  ///
  /// Deliberately narrow. "Function", "class", "website" and "query" are
  /// networking words too (a routing protocol's function, class of service, a
  /// hosted website), so only a language or the words script/code/program
  /// count - and never when the sentence goes on to name the Cisco side
  /// ("write a config script for my routers").
  static final RegExp _programAsk = RegExp(
    r'\b(?:write|create|make|give|build|generate|code|program|develop)\b'
    r'[^.?!]{0,40}?'
    r'\b(?:python|javascript|typescript|golang|kotlin|flutter|django|'
    r'flask|node\.js|ruby|rust|php|vba|matlab|c\+\+|c#)\b|'
    r'\b(?:python|javascript|typescript|golang|kotlin|swift|flutter|django|'
    r'flask|node\.js|ruby|rust|php|vba|matlab|leetcode)\b[^.?!]{0,30}?'
    r'\b(?:script|code|program|function|app|application)\b|'
    r'\b(?:write|create|make|generate|give\s+me)\b(?![^.!?\n]*\bconfig\b)'
    r'[^.?!]{0,20}?\b(?:an?\s+)?(?:script|code|program)\b'
    r'(?![^.!?\n]*\b(?:ios|cisco|routers?|switches?|configs?|vlans?|'
    r'ospf|eigrp|bgp|interfaces?|cli)\b)',
  );

  /// True for a request for a program, whatever else the message mentions.
  static bool isProgramAsk(String text) => _programAsk.hasMatch(text);

  /// The decline, with a light opener matched to what was actually asked.
  /// Short, says what this app IS, and points at the very thing it can do
  /// instead - a refusal with no door through it is just a wall. The wit
  /// is one line and deterministic (chosen by the text itself), never at
  /// the user's expense, and never a coverage confession.
  static String declineFor(String text) {
    final t = text.trim().toLowerCase();
    if (RegExp(r'[\u0621-\u064a]').hasMatch(text)) {
      return 'سؤال خارج ملعبي المعتاد، لكن الشبكات هي تخصصي.\n\n$declineAr';
    }
    return '${_openerFor(t)}\n\n$declineShort';
  }

  static const String declineAr =
      'أساعد في تخطيط الشبكات وبناء مختبراتها وشرحها فقط. صف الشبكة التي تريدها أو اسأل عن تقنية شبكية.';

  static final RegExp _mathAsk = RegExp(
    r'\d\s*[-+*/x×÷]\s*\d|\bmath\b|\bmaths\b|\bcalculator\b|'
    r'\bcalculate\b|\balgebra\b|\bequation\b|\bhow much is\b',
  );

  static String _openerFor(String t) {
    final List<String> pool;
    // A request for a program stays a code question even when it is also
    // arithmetic or a website: "code a subnet calculator in javascript" is
    // about the code, not the maths.
    final program = _codeAsk.hasMatch(t) || _codeTools.hasMatch(t);
    if (_mathAsk.hasMatch(t) && !program) {
      pool = const [
        'Ah, arithmetic - my one blind spot. I count hosts and subnets, not exam answers.',
        'Math homework? I do subnet math gladly; general math stays with the calculator on your phone.',
        'Numbers I can do - just usually in CIDR notation.',
      ];
    } else if (_codeAsk.hasMatch(t) || _codeTools.hasMatch(t)) {
      pool = const [
        'Code? I write Cisco configs, not Python - a `show run` block is my idea of a script.',
        "That's a compiler's job; mine pings things and reads configs.",
        'I speak IOS CLI fluently and JavaScript not at all.',
      ];
    } else if (_writingAsk.hasMatch(t)) {
      pool = const [
        'Essays are beyond my patch panel.',
        'I explain networks rather than draft resumes - though I will happily explain a routing table in paragraph form.',
      ];
    } else if (_roleplay.hasMatch(t)) {
      pool = const [
        'Still me, still just the networking side - no costumes in the rack.',
      ];
    } else {
      pool = const [
        'Tempting, but my small talk starts and ends with spanning tree.',
        'I checked my routing table for that one - no route.',
        'Beyond the lab, that one. Inside it, I am very useful.',
      ];
    }
    var seed = 0;
    for (final unit in t.codeUnits) {
      seed += unit;
    }
    return pool[seed % pool.length];
  }

  /// Shorter body used after a witty opener in [declineFor]: the
  /// networking-side sentence plus the example line, without the middle
  /// capability list of [decline] (which stays unchanged for other callers).
  static const String declineShort =
      'I\'m the networking side of NetBuilder AI: I focus on network '
      'planning, Cisco configuration, subnet math and troubleshooting. '
      'Ask me a networking question, or describe the network you want - for '
      'example "10 employees on two floors, build the network".';

  static const String decline =
      'I\'m the networking side of NetBuilder AI: I focus on network '
      'planning, Cisco configuration, subnet math and troubleshooting.\n\n'
      'What I do here: plan a lab from plain words, build the real .pkt '
      'offline, work out subnet math, explain Cisco configuration, and '
      'repair a plan.\n\n'
      'Ask me a networking question, or describe the network you want - for '
      'example "10 employees on two floors, build the network".';
}
