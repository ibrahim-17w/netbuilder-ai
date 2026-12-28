import '../../models/network_intent.dart';
import '../../models/request_requirement.dart';
import 'lexicon.dart';
import 'model_number_intent.dart';
import 'requirement_scope_reader.dart';
import '../domain_vocabulary.dart';

/// One extracted slot: what was found and where it was said.
class Slot<T> {
  final String name;
  final T value;
  final int position;

  const Slot(this.name, this.value, this.position);
}

/// The composed result of the slot pipeline over one brief.
class BriefSlots {
  /// Device counts by type, merged from quantity phrases, bare mentions,
  /// explicit labels (R1/SW2/...), per-site clauses and defaults.
  final Map<String, int> counts;

  /// Server roles found, in the order the brief said them.
  final List<String> roles;

  /// True when an AAA/TACACS+/RADIUS ask should provision a server even
  /// though no server count was stated.
  final bool impliesServer;

  /// Per-site counts when the brief names multiple sites (null otherwise).
  final Map<String, int>? perSite;

  /// Number of sites the brief names (null when not a multi-site brief).
  final int? sites;

  /// Routing protocol slot: static/ospf/eigrp/bgp.
  final String routing;

  const BriefSlots({
    required this.counts,
    required this.roles,
    required this.impliesServer,
    this.perSite,
    this.sites,
    this.routing = 'static',
  });

  int count(String type) => counts[type] ?? 0;
}

/// One quantity phrase read by the same rules that fill [BriefSlots].
class ExtractedQuantity {
  final String kind;
  final int value;
  final int start;
  final int end;
  final String? site;
  final bool increment;
  final bool correction;
  final bool minimum;
  final bool maximum;
  final String? role;

  /// An explicit project inventory total, as opposed to its site breakdown.
  final bool total;

  /// A site's share of project inventory or a server's role allocation.
  final bool allocation;
  final RequirementScope? scope;

  /// True when the number describes how many existing devices a connection
  /// uses ("connect 5 PCs to Switch 1"), not how many to create.
  final bool distribution;

  const ExtractedQuantity({
    required this.kind,
    required this.value,
    required this.start,
    required this.end,
    this.site,
    this.increment = false,
    this.correction = false,
    this.minimum = false,
    this.maximum = false,
    this.role,
    this.total = false,
    this.allocation = false,
    this.scope,
    this.distribution = false,
  });
}

/// Slot pipeline: composed extractors instead of a pile of competing regexes.
///
/// Each extractor reads the normalized lower-case text and contributes slots;
/// later merge rules (labels raise counts, per-site clauses multiply, defaults
/// fill) are applied here so `parseSimple` consumes one coherent result.
///
/// Behavior-preserving: `parseSimple` delegates to this pipeline and the
/// existing parser suite must pass unmodified.
class BriefSlotPipeline {
  // Hoisted hot-path patterns (perf): constructed once instead of per call.
  static final RegExp _rx1 = RegExp(r'\b(?:more|extra|additional|further)\b');
  static final RegExp _rx2 = RegExp(
    r'\b(?:add|include|create|introduce|insert)\s+(?:(?:another|more|an\s+additional)\s+)?$',
  );
  static final RegExp _rx3 = RegExp(
    r'(?:at\s+most|no\s+more\s+than|not\s+more\s+than|up\s+to|under|below|fewer\s+than|less\s+than|maximum\s+of)\s*$',
  );
  static final RegExp _rx4 = RegExp(
    r'(?:under|below|fewer\s+than|less\s+than)\s*$',
    caseSensitive: false,
  );
  static final RegExp _rx5 = RegExp(
    r'\b(?:router\s+dhcp|dhcp\s+(?:server\s+)?(?:on|from|by)\s+(?:the\s+)?(?:router|r\d+)\b|'
    r'(?:router|r\d+)\s+(?:provides?|serves?|runs?|hosts?)\s+dhcp|'
    r'(?:router|r\d+)\s+(?:as\s+(?:a\s+)?|for\s+)dhcp)',
    caseSensitive: false,
  );
  static final RegExp _rx6 = RegExp(
    r'\b(?:no|without|zero|0)\s+servers?\b|\bdo\s+not\s+(?:add|include|create|use)\s+servers?\b',
    caseSensitive: false,
  );
  static final RegExp _rx7 = RegExp(
    r'\bdns\b[^,;.]{0,24}?\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}',
  );
  static final RegExp _rx8 = RegExp(
    r'\b(first|second|third|fourth|fifth|sixth|seventh|eighth)\s+'
    r'(routers?|switch(?:es)?|pcs?|servers?)\b',
    caseSensitive: false,
  );
  static final RegExp _rx9 = RegExp(
    r'\b(?:connect(?:ed|ing|s)?|cable[ds]?|cabling|attach(?:ed|ing|es)?|'
    r'link(?:ed|ing|s)?|wire[ds]?|wiring|plug(?:ged|ging|s)?|'
    r'spread(?:ing|s)?|distribut(?:e|es|ed|ing)|'
    r'hook(?:ed|ing|s)?(?:\s+up)?)\b[^.;]{0,24}$',
    caseSensitive: false,
  );
  static final RegExp _rx10 = RegExp(
    r'^[^.;]{0,40}?\b(?:to|into|onto)\s+\S',
    caseSensitive: false,
  );
  static final RegExp _rx11 = RegExp(r'\bvlans?\s+(?:\d+\s*(?:,|and|&)?\s*)*$');
  static final RegExp _rx12 = RegExp(r'^\d+$');
  static final RegExp _rx13 = RegExp(r'^\s+(more|extra|additional|further)\b');
  static final RegExp _rx14 = RegExp(r'\b(each|every)\b');
  static final RegExp _rx15 = RegExp(r'^\s+of\s+(\d+)');
  static final RegExp _rx16 = RegExp(
    r'(\d+)\s+(?:branch\s+)?(?:offices?|branches|sites?|floors?|buildings?|rooms?|stores?|shops?|lobbies|lobby|cafes?|cafeterias?|warehouses?|halls?)',
  );
  static final RegExp _rx17 = RegExp(r'[.;\n]');
  static final RegExp _rx18 = RegExp(
    r'^\s+((?:core|edge|access|distribution|main|central)\s+)?'
    r'(routers?|switch(?:es)?|pcs?|servers?)\b',
  );
  static final RegExp _rx19 = RegExp(r'[.;\n]');
  static final RegExp _rx20 = RegExp(r'\b(\d{1,3})\s+of\s+them\b');
  static final RegExp _rx21 = RegExp(
    r'\b(?:users?|people|employees?|staff|headcount|students?)\b',
  );
  static final RegExp _rx22 = RegExp(
    r'\b(?:total(?:\s+of)?|overall|global(?:\s+total)?)\s*[:=]?\s*$',
  );
  static final RegExp _rx23 = RegExp(r'^\s*(?:in\s+total|total|overall)\b');
  static final RegExp _rx24 = RegExp(r'\b(?:and|plus)\b[^,;.]{0,24}$');
  static final RegExp _rx25 = RegExp(
    r'\b(?:\d{1,2}|a|an|one|two|three|four|five|six|seven|eight|nine|ten)\s+'
    r'(?:dhcp|dhcpv6|dns|http|https|web|aaa|radius|tacacs\+?|ftp|mail|email|'
    r'ntp|tftp|syslog)\b',
  );
  static final RegExp _rx26 = RegExp(
    r'(?<![\d.])(\d{1,3})\s*(?:to|\u2013|\u2014|-)\s*$',
  );
  static final RegExp _rx27 = RegExp(r'^\s*$');
  static final RegExp _rx28 = RegExp(
    r'(?:at\s+least|no\s+fewer\s+than|not\s+less\s+than|more\s+than|over|minimum\s+of)\s*$',
    caseSensitive: false,
  );
  static final RegExp _rx29 = RegExp(r'^\d');
  static final RegExp _rx30 = RegExp(r'^(?:[a-z]+\d+|\d+)[a-z0-9]*$');
  static final RegExp _rx31 = RegExp(
    r'[a-z0-9]+(?:-[a-z0-9]+)*',
    caseSensitive: false,
  );
  static final RegExp _rx32 = RegExp(r'^[./]\d');
  static final RegExp _rx34 = RegExp(
    r'\b(?:domain|directory|active\s+directory|ad)\s+$',
    caseSensitive: false,
  );
  static final RegExp _rx35 = RegExp(
    r'\b(?:do\s+not|don.t|never|must\s+not|should\s+not)\s+'
    r'(?:add|include|create|introduce|insert)\b',
  );
  static final RegExp _rx36 = RegExp(
    r'\b(?:but|however)\s+(?:do\s+)?(?:add|include|create|introduce|insert)\b',
  );
  static final RegExp _rx37 = RegExp(
    r'\b(?:at\s+least|at\s+most|no\s+more\s+than|no\s+fewer\s+than|not\s+more\s+than|not\s+less\s+than|up\s+to)\s*$',
  );
  static final RegExp _rx38 = RegExp(r'\d');
  static final RegExp _rx39 = RegExp(
    r"(?:don'?t|do\s+not|without|never|not|no|skip|omit|excluding)\b[^,;.]{0,25}$",
    caseSensitive: false,
  );
  static final RegExp _rx40 = RegExp(r'\bto\s+\w+\s*$', caseSensitive: false);
  static final RegExp _rx41 = RegExp(
    r'^\w+(?:\s+servers?)?\s+(?:is|are|was|were)?\s*(?:not|never|no\s+longer)\s+'
    r'(?:needed|required|wanted|used|enabled)\b',
    caseSensitive: false,
  );
  // "each with|has|gets ...": the word introduces a per-device list.
  static final RegExp _eachListOpener = RegExp(
    r'^\s+(?:with|has|have|having|gets?|needs?|contains?|includes?)\b',
  );
  static final RegExp _onlyCommas = RegExp(r'^[\s,]*$');
  // A comma that ends a per-repetition list: what follows belongs to the
  // whole site ("..., and one router for the whole building", "..., plus a
  // router in the it room").
  static final RegExp _globalTail = RegExp(
    r',\s*(?:and\s+|plus\s+)?(?=[^,.;]*?\b(?:for the whole\b|for all\b|'
    r'for the entire\b|in total\b|overall\b|for the building\b|for the office\b|'
    r'for the site\b|for the network\b|in the (?:it|server|technical|'
    r'equipment)\s+(?:room|closet)\b))',
  );

  static const _roleWords = <String, String>{
    'dhcp': 'dhcp',
    'dhcpv6': 'dhcpv6',
    'dns': 'dns',
    'http': 'http',
    'https': 'http',
    'web': 'http',
    'aaa': 'aaa',
    'radius': 'aaa',
    'email': 'email',
    'mail server': 'email',
    'ftp': 'ftp',
    'ntp': 'ntp',
    'tftp': 'tftp',
    'syslog': 'syslog',
    'iot': 'iot',
    'prp': 'prp',
    'snmp': 'snmp',
    'vm management': 'vm',
    'vm': 'vm',
    'tacacs': 'aaa',
    'tacacs+': 'aaa',
  };

  static final _aaaWord = RegExp(
    r'\baaa\b|\btacacs\+?\b|\bradius\b',
    caseSensitive: false,
  );

  /// Run the full pipeline over a raw brief.
  static BriefSlots extract(String projectName, String rawText) {
    final text = NetworkIntent.bridgeBrief(rawText);
    final lower = text.toLowerCase();

    final counts = extractCounts(lower, text);
    final roles = extractRoles(text);
    final routing = extractRouting(lower);
    final sites = NetworkIntent.siteCount(text);
    final perSite = sites == null ? null : NetworkIntent.perSiteCounts(text);

    return BriefSlots(
      counts: counts,
      roles: roles,
      impliesServer: _aaaWord.hasMatch(lower),
      perSite: perSite,
      sites: sites,
      routing: routing,
    );
  }

  /// Quantity mentions with their normalized-text offsets. This exposes the
  /// existing clause and negation rules to request interpretation without
  /// reimplementing quantity parsing in a second reader.
  static List<ExtractedQuantity> extractQuantities(String rawText) {
    return _extractQuantitiesFromNormalized(NetworkIntent.bridgeBrief(rawText));
  }

  /// Read the result of [NetworkIntent.bridgeBriefWithMapping] directly so
  /// offsets stay in the same normalized message as its source map.
  static List<ExtractedQuantity> extractNormalizedQuantities(
    String normalizedText,
  ) => _extractQuantitiesFromNormalized(normalizedText);

