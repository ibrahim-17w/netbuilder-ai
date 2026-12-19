/// Deterministic Arabizi (Franco-Arabic) -> Arabic script transliteration.
///
/// Many users type Arabic in Latin letters with digits for ع ح خ غ ط ق
/// ("el wifi byefsal", "mesh 3aref akhod config"). The Arabic networking
/// bridge only sees Arabic script, so an Arabizi turn fell through to the
/// generic context dump or the brief clarifier. This bridge is the same
/// shape as [ArabicNetworkingBridge]: detect strictly, transliterate
/// token-wise into Arabic script, and let the existing bridge do the
/// canonical-token work. English networking loanwords (router, switch,
/// wifi, ospf, config, ping...) pass through untouched, because the
/// downstream matchers already understand them in Latin script.
class ArabiziBridge {
  const ArabiziBridge._();

  /// Tokens that are Arabizi by dictionary, no digit required. One alone is
  /// not proof (English has these as rare words), two in one turn are.
  static const Set<String> _markers = {
    'shlon',
    'shno',
    'mako',
    'yishtighil',
    'areed',
    'shinu',
    'mesh',
    'mish',
    'msh',
    'feha',
    'fiha',
    'feeh',
    'feeha',
    'shabaka',
    'shabkah',
    'shabkt',
    'awi',
    'keda',
    'kida',
    'ezay',
    'ezzay',
    'izai',
    '3ayez',
    '3ayza',
    'gawi',
    'gowy',
    'y3ni',
    'ya3ni',
    'ta2riban',
    'shwaya',
    'ba2a',
  };

  /// Word-level dictionary: common Egyptian/Levantine Arabizi spellings of
  /// the words a networking question actually contains, mapped to the
  /// Arabic-script form the networking bridge's phrase map keys on.
  static const Map<String, String> _words = {
    'shlon': 'شلون',
    'shno': 'شنو',
    'shinu': 'شنو',
    'mako': 'ماكو',
    'yishtighil': 'يشتغل',
    'areed': 'اريد',
    // network vocabulary
    'shabaka': 'شبكة',
    'shabkah': 'شبكة',
    'shabkt': 'شبكة',
    'shabakaat': 'شبكات',
    'net': 'نت', 'enternet': 'انترنت',
    'aghzeh': 'أجهزة', 'agzeh': 'أجهزة', 'aghiza': 'أجهزة',
    'gehaz': 'جهاز', 'ajhiza': 'أجهزة',
    'sowitch': 'سويتش', 'sweitch': 'سويتش', 'switsh': 'سويتش',
    'tabe3a': 'طابعة',
    'telefon': 'هاتف',
    'kompyouter': 'كمبيوتر',
    // verbs & frames a question is built from
    'arkeb': 'ابني', 'erkeb': 'ابني', 'rakeb': 'ابني', 'rakkab': 'ابني',
    'a3mel': 'اعمل', 'aamel': 'اعمل', 'e3mel': 'اعمل', 'aeml': 'اعمل',
    'a2ouli': 'قولي', 'ouli': 'قولي', 'oul': 'قول', 'aoul': 'اقول',
    'ashra7': 'اشرح', 'eshra7': 'اشرح',
    'a3raf': 'اعرف', 'a3rf': 'اعرف', 'araf': 'اعرف',
    'mesh': 'مش', 'mish': 'مش', 'msh': 'مش',
    'feha': 'فيها', 'fiha': 'فيها', 'feeh': 'فيه', 'feeha': 'فيها',
    'leha': 'لها', 'leh': 'ليه', 'leih': 'ليه', 'leeh': 'ليه',
    'lel': 'لل', 'lil': 'لل', '3ala': 'على', '3la': 'على', 'ala': 'على',
    '3andi': 'عندي', '3andak': 'عندك', '3andaha': 'عندها',
    '3ayez': 'عايز', '3ayza': 'عايزة',
    'awi': 'أوي', 'awe': 'أوي', 'gawi': 'أوي',
    'keda': 'كده', 'kida': 'كده',
    'ezay': 'ازاي', 'ezzay': 'ازاي', 'izai': 'ازاي',
    'y3ni': 'يعني', 'ya3ni': 'يعني', 'yani': 'يعني',
    'shwaya': 'شوية', 'shwiya': 'شوية',
    'kol': 'كل', 'koll': 'كل',
    'daeef': 'ضعيف', 'dayeef': 'ضعيف', 'da3if': 'ضعيف', 'dayef': 'ضعيف',
    'byefsal': 'بيفصل', 'byifsal': 'بيفصل', 'yefsal': 'يفصل',
    'akhd': 'آخد', 'akhid': 'آخد', 'akhoud': 'آخد', 'yakhoud': 'ياخد',
    'byebawaz': 'بيبوظ', 'bibawaz': 'بيبوظ',
    'shagal': 'شغال', 'shagala': 'شغالة',
    'w2a2f': 'وقف', 'wa2af': 'وقف', 'waa2ef': 'واقف',
    'ta2riban': 'تقريبا', 'taqriban': 'تقريبا',
    'akid': 'أكيد', 'akeed': 'أكيد',
    'momken': 'ممكن', 'ymkn': 'ممكن',
    'dee': 'دي', 'da': 'ده',
    'ana': 'أنا', 'enta': 'انت', 'enti': 'انت', 'howa': 'هو',
    'mashakel': 'مشاكل', 'moshkila': 'مشكلة', 'moshkela': 'مشكلة',
    'e7na': 'احنا', 'ehna': 'احنا',
    'ma3refsh': 'معرفش', 'ma3rafsh': 'معرفش', 'ma3arfsh': 'معرفش',
    '3aref': 'عارف', 'aaref': 'عارف', '3arf': 'اعرف',
    'mafish': 'مفيش', 'mfeesh': 'مفيش',
    'sa3b': 'صعب', 's3b': 'صعب',
    'sahal': 'سهل', 'sahl': 'سهل',
    'a2dar': 'أقدر', 'a2der': 'أقدر', 'aader': 'أقدر',
    'tyb': 'طيب', 'taib': 'طيب',
    'bas': 'بس',
    '3lshan': 'علشان', '3ashan': 'عشان', 'alshan': 'علشان', 'lashan': 'علشان',
    'estdeshary': 'استشاري',
  };

