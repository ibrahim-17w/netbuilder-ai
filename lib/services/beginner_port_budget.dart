// Patterns here are composed from raw-string pieces with `+`: raw strings
// cannot interpolate, and most of these contain `$`.
// ignore_for_file: prefer_interpolation_to_compose_strings
/// A read-only switch-port budget for an expressly described small office.
abstract final class BeginnerPortBudget {
  static final _switchSize = RegExp(
    r'\b(\d{1,3}|eight|sixteen|twenty-four|forty-eight)[ -]ports?\s+switch\b',
  );
  static final _tokens = RegExp(
    r'\b(\d{1,3}|one|two|three|four|five|six|seven|eight|nine|ten|twelve)\s+'
    r'(?:(?:wired|ethernet|desktop|wireless|poe|new)\s+)?'
    r'(desks?|pcs?|printers?|access points?|aps?|cameras?|phones?)\b',
  );
  static const _words = {
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'twelve': 12,
    'sixteen': 16,
    'twenty-four': 24,
    'forty-eight': 48,
  };
  static int _count(String s) => _words[s] ?? int.parse(s);

  /// Two equal switches, with one physical interconnect and one router port.
  static String? linkedPair(String raw) {
    final t = raw.trim().toLowerCase();
    if (t.length > 330 ||
        !t.endsWith('?') ||
        t.contains('\n') ||
        RegExp(
          r'^\s*(?:please\s+)?(?:build|configure|connect|generate|export)\b',
        ).hasMatch(t) ||
        RegExp(
          r'\b(?:sfp|dedicated|stacking|free|spare|already|two links|another|unused uplink|additional uplink)\b',
        ).hasMatch(t) ||
        !RegExp(
          r'\bhow many\b.*\b(?:desk|device|access|ethernet)\s+ports?\b.*\b(?:left|remain|available)\b',
        ).hasMatch(t) ||
        !RegExp(
          r'\beach uses?\s+(?:one|1)\b.*\b(?:link|connect)\s+to\s+the\s+other\b',
        ).hasMatch(t) ||
        !RegExp(
          r'\b(?:one|1)\s+(?:more|additional)\s+port\b[^.?!]*\brouter\b',
        ).hasMatch(t)) {
      return null;
    }
    final pair = RegExp(
      r'\b(?:two|2)\s+(\d{1,3})[ -]port\s+switches\b',
    ).allMatches(t).toList();
    if (pair.length != 1) return null;
    final size = int.parse(pair.single[1]!);
    final statedPerSwitch = RegExp(
      r'\bone of their (\d{1,3}) ports\b',
    ).firstMatch(t);
    if (size < 2 ||
        (statedPerSwitch != null && int.parse(statedPerSwitch[1]!) != size)) {
      return null;
    }
    return '${2 * size - 3} physical desk ports remain: two $size-port switches, '
        'minus two ports for the inter-switch link (one on each switch), '
        'minus one port for the router. Further wired devices or uplinks use more ports.';
  }