  static List<ExtractedQuantity> _extractQuantitiesFromNormalized(
    String normalizedText,
  ) {
    final lower = normalizedText.toLowerCase();
    final clauses = _clauses(lower);
    final scopeReader = RequirementScopeReader(normalizedText);
    return [
      for (final quantity in _quantityRecords(lower))
        if (quantity.end > quantity.at)
          if (_clauseOf(clauses, quantity.at) case final clause)
            ExtractedQuantity(
              kind: quantity.kind,
              value: _strictUpperBoundValue(
                quantity.value,
                clause.text,
                quantity.at - clause.start,
              ),
              start: quantity.at,
              end: quantity.end,
              site: quantity.site,
              increment:
                  _rx1.hasMatch(lower.substring(quantity.at, quantity.end)) ||
                  _rx2.hasMatch(
                    clause.text.substring(0, quantity.at - clause.start),
                  ),
              correction: quantity.correction,
              minimum: _minimumBefore(
                clause.text.substring(0, quantity.at - clause.start),
              ),
              maximum: _rx3.hasMatch(
                clause.text.substring(0, quantity.at - clause.start),
              ),
              role: quantity.role,
              total: quantity.total,
              allocation:
                  quantity.site != null ||
                  (quantity.kind == 'server' &&
                      (quantity.role ?? '').isNotEmpty),
              scope: quantity.site != null
                  ? RequirementScope(
                      kind: RequirementScopeKind.site,
                      scopeId: quantity.site!,
                      siteId: quantity.site!,
                    )
                  : scopeReader.scopeAt(
                      quantity.at,
                      end: quantity.end,
                      includeService: false,
                    ),
              distribution: quantity.distribution,
            ),
    ];
  }

  static int _strictUpperBoundValue(int value, String clause, int localAt) {
    if (value <= 0) return value;
    final prefix = clause.substring(0, localAt.clamp(0, clause.length));
    if (_rx4.hasMatch(prefix)) {
      return value - 1;
    }
    return value;
  }

  static final _tacacsOrRadius = RegExp(r'\btacacs\+?\b|\bradius\b');

  static final _wifiWord = RegExp(r'\b(wifi|wi-fi|wireless|wlan)\b');

  // Case-insensitive: a brief typed "r1, r2, sw1" names the same
  // devices as "R1, R2, SW1" - the old uppercase-only patterns dropped
  // every lowercase label outright.
  static final _routerLabel = RegExp(r'\bR(\d+)\b', caseSensitive: false);
  static final _switchLabel = RegExp(r'\bSW(\d+)\b', caseSensitive: false);
  static final _pcLabel = RegExp(r'\bPC(\d+)\b', caseSensitive: false);
  static final _serverLabel = RegExp(r'\bSRV(\d+)\b', caseSensitive: false);
  // The other kinds' label prefixes (devicePrefixes): "AP1 and AP2",
  // "FW1", "WLC1" used to vanish entirely - no label raise existed.
  static final _apLabel = RegExp(r'\bAP(\d+)\b', caseSensitive: false);
  static final _firewallLabel = RegExp(r'\bFW(\d+)\b', caseSensitive: false);
  static final _wlcLabel = RegExp(r'\bWLC(\d+)\b', caseSensitive: false);
  static final _printerLabel = RegExp(r'\bPRN(\d+)\b', caseSensitive: false);
  static final _laptopLabel = RegExp(r'\bLT(\d+)\b', caseSensitive: false);
  static final _phoneLabel = RegExp(r'\bPH(\d+)\b', caseSensitive: false);
  static final _wirelessRouterLabel = RegExp(
    r'\bWR(\d+)\b',
    caseSensitive: false,
  );

  /// Router-owned DHCP is not a request to provision a Server-PT.
  static bool routerDhcpRequested(String text) => _rx5.hasMatch(text);

  static bool _serversExcluded(String text) => _rx6.hasMatch(text);

  /// Device counts - the offline parser's own rules, in the parser's own
  /// order, so the app has ONE implementation of "what did this brief ask
  /// for": [NetworkIntent.parseSimple] consumes this map instead of keeping
  /// a second copy that could drift away from it.
  ///
  /// Order matters and mirrors the parser exactly: quantity phrases, bare
  /// mentions, AAA and service roles provisioning a server, the rest of the
  /// catalog, wifi, per-site multiplication, explicit labels, named server
  /// labels, and the tiny-office default.
  static Map<String, int> extractCounts(
    String lower,
    String normText, {
    bool tinyOfficeDefault = true,
  }) {
    final counts = <String, int>{};

    // Every quantity the brief states, clause by clause, so a count split
    // across clauses adds up instead of being read once: see
    // [quantityTotal].
    final records = _quantityRecords(lower);

    // Model numbers are not quantities: "Cisco 2911 routers" means named
    // 2911 routers, not 2911 devices. Router/switch quantities are capped
    // at three digits, exactly as the parser reads them.
    var routerCount = _quantityTotal(records, 'router') ?? 0;
    if (routerCount == 0 && _mentionedBeyondHowMany(lower, const ['router'])) {
      routerCount = 1;
    }
    var switchCount = _quantityTotal(records, 'switch') ?? 0;
    if (switchCount == 0 && _mentionedBeyondHowMany(lower, const ['switch'])) {
      switchCount = 1;
    }
    // A bare "pc" means one, like every other kind: "one PC for testing"
    // asks for a PC whether or not it spells a digit.
    var pcCount = _quantityTotal(records, 'pc') ?? 0;
    if (pcCount == 0 &&
        _mentionedBeyondHowMany(lower, const [
          'pc',
          'computer',
          'workstation',
          'hosts',
          'desktop',
        ])) {
      pcCount = 1;
    }
    // Counted generic devices ("4 devices and a router") are endpoints
    // only when nothing more specific was named - see [_pcQty]. An
    // inventory total over named kinds never reaches here (pcCount > 0).
    if (pcCount == 0) {
      final generic = RegExp(
        r'\b(\d+)\s+(?:end\s+)?devices?\b',
      ).firstMatch(lower);
      if (generic != null) {
        pcCount = int.tryParse(generic.group(1) ?? '') ?? 0;
      }
    }
    var serverCount = _quantityTotal(records, 'server') ?? 0;
    serverCount = _additiveRoleServer(records, lower, serverCount);
    if (serverCount == 0 &&
        _mentionedBeyondHowMany(lower, const [
          'server',
          'nas',
          'network attached storage',
        ])) {
      serverCount = 1;
    }
    // An AAA/TACACS+/RADIUS ask with no server named still means an AAA
    // server exists to configure - without it the role had no owner.
    // A refused AAA ("aaa is not needed") provisions nothing.
    if (serverCount == 0 &&
        !_serversExcluded(lower) &&
        (lower.contains('aaa') || _tacacsOrRadius.hasMatch(lower)) &&
        !_roleMentionNegated(lower, 'aaa') &&
        !_roleMentionNegated(lower, 'tacacs') &&
        !_roleMentionNegated(lower, 'radius')) {
      serverCount = 1;
    }
    // A role with an explicit router owner is not server inventory. Other
    // named roles still provision a server unless the brief excludes servers.
    // Start-anchored (no trailing boundary) so everyday compounds like
    // "website" still carry their role word ("web") into this check.
    if (serverCount == 0 &&
        !_serversExcluded(lower) &&
        _roleWords.keys.any(
          (word) =>
              !(word == 'dhcp' && routerDhcpRequested(lower)) &&
              // "dns 8.8.8.8" names an outside resolver, not a server
              // to build: the address is the whole ask.
              !(word == 'dns' && _rx7.hasMatch(lower)) &&
              RegExp('\\b${RegExp.escape(word)}').hasMatch(lower) &&
              !_roleMentionNegated(lower, word),
        )) {
      serverCount = 1;
    }
    counts['router'] = routerCount;
    counts['switch'] = switchCount;
    counts['pc'] = pcCount;
    counts['server'] = serverCount;

    // every other catalog kind, counted the same way (word-boundary test so
    // a plain contains('ap') never reads 'laptop' as an AP)
    for (final kind in deviceKinds) {
      if (const ['router', 'switch', 'pc', 'server'].contains(kind.type)) {
        continue;
      }
      var n = _quantityTotal(records, kind.type) ?? 0;
      if (n == 0 && _mentionedBeyondHowMany(lower, kind.keywords)) {
        n = 1;
      }
      if (n > 0) counts[kind.type] = n;
    }

    // 'wireless' alone still means a wireless network: one AP - unless
    // every wireless mention is negated ("no wireless at all", "wired
    // only, not wifi"), which used to invent the AP it was excluding.
    if ((counts['wireless'] ?? 0) == 0 &&
        _wifiWord.hasMatch(lower) &&
        !_wifiNegated(lower)) {
      counts['wireless'] = 1;
    }

    // Bare model names are devices: "a 2911 and a 2960", "ISR4331 and
    // ISR4331". A mention the type word already counted never raises the
    // total (see [_bareModelCounts]), and a restated model never exceeds
    // a stated quantity, so this can only lift a count the quantity and
    // bare-mention rules missed entirely.
    for (final e in _bareModelCounts(lower).entries) {
      if (e.value > (counts[e.key] ?? 0)) counts[e.key] = e.value;
    }

    // per-site clauses can only raise a count, never shrink the plan
    final sites = NetworkIntent.siteCount(normText);
    final perSite = sites == null
        ? null
        : NetworkIntent.perSiteCounts(normText);
    if (perSite != null) {
      int perSiteTotal(String type) {
        if (records.any((r) => r.kind == type && r.site == null && r.total)) {
          return counts[type] ?? 0;
        }
        final per = perSite[type] ?? 0;
        if (per <= 0) return counts[type] ?? 0;
        final total = per * sites!;
        return total > (counts[type] ?? 0) ? total : counts[type] ?? 0;
      }

      for (final type in ['router', 'switch', 'pc', 'server']) {
        counts[type] = perSiteTotal(type);
      }
      for (final type in counts.keys.toList()) {
        counts[type] = perSiteTotal(type);
      }
    }

    // MULTI-SITE COMPLETION: "two physical sites and 50 PCs" describes a
    // network, not a PC farm. When the brief names several sites, states no
    // per-site breakdown ("each with ...") and carries no infrastructure
    // of its own, each site gets a router and its share of access switches
    // so the plan matches the multi-site network that was described. The
    // parser adds the matching assumption and question to the plan.
    if (completesMultiSite(lower, normText)) {
      final sites = NetworkIntent.siteCount(normText)!;
      var endpoints = 0;
      for (final t in const ['pc', 'server', 'phone', 'printer', 'laptop']) {
        endpoints += counts[t] ?? 0;
      }
      final perSiteEndpoints = (endpoints + sites - 1) ~/ sites;
      final switchesPerSite = perSiteEndpoints <= 22
          ? 1
          : (perSiteEndpoints + 21) ~/ 22;
      counts['router'] = sites;
      counts['switch'] = sites * switchesPerSite;
    }

    // explicit labels are authoritative when the user names devices
    void raiseByLabel(String type, RegExp pattern) {
      if (records.any((r) => r.kind == type && r.site == null && r.total)) {
        return;
      }
      final highest = pattern
          .allMatches(normText)
          .map((m) => int.tryParse(m.group(1) ?? '') ?? 0)
          .fold(0, (max, v) => v > max ? v : max);
      if (highest > (counts[type] ?? 0)) counts[type] = highest;
    }

    raiseByLabel('router', _routerLabel);
    raiseByLabel('switch', _switchLabel);
    raiseByLabel('pc', _pcLabel);
    raiseByLabel('server', _serverLabel);
    raiseByLabel('wireless', _apLabel);
    raiseByLabel('firewall', _firewallLabel);
    raiseByLabel('wlc', _wlcLabel);
    raiseByLabel('printer', _printerLabel);
    raiseByLabel('laptop', _laptopLabel);
    raiseByLabel('phone', _phoneLabel);
    raiseByLabel('wireless-router', _wirelessRouterLabel);

    // Ordinal references name a numbered device: "the third switch"
    // only exists in a lab with three switches, exactly as SW3 does.
    const ordinals = {
      'first': 1,
      'second': 2,
      'third': 3,
      'fourth': 4,
      'fifth': 5,
      'sixth': 6,
      'seventh': 7,
      'eighth': 8,
    };
    for (final m in _rx8.allMatches(lower)) {
      final kindWord = m.group(2)!.toLowerCase();
      final type =
          _wordTypeForMention[kindWord] ??
          (kindWord.startsWith('switch')
              ? 'switch'
              : kindWord.startsWith('router')
              ? 'router'
              : kindWord.startsWith('pc')
              ? 'pc'
              : 'server');
      final n = ordinals[m.group(1)!.toLowerCase()]!;
      if (n > (counts[type] ?? 0)) counts[type] = n;
    }

    // Servers the brief names one by one ("DHCP1, DNS1, WEB1, AAA1, FTP1
    // and MAIL1") are the authoritative count as well as the names.
    final namedServers = NetworkIntent.namedServerLabels(normText);
    if (!records.any((r) => r.kind == 'server' && r.site == null && r.total) &&
        namedServers.length > (counts['server'] ?? 0)) {
      counts['server'] = namedServers.length;
    }

    // Ratio sizing: "a switch per 10 pcs, 30 pcs total" asks for one switch
    // per ten PCs, so with thirty PCs the switch count is three - the restated
    // total already won for the PCs above. This runs in the merge step, after
    // every count (including totals and labels) is settled: kindA is sized
    // as ceil(kindB total / N), but only when the brief states no kindA count
    // of its own outside the ratio phrase itself. A bare "a switch" inside
    // the phrase is the ratio's own wording, not that explicit count.
    final ratioClauses = _clauses(lower);
    for (final m in _ratioPerPattern.allMatches(lower)) {
      final kindA = _wordTypeForMention[m.group(1)!.toLowerCase()];
      final kindB = _wordTypeForMention[m.group(3)!.toLowerCase()];
      if (kindA == null || kindB == null || kindA == kindB) continue;
      final per = int.parse(m.group(2)!);
      if (per <= 0) continue;
      final clause = _clauseOf(ratioClauses, m.start);
      final local = m.start - clause.start;
      if (_negationBefore(clause.text, local) ||
          _correctionBefore(clause.text, local)) {
        continue;
      }
      final explicitOutside = records.any(
        (r) =>
            r.kind == kindA &&
            !r.distribution &&
            (r.at < m.start || r.at >= m.end || r.end > m.end),
      );
      final labelPattern = switch (kindA) {
        'router' => _routerLabel,
        'switch' => _switchLabel,
        'pc' => _pcLabel,
        'server' => _serverLabel,
        _ => null,
      };
      if (explicitOutside ||
          (labelPattern != null && labelPattern.hasMatch(normText))) {
        continue;
      }
      final kindBTotal = counts[kindB] ?? _quantityTotal(records, kindB) ?? 0;
      if (kindBTotal <= 0) continue;
      final needed = (kindBTotal + per - 1) ~/ per;
      if (needed > (counts[kindA] ?? 0)) counts[kindA] = needed;
    }

    // A brief of only servers describes a lab, not a row of floating boxes:
    // a Server-PT has one Ethernet port and nothing to plug into. Give it the
    // switch a person would draw, and - when the brief asks for AAA - the
    // router those logins are applied to. A correction fragment opts out: it
    // adjusts a standing lab that already has its own gear.
    if (tinyOfficeDefault &&
        (counts['server'] ?? 0) > 0 &&
        (counts['router'] ?? 0) == 0 &&
        (counts['switch'] ?? 0) == 0) {
      counts['switch'] = 1;
      if (lower.contains('aaa') || _tacacsOrRadius.hasMatch(lower)) {
        counts['router'] = 1;
      }
    }

    // all-empty default: a tiny office. Only the four kinds count here,
    // exactly as the parser applies it: "2 firewalls" with no router still
    // gets its router and switch. A caller counting a CORRECTION fragment
    // ("actually 8 pcs") opts out: the kinds the correction did not name
    // must stay with the standing lab, not grow an office out of nothing.
    final explicitLaptopList =
        (counts['laptop'] ?? 0) > 0 &&
        records.any((r) => r.kind == 'laptop') &&
        counts.entries
            .where((e) => e.value > 0)
            .every((e) => e.key == 'laptop');
    if (tinyOfficeDefault &&
        !explicitLaptopList &&
        (counts['router'] ?? 0) == 0 &&
        (counts['switch'] ?? 0) == 0 &&
        (counts['pc'] ?? 0) == 0 &&
        (counts['server'] ?? 0) == 0) {
      counts['router'] = 1;
      counts['switch'] = 1;
    }
    return counts;
  }