  /// English loanwords a networking turn keeps in Latin script elsewhere in
  /// the app; transliterating them to Arabic would only lose the match.
  static const Set<String> _keepLatin = {
    'router',
    'switch',
    'wifi',
    'wi',
    'fi',
    'wireless',
    'server',
    'printer',
    'config',
    'configuration',
    'ospf',
    'bgp',
    'eigrp',
    'rip',
    'dns',
    'dhcp',
    'ip',
    'ping',
    'vlan',
    'vlans',
    'subnet',
    'gateway',
    'trunk',
    'acl',
    'nat',
    'vpn',
    'wan',
    'lan',
    'port',
    'ports',
    'cable',
    'cables',
    'cloud',
    'hub',
    'modem',
    'firewall',
    'ap',
    'access',
    'point',
    'ssid',
    'password',
    'psk',
    'radius',
    'aaa',
    'ntp',
    'snmp',
    'telnet',
    'ssh',
    'ftp',
    'http',
    'https',
    'tcp',
    'udp',
    'osi',
    'ccna',
    'lab',
    'labs',
    'exam',
    'quiz',
    'pc',
    'pcs',
    'laptop',
    'laptops',
    'desktop',
    'desktops',
    'tablet',
    'phone',
    'phones',
    'ethernet',
    'serial',
    'fiber',
    'console',
    // Product and protocol names with digits inside them are never
    // Arabizi: "can you make gns3 files?" garbled to Arabic script
    // before the identity branch could claim it.
    'gns3',
    'gns',
    'ipv4',
    'ipv6',
    'ec2',
    's3',
    '80211',
  };

  static final RegExp _wordChars = RegExp(r'[A-Za-z0-9]+');