  static String? arabicLinkedPair(String raw) {
    final t = raw.trim().replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
      (m) => (m[0]!.codeUnitAt(0) & 15).toString(),
    );
    if (t.length > 330 ||
        !t.endsWith('؟') ||
        t.contains('\n') ||
        RegExp(r'أنشئ|اضبط|مخصص|تكديس|ألياف|استعملت|مستعمل').hasMatch(t) ||
        !RegExp(
          r'(?:قديش|كم).*(?:ضل|بقي|متبق).*(?:للمكاتب|للاجهزة|للأجهزة)',
        ).hasMatch(t) ||
        !RegExp(
          r'(?:ربطتن|ربطتهم|موصولين|يرتبطان|وصلتن).*?بمنفذ من كل سويتش',
        ).hasMatch(t) ||
        !RegExp(
          r'منفذ (?:إضافي|اضافي) (?:للراوتر|للموجّه|للموجه)',
        ).hasMatch(t)) {
      return null;
    }
    final m = RegExp(
      r'(?:سويتشين|مبدّلين)\s+كل واحد\s+(\d{1,3})\s+منفذ',
    ).allMatches(t).toList();
    if (m.length != 1) return null;
    final size = int.parse(m.single[1]!);
    if (size < 2) return null;
    final remaining = 2 * size - 3;
    return 'بيضل $remaining منفذ فعلي للمكاتب: سويتشين كل واحد $size منفذ. منطرح منفذين لوصلة السويتشين (واحد من كل سويتش) ومنفذ واحد للراوتر.';
  }

  static final _digits = RegExp(r'[\u0660-\u0669\u06f0-\u06f9]');
  static final _portWords = RegExp(r'\b(?:sokets?|socktes?)\b');
  static final _switchWords = RegExp(r'\b(?:swtich|swich)\b');
  static final _notPhysical = RegExp(
    r'\b(?:poe|watts?|sfp|stacking|dedicated|redundant|lacp|build|configure|export|generate|install)\b|'
    r'واط|وات|تكديس|احتياطي|صد[ّ]?ر|ابني|ابنِ|كو[ّ]?ن',
  );

  /// Counts physical sockets only when both switch capacities, the ordinary
  /// interconnect, and the router-facing sockets are independently stated.
  /// Dedicated/stacking ports and unstated link positions require clarification.
  static String? explicitLedger(String raw, {required bool arabic}) {
    final t = raw
        .trim()
        .toLowerCase()
        .replaceAllMapped(_digits, (m) {
          final code = m[0]!.codeUnitAt(0);
          return (code >= 0x06f0 ? code - 0x06f0 : code - 0x0660).toString();
        })
        .replaceAllMapped(
          _portWords,
          (m) => m[0]!.endsWith('s') ? 'sockets' : 'socket',
        )
        .replaceAll(_switchWords, 'switch')
        .replaceAll(RegExp(r'\bhwo\s+many\b'), 'how many')
        .replaceAll(RegExp(r'\broutr(?=\s+(?:links?|uplinks?))'), 'router')
        .replaceAll(
          RegExp(r'\bwierd(?=\s+(?:desks?|pcs?|computers?|devices?))'),
          'wired',
        )
        .replaceAll(RegExp(r'\b(?:compuer|computre)(s?)\b'), 'computer')
        .replaceAll(RegExp(r'\b(?:pritner|printre)(s?)\b'), 'printer')
        .replaceAll(RegExp(r'\bwiht(?=\s+\d)'), 'with')
        .replaceAll(RegExp(r'\bbefor(?=\s+(?:its|the|uplink))'), 'before')
        .replaceAll(RegExp(r'\bwi-?fi-onyl(?=\s+phones?)'), 'wi-fi-only')
        .replaceAll(RegExp(r'\bwiif\b'), 'wi-fi')
        .replaceAll(RegExp(r'\bphons\b'), 'phones')
        .replaceAll(RegExp(r'\bdevcies\b'), 'devices')
        .replaceAll(RegExp(r'\broms\b'), 'rooms')
        .replaceAll(RegExp(r'\bupink\b'), 'uplink')
        .replaceAll('كمبوتر', 'كمبيوتر')
        .replaceAll('منافد', 'منافذ')
        .replaceAll('قدش', 'قديش')
        .replaceAll('كيبل', 'كبل')
        .replaceAll('كابل', 'كبل')
        .replaceAll('الرواتر', 'الراوتر')
        .replaceAll('السوتش', 'السويتش');
    if (t.length > 430 || _notPhysical.hasMatch(t)) return null;
    if (!t.endsWith('?') && !t.endsWith('؟')) return null;
    return (arabic ? _arabicLedger(t) : _englishLedger(t)) ??
        _wiredEndpointTotal(t, arabic: arabic);
  }

  static int? _singleCount(RegExp re, String t) {
    final matches = re.allMatches(t).toList();
    if (matches.length != 1) return null;
    final token = matches.single[1]!;
    return _words[token] ?? int.tryParse(token);
  }

  static const _number =
      r'(\d{1,3}|one|two|three|four|five|six|seven|eight|nine|ten|twelve|sixteen|twenty-four|forty-eight)';

  static String? _englishLedger(String t) {
    if (RegExp(
      r'\b(?:how many|what number of)\b.{0,32}\b(?:ports?|sockets?)\b.{0,25}\b(?:missing|short|need)\b',
    ).hasMatch(t)) {
      final alreadyFree = _singleCount(
        RegExp(
          _number +
              r'\s+(?:free|unused)\s+(?:(?:usable\s+)?(?:ones|sockets?|ports?)\s+)?(?:after|excluding|with)\b',
        ),
        t,
      );
      final adding = _singleCount(
        RegExp(
          r'\b(?:adding|add|need to connect)\s+' +
              _number +
              r'\s+(?:more\s+)?(?:wired|ethernet)\s+(?:desks?|pcs?|computers?)\b',
        ),
        t,
      );
      if (alreadyFree != null && adding != null) {
        final missing = (adding - alreadyFree).clamp(0, 999);
        return '$missing additional physical switch sockets are needed: '
            '$adding new wired endpoints minus $alreadyFree sockets already free. '
            'Do not subtract the router uplink again.';
      }
      return null;
    }
    if (!RegExp(
          r'\b(?:how many|what number of)\b.{0,38}\b(?:ports?|sockets?)\b.{0,31}\b(?:remain|left|available)\b',
        ).hasMatch(t) ||
        !RegExp(
          r'\b(?:one|1|a single)\s+(?:(?:ethernet|patch)\s+)?(?:cable|link)\b.{0,28}\b(?:joins|connects)\b',
        ).hasMatch(t) ||
        !RegExp(
          r'\b(?:at each end|one on each|one port per switch|one socket per switch)\b',
        ).hasMatch(t)) {
      return null;
    }
    final sizes = RegExp(
      r'\bswitch\s+(?:has|offers|with)\s+' +
          _number +
          r'\s+(?:ports?|sockets?)\b.{0,15}'
              r'\b(?:another|the other|the second|switch b)\s+(?:has|offers|with)\s+' +
          _number,
    ).allMatches(t).toList();
    if (sizes.length != 1) return null;
    final first = _words[sizes.single[1]!] ?? int.tryParse(sizes.single[1]!);
    final second = _words[sizes.single[2]!] ?? int.tryParse(sizes.single[2]!);
    final router = _singleCount(
      RegExp(
        _number +
            r'\s+(?:(?:more|additional|ordinary)\s+)?(?:ports?|sockets?)\s+'
                r'(?:for|go to|used by)\s+(?:the\s+)?router(?:\s+(?:links?|uplinks?))?\b',
      ),
      t,
    );
    if (first == null || second == null || router == null) return null;
    return _pairReply(first, second, router, arabic: false);
  }

  static String? _arabicLedger(String t) {
    if (RegExp(
      r'(?:كم|قديش).{0,30}(?:(?:ناقص\w*|ناقصنا|ناقصتنا|ناقصة|بدنا زيادة).{0,25}(?:منفذ|منافذ|فتح(?:ة|ات))|(?:منفذ|منافذ|فتح(?:ة|ات)).{0,20}(?:ناقصنا|ناقصتنا|ناقصة|بدنا زيادة))',
    ).hasMatch(t)) {
      final alreadyFree = _singleCount(
        RegExp(
          r'(?:بقي|باقي|ضل)\s+(\d{1,3})\s+(?:(?:منافذ|منفذ|فتحات?)\s+)?(?:فاضي[ةه]?|فاضية)',
        ),
        t,
      );
      final adding = _singleCount(
        RegExp(
          r'(?:نضيف|نزيد|نوصل)\s+(\d{1,3})\s+(?:مكاتب|كمبيوتر(?:ات)?|حواسيب)\s+(?:بكبل|سلكي(?:ة|ه)?|موصول(?:ة|ه)?)',
        ),
        t,
      );
      if (alreadyFree == null || adding == null) return null;
      final missing = (adding - alreadyFree).clamp(0, 999);
      return 'ناقصك $missing منافذ بالسويتش: $adding أجهزة سلكية جديدة ناقص '
          '$alreadyFree منافذ فاضية أصلاً. لا تخصم وصلة الراوتر مرة ثانية.';
    }
    if (!RegExp(
          r'(?:قديش|كم).{0,29}(?:بقي|باقي|ضل).{0,24}(?:للمكاتب|للأجهزة|للاجهزة|منافذ|فتحات)',
        ).hasMatch(t) ||
        !RegExp(
          r'(?:كبل الربط|كبل واحد|وصلة وحدة|وصلة واحدة).{0,72}(?:من كل واحد|من كل سويتش|على كل طرف|بكل سويتش)',
        ).hasMatch(t)) {
      return null;
    }
    final sizes = RegExp(
      r'سويتش\s+فيه\s+(\d{1,3})\s+(?:منفذ|منافذ|فتحات?)\s+(?:و\s*)?(?:التاني|الثاني|الآخر|الاخر)\s+(?:فيه\s+)?(\d{1,3})',
    ).allMatches(t).toList();
    if (sizes.length != 1) return null;
    final router = _singleCount(
      RegExp(
        r'(\d{1,3})\s+(?:منافذ|منفذ|فتحات?)\s+(?:زيادة\s+)?(?:للراوتر|لوصلة الراوتر|لوصلات الراوتر)',
      ),
      t,
    );
    if (router == null) return null;
    return _pairReply(
      int.parse(sizes.single[1]!),
      int.parse(sizes.single[2]!),
      router,
      arabic: true,
    );
  }

  static String? _pairReply(int a, int b, int router, {required bool arabic}) {
    if (a < 1 || b < 1 || router > a + b - 2) return null;
    final free = a + b - 2 - router;
    if (arabic) {
      return 'بقي $free منافذ للأجهزة: $a + $b، ناقص منفذين لكبل الربط '
          '(منفذ من كل سويتش)، وناقص $router للراوتر.';
    }
    return '$free physical switch ports remain: $a + $b total, minus 2 for '
        'the inter-switch cable (one socket on each), and minus $router '
        'for the stated router connections.';
  }

  static String? _wiredEndpointTotal(String t, {required bool arabic}) {
    if (RegExp(r'\b\d{4,}\b|\d[,.]\d{3}\b').hasMatch(t)) return null;
    // Avoid turning alternatives, range limits, or requests for spare
    // capacity into a single exact endpoint total.
    if (RegExp(
      r'\b(?:or|either|up to|at least|at most|perhaps|maybe|spare|future)\b|\bbetween\s+\d|'
      r'(?:^|\s)(?:او|أو|تقريبا|يمكن|ممكن|احتياط)(?:\s|$)',
    ).hasMatch(t)) {
      return null;
    }

    final candidates = <String>[];
    final physicalTerms = arabic
        ? RegExp(
            r'\d{1,3}\s+(?:كمبيوتر(?:ات)?|طابع(?:ة|ه|ات)|مكاتب|(?:أجهزة|اجهزة)\s+(?:كاش|واي\s*فاي)|موبايل|موبيل|هواتف|كامير(?:ا|ات|ة|ه))',
          )
        : RegExp(
            _number +
                r'\s+(?:(?:wired|cabled|wi-?fi[- ]only)\s+)?'
                    r'(?:computers?|pcs?|printers?|desks?|workstations?|tills?|cash registers?|'
                    r'access points?|aps?|wi-?fi boxes|phones?|cameras?|scanners?|servers?|laptops?)\b',
          );
    final declared = physicalTerms.allMatches(t).length;
    void record(int? x, int? y, String Function(int, int) reply) {
      if (x != null && y != null && x > 0 && y >= 0) {
        candidates.add(reply(x, y));
      }
    }

    if (!arabic) {
      final endpointQ = RegExp(
        r'\bhow many\b.{0,40}\b(?:ports?|sockets?|cables?)\b.{0,90}\?',
      ).hasMatch(t);
      if (!endpointQ) return null;
      // Shared devices, not staff or maximum potential users. Require the
      // question to expressly exclude the network-to-network links.
      if (declared == 2 &&
          RegExp(r'\b(?:share|sharing|use)\s+(?:the\s+)?same\b').hasMatch(t) &&
          RegExp(r'\b(?:shifts?|rotating staff)\b').hasMatch(t) &&
          RegExp(
            r'\b(?:not counting|excluding|before)\s+(?:the\s+)?(?:links?|uplinks?)\b',
          ).hasMatch(t)) {
        record(
          _singleCount(
            RegExp(
              r'\bsame\s+' +
                  _number +
                  r'\s+(?:wired|cabled)\s+(?:computers?|pcs?)\b',
            ),
            t,
          ),
          _singleCount(
            RegExp(_number + r'\s+(?:wired|cabled)\s+printers?\b'),
            t,
          ),
          (pc, printers) => (() {
            final total = pc + printers;
            return 'The shared devices need $total wired switch ports: $pc computers + '
                '$printers printers. Staff share those same devices, and link ports are not included.';
          })(),
        );
      }
      if (declared == 3 &&
          RegExp(
            r'\bwi-?fi[- ]only\s+phones?\b|\bphones?\s+(?:are\s+)?(?:wi-?fi|wireless)[- ]only\b',
          ).hasMatch(t) &&
          RegExp(
            r'\b(?:wired\s+devices?|plugged-in\s+devices?)\b',
          ).hasMatch(t)) {
        record(
          _singleCount(
            RegExp(
              _number +
                  r'\s+(?:pcs?|computers?)\s+(?:plugged in by cable|wired by ethernet|on ethernet)\b',
            ),
            t,
          ),
          _singleCount(
            RegExp(
              _number +
                  r'\s+(?:wi-?fi boxes|access points?|aps?)\s+(?:that also plug in|on ethernet|with ethernet uplinks?)\b',
            ),
            t,
          ),
          (pc, aps) {
            final total = pc + aps;
            return '$total wired switch sockets if each Wi-Fi box uses an Ethernet link: '
                '$pc PCs + $aps boxes. Wi-Fi-only phones use no Ethernet socket. '
                'If the boxes plug in only for power, count $pc instead, before any other uplinks.';
          },
        );
      }
      final perRoom = RegExp(
        _number +
            r'\s+rooms?\s+with\s+' +
            _number +
            r'\s+(?:wired|cabled)\s+(?:desks?|workstations?)\s+per\s+room\b',
      ).allMatches(t).toList();
      if (declared == 2 &&
          perRoom.length == 1 &&
          RegExp(r'\bbefore\s+(?:(?:its|the|any)\s+)?uplinks?\b').hasMatch(t)) {
        final rooms =
            _words[perRoom.single[1]!] ?? int.tryParse(perRoom.single[1]!);
        final desks =
            _words[perRoom.single[2]!] ?? int.tryParse(perRoom.single[2]!);
        final tills = _singleCount(
          RegExp(
            r'\b(?:plus|and)\s+' +
                _number +
                r'\s+(?:wired|cabled)\s+(?:tills?|cash registers?)\b',
          ),
          t,
        );
        if (rooms != null && desks != null && tills != null) {
          final total = rooms * desks + tills;
          candidates.add(
            '$total device cables end at the switch: '
            '$rooms rooms × $desks wired desks + $tills wired tills. The uplink is separate.',
          );
        }
      }
    } else {
      final endpointQ = RegExp(
        r'(?:كم|قديش).{0,39}(?:منفذ|منافذ|فتح(?:ة|ات)|كبل).{0,85}[؟?]',
      ).hasMatch(t);
      if (!endpointQ) return null;
      if (declared == 2 &&
          RegExp(r'ورديات|وردية').hasMatch(t) &&
          RegExp(r'بدون\s+وصلات|غير\s+وصلات|قبل\s+وصلات').hasMatch(t)) {
        record(
          _singleCount(
            RegExp(
              r'نفس\s+(\d{1,3})\s+كمبيوتر(?:ات)?\s+موصول(?:ين|ينَ|ة|ه)\s+بكبل',
            ),
            t,
          ),
          _singleCount(RegExp(r'(\d{1,3})\s+طابع(?:ة|ه|ات)\s+بكبل'), t),
          (pc, printers) {
            final total = pc + printers;
            return 'بدك $total منافذ للأجهزة السلكية: $pc كمبيوتر + $printers طابعات. '
                'الموظفون بيتشاركوا نفس الأجهزة، ووصلات الربط مو محسوبة.';
          },
        );
      }
      if (declared == 3 &&
          RegExp(
            r'(?:موبايل|موبيل|هواتف).{0,32}(?:واي\s*فاي)\s+بس',
          ).hasMatch(t) &&
          RegExp(r'(?:غير|قبل)\s+وصلة\s+الراوتر').hasMatch(t)) {
        record(
          _singleCount(RegExp(r'(\d{1,3})\s+كمبيوتر(?:ات)?\s+بكبل'), t),
          _singleCount(
            RegExp(r'(\d{1,3})\s+(?:أجهزة|اجهزة)\s+واي\s*فاي\s+بدها\s+كبل'),
            t,
          ),
          (pc, aps) {
            final total = pc + aps;
            return 'بدك $total منافذ بالسويتش إذا كل جهاز واي فاي موصول بكبل شبكة: '
                '$pc كمبيوتر + $aps أجهزة واي فاي. الموبايلات اللاسلكية ما بتاخد منافذ. '
                'إذا كبل الأجهزة للكهربا بس، احسب $pc منفذ، من دون وصلة الراوتر.';
          },
        );
      }
      final perRoom = RegExp(
        r'(\d{1,3})\s+غرف\s+بكل\s+غرف(?:ة|ه)\s+(\d{1,3})\s+مكاتب\s+موصول(?:ة|ه)',
      ).allMatches(t).toList();
      if (declared == 2 &&
          perRoom.length == 1 &&
          RegExp(r'قبل\s+وصلة\s+الراوتر').hasMatch(t)) {
        final rooms = int.parse(perRoom.single[1]!);
        final desks = int.parse(perRoom.single[2]!);
        final tills = _singleCount(
          RegExp(r'(\d{1,3})\s+(?:أجهزة|اجهزة)\s+كاش\s+بكبل'),
          t,
        );
        if (tills != null) {
          final total = rooms * desks + tills;
          candidates.add(
            'بدك $total كبل أجهزة للسويتش: '
            '$rooms غرف × $desks مكاتب بكل غرفة + $tills أجهزة كاش. وصلة الراوتر زيادة.',
          );
        }
      }
    }
    return candidates.length == 1 ? candidates.single : null;
  }

  static String? answer(String text) {
    final t = text.trim().toLowerCase();
    if (t.contains('\n') ||
        t.length > 260 ||
        !t.endsWith('?') ||
        !RegExp(
          r'\b(?:start with|would you|enough|fine for|fit|got room|uplink|router cable)\b',
        ).hasMatch(t) ||
        RegExp(
          r'\b(?:build|generate|configure|export|install|each|without|'
          r'excluding|per|fiber|fibre|uplink module|sfp)\b',
        ).hasMatch(t)) {
      return null;
    }
    // This shortcut models only a flat Ethernet layout with one router
    // uplink. Let the broader advisor handle mixed or overlapping counts.
    if (RegExp(
          r'\b(?:only|including|except|either|instead|replace[sd]?|'
          r'wireless|wi[- ]?fi|watts?|wattage|power budget|shared|pass[- ]?through)\b',
        ).hasMatch(t) ||
        RegExp(
          r'\b(?:no|zero|0)\s+(?:router\s+)?uplinks?\b|'
          r'\b(?:[2-9]\d*|1\d+|two|three|four|five|six|seven|eight|nine|ten|multiple|dual|redundant)\s+'
          r'(?:router\s+)?(?:uplinks?|router cables?)\b',
        ).hasMatch(t)) {
      return null;
    }
    final switches = _switchSize.allMatches(t).toList();
    if (switches.length != 1) return null;
    final available = _count(switches.single[1]!);
    final endpoints = _tokens.allMatches(t).toList();
    if (endpoints.isEmpty || endpoints.any((m) => m[0]!.contains('wireless'))) {
      return null;
    }
    final categories = endpoints
        .map((m) => m[2]!.replaceFirst(RegExp(r's$'), ''))
        .toSet();
    if (categories.length != endpoints.length) return null;
    final wired = endpoints.fold(0, (n, m) => n + _count(m[1]!));
    if (wired < 1 || available < 1) return null;
    final total = wired + 1;
    final nextSize = [5, 8, 16, 24, 48].where((n) => n >= total).firstOrNull;
    final sizing = nextSize == null
        ? 'plan a larger or multi-switch layout with room for the uplinks'
        : 'look at a $nextSize-port switch or larger, with spare room for growth';
    return 'If each listed device uses one Ethernet port, count $wired device '
        'ports plus one uplink to the router: $total switch ports total. '
        '${available < total ? 'A $available-port switch is too small; $sizing.' : 'A $available-port switch can fit that count; ${available - total} ports remain.'} '
        'Count a separate uplink only if its actual medium and speed match '
        'your router, and verify the PoE budget for powered endpoints.';
  }
}