  /// The kind the brief counted LAST, or null when it counted nothing.
  ///
  /// A bare correction ("actually 8") names no kind of its own; it corrects
  /// the kind the conversation was last talking about - the same recency the
  /// elliptical quantities ("... and the ground floor 4") already resolve
  /// by. "2 routers, 2 switches and 50 PCs, actually 8" is eight PCs.
  static String? lastCountedKind(String lower) {
    final records = _quantityRecords(lower);
    for (var i = records.length - 1; i >= 0; i--) {
      if (records[i].value > 0 && !records[i].distribution) {
        return records[i].kind;
      }
    }
    return null;
  }

  static final _fragmentSplit = RegExp(r'[\n.]');

  /// Server roles in the order the brief said them, sentence by sentence,
  /// with the same distribute-to-"the other" rule the parser applies.
  static List<String> extractRoles(String normText) {
    final found = <String>[];
    final fragments = normText.toLowerCase().split(_fragmentSplit);
    for (final frag in fragments) {
      final hits = <MapEntry<int, String>>[];
      _roleWords.forEach((word, role) {
        final at = frag.indexOf(word);
        if (at >= 0) hits.add(MapEntry(at, role));
      });
      // Everyday words for the same services: "a website" is http, "login
      // accounts" is aaa, "shared folders" is ftp. Longest first, so "web
      // server" is not read as the bare word "web" standing in for http.
      final everyday = <String, List<String>>{
        for (final entry in DomainVocabulary.everydayServiceWords().entries)
          entry.key: entry.value,
      };
      everyday.forEach((role, words) {
        for (final word in words) {
          final at = frag.indexOf(word);
          if (at >= 0) hits.add(MapEntry(at, role));
        }
      });
      hits.sort((a, b) => a.key.compareTo(b.key));
      for (final hit in hits) {
        if (!found.contains(hit.value)) found.add(hit.value);
      }
    }
    return found;
  }

  static String extractRouting(String lower) =>
      NetworkIntent.resolveRouting(lower) ?? 'static';

  /// How many routers each site of a multi-site brief asked for, in the order
  /// the brief named the sites.
  ///
  /// "Site A ... with 2 routers ... Site B is a branch with 1 router" reads as
  /// `[2, 1]`. Nodes are created in that same order (R1 and R2 are Site A's,
  /// R3 is the branch's), so this is what lets the addressing step place a
  /// subnet the brief qualified with a site word - "192.168.20.0/24 at the
  /// branch" - on the LAN that site actually owns, instead of handing it to
  /// whichever LAN link happened to come second.
  ///
  /// An empty list means the brief did not split its routers by site (a
  /// single-site brief, or one that names no site at all).
  static List<int> siteRouterCounts(String normText) {
    final lower = NetworkIntent.bridgeBrief(normText).toLowerCase();
    final records = _quantityRecords(lower);
    final order = <String>[];
    for (final r in records) {
      if (r.distribution) continue;
      if (r.kind == 'router' && r.site != null && !order.contains(r.site)) {
        order.add(r.site!);
      }
    }
    final out = <int>[];
    for (final label in order) {
      var total = 0;
      for (final r in records) {
        if (r.kind != 'router' || r.site != label) continue;
        // Same rule [quantityTotal] applies inside one site: a repeat
        // restates the count rather than adding to it.
        total = r.correction
            ? r.value
            : (r.add ? total + r.value : (r.value > total ? r.value : total));
      }
      if (total > 0) out.add(total);
    }
    return out;
  }

  /// Explicit per-site inventory counts, in the order the sites appear in the
  /// brief. Repeated "each branch" clauses are expanded into stable IDs such
  /// as `branch#1`; site ownership is never inferred from device numbering.
  static Map<String, Map<String, int>> siteDeviceCounts(String rawText) {
    final lower = NetworkIntent.bridgeBrief(rawText).toLowerCase();
    final records = _quantityRecords(lower);
    final siteOrder = <String>[];
    for (final record in records) {
      final site = record.site;
      if (site != null && !siteOrder.contains(site)) siteOrder.add(site);
    }
    final result = <String, Map<String, int>>{};
    for (final site in siteOrder) {
      final counts = <String, int>{};
      for (final kind in deviceKinds.map((item) => item.type)) {
        final own = records
            .where(
              (record) =>
                  !record.distribution &&
                  record.site == site &&
                  record.kind == kind,
            )
            .toList();
        if (own.isEmpty) continue;
        final total = _inventoryTotal(own);
        if (total > 0) counts[kind] = total;
      }
      if (counts.isNotEmpty) result[site] = counts;
    }
    return result;
  }

  // --- quantities across clauses ------------------------------------------

  static final RegExp _credentialValuePrefix = RegExp(
    r'\b(?:password|passwd|pwd|pass|secret|psk|key|pin)\s*'
    r'(?:is\s+|[:=]\s*)?$',
  );

  /// Rejects digits that appear as a credential value ("password 568\ndhcp
  /// server", "secret: 123 servers") even when separated by whitespace or a
  /// newline from the credential keyword.
  static bool _numberIsCredentialValueAt(String text, int at) {
    if (at <= 0) return false;
    final start = at > 40 ? at - 40 : 0;
    return _credentialValuePrefix.hasMatch(text.substring(start, at));
  }

  // "5 x pc": the multiplier cross between the number and the noun. Each
  // quantity pattern below allows it, non-capturing so group 1 stays the
  // number and group 2 (where present) stays the role adjectives.
  //
  // Two more gaps sit in the same place in every pattern:
  // * "two of those wireless access points" - the demonstrative between the
  //   count and the noun. Only "of those/these": "2 of the switches" names a
  //   subset of switches that exist, and is not a quantity of new ones;
  // * "two 24 port switches" - a port count is part of the model being
  //   described, not a second quantity, so it never blocked the phrase.
  static const _qtyGap = r'(?:of\s+(?:those|these)\s+)?';
  static const _portCount = r'(?:(?:\d{1,4})[\s-]*ports?\s+)?';

  static final _routerQty = RegExp(
    r'\b(\d+|a|an)\s*(?:x\s+|×\s+)?(?:(?:more|extra|additional|further)\s+)?'
    '$_qtyGap'
    r'((?:(?:core|edge|distribution|backbone|wan|hq|branch|main|central)\s+)*)'
    r'routers?\b',
  );

  static final _switchQty = RegExp(
    r'\b(\d+|a|an)\s*(?:x\s+|×\s+)?(?:(?:more|extra|additional|further)\s+)?'
    '$_qtyGap$_portCount'
    r'((?:(?:core|access|distribution|multilayer|layer\s+3|managed|unmanaged)\s+)*)'
    r'switch(?:es)?\b',
  );

  static final _pcQty = RegExp(
    r'(?<![\d./])\b(\d+)\s*(?:x\s+|×\s+)?(?:(?:more|extra|additional|further)\s+)?'
    '$_qtyGap'
    r'(?:wired\s+)?'
    // Only the plural "hosts": singular "host" is also infrastructure
    // wording ("a host route"), and counting it would invent a PC.
    // "desktops" and "end devices" are the endpoint words home and office
    // briefs use ("10 desktops", "10 end devices"). A counted GENERIC
    // "devices" is deliberately not here: an inventory brief totals it
    // over the named kinds ("exactly 48 devices" above a list of routers,
    // switches, PCs...), and counting it again as PCs inflated a pinned
    // 48-device lab to 72. [extractCounts] reads generic devices only
    // when no endpoint kind was named at all.
    r'(?:pcs?|computers?|workstations?|hosts|desktops?|end\s+devices?)\b',
  );

  static final _serverQty = RegExp(
    r'\b(\d+|a|an)\s*(?:x\s+|×\s+)?(?:(?:more|extra|additional|further)\s+)?'
    '$_qtyGap'
    // "3 separate servers for dns dhcp and web": these say the servers are
    // distinct boxes. They are not roles, so they stay out of group 2.
    r'(?:(?:separate|dedicated|individual|distinct)\s+)*'
    r'((?:(?:second|web|http|https|dhcp|dns|tacacs\+?|aaa|radius|ftp|mail|email|ntp|syslog)\s+)*)'
    r'(?:servers?(?:-pt)?|nas|network attached storage)\b',
  );

  static final Map<String, RegExp> _keywordQty = {
    for (final kind in deviceKinds)
      for (final k in kind.keywords)
        k: RegExp(
          '\\b(\\d+)\\s*(?:x\\s+|×\\s+)?(?:(?:more|extra|additional|further)\\s+)?'
          '$_qtyGap'
          '${kind.type == 'printer' ? r'(?:wired\s+)?' : ''}'
          '${RegExp.escape(k)}s?\\b',
        ),
  };