  /// Digit letters Arabizi uses for Arabic emphatics/uvulars. 2 (ء) alone
  /// also appears in English abbreviations (b2b), so it only counts when
  /// the token is at least 4 chars with letters on both sides.
  static bool _isDigitToken(String token) {
    var hasLetter = false;
    var strong = false;
    var weak = false;
    for (var i = 0; i < token.length; i++) {
      final c = token.codeUnitAt(i);
      final isDigit = c >= 0x30 && c <= 0x39;
      final isLetter = (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
      if (isDigit) {
        if (c == 0x32) {
          if (i > 0 &&
              i < token.length - 1 &&
              token.length >= 4 &&
              ((token.codeUnitAt(i - 1) >= 0x61 &&
                      token.codeUnitAt(i - 1) <= 0x7A) ||
                  (token.codeUnitAt(i - 1) >= 0x41 &&
                      token.codeUnitAt(i - 1) <= 0x5A)) &&
              ((token.codeUnitAt(i + 1) >= 0x61 &&
                      token.codeUnitAt(i + 1) <= 0x7A) ||
                  (token.codeUnitAt(i + 1) >= 0x41 &&
                      token.codeUnitAt(i + 1) <= 0x5A))) {
            weak = true;
          }
        } else if (c == 0x33 || c == 0x35 || c == 0x37) {
          strong = true;
        }
      } else if (isLetter) {
        hasLetter = true;
      } else {
        return false;
      }
    }
    if (!hasLetter || token.length < 3 || !(strong || weak)) return false;
    // Product/protocol names carry digits too (iperf3, snmpv3, oauth2,
    // gns3) and are not transliterated words. Two shapes give them away:
    // no vowel anywhere (snmpv3), or the digit is the last character
    // (iperf3, oauth2) where an Arabizi digit-letter stands inside the
    // word (3andi, a2ouli, y3ni). Rare trailing-digit Arabizi spellings
    // (esma3) lose detection on this token - a second digit word or two
    // markers in the same turn still turns detection on.
    if (!RegExp(r'[aeiou]').hasMatch(token)) return false;
    final last = token.codeUnitAt(token.length - 1);
    if (last >= 0x30 && last <= 0x39) return false;
    return true;
  }

  /// Strict detection: one digit-letter Arabizi token, or two dictionary
  /// markers. Ordinary English (including b2b, 802.11, g0/1) stays false.
  static bool hasArabizi(String text) {
    if (text.isEmpty) return false;
    var markers = 0;
    for (final token in _wordChars.allMatches(text)) {
      final word = token.group(0)!.toLowerCase();
      if (const {'shlon', 'shno', 'shinu', 'mako', 'areed'}.contains(word) &&
          RegExp(
            r'\b(?:ping|vlan|router|switch|wifi|ospf|dhcp|dns|config)\b',
            caseSensitive: false,
          ).hasMatch(text)) {
        return true;
      }
      if (_keepLatin.contains(word)) continue;
      if (_isDigitToken(word)) return true;
      if (_markers.contains(word)) markers++;
    }
    return markers >= 2;
  }

  static const Map<String, String> _digitLetters = {
    '2': 'ء',
    '3': 'ع',
    '5': 'خ',
    '7': 'ح',
    '8': 'غ',
    '9': 'ق',
    '6': 'ط',
  };

  static String _transliterateToken(String token) {
    final lower = token.toLowerCase();
    final known = _words[lower];
    if (known != null) return known;
    if (_keepLatin.contains(lower)) return token;
    if (!RegExp(r'^[A-Za-z0-9]+$').hasMatch(token)) return token;
    // Generic consonant-skeleton transliteration for the long tail:
    // digraphs first, then digit letters, then drop short vowels.
    var s = token.toLowerCase();
    s = s.replaceAll('kh', 'خ').replaceAll('gh', 'غ').replaceAll('sh', 'ش');
    s = s.replaceAll('ch', 'ش').replaceAll('th', 'ث').replaceAll('dh', 'ذ');
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      final digit = _digitLetters[c];
      if (digit != null) {
        out.write(digit);
        continue;
      }
      if (c == 'a' || c == 'e' || c == 'i' || c == 'o' || c == 'u') {
        // Keep a word-initial a/e for the alif/hamza onset, and doubled
        // vowels as ا where they started the syllable; drop the rest.
        if (i == 0) out.write('ا');
        continue;
      }
      out.write(switch (c) {
        'b' => 'ب',
        'p' => 'ب',
        't' => 'ت',
        'd' => 'د',
        's' => 'س',
        'z' => 'ز',
        'j' => 'ج',
        'f' => 'ف',
        'v' => 'ف',
        'q' => 'ق',
        'k' => 'ك',
        'g' => 'ج',
        'l' => 'ل',
        'm' => 'م',
        'n' => 'ن',
        'h' => 'ه',
        'w' => 'و',
        'y' => 'ي',
        'r' => 'ر',
        'x' => 'كس',
        _ => c,
      });
    }
    final result = out.toString();
    return result.isEmpty ? token : result;
  }

  /// Arabic-script rendering of an Arabizi turn. Pure digit tokens, IPs and
  /// CIDRs are preserved verbatim; already-Arabic spans pass through.
  static String toArabic(String text) {
    return text.replaceAllMapped(_wordChars, (match) {
      final token = match.group(0)!;
      if (RegExp(r'^\d+$').hasMatch(token)) return token;
      return _transliterateToken(token);
    });
  }
}