  /// "`<kind> <N>`" ("routers 2, switches 4, pcs 20"): the whiteboard
  /// inventory order, precompiled per keyword like [_keywordQty]. The
  /// bare ambiguous form excludes model-like long numbers; punctuation permits explicit counts. A value may not be glued to an address
  /// or a following fraction, so a model after its noun ("switch 2960")
  /// never reads as a count.
  static final Map<String, RegExp> _nounBeforeQty = {
    for (final kind in deviceKinds)
      for (final k in kind.keywords)
        k: RegExp(
          '\\b${RegExp.escape(k)}(?:es|s)?(?:\\s*[:=]\\s*(?=\\d)|\\s+(?=\\d{1,3}(?!\\d)))(\\d+)(?!\\d|[./:]\\d)',
          caseSensitive: false,
        ),
  };

  /// "both `<kind>`": the pair quantifier, precompiled per keyword like
  /// [_keywordQty]. Only the kind named right after "both" (past a short
  /// adjective run) is counted - see the scan in [_quantityRecords].
  static final Map<String, RegExp> _bothQty = {
    for (final kind in deviceKinds)
      for (final k in kind.keywords)
        k: RegExp(
          r'\bboth\s+(?:(?:core|edge|distribution|backbone|wan|hq|branch|main|central|access|multilayer|managed|unmanaged)\s+)*'
          '${RegExp.escape(k)}(?:es|s)?\\b',
          caseSensitive: false,
        ),
  };

  /// One quantity the brief stated for a device kind: the number, the kind
  /// it names, where it was said, and how it relates to the kind's other
  /// amounts (which site it belongs to, whether it corrects an earlier
  /// number, whether it is announced as an addition).
  /// A connection instruction that names where the devices go
  /// ("connect 5 PCs to Switch 1") is a distribution of the inventory, not
  /// another requirement for it.
  ///
  /// The destination matters. "connect two routers over a serial WAN" is a
  /// request to build two routers, not a note about two that already exist;
  /// treating every connection verb as distribution made that brief plan one
  /// router and lose the serial WAN entirely.
  static bool _distributionAt(String clause, int start, int end) {
    final before = clause.substring(0, start.clamp(0, clause.length));
    final after = clause.substring(end.clamp(0, clause.length));
    final connector = _rx9.hasMatch(before);
    if (!connector) return false;
    return _rx10.hasMatch(after);
  }

  /// Characters that glue a number to the token it belongs to: a password
  /// written `Net@99`, an address written `10.0.0.99`, a hostname, a port.
  static const _tokenGlueCharacters =
      r'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'
      r'@./\_#$%^&*+=:';

  /// True when a quantity's number starts in the MIDDLE of a token.
  ///
  /// The quantity patterns open with `\b`, which treats a symbol as a word
  /// boundary: in `password Net@99 dhcp server` the `0` of `@99` starts a
  /// new word, and "99 dhcp server" then read as a quantity of DHCP servers.
  /// A brief asking for one AAA server, one DHCP server and one HTTP server -
  /// with the password in between - came back as 99 servers plus an AAA
  /// server, 133 devices for an office that stated 35. The same read turned
  /// "10.0.0.99 servers" into ninety-nine servers. A count is a standalone
  /// number: a letter or a symbol that belongs to the same token means the
  /// digits are part of a password, an address or a name, not a quantity.
  static bool _numberStartsMidToken(String text, int at, String number) {
    if (int.tryParse(number) == null) return false; // "a"/"an" are not numbers
    if (at <= 0) return false;
    final previous = text[at - 1];
    if (previous.trim().isEmpty) return false;
    return _tokenGlueCharacters.contains(previous);
  }

  static List<_Qty> _quantityRecords(String lower) {
    final clauses = _clauses(lower);
    final scopeReader = RequirementScopeReader(lower);
    final records = <_Qty>[];

    void scan(String type, RegExp pattern) {
      for (final m in pattern.allMatches(lower)) {
        final at = m.start;
        // A number glued to a password, address or name is not a count - see
        // [_numberStartsMidToken] and [_numberIsCredentialValueAt].
        final first = m.group(1) ?? '';
        if (_numberStartsMidToken(lower, at, first)) continue;
        if (_numberIsCredentialValueAt(lower, at)) continue;
        // A catalog model next to its device noun identifies the model,
        // not thousands of devices, unless the prompt marks it as a count.
        if (_bareModelTypes[first] == type &&
            !numericModelIsExplicitQuantity(
              lower.substring((at - 42).clamp(0, at), at),
              lower.substring(at + first.length),
              type,
            )) {
          continue;
        }
        // "domain controller" is a software role, not Packet Tracer's generic
        // controller device: counting one invented a CTRL1 nobody asked for.
        if (_softwareControllerAt(lower, at)) continue;
        // "VLAN 20 servers" names the VLAN - the 20 is an ID, not a count.
        // Reading it inflated every later lab: "4 switches with VLAN 20
        // servers" built twenty servers where the brief named none.
        if (_rx11.hasMatch(lower.substring(0, at))) {
          continue;
        }
        final clause = _clauseOf(clauses, at);
        final local = at - clause.start;
        // "not 6 access points" states a number to REJECT, not a count.
        if (_negationBefore(clause.text, local)) continue;
        // "more than 2 switches" asks for at least three: planning the
        // stated number would make the lab SMALLER than what was asked for.
        final moreThan = _moreThanBefore(clause.text, local);
        // "5 to 10 pcs" is a range: build the lower end rather than
        // silently taking the upper one (and building the most gear
        // the user may not want). The stated range is still visible in
        // the brief the plan quotes.
        final rangeLower = _rangeLowerBefore(clause.text, local);
        // "fewer than 3 switches" caps the count at two: the public
        // quantity view already applied this, but the plan counts did
        // not, so the built lab violated the cap it had recorded.
        final stated = int.tryParse(m.group(1)!) ?? 1;
        final value =
            rangeLower ??
            (moreThan
                ? stated + 1
                : _strictUpperBoundValue(stated, clause.text, local));
        if (value <= 0) continue;
        records.add(
          _Qty(
            kind: type,
            value: value,
            at: at,
            end: m.end,
            site: scopeReader.siteAt(at, end: m.end),
            total: _explicitTotalAt(lower, scopeReader, at, m.end),
            add: _rx1.hasMatch(m.group(0)!),
            correction:
                _correctionBefore(clause.text, local) ||
                _tooManyJustBefore(lower, at),
            role: m.groupCount > 1 ? m.group(2)?.trim() : null,
            distribution: _distributionAt(
              clause.text,
              local,
              m.end - clause.start,
            ),
          ),
        );
      }
    }

    // The kind's own quantity phrases, in the parser's own patterns: the
    // first phrase of a kind is read exactly as the parser always read it,
    // and every further phrase is weighed by [quantityTotal]'s merge rules.
    for (final kind in deviceKinds) {
      switch (kind.type) {
        case 'router':
          scan(kind.type, _routerQty);
          break;
        case 'switch':
          scan(kind.type, _switchQty);
          break;
        case 'pc':
          scan(kind.type, _pcQty);
          break;
        case 'server':
          scan(kind.type, _serverQty);
          break;
        default:
          for (final k in kind.keywords) {
            scan(kind.type, _keywordQty[k]!);
          }
      }
    }
    // "both <kind>" counts exactly two, but only when "both" directly
    // quantifies the kind: "configure static routes on both routers" is two
    // routers. A following kind joined by "and" is NOT swept in - "both
    // routers and switches connect ..." still leaves the switches to the
    // bare-mention rule (one). Reading the pair here, next to its noun,
    // keeps a global both->2 rewrite out of "both ends/sides/VLANs" prose.
    void scanBoth(String type, String keyword) {
      for (final m in _bothQty[keyword]!.allMatches(lower)) {
        final at = m.start;
        if (_numberIsCredentialValueAt(lower, at)) continue;
        final clause = _clauseOf(clauses, at);
        final local = at - clause.start;
        // "not both routers" states a pair to reject, not a count.
        if (_negationBefore(clause.text, local)) continue;
        if (records.any((r) => r.at == at)) continue;
        records.add(
          _Qty(
            kind: type,
            value: 2,
            at: at,
            end: m.end,
            site: scopeReader.siteAt(at, end: m.end),
            total: _explicitTotalAt(lower, scopeReader, at, m.end),
            correction: _correctionBefore(clause.text, local),
            // Deliberately not a distribution: "both routers" names the
            // pair to build/configure, even inside a connect sentence.
          ),
        );
      }
    }

    final bothSeen = <String>{};
    for (final kind in deviceKinds) {
      for (final k in kind.keywords) {
        if (bothSeen.add('${kind.type}:$k')) scanBoth(kind.type, k);
      }
    }

    // The longest technical compound owns a quantity. Otherwise "2 analog
    // phones" becomes both 2 phones and 2 analog phones, and the fallback
    // "2 wireless" below can shadow "2 wireless controllers".
    final shadowed = records
        .where(
          (short) => records.any(
            (long) => long.at == short.at && long.end > short.end,
          ),
        )
        .toSet();
    records.removeWhere(shadowed.contains);

    // Noun-before-number: "routers 2, switches 4, pcs 20" is how an
    // inventory is written on a whiteboard, but every pattern above looks
    // BACKWARD from the noun, so this order read as one of each. The scan
    // reuses the same clause/negation/correction rules as the number-first
    // patterns, and refuses a noun a number-first record already owns
    // ("3 routers 3 switches" - the "routers 3" reading is the same three
    // routers, not another three). Candidates claim their noun span
    // longest-first, so "wireless routers 2" is the wireless routers only.
    final nounBeforeCandidates =
        <
          ({
            String kind,
            int value,
            int at,
            int end,
            int nounFrom,
            int nounTo,
            String? site,
            bool correction,
            bool add,
            bool total,
          })
        >[];
    final nounBeforeSeen = <String>{};
    for (final kind in deviceKinds) {
      final modelDigits = {
        for (final model in kind.models)
          if (_rx12.hasMatch(model)) model,
      };
      for (final k in kind.keywords) {
        if (!nounBeforeSeen.add('${kind.type}:$k')) continue;
        for (final m in _nounBeforeQty[k]!.allMatches(lower)) {
          final digits = m.group(1)!;
          final numberAt = m.start + m.group(0)!.lastIndexOf(digits);
          // A plain "router 829" names the model. An explicit plural
          // inventory label such as "routers: 829" gives a quantity.
          if (modelDigits.contains(digits) &&
              !explicitInventoryLabelBeforeNumber(
                lower.substring(m.start, numberAt),
              )) {
            continue;
          }
          // "routers:2" and "pcs = 6": the separator belongs to this phrase,
          // so the glue rule must not read the colon as part of a name.
          final separatorBefore =
              numberAt > 0 &&
              (lower[numberAt - 1] == ':' || lower[numberAt - 1] == '=');
          if (!separatorBefore &&
              _numberStartsMidToken(lower, numberAt, digits)) {
            continue;
          }
          if (_numberIsCredentialValueAt(lower, numberAt)) continue;
          if (_softwareControllerAt(lower, m.start)) continue;
          if (_rx11.hasMatch(lower.substring(0, numberAt))) {
            continue;
          }
          // A number-first (or both) record already spanning this noun
          // owns the count; the number after it belongs to the next item.
          if (records.any(
            (r) => r.kind == kind.type && r.at <= m.start && m.start < r.end,
          )) {
            continue;
          }
          // The digits themselves already start another kind's quantity:
          // "firewall 2 pcs" is one firewall and two PCs, not two
          // firewalls - the 2 belongs to the pcs named right after it.
          if (records.any((r) => r.at == numberAt)) continue;
          final clause = _clauseOf(clauses, m.start);
          final numberLocal = numberAt - clause.start;
          if (_negationBefore(clause.text, numberLocal)) continue;
          var end = m.end;
          var add = false;
          final moreAfter = _rx13.firstMatch(lower.substring(m.end));
          if (moreAfter != null) {
            add = true;
            end = m.end + moreAfter.end;
          }
          nounBeforeCandidates.add((
            kind: kind.type,
            value: int.parse(digits),
            at: m.start,
            end: end,
            nounFrom: m.start,
            nounTo: numberAt,
            site: scopeReader.siteAt(m.start, end: m.end),
            correction: _correctionBefore(clause.text, numberLocal),
            add: add,
            total: _explicitTotalAt(lower, scopeReader, m.start, m.end),
          ));
        }
      }
    }
    nounBeforeCandidates.sort((a, b) {
      final byLength = (b.nounTo - b.nounFrom).compareTo(a.nounTo - a.nounFrom);
      if (byLength != 0) return byLength;
      return a.at.compareTo(b.at);
    });
    final claimedNouns = <(int, int)>[];
    for (final c in nounBeforeCandidates) {
      final overlaps = claimedNouns.any(
        (span) => c.nounFrom < span.$2 && span.$1 < c.nounTo,
      );
      if (overlaps) continue;
      // The same noun read twice for one kind (keyword aliases) is one
      // count, keyed like [_dedupeAt]: position plus site.
      if (records.any(
        (r) => r.kind == c.kind && r.at == c.at && r.site == c.site,
      )) {
        continue;
      }
      claimedNouns.add((c.nounFrom, c.nounTo));
      records.add(
        _Qty(
          kind: c.kind,
          value: c.value,
          at: c.at,
          end: c.end,
          site: c.site,
          correction: c.correction,
          add: c.add,
          total: c.total,
        ),
      );
    }

    final each = _rx14.firstMatch(lower);
    if (each != null) {
      final explicit = _rx15.firstMatch(lower.substring(each.end));
      final before = lower.substring(0, each.start);
      final placeCount = _rx16;
      final preceding = placeCount.allMatches(before).toList();
      final stop0 = lower.indexOf(_rx17, each.end);
      final sentenceEnd = stop0 < 0 ? lower.length : stop0;
      // "a printer in every room, 2 rooms": the count trails the list.
      final trailing = placeCount.firstMatch(
        lower.substring(each.end, sentenceEnd),
      );
      // "each router has ...": the antecedent is a counted kind.
      final eachKindWord = _rx18.firstMatch(lower.substring(each.end));
      int? eachKindRepetitions;
      String? antecedentKind;
      if (eachKindWord != null) {
        final word = eachKindWord.group(2)!;
        final type =
            _wordTypeForMention[word] ??
            (word.startsWith('switch')
                ? 'switch'
                : word.startsWith('router')
                ? 'router'
                : word.startsWith('pc')
                ? 'pc'
                : 'server');
        antecedentKind = type;
        final beforeRecords = records
            .where((r) => r.kind == type && r.at < each.start)
            .toList();
        eachKindRepetitions =
            _quantityTotal(beforeRecords, type) ??
            _quantityTotal(
              records.where((r) => r.kind == type && !r.distribution).toList(),
              type,
            );
      }
      // "3 routers, each with a switch and 2 pcs": the antecedent is the
      // counted kind the word is attached to, and that count is the
      // multiplier. Only a list opener after "each" introduces a per-device
      // inventory; "3 routers each running ospf" states a property of the
      // three, not something each of them comes with.
      int? attachedAntecedent;
      if (eachKindRepetitions == null &&
          _eachListOpener.hasMatch(lower.substring(each.end))) {
        for (final r in records) {
          if (r.value < 2 || r.distribution || r.end > each.start) continue;
          if (each.start - r.end > 3) continue;
          if (!_onlyCommas.hasMatch(lower.substring(r.end, each.start))) {
            continue;
          }
          attachedAntecedent = r.value;
          antecedentKind = r.kind;
        }
      }
      // "R1, R2 and R3 ... with a switch each": the antecedent is the
      // named device list itself.
      final namedLabels = <String>{
        for (final pattern in [
          _routerLabel,
          _switchLabel,
          _pcLabel,
          _serverLabel,
          _apLabel,
          _firewallLabel,
        ])
          for (final m in pattern.allMatches(before))
            '${pattern.pattern}:${m.group(1)}',
      };
      final repetitions = explicit != null
          ? int.parse(explicit.group(1)!)
          : preceding.isNotEmpty
          ? int.parse(preceding.last.group(1)!)
          : trailing != null
          ? int.parse(trailing.group(1)!)
          : (eachKindRepetitions != null && eachKindRepetitions > 1)
          ? eachKindRepetitions
          : (attachedAntecedent ?? 0) > 1
          ? attachedAntecedent!
          : namedLabels.length > 1
          ? namedLabels.length
          : NetworkIntent.siteCount(lower) ?? 1;
      if (repetitions > 1 && repetitions <= 25) {
        final stop = lower.indexOf(_rx17, each.end);
        final end = stop < 0 ? lower.length : stop;
        // A trailing site qualifier is already owned by the shared reader;
        // only quantities in the repeated site's list are expanded. The
        // list ends where a trailing counted place begins ("every room,
        // 2 ROOMS, 1 router..."): inventory after that is global. A
        // count that INTRODUCES the list ("each of 2 branch offices
        // needs...") is not that restatement - no comma precedes it.
        final trailingIsRestatement =
            trailing != null &&
            lower.substring(each.end, each.end + trailing.start).contains(',');
        final itemEnd = trailingIsRestatement ? each.end + trailing.start : end;
        // "..., and one router for the whole building": what follows the list
        // belongs to the site, not to every repetition of it.
        final globalTail = _globalTail.firstMatch(
          lower.substring(each.end, end),
        );
        final listEnd = globalTail == null
            ? itemEnd
            : (itemEnd < each.end + globalTail.start
                  ? itemEnd
                  : each.end + globalTail.start);
        // The antecedent's own count never multiplies itself: "4 pcs for
        // each switch, and there are 3 switches" is four PCs per switch,
        // not three switches per switch.
        var candidates = records
            .where(
              (r) =>
                  r.at >= each.end &&
                  r.at < listEnd &&
                  r.kind != antecedentKind,
            )
            .toList();
        if (candidates.isEmpty) {
          // "a switch each": the quantity sits right before the word.
          final justBefore = records
              .where(
                (r) =>
                    r.end <= each.start &&
                    r.end >= each.start - 30 &&
                    !r.distribution &&
                    // The antecedent's own total ("9 pcs, every pc...")
                    // is the multiplier, never the thing multiplied.
                    r.kind != antecedentKind &&
                    // Same sentence: "20 PCs. Each..." must not pull the
                    // previous sentence's total into this list.
                    !_rx19.hasMatch(lower.substring(r.end, each.start)),
              )
              .toList();
          if (justBefore.isNotEmpty) {
            candidates = [justBefore.last];
          } else {
            // "a printer in every room": a bare kind before the word,
            // with no quantity record of its own, still distributes.
            final windowStart = (each.start - 48).clamp(0, lower.length);
            final window = lower.substring(windowStart, each.start);
            String? bareKind;
            Match? bareHit;
            for (final entry in _mentionByWord.entries) {
              final type = _wordTypeForMention[entry.key];
              if (type == null || type == antecedentKind) continue;
              final hit = entry.value.allMatches(window).lastOrNull;
              if (hit != null &&
                  (bareHit == null || hit.start > bareHit.start)) {
                bareKind = type;
                bareHit = hit;
              }
            }
            if (bareKind != null && bareHit != null) {
              final at = windowStart + bareHit.start;
              candidates = [
                _Qty(
                  kind: bareKind,
                  value: 1,
                  at: at,
                  end: windowStart + bareHit.end,
                  site: scopeReader.siteAt(at, end: windowStart + bareHit.end),
                ),
              ];
            }
          }
        }
        final site = candidates.isEmpty ? null : candidates.first.site;
        final repeated = candidates.where((r) => r.site == site).toList();
        records.removeWhere((r) => repeated.contains(r));
        for (final r in repeated) {
          for (var i = 0; i < repetitions; i++) {
            records.add(
              _Qty(
                kind: r.kind,
                value: r.value,
                at: r.at,
                end: r.end,
                site: '${r.site ?? 'site'}#${i + 1}',
                correction: r.correction,
                add: r.add,
                role: r.role,
                distribution: r.distribution,
                total: r.total,
              ),
            );
          }
        }
      }
    }
    records.sort((a, b) => a.at.compareTo(b.at));
    _dedupeAt(records);

    // "N of them" anaphora: "2960 switches 3 of them and 6 pcs" counts
    // three switches. The clause DOES name a device (the switches), so the
    // elliptical scan below skips it - this shape is handled explicitly.
    // The kind is the most recent counted kind in the clause chain, or a
    // kind named in the few words right after "them" ("3 of them are
    // switches"), or the most recent kind mentioned at all. A noun-first
    // record for the same number right before ("switches 3 of them") is
    // the same count, not a second one, and is not recorded twice.
    for (final m in _rx20.allMatches(lower)) {
      final at = m.start;
      final digits = m.group(1)!;
      if (_numberStartsMidToken(lower, at, digits)) continue;
      if (_numberIsCredentialValueAt(lower, at)) continue;
      if (_rx11.hasMatch(lower.substring(0, at))) {
        continue;
      }
      final clause = _clauseOf(clauses, at);
      final local = at - clause.start;
      if (_negationBefore(clause.text, local)) continue;
      final value = int.parse(digits);

      String? followingKind(String tail) {
        final window = tail.length > 28 ? tail.substring(0, 28) : tail;
        String? best;
        var bestAt = 1 << 30;
        for (final entry in _mentionByWord.entries) {
          final type = _wordTypeForMention[entry.key];
          if (type == null) continue;
          final hit = entry.value.firstMatch(window);
          if (hit != null && hit.start < bestAt) {
            bestAt = hit.start;
            best = type;
          }
        }
        return bestAt <= 20 ? best : null;
      }

      String? resolved;
      final tail = clause.text.substring(
        (m.end - clause.start).clamp(0, clause.text.length),
      );
      resolved = followingKind(tail);
      if (resolved == null) {
        _Qty? last;
        for (final r in records) {
          if (r.at < at && r.value > 0 && !r.distribution) {
            if (last == null || r.at > last.at) last = r;
          }
        }
        resolved = last?.kind;
      }
      if (resolved == null) {
        var bestAt = -1;
        for (final entry in _mentionByWord.entries) {
          final type = _wordTypeForMention[entry.key];
          if (type == null) continue;
          for (final hit in entry.value.allMatches(lower)) {
            if (hit.start >= at) continue;
            if (hit.start <= bestAt) continue;
            if (_shadowedByLongerKeyword(
              lower,
              entry.key,
              hit.start,
              hit.end,
            )) {
              continue;
            }
            if (_softwareControllerAt(lower, hit.start)) continue;
            bestAt = hit.start;
            resolved = type;
          }
        }
      }
      if (resolved == null) continue;
      final sameNumberJustBefore = records.any(
        (r) =>
            r.kind == resolved &&
            r.value == value &&
            r.end <= at &&
            at - r.end <= 20,
      );
      if (sameNumberJustBefore) continue;
      records.add(
        _Qty(
          kind: resolved,
          value: value,
          at: at,
          end: m.end,
          site: scopeReader.siteAt(at, end: m.end),
          total: _explicitTotalAt(lower, scopeReader, at, m.end),
          correction: _correctionBefore(clause.text, local),
        ),
      );
    }

    // Everyday words that name a device: "15 staff", "8 guest laptops",
    // "3 websites". Without this those counts were simply dropped, so the
    // devices a person actually talked about never reached the plan.
    //
    // Deliberately ADDITIVE: a word the technical patterns already read is
    // skipped, so every brief phrased in network terms resolves exactly as it
    // always did. Only words the pipeline had never heard of are picked up
    // here, and they go through the same quantity, negation, correction and
    // per-site rules as everything else - "not 8 staff" is a number to reject,
    // not a count.
    _scanEverydayDeviceWords(records, lower, clauses);

    // A second, explicitly located count can omit the PC noun when both
    // branches use the same grammatical form ("18 PCs in Accounts and
    // 12 in Sales"). Keep them as two allocations, not an invented total.
    for (final m in _parallelPcLocations.expand((p) => p.allMatches(lower))) {
      final firstLocation = m.group(2)!;
      final secondLocation = m.group(4)!;
      if (firstLocation == secondLocation ||
          const {
            'total',
            'all',
            'use',
            'stock',
            'reserve',
            'service',
            'مجموع',
            'اجمال',
            'اجمالي',
            'كامل',
            'عدد',
          }.contains(secondLocation)) {
        continue;
      }
      final secondAt = m.start + m.group(0)!.lastIndexOf(m.group(3)!);
      final index = records.indexWhere(
        (r) =>
            r.kind == 'pc' &&
            r.at == m.start &&
            !r.total &&
            !r.correction &&
            !r.distribution &&
            !r.add &&
            r.value.toString() == m.group(1),
      );
      if (index < 0 || records.any((r) => r.at == secondAt)) continue;
      final secondValue = int.tryParse(m.group(3)!);
      if (secondValue == null || secondValue < 1) continue;
      final first = records[index];
      records[index] = _Qty(
        kind: 'pc',
        value: first.value,
        at: first.at,
        end: first.end,
        site: firstLocation,
      );
      records.add(
        _Qty(
          kind: 'pc',
          value: secondValue,
          at: secondAt,
          end: m.end,
          site: secondLocation,
        ),
      );
    }
    records.sort((a, b) => a.at.compareTo(b.at));

    // Elliptical quantities: "the ground floor 4", "4 on the ground floor",
    // "and 4 more" state a number without a device word of their own. They
    // finish the count of the kind the brief was just talking about, which
    // is what makes "the second floor needs 6 access points and the ground
    // floor 4" add up to 10 instead of stopping at 6.
    for (final clause in clauses) {
      final text = clause.text.trim();
      if (text.isEmpty) continue;
      final lowerClause = clause.text.toLowerCase();
      if (NetworkIntent.namesAnyDeviceIn(lowerClause)) continue;
      final shape = _ellipse(text);
      if (shape == null) continue;
      _Qty? last;
      for (final r in records) {
        if (r.at < clause.start) last = r;
      }
      if (last == null) continue;
      records.add(
        _Qty(
          kind: last.kind,
          value: shape.value,
          at: clause.start,
          site: shape.site,
          correction: shape.correction,
          add: shape.add,
        ),
      );
    }
    return records;
  }

  static final _parallelPcLocations = [
    RegExp(
      r'\b(\d+)\s+(?:wired\s+)?(?:pcs?|computers?|workstations?|desktops?)\s+'
      r'in\s+([a-z][a-z-]{1,29})\s+and\s+(\d+)\s+in\s+'
      r'([a-z][a-z-]{1,29})(?=\s*(?:[,;.!?]|$))',
    ),
    // The quantity bridge emits Latin digits, "pcs" and "and", but keeps
    // Arabic department names and the attached locative preposition بالـ.
    RegExp(
      r'\b(\d+)\s+(?:wired\s+)?(?:pcs?|computers?|workstations?|desktops?)\s+'
      r'بال([\u0621-\u064A]{2,29})\s+and\s+(\d+)\s+'
      r'بال([\u0621-\u064A]{2,29})(?=\s*(?:[,،;؛.!?؟]|$))',
    ),
  ];

  static final _pluralSuffix = RegExp(r'(s|x|z|ch|sh)$');

  /// Quantity patterns for the everyday device words. The vocabulary can
  /// learn new words mid-session, so each is compiled on first sight and
  /// kept for every parse after that.
  ///
  /// The `RegExp` below is the ONE construction left inside a function body,
  /// and it is not a per-call one: it is the `putIfAbsent` initializer for a
  /// map that is itself `static final`, so it runs once in the app's lifetime
  /// per word and the compiled pattern is handed to every parse after that.
  /// It cannot be hoisted to a `static final` the way the fixed patterns are,
  /// because the pattern is built from a word the vocabulary learned at
  /// runtime - the very case the fixed patterns above cannot cover.
  static final Map<String, RegExp> _everydayQty = {};

  static RegExp _everydayPattern(String word) => _everydayQty.putIfAbsent(
    word,
    () => RegExp(
      // The head is raw so \b and \s stay regex escapes; the tail is a
      // NORMAL string because that is the only kind that interpolates
      // (Dart raw strings do not), so its backslash is doubled. Writing
      // '\b' there instead would put a backspace character in the pattern
      // and the word would silently never match.
      //
      // The plural is optional because a brief counts the plural far more
      // often than the singular - "6 kiosks", "15 staff" - and a pattern
      // that only knew the singular dropped every one of them.
      // A number following a slash or dot belongs to an IP address or CIDR
      // prefix, not to a quantity. Without this guard `10.255.0.8/30 WAN`
      // read the `/30` as thirty cloud devices because WAN is an everyday
      // synonym for cloud.
      r'(?<![\d./])\b(\d{1,3})\s*(?:(?:more|extra|additional|further)\s+)?'
      '${RegExp.escape(word)}'
      '${_pluralSuffix.hasMatch(word) ? '(?:es)?' : 's?'}'
      '\\b',
    ),
  );

  static final RegExp _gapRun = RegExp(r'^\s+');

  /// The device noun a wifi word modifies in "6 wireless laptops", or null
  /// when the word stands on its own ("6 wireless access points" is already
  /// read by the technical patterns, and a bare "wifi" is the network).
  static ({String kind, int end})? _deviceAfter(String lower, int from) {
    final rest = lower.substring(from);
    final gap = _gapRun.firstMatch(rest);
    if (gap == null) return null;
    final nounStart = from + gap.end;
    final tail = rest.substring(gap.end);
    ({String kind, int end})? found;
    for (final kind in deviceKinds) {
      for (final keyword in kind.keywords) {
        final m = _mentionByWord[keyword]?.matchAsPrefix(tail);
        if (m != null && (found == null || nounStart + m.end > found.end)) {
          found = (kind: kind.type, end: nounStart + m.end);
        }
      }
    }
    return found;
  }

  /// Records a quantity for every everyday word in the brief that names a
  /// device the technical patterns never had a phrase for.
  ///
  /// A word is skipped when the technical catalog already reads it - `pc`,
  /// `server`, `laptop` all have their own patterns, and counting them twice
  /// would make the merge rules do arithmetic nobody asked for. What is left
  /// is only the everyday phrasing, and it resolves through exactly the same
  /// clause, negation and correction rules as everything else.
  ///
  /// Overlapping readings are resolved BEFORE anything is recorded. "4 guest
  /// laptops" is read twice - once as the group word `guest` (which implies a
  /// computer) and once as the real noun `laptops` - and recording both
  /// planned 4 laptops AND 4 PCs for the same four people. The longer reading
  /// is the specific one and the shorter is the fallback, so the shorter is
  /// the one dropped.
  static void _scanEverydayDeviceWords(
    List<_Qty> records,
    String lower,
    List<({int start, String text})> clauses,
  ) {
    final technical = <String>{
      for (final kind in deviceKinds)
        for (final word in kind.keywords) word.toLowerCase(),
    };

    final candidates =
        <
          ({
            int from,
            int to,
            String kind,
            int value,
            int at,
            int end,
            String? site,
            bool correction,
          })
        >[];
    for (final entry in DomainVocabulary.everydayDeviceWords().entries) {
      if (!deviceKinds.any((k) => k.type == entry.key)) continue;
      for (final word in entry.value) {
        if (technical.contains(word)) continue;
        final pattern = _everydayPattern(word);
        for (final m in pattern.allMatches(lower)) {
          final at = m.start;
          if (records.any((record) => record.at == at && record.end >= m.end)) {
            continue;
          }
          final clause = _clauseOf(clauses, at);
          final local = at - clause.start;
          if (_negationBefore(clause.text, local)) continue;
          final moreThan = _moreThanBefore(clause.text, local);
          // "6 wireless laptops": the wifi word is an ADJECTIVE here. Reading
          // it as the device planned six access points and one laptop. The
          // count belongs to the noun it modifies, and the span is extended
          // over that noun so nothing else can claim the same number.
          final modified = _wifiWord.hasMatch(word)
              ? _deviceAfter(lower, m.end)
              : null;
          candidates.add((
            from: at,
            to: modified?.end ?? m.end,
            kind: modified?.kind ?? entry.key,
            value: int.parse(m.group(1)!) + (moreThan ? 1 : 0),
            at: at,
            end: modified?.end ?? m.end,
            site: RequirementScopeReader(
              lower,
            ).siteAt(at, end: modified?.end ?? m.end),
            correction: _correctionBefore(clause.text, local),
          ));
        }
      }
    }

    // Longest reading first, so a specific word claims its span before the
    // general one gets a chance to. Two readings of the SAME quantity both
    // start at the same digit, so the longer phrase is always the one that
    // names the real device.
    candidates.sort((a, b) {
      final byLength = (b.to - b.from).compareTo(a.to - a.from);
      if (byLength != 0) return byLength;
      return a.from.compareTo(b.from);
    });
    final claimed = <int>{};
    for (final c in candidates) {
      var overlaps = false;
      for (var i = c.from; i < c.to; i++) {
        if (claimed.contains(i)) {
          overlaps = true;
          break;
        }
      }
      if (overlaps) continue;
      for (var i = c.from; i < c.to; i++) {
        claimed.add(i);
      }
      records.add(
        _Qty(
          kind: c.kind,
          value: c.value,
          at: c.at,
          end: c.end,
          site: c.site,
          userLoad: _rx21.hasMatch(lower.substring(c.at, c.end)),
          correction: c.correction,
        ),
      );
    }
  }

  /// The count a kind adds up to across the brief, or null when no quantity
  /// named it.
  ///
  /// Merge rules, in the order they are applied:
  ///
  /// * a correction ("actually 8") replaces everything counted before it;
  /// * a quantity for the SAME site the kind was already counted for is a
  ///   restatement (or a correction of that site) and replaces that site's
  ///   number rather than adding to it;
  /// * a quantity announced as an addition ("and 4 more") adds;
  /// * a quantity naming a DIFFERENT site adds - each site needs its own
  ///   count - unless the whole total was restated unlabeled first and the
  ///   sites distribute it exactly ("6 access points: 3 upstairs and 3
  ///   downstairs" is still 6);
  /// * an unlabeled repeat is a restatement and adds nothing.
  static bool _explicitTotalAt(
    String lower,
    RequirementScopeReader reader,
    int start,
    int end,
  ) {
    final context = reader.contextAt(start, end: end);
    if (context.siteId != null) return false;
    if (context.globalTotal) return true;
    final prefix = lower.substring(start > 60 ? start - 60 : 0, start);
    final suffix = lower.substring(
      end,
      end + 30 < lower.length ? end + 30 : lower.length,
    );
    return _rx22.hasMatch(prefix) || _rx23.hasMatch(suffix);
  }

  /// Merge one site's inventory independently of its role allocations. If a
  /// generic inventory count exists, the role list describes those devices,
  /// not additional devices, even when its sum disagrees with the inventory.
  static int _inventoryTotal(List<_Qty> own) {
    final inventory = own.where((r) => (r.role ?? '').isEmpty).toList();
    if (inventory.isNotEmpty) {
      var total = inventory.first.value;
      for (final r in inventory.skip(1)) {
        total = r.correction
            ? r.value
            : r.add
            ? total + r.value
            : (r.value > total ? r.value : total);
      }
      // A role phrase said as an ADDITION ("2 servers and 2 more web
      // servers") is another box even though a plain total exists. Without
      // "more" the role list is how the stated total is allocated, not extra
      // inventory, and stays ignored here.
      for (final r in own.where((r) => (r.role ?? '').isNotEmpty && r.add)) {
        total += r.value;
      }
      return total;
    }
    final byRole = <String, int>{};
    for (final r in own) {
      final role = r.role ?? '';
      final before = byRole[role] ?? 0;
      byRole[role] = r.correction
          ? r.value
          : r.add
          ? before + r.value
          : (r.value > before ? r.value : before);
    }
    return byRole.values.fold(0, (sum, value) => sum + value);
  }

  /// "2 servers and an HTTP server" asks for three boxes: the HTTP one is a
  /// separate device, not a role assigned to one of the two.
  ///
  /// The shape is deliberately narrow, because the opposite reading is just as
  /// common and is the one the reported brief used: "2 servers 1 AAA server
  /// ... and an http server" ENUMERATES the two servers, one role each, and
  /// must stay two. Only a plain server total followed by exactly one
  /// role-named server joined with "and"/"plus" adds. Several role phrases
  /// are an enumeration of the total ("3 servers: 1 AAA server and 1 HTTP
  /// server" is still three), and a role phrase with no connector at all
  /// ("2 servers, one with AAA") is an allocation of the stated total.
  static int _additiveRoleServer(List<_Qty> records, String lower, int total) {
    if (total <= 0) return total;
    bool isServer(_Qty r) =>
        r.kind == 'server' && r.site == null && !r.distribution;
    final plain = records
        .where((r) => isServer(r) && (r.role ?? '').isEmpty)
        .toList();
    final named = records
        .where((r) => isServer(r) && (r.role ?? '').isNotEmpty)
        .toList();
    if (plain.isEmpty || named.length != 1) return total;
    final role = named.single;
    // "and 2 MORE web servers" was already added by the merge rules; adding
    // it again here would count four servers behind one phrase.
    if (role.add) return total;
    bool afterConnector(_Qty q) {
      final head = lower.substring(0, q.at.clamp(0, lower.length));
      final tail = head.length > 32 ? head.substring(head.length - 32) : head;
      return _rx24.hasMatch(tail);
    }

    if (!afterConnector(role) && !plain.any(afterConnector)) return total;
    // A numbered role phrase BEFORE this one ("3 servers: 1 dhcp, 1 dns and
    // 1 http server") means the brief is enumerating the roles of the total
    // it already stated. There the connector joins list items; it does not
    // introduce another box.
    final head = lower.substring(0, role.at.clamp(0, lower.length));
    final enumerated = _rx25.hasMatch(head);
    if (enumerated) return total;
    return total + role.value;
  }

  static int? _quantityTotal(List<_Qty> records, String type) {
    final candidates = records
        .where((r) => r.kind == type && !r.distribution)
        .toList();
    final own = candidates.any((r) => !r.userLoad)
        ? candidates.where((r) => !r.userLoad).toList()
        : candidates;
    if (own.isEmpty) return null;
    final project = own.where((r) => r.site == null).toList();
    final scoped = <String, List<_Qty>>{};
    for (final r in own) {
      if (r.site != null) scoped.putIfAbsent(r.site!, () => []).add(r);
    }
    if (project.isNotEmpty) {
      // Explicit project totals are authoritative, including mismatches. The
      // requirement validator, not the generator, reconciles allocations.
      final explicit = project.where((r) => r.total).toList();
      if (explicit.isNotEmpty) return _inventoryTotal(explicit);
      final total = _inventoryTotal(project);
      if (scoped.isEmpty) return total;
      // An unqualified inventory followed by named site shares is a project
      // total too ("3 routers: HQ has 1, North has 1, South has 1").
      if (project.any((r) => (r.role ?? '').isEmpty && !r.add)) return total;
      return total +
          scoped.values.fold<int>(
            0,
            (sum, site) => sum + _inventoryTotal(site),
          );
    }
    return scoped.values.fold<int>(
      0,
      (sum, site) => sum + _inventoryTotal(site),
    );
  }

  static void _dedupeAt(List<_Qty> records) {
    final seen = <String>{};
    records.removeWhere((r) => !seen.add('${r.at}:${r.site ?? ''}'));
  }

  static final _clauseSegment = RegExp(r'[^,;.\n]+');
  static final _clauseCoordinator = RegExp(r'\b(?:and|but)\b');

  /// Clause runs with positions. Sentence breaks, commas and the
  /// coordinators "and"/"but" are boundaries, because a quantity stated in
  /// a second coordinated clause ("... and the ground floor 4") belongs to
  /// that clause's site rather than to the first phrase.
  static List<({int start, String text})> _clauses(String lower) {
    final out = <({int start, String text})>[];
    for (final seg in _clauseSegment.allMatches(lower)) {
      final s = seg.group(0)!;
      var from = 0;
      for (final m in _clauseCoordinator.allMatches(s)) {
        out.add((start: seg.start + from, text: s.substring(from, m.start)));
        from = m.end;
      }
      out.add((start: seg.start + from, text: s.substring(from)));
    }
    return out;
  }

  static ({int start, String text}) _clauseOf(
    List<({int start, String text})> clauses,
    int at,
  ) {
    var best = clauses.first;
    for (final c in clauses) {
      if (c.start <= at) best = c;
    }
    return best;
  }

  /// "actually", "make it", "use" - the number that follows restates or
  /// replaces what was counted before instead of adding to it.
  static final RegExp _correctionCue = RegExp(
    r'\b(actually|rather|no\s+wait|i\s+mean|i\s+meant|meant|correction|use|set\s+it\s+to|'
    r'make\s+it|change\s+it\s+to|switch\s+it\s+to|corrected\s+to)\b',
  );

  /// True when a correction cue stands IN FRONT of the number, in the same
  /// clause: "actually 8", "make it 16 PCs", "use 2 routers".
  ///
  /// The cue was matched against the whole clause, so a cue that followed the
  /// number fired too - and one of those cues is "use". A brief ending
  /// "... and 10 PCs. Use 192.168.10.0/24 at HQ" then read its LAST PC count
  /// as a correction and replaced the four earlier site counts with it: "40
  /// users across 2 sites ... 15 PCs ... 10 PCs" planned 10 PCs instead of
  /// 25, and the summary the user read described a network they never asked
  /// for. A cue that comes after a quantity is describing something else
  /// ("use 192.168..." is addressing, not a count), so only the text before
  /// the number can make it a correction.
  static bool _correctionBefore(String clause, int at) =>
      _correctionCue.hasMatch(clause.substring(0, at.clamp(0, clause.length)));

  static final RegExp _infraWords = RegExp(r'\brouters?\b|\bswitch(?:es)?\b');
  static final RegExp _anyBulkEndpoints = RegExp(
    r'\b(?:[2-9]|\d{2,})\s*(?:pcs?|servers?|phones?|printers?|laptops?|hosts)\b',
  );
  static const List<String> _wiredKindWords = [
    'pc',
    'server',
    'phone',
    'printer',
    'laptop',
  ];
  static final List<RegExp> _wiredKindPatterns = [
    for (final k in _wiredKindWords) RegExp('\\b$k(?:es|s)?\\b'),
  ];

  /// True when the brief describes several sites with wired devices but
  /// neither a per-site breakdown ("each with ...") nor any router or
  /// switch of its own: the stated counts are totals and each site is given
  /// a router and its share of access switches (see [extractCounts]).
  static bool completesMultiSite(String lower, String normText) {
    final sites = NetworkIntent.siteCount(normText);
    if (sites == null || sites < 2) return false;
    // "each with a router" is a per-site SPEC the parser already multiplies.
    if (NetworkIntent.perSiteCounts(normText) != null) return false;
    // Routers or switches of its own: whatever the brief described is kept.
    if (_infraWords.hasMatch(lower)) return false;
    if (_anyBulkEndpoints.hasMatch(lower)) return true;
    // Two or more wired kinds named is a network worth splitting.
    var kinds = 0;
    for (final pattern in _wiredKindPatterns) {
      if (pattern.hasMatch(lower)) kinds++;
    }
    return kinds >= 2;
  }

  static final RegExp _moreThanTail = RegExp(r'\b(?:more\s+than|over)\s*$');

  /// True when a distribution phrase ("spread over", "distributed across",
  /// "across") directly governs the number: "6 pcs spread over 2 switches"
  /// states exactly two switches - the PCs are spread over them - not "over
  /// 2" as in more than 2. Without this guard the more-than rule below read
  /// the "over" as a lower bound and built a third switch nobody asked for.
  /// A bare "over 2 switches" with no such phrase keeps its floor meaning.
  static final RegExp _distributionPrepTail = RegExp(
    r'\b(?:spread|distribute[ds]?|distributing|across)\b[^,;.]{0,20}$',
    caseSensitive: false,
  );

  static bool _distributionPrepBefore(String head) =>
      _distributionPrepTail.hasMatch(head);

  /// "more than 2", "over 2" directly in front of a number: the stated
  /// value is a lower bound, so the count is read as one more than stated.
  static bool _moreThanBefore(String clause, int at) {
    final head = clause.substring(0, at.clamp(0, clause.length));
    if (_distributionPrepBefore(head)) return false;
    return _moreThanTail.hasMatch(head);
  }

  /// The lower end of a range directly in front of this number:
  /// "5 to 10 pcs", "5-10 pcs". Only a standalone short number counts -
  /// an address tail ("10.0.0.5 to ...") never reaches here because the
  /// quantity patterns demand a device noun right after the number.
  static int? _rangeLowerBefore(String clause, int at) {
    final head = clause.substring(0, at.clamp(0, clause.length));
    final m = _rx26.firstMatch(head);
    if (m == null) return null;
    return int.tryParse(m.group(1)!);
  }

  /// "a dozen switches is too many, JUST 2 switches": the correction
  /// sits in the NEXT clause from the rejected amount, so the
  /// clause-local cue check cannot see it. A "just + number" whose brief
  /// already rejected a pile with "too many" is a correction.
  static bool _tooManyJustBefore(String lower, int at) {
    final from = (at - 90).clamp(0, lower.length);
    final head = lower.substring(from, at.clamp(0, lower.length));
    final tooMany = head.lastIndexOf('too many');
    if (tooMany < 0) return false;
    final just = head.lastIndexOf('just');
    return just > tooMany && _rx27.hasMatch(head.substring(just + 4));
  }

  /// A stated floor ("at least 2", "more than 2", "over 2") in front of a
  /// quantity, for the public [ExtractedQuantity] view. A distribution
  /// phrase ("spread over 2 switches") is an exact count, not a floor.
  static bool _minimumBefore(String head) =>
      !_distributionPrepBefore(head) && _rx28.hasMatch(head);

  static final RegExp _howManyWord = RegExp(
    r'how\s+many',
    caseSensitive: false,
  );

  static final Map<String, RegExp> _mentionByWord = {
    for (final w in const [
      'router',
      'switch',
      'pc',
      'computer',
      'workstation',
      'server',
    ])
      w: RegExp('\\b${RegExp.escape(w)}(?:es|s)?\\b'),
    for (final kind in deviceKinds)
      for (final w in kind.keywords)
        w: RegExp('\\b${RegExp.escape(w)}(?:es|s)?\\b'),
  };

  /// Normalized bare-model token -> device kind, built from the models
  /// lists in lexicon.dart. Only models with digits survive ("2911",
  /// "asa5505"); template names without digits ("PC-PT") are not bare
  /// inventory words. Brand prefixes ("isr4331") also register their bare
  /// digits ("4331") so both spellings land on the same kind.
  static final Map<String, String> _bareModelTypes = () {
    final map = <String, String>{};
    bool brandCore(String norm, StringBuffer core) {
      for (final prefix in const ['catalyst', 'cisco', 'isr', 'asa']) {
        if (norm.startsWith(prefix) &&
            norm.length > prefix.length &&
            _rx29.hasMatch(norm.substring(prefix.length))) {
          core.write(norm.substring(prefix.length));
          return true;
        }
      }
      return false;
    }

    for (final kind in deviceKinds) {
      for (final model in kind.models) {
        final norm = model
            .toLowerCase()
            .replaceAll('-', '')
            .replaceAll(' ', '');
        if (!_rx30.hasMatch(norm)) {
          continue;
        }
        map[norm] = kind.type;
        final core = StringBuffer();
        if (brandCore(norm, core)) map[core.toString()] = kind.type;
      }
    }
    return map;
  }();

  /// Mention word -> device kind, for resolving anaphora ("3 of them") and
  /// bare model neighbours back to the kind a brief was just talking about.
  static final Map<String, String> _wordTypeForMention = {
    'router': 'router',
    'switch': 'switch',
    'pc': 'pc',
    'computer': 'pc',
    'workstation': 'pc',
    'hosts': 'pc',
    'server': 'server',
    for (final kind in deviceKinds)
      for (final w in kind.keywords) w: kind.type,
  };

  static final RegExp _mentionSeparator = RegExp(
    r'\b(?:and|but|or|with|plus)\b|[,;.]',
    caseSensitive: false,
  );

  /// "`<kindA> per <N> <kindB>`" ("a switch per 10 pcs"), both kinds from the
  /// mention vocabulary, longest phrase first so "access points" wins over
  /// "pc" fragments. Group 1 is kindA's phrase, group 2 the divisor, group
  /// 3 kindB's phrase.
  static final RegExp _ratioPerPattern = RegExp(() {
    final words = _wordTypeForMention.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final alt = words.map(RegExp.escape).join('|');
    return r'(?:\b(?:a|an|one|\d{1,3})\s+)?\b(' +
        alt +
        r')(?:es|s)?\s+per\s+(\d{1,3})\s+(' +
        alt +
        r')(?:es|s)?\b';
  }());

  /// The device kind named right next to a span (either side, a few words
  /// at most, with no conjunction or clause break between), or null.
  /// "2911 routers" touches router; "2911 and a 2960 with 3 pcs" touches
  /// nothing, because every kind word sits past a separator.
  static String? _touchingKindWord(String lower, int from, int to) {
    String? best;
    var bestGap = 1 << 30;
    for (final entry in _mentionByWord.entries) {
      final type = _wordTypeForMention[entry.key];
      if (type == null) continue;
      for (final hit in entry.value.allMatches(lower)) {
        final int gap;
        final String between;
        if (hit.end <= from) {
          gap = from - hit.end;
          between = lower.substring(hit.end, from);
        } else if (hit.start >= to) {
          gap = hit.start - to;
          between = lower.substring(to, hit.start);
        } else {
          continue;
        }
        if (gap > 28 || gap >= bestGap) continue;
        if (_mentionSeparator.hasMatch(between)) continue;
        bestGap = gap;
        best = type;
      }
    }
    return best;
  }

  /// Devices a brief names by bare model alone: "a 2911 and a 2960",
  /// "ISR4331 and ISR4331". Each mention is one device (a digit right
  /// before it - "2 ISR4331" - says how many), unless a type word right
  /// next to it already counts that same device ("Cisco 2911 routers",
  /// "2960 switches"), in which case the quantity/bare-mention rules own
  /// it and the model must not add a second copy.
  static Map<String, int> _bareModelCounts(String lower) {
    final tokens = _rx31.allMatches(lower).toList();
    final clauses = _clauses(lower);
    final counts = <String, int>{};

    String? adjacentPrev(int i) {
      if (i <= 0) return null;
      final gap = lower.substring(tokens[i - 1].end, tokens[i].start);
      if (!_rx27.hasMatch(gap)) return null;
      return tokens[i - 1].group(0)!.toLowerCase();
    }

    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      final norm = token.group(0)!.toLowerCase().replaceAll('-', '');
      var type = _bareModelTypes[norm];
      if (type == null) {
        for (final prefix in const ['catalyst', 'cisco', 'isr', 'asa']) {
          if (norm.startsWith(prefix) &&
              norm.length > prefix.length &&
              _rx29.hasMatch(norm.substring(prefix.length))) {
            type = _bareModelTypes[norm.substring(prefix.length)];
            break;
          }
        }
      }
      if (type == null) continue;
      // Glued to an address or a port path ("10.0.0.2960", "g0/2960") the
      // digits are part of that token, not a model mention.
      if (token.start > 0 &&
          (lower[token.start - 1] == '.' || lower[token.start - 1] == '/')) {
        continue;
      }
      if (_rx32.hasMatch(lower.substring(token.end))) {
        continue;
      }
      var countIndex = i - 1;
      var prev = adjacentPrev(i);
      if (const {'cisco', 'catalyst', 'isr', 'asa'}.contains(prev)) {
        prev = adjacentPrev(i - 1);
        countIndex--;
      }
      if (prev == 'vlan') continue;
      if (_numberIsCredentialValueAt(lower, token.start)) continue;
      final clause = _clauseOf(clauses, token.start);
      if (_negationBefore(clause.text, token.start - clause.start)) {
        continue;
      }

      int? digitBefore;
      if (prev != null && RegExp(r'^\d+$').hasMatch(prev)) {
        final beforePrev = adjacentPrev(countIndex);
        if (!const {
          'vlan',
          'area',
          'chapter',
          'port',
          'interface',
          'ssid',
        }.contains(beforePrev)) {
          digitBefore = int.tryParse(prev);
        }
      }

      final touching = _touchingKindWord(lower, token.start, token.end);
      if (touching != null) {
        // The type word beside the model owns this device - unless a
        // digit before the model counts several of them ("2 2911
        // routers"), which the bare-mention rule would flatten to one.
        if (!(touching == type && digitBefore != null)) continue;
      }
      counts[type] = (counts[type] ?? 0) + (digitBefore ?? 1);
    }
    return counts;
  }

  /// True when a "... controller" word names a software role rather than a
  /// controller appliance: "domain controller", "Active Directory domain
  /// controller", "AD controller". Those are service-model requests
  /// (reported as unsupported), not inventory.
  static bool _softwareControllerAt(String lower, int at) {
    final before = lower.substring(0, at);
    return _rx34.hasMatch(before);
  }

  /// A short keyword inside a longer device phrase belongs to the longer
  /// kind, not to both. Without this, "wireless lan controller" was counted
  /// as a WLC and a generic controller, "wireless router" as a wireless
  /// router and a wired router, and "iot server" as an IoT device and a
  /// server.
  static bool _shadowedByLongerKeyword(
    String lower,
    String keyword,
    int start,
    int end,
  ) {
    for (final kind in deviceKinds) {
      for (final other in kind.keywords) {
        if (other.length <= keyword.length || !other.contains(keyword)) {
          continue;
        }
        for (final longer in _mentionByWord[other]!.allMatches(lower)) {
          if (longer.start <= start && longer.end >= end) return true;
        }
      }
    }
    return false;
  }

  /// True when at least one mention of this kind is NOT part of a "how
  /// many ..." question. "i don't know how many phones" asks ABOUT phones
  /// instead of asking FOR them, so the bare mention must not become a
  /// device - the parser answers with a question instead (see
  /// `NetworkIntent._howManyQuestions`).
  static bool _mentionedBeyondHowMany(String lower, List<String> keywords) {
    for (final k in keywords) {
      for (final m in _mentionByWord[k]!.allMatches(lower)) {
        if (_shadowedByLongerKeyword(lower, k, m.start, m.end)) continue;
        if (_softwareControllerAt(lower, m.start)) continue;
        final from = m.start - 40 < 0 ? 0 : m.start - 40;
        if (!_howManyWord.hasMatch(lower.substring(from, m.start))) {
          final clauses = _clauses(lower);
          final clause = _clauseOf(clauses, m.start);
          if (_negationBefore(clause.text, m.start - clause.start) ||
              _isInNegativeDeviceList(lower, m.start)) {
            continue;
          }
          return true;
        }
      }
    }
    return false;
  }

  /// A prohibition can name several device kinds as one list:
  /// "do not add cloud devices, printers, or spare endpoints." The comma
  /// starts a new count clause, but it does not cancel the prohibition.
  static bool _isInNegativeDeviceList(String lower, int at) {
    if (at <= 0) return false;
    final sentenceStart =
        [
          lower.lastIndexOf('.', at - 1),
          lower.lastIndexOf(';', at - 1),
          lower.lastIndexOf('\n', at - 1),
        ].reduce((a, b) => a > b ? a : b) +
        1;
    final head = lower.substring(sentenceStart, at);
    final negative = _rx35.allMatches(head).lastOrNull;
    if (negative == null) return false;
    final laterPositive = _rx36
        .allMatches(head)
        .any((match) => match.start > negative.start);
    return !laterPositive;
  }

  static final RegExp _negationTail = RegExp(
    r'\b(?:not|no|never|instead\s+of|rather\s+than|without|except|'
    r'anything\s+but|other\s+than|skip|omit|leave\s+out|excluding)\b'
    r'[^,;.]{0,14}$',
  );

  /// "not 6 access points" writes a number to reject. Negation binds to the
  /// nearest few words, not across a clause break.
  static bool _negationBefore(String clause, int at) {
    final head = clause.substring(0, at.clamp(0, clause.length));
    if (_rx37.hasMatch(head)) {
      return false;
    }
    final negation = _negationTail.firstMatch(head);
    if (negation == null) return false;
    // A negation binds to the number it sits next to, and only that one.
    // "not 99 servers 3 servers AAA, dhcp, and http" corrects an inventory:
    // the "not" rejects 99, and the 3 that follows is the replacement. The
    // 14-character window reached across the rejected quantity and negated
    // the correction too, so the user's fix was read as "no servers at all"
    // and the plan kept the single role server.
    if (_rx38.hasMatch(negation.group(0)!)) return false;
    return true;
  }

  /// True when every wireless/wifi mention sits under a negation:
  /// "no wireless at all" excludes the AP the bare word would add,
  /// while "wireless for the laptops, no wired-only rule" keeps it.
  static bool _wifiNegated(String lower) {
    final clauses = _clauses(lower);
    var sawMention = false;
    for (final m in _wifiWord.allMatches(lower)) {
      sawMention = true;
      final clause = _clauseOf(clauses, m.start);
      if (!_negationBefore(clause.text, m.start - clause.start)) return false;
    }
    return sawMention;
  }

  /// True when this service word's mention is the thing being refused:
  /// "we don't NEED dhcp", "without SETTING UP dns", "dhcp is NOT
  /// needed". A negated role must not provision the server that would
  /// have run it. Only the first mention in its clause is judged -
  /// "no dhcp, but dns please" keeps dns.
  static bool _roleMentionNegated(String lower, String word) {
    final pattern = RegExp('\\b${RegExp.escape(word)}', caseSensitive: false);
    final m = pattern.firstMatch(lower);
    if (m == null) return false;
    final clauses = _clauses(lower);
    final clause = _clauseOf(clauses, m.start);
    final local = m.start - clause.start;
    if (_negationBefore(clause.text, local)) return true;
    final head = clause.text.substring(0, local.clamp(0, clause.text.length));
    if (_rx39.hasMatch(head)) {
      // "no need to change dhcp" refuses a change, not the service:
      // the head trails "to <verb>", so the service is that verb's
      // object, not the thing being refused.
      if (_rx40.hasMatch(head)) {
        return false;
      }
      return true;
    }
    final tail = clause.text.substring(local.clamp(0, clause.text.length));
    return _rx41.hasMatch(tail);
  }

  /// The elliptical shapes' own pieces, hoisted out of [_ellipse] so the
  /// pattern is compiled once instead of on every call.
  static final String _ellipseAdjacent =
      r'(?:ground|first|second|third|'
      r'fourth|fifth|sixth|top|upper|'
      r'lower|main|front|back|branch|left|right|north|south|east|west)';
  static const String _ellipseSiteWord =
      r'(?:floor|office|branch|site|'
      r'building|classroom|room|'
      // Everyday place nouns the site list in parser.dart does not know:
      // "the lobby 2", "the cafe 2" are elliptical counts just like
      // "the ground floor 4". (The first clause's site label still comes
      // from RequirementScopeReader - see the integrator remainder.)
      r'store|shop|lobby|cafeteria|cafe|warehouse|hall|'
      'department|location)(?:es|s)?';
  static final RegExp _ellipseNumberFirst = RegExp(
    '^\\s*(?:and\\s+)?(\\d{1,3})\\s*(?:(more|extra|additional|further)\\s*)?'
    '(?:on|in|at|for|to)\\s+(?:(?:the|our|its)\\s+)?(?:($_ellipseAdjacent)\\s+)?'
    '($_ellipseSiteWord)\\s*\$',
    caseSensitive: false,
  );
  static final RegExp _ellipseSiteFirst = RegExp(
    '^\\s*(?:and\\s+)?(?:(?:the|our|its)\\s+)(?:($_ellipseAdjacent)\\s+)?'
    '($_ellipseSiteWord)\\s*'
    '(?:(?:also|then|still|needs?|has|having|gets?|takes?|wants?|with|'
    'holds?|will\\s+have)\\s+)*(\\d{1,3})\\s*(?:(more|extra|additional|'
    'further)\\s*)?\$',
    caseSensitive: false,
  );
  static final RegExp _ellipseMoreOnly = RegExp(
    r'^\s*(?:and\s+)?(\d{1,3})\s+(more|extra|additional|further)\s*$',
    caseSensitive: false,
  );
  static final RegExp _ellipseCorrection = RegExp(
    r'^\s*(?:and\s+)?(actually|rather|no\s+wait|i\s+mean|correction)\s*,?\s*(\d{1,3})\s*$',
    caseSensitive: false,
  );
  static final RegExp _pluralTail = RegExp(r'(es|s)$');

  /// One elliptical quantity shape, or null. The shapes are deliberately
  /// strict - they only accept a clause that is a number plus a site phrase
  /// (or a bare "... and 2 more") - so random numbers elsewhere in a brief
  /// are never folded into a device count.
  static ({int value, String? site, bool add, bool correction})? _ellipse(
    String text,
  ) {
    String? label(String? adj, String site) =>
        adj == null ? site : '${adj.toLowerCase()} $site';
    // "4 on the ground floor", "4 for the second floor"
    final numberFirst = _ellipseNumberFirst.firstMatch(text);
    if (numberFirst != null) {
      return (
        value: int.parse(numberFirst.group(1)!),
        site: label(
          numberFirst.group(3),
          numberFirst.group(4)!.replaceAll(_pluralTail, ''),
        ),
        add: numberFirst.group(2) != null,
        correction: false,
      );
    }

    // "the ground floor 4", "the second floor needs 4"
    final siteFirst = _ellipseSiteFirst.firstMatch(text);
    if (siteFirst != null) {
      return (
        value: int.parse(siteFirst.group(3)!),
        site: label(
          siteFirst.group(1),
          siteFirst.group(2)!.replaceAll(_pluralTail, ''),
        ),
        add: siteFirst.group(4) != null,
        correction: false,
      );
    }

    // "and 4 more"
    final moreOnly = _ellipseMoreOnly.firstMatch(text);
    if (moreOnly != null) {
      return (
        value: int.parse(moreOnly.group(1)!),
        site: null,
        add: true,
        correction: false,
      );
    }

    // "actually 8" (a correction with no device word of its own)
    final correction = _ellipseCorrection.firstMatch(text);
    if (correction != null) {
      return (
        value: int.parse(correction.group(2)!),
        site: null,
        add: false,
        correction: true,
      );
    }
    return null;
  }
}

/// One quantity record (see [BriefSlotPipeline._quantityRecords]).
class _Qty {
  final String kind;
  final int value;
  final int at;
  final int end;
  final String? site;
  final bool correction;
  final bool add;
  final String? role;
  final bool distribution;
  final bool total;
  final bool userLoad;
  const _Qty({
    required this.kind,
    required this.value,
    required this.at,
    int? end,
    this.site,
    this.correction = false,
    this.add = false,
    this.role,
    this.distribution = false,
    this.total = false,
    this.userLoad = false,
  }) : end = end ?? at;
}
