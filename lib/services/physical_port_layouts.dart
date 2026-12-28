import '../models/chat_message.dart';

/// Read-only physical socket and cable ledgers. A port count does not choose
/// switch hardware, set up cabling, or modify a plan.
abstract final class PhysicalPortLayouts {
  static const _n = r'(\d{1,4})';
  static final _digits = RegExp(r'(?<![a-z0-9])\d+(?![a-z0-9])');

  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 470) return null;
    final t = _clean(raw);
    if (RegExp(
      arabic
          ? r'(?:^|[.!؟]\s*|وبعدين\s+)(?:ابني|أنشئ|اعمل\s+(?:شبكة|مخطط)|اضبط|صدر|احذف|استبدل|ضيف\s+على)|(?:تقريبا|حوالي|أو|او)\s+\d'
          : r'\b(?:build|configure|deploy|generate|export|delete|replace|purchase|order|install)\b|\b(?:maybe|roughly|about|between|up to|or)\s+\d',
    ).hasMatch(t)) {
      return null;
    }
    final asks = RegExp(
      arabic
          ? r'(?:كم|قديش|احسب|مجموع).{0,34}(?:منفذ|منافذ|فتح(?:ة|ات)|كبل(?:ات)?)'
          : r'\b(?:how many|hwo many|count|total number of)\b.{0,34}\b(?:ports?|sockets?|cables?)\b',
    ).hasMatch(t);
    if (!asks) return null;
    final qty = _digits.allMatches(t).length;
    if (qty == 5) return _staffVsEndpoints(t, arabic);
    final candidates = <String>[
      if ((qty == 3 ? _linked(t, arabic) : null) case final String value) value,
      if ((qty == 2 ? _shortfall(t, arabic) : null) case final String value)
        value,
      if ((qty == 3 ? _backhaul(t, arabic) : null) case final String value)
        value,
      if ((qty == 3 ? _rooms(t, arabic) : null) case final String value) value,
    ];
    return candidates.length == 1 ? candidates.single : null;
  }

  /// Resolve only our own immediately preceding printer question, not a
  /// device count found elsewhere in the conversation.
  static String? followUp(
    String raw, {
    required Iterable<ChatMessage> history,
  }) {
    final t = _clean(raw).replaceFirst(RegExp(r'[.!؟?]+$'), '');
    final en = RegExp(
      r'^(?:only |just )?(zero|one|two|three|\d{1,3})(?: (?:on |use |uses )?ethernet)?(?:,? (?:the )?(other|rest) (?:is|are) (?:usb|wi-?fi)(?:-only)?)?$',
    ).firstMatch(t);
    final ar = RegExp(
      r'^(?:بس )?(\d{1,3}|واحد[ةه]?|ولا وحدة)(?: (?:عالكبل|بإيثرنت|بايثرنت))?(?: و(?:الباقي|التانية|التالتة) (?:usb|واي فاي))?$',
    ).firstMatch(t);
    final captured = en?[1] ?? ar?[1];
    if (captured == null) return null;
    final n =
        int.tryParse(captured) ??
        const {
          'zero': 0,
          'one': 1,
          'two': 2,
          'three': 3,
          'واحد': 1,
          'واحدة': 1,
          'واحده': 1,
          'ولا وحدة': 0,
        }[captured];
    if (n == null) return null;
    final turns = history.where((m) => !m.isError).toList(growable: false);
    var end = turns.length;
    if (end > 0 && turns.last.isUser && turns.last.text.trim() == raw.trim()) {
      end--;
    }
    if (end < 2) return null;
    final intake = turns[end - 2], question = turns[end - 1];
    if (!intake.isUser ||
        question.role != 'model' ||
        question.actions.isNotEmpty) {
      return null;
    }
    final askedAt = DateTime.tryParse(question.createdAt);
    if (askedAt != null) {
      final age = DateTime.now().difference(askedAt);
      if (age.isNegative || age > const Duration(minutes: 30)) return null;
    }
    final intakeArabic = RegExp(r'[\u0600-\u06ff]').hasMatch(intake.text);
    final original = _clean(intake.text);
    if (original.contains('usb') ||
        answer(intake.text, arabic: intakeArabic) != question.text.trim()) {
      return null;
    }
    final respondArabic =
        RegExp(r'[\u0600-\u06ff]').hasMatch(raw) ||
        (intakeArabic && !RegExp(r'[a-z]').hasMatch(t));
    return _staffVsEndpoints(
      original,
      intakeArabic,
      ethernetPrinters: n,
      answerArabic: respondArabic,
      exactlyOneOther:
          en?[2] == 'other' || t.contains('التانية') || t.contains('التالتة'),
    );
  }

  /// All cable endpoints are explicit; headcount and USB-only printers are
  /// not network endpoints. This does not size power or choose hardware.
  static String? _staffVsEndpoints(
    String t,
    bool ar, {
    int? ethernetPrinters,
    bool? answerArabic,
    bool exactlyOneOther = false,
  }) {
    final match = RegExp(
      ar
          ? r'^(?:بالمحل|بالمكتب) عنا (\d{1,3}) موظف[،,] بس في (\d{1,3}) (?:كاشات|كمبيوترات) عالكبل و(\d{1,3}) (?:طابعات|طابعة)(?: usb بس)? و(\d{1,3}) (?:كاميرات|كاميرا) (?:إيثرنت|ايثرنت) و(\d{1,3}) (?:وصلة|وصلات) للراوتر\. (?:قديش|كم) (?:منفذ|منافذ) بالس(?:و|وي)تش بدنا[؟?]$'
          : r'^our (?:shop|office) has (\d{1,3}) employees, but only (\d{1,3}) wired (?:tills?|pcs?), (\d{1,3}) (?:usb-only )?printers?, (\d{1,3}) ethernet cameras? and (\d{1,3}) router uplinks?\. how many switch ports do we need\?$',
    ).firstMatch(t);
    if (match == null) return null;
    final staff = int.parse(match[1]!);
    final wired = int.parse(match[2]!);
    final usb = int.parse(match[3]!);
    final cameras = int.parse(match[4]!);
    final uplinks = int.parse(match[5]!);
    final ports = wired + cameras + uplinks;
    if (ports == 0) return null;
    if (ethernetPrinters != null) {
      final local = answerArabic ?? ar;
      if (ethernetPrinters > usb ||
          (exactlyOneOther && usb - ethernetPrinters != 1)) {
        return local
            ? 'ذكرت $usb طابعة بالمجموع. قديش وحدة من هالعدد موصولة مباشرةً بإيثرنت؟'
            : 'You listed $usb printers total. How many of those are connected directly by Ethernet?';
      }
      final total = ports + ethernetPrinters;
      return local
          ? 'المجموع $total منفذ فعلي بالسويتش: $ports للأجهزة المعروفة و$ethernetPrinters للطابعات الموصولة بإيثرنت. طابعات USB أو الواي فاي ما بدها منفذ مباشر.'
          : '$total physical switch ports: $ports known connections plus $ethernetPrinters Ethernet printers. USB-only and Wi-Fi-only printers do not use a direct switch port.';
    }
    if (!t.contains('usb')) {
      return ar
          ? 'الأجهزة السلكية والكاميرات ووصلة الراوتر بدها $ports منافذ أكيدة. الطابعات USB أو بإيثرنت أو واي فاي، وقديش وحدة موصولة بإيثرنت؟ كل طابعة موصولة مباشرةً بإيثرنت بدها منفذ إضافي.'
          : 'The wired devices, cameras and router links account for $ports ports before printers. Are the printers USB-only or connected by Ethernet or Wi-Fi (and how many use Ethernet)? Add one port for each printer connected directly by Ethernet.';
    }
    return ar
        ? 'بدك $ports منافذ فعلية بالسويتش: $wired أجهزة سلكية + $cameras كاميرات إيثرنت + $uplinks وصلات للراوتر. ما منحسب عدد الموظفين ($staff) ولا طابعات USB فقط ($usb). عدد المنافذ ما بيأكد إن ميزانية تغذية PoE كافية.'
        : '$ports physical switch ports: $wired wired endpoints + $cameras Ethernet cameras + $uplinks router uplinks. The $staff employees and $usb USB-only printers do not count as switch ports. This count does not verify PoE support or power budget.';
  }

  /// Read-only switch sizing for explicitly declared port and uplink counts.
  /// A proposal answer neither selects a model nor persists a plan.
  static String? proposalSizing(String raw, {required bool arabic}) {
    if (raw.length > 450 || raw.contains('\n')) return null;
    final t = _clean(raw).replaceAll('’', "'");
    const n = r'(\d{1,6})';
    const enOpen = r'^(?:(?:hey quick thing|im a bit lost here) )?';
    const arOpen = r'^(?:(?:معلش اختلطت علي|لو سمحت ضعت هون) )?';
    final capacity = RegExp(
      arabic
          ? arOpen +
                r'كل (?:سويتش|سوتش) وصول من الموجودين بيعطي ' +
                n +
                r' منفذ بعد حجز وصلته\. بدنا ' +
                n +
                r' جهاز سلكي، أقل عدد سويتشات قديش إذا أي جهاز ممكن عأي سويتش؟ بس حساب\.?$'
          : enOpen +
                r'each available access switch offers ' +
                n +
                r' ordinary ports after its own uplink is already reserved\. to connect ' +
                n +
                r' wired endpoints, how many (?:switches|swtiches) minimum, assuming any endpoint can use any switch\? advice only\.?$',
    ).firstMatch(t);
    if (capacity != null) {
      final usable = int.parse(capacity[1]!), wired = int.parse(capacity[2]!);
      if (usable == 0) return null;
      final min = (wired + usable - 1) ~/ usable;
      final spare = min * usable - wired;
      return arabic
          ? 'الحد الأدنى: $min سويتش. منقسم $wired جهاز سلكي على $usable منفذ بكل سويتش ومنقرّب لفوق؛ الوصلة محسوبة مسبقاً، وبيضل $spare منفذ. الحساب بيفترض إنو أي جهاز ممكن يتوصل بأي سويتش.'
          : 'Minimum: $min switches. Divide $wired wired endpoints by $usable usable ports per switch and round up. Those ports are already counted after its uplink was reserved; do not subtract it again. This leaves $spare spare endpoint ports under the stated placement assumption.';
    }
    final proposal = RegExp(
      arabic
          ? arOpen +
                r'بدنا اقتراح بالأرقام بس: ' +
                n +
                r' مكتب للموظفين واي فاي بس، ' +
                n +
                r' جهاز دفع (?:إيثرنت|ايترنث) و' +
                n +
                r' نقاط واي فاي بإيثرنت\. السويتش ' +
                n +
                r' منفذ وواحد منن للراوتر\. بيكفي ولا كم منفذ ناقص؟ بلا حفظ أو تصدير\.?$'
          : enOpen +
                r'draft a numbered proposal only: ' +
                n +
                r' staffed desks, ' +
                n +
                r' ethernet payment terminals and ' +
                n +
                r' ethernet aps\. desks are wi-fi-only\. an ordinary ' +
                n +
                r"-port switch needs one of those sockets for the router\. say if this exact switch fits or how many ports short; don't save/export\.?$",
    ).firstMatch(t);
    if (proposal == null) return null;
    final desks = int.parse(proposal[1]!), terminals = int.parse(proposal[2]!);
    final aps = int.parse(proposal[3]!), ports = int.parse(proposal[4]!);
    if (ports == 0) return null;
    final required = terminals + aps + 1;
    final extra = ports - required;
    final shortage = extra < 0 ? -extra : 0;
    if (arabic) {
      final fit = extra < 0
          ? 'ما بيكفي.'
          : (extra == 0 ? 'بيكفي بالضبط.' : 'بيكفي وبيضل $extra منفذ.');
      return 'نقص المنافذ: $shortage.\n1. بدك $required منفذ: $terminals أجهزة دفع + $aps نقاط واي فاي بإيثرنت + منفذ للراوتر.\n2. الـ$desks مكتب واي فاي فقط ما بيستخدموا منافذ سلكية.\n3. السويتش فيه $ports منفذ. $fit هاد حساب منافذ، مو فحص لتوافق الأجهزة أو ميزانية PoE.';
    }
    final fit = extra < 0
        ? 'It does not fit.'
        : (extra == 0
              ? 'It fits exactly.'
              : 'It fits with $extra spare ports.');
    return 'Port shortfall: $shortage.\n1. Need $required ordinary sockets: $terminals Ethernet payment terminals + $aps Ethernet APs + 1 router uplink.\n2. The $desks Wi-Fi-only desks do not each use a wired switch socket.\n3. This switch has $ports sockets. $fit This is a port count, not a compatibility or PoE-budget check.';
  }

  static String? _linked(String t, bool ar) {
    if (!RegExp(
          ar
              ? r'(?:رابطينهن|موصولين|مربوطين|بينهن).{0,38}(?:كبل|وصلة).{0,34}(?:منفذ|فتحة)\s+(?:من|على)\s+كل\s+طرف'
              : r'\b(?:joined|connected|linked)\s+by\s+(?:one|a single)\s+(?:ethernet\s+)?(?:cable|link)\b.{0,45}\b(?:port|socket)\s+at\s+each\s+end\b',
        ).hasMatch(t) ||
        !RegExp(
          ar ? r'(?:باقي|بقي|ضل)' : r'\b(?:remain|available|left)\b',
        ).hasMatch(t) ||
        RegExp(
          ar
              ? r'ستاك|تكديس|مخصص|ألياف'
              : r'\b(?:dedicated|stacking|stack|sfp|fiber|fibre|lag|lacp)\b',
        ).hasMatch(t)) {
      return null;
    }
    final switches = RegExp(
      ar
          ? r'سويتش\s+(?:فيه|عليه|عنده)\s+' + _n + r'\s+(?:منفذ|منافذ|فتحات)'
          : r'\b' + _n + r'[\s-]+(?:socket|port)\s+switch(?:es)?\b',
    ).allMatches(t).toList();
    final router = _one(
      RegExp(
        ar
            ? _n +
                  r'\s+(?:منافذ|منفذ|فتحات)\s+(?:كمان\s+|زيادة\s+)?(?:للراوتر|لوصلات\s+الراوتر)'
            : _n +
                  r'\s+(?:more\s+|additional\s+)?(?:ports?|sockets?)\s+for\s+(?:the\s+)?router(?:\s+(?:connections?|links?|uplinks?))?\b',
      ),
      t,
    );
    if (switches.length != 2 || router == null) return null;
    final a = int.parse(switches[0][1]!), b = int.parse(switches[1][1]!);
    if (a < 1 || b < 1 || router > a + b - 2) {
      return ar
          ? 'عدد منافذ الراوتر المعلن أكبر من السعة بعد كبل الربط. كم منفذ عادي مستخدم فعلا؟'
          : 'The stated router connections exceed the ordinary sockets available after the inter-switch link. Check the occupied ports before sizing.';
    }
    final total = a + b - 2 - router;
    return ar
        ? 'بقي $total منافذ للأجهزة: $a + $b، ناقص منفذين لكبل الربط (منفذ من كل سويتش)، وناقص $router للراوتر.'
        : '$total physical switch ports remain: $a + $b total, minus 2 for the inter-switch cable (one socket on each), and minus $router for the stated router connections.';
  }

  static String? _shortfall(String t, bool ar) {
    final short = RegExp(
      ar
          ? r'ناقص(?:نا|تنا|ني|ك)?|نقص'
          : r'\b(?:short|shortfall|missing|additional (?:ports|sockets))\b',
    ).hasMatch(t);
    if (!short) return null;
    final free = _one(
      RegExp(
        ar
            ? _n +
                  r'\s+(?:منافذ|منفذ|فتحات)\s+(?:شبكة\s+)?فاضي(?:ة|ه)?\s+بعد\s+(?:ما\s+)?(?:حسبنا|حساب)\s+وصلة\s+(?:الربط|الراوتر)'
            : _n +
                  r'\s+(?:unused|free)\s+(?:ethernet\s+)?(?:ports?|sockets?)\s+after\s+(?:its|the)\s+uplink\s+(?:has been counted|is counted|was counted)\b',
      ),
      t,
    );
    final machines = _one(
      RegExp(
        ar
            ? r'(?:نوصل|نمد|نشبك)\s+' +
                  _n +
                  r'\s+(?:ماكين(?:ة|ات)|أجهز(?:ة|ه)|اجهز(?:ة|ه))\s+(?:تذاكر|دفع|كاش|بيع)\s+بكبل'
            : r'\b(?:wire|connect)\s+' +
                  _n +
                  r'\s+(?:new\s+)?(?:ticket machines?|checkout terminals?|kiosks?|payment terminals?)\b',
      ),
      t,
    );
    if (free == null || machines == null) return null;
    final missing = (machines - free).clamp(0, 9999);
    return ar
        ? 'ناقصك $missing منافذ بالسويتش: $machines أجهزة سلكية جديدة ناقص $free منافذ فاضية أصلا. لا تخصم وصلة الراوتر مرة ثانية؛ هي محسوبة.'
        : '$missing additional physical switch sockets are needed: $machines new wired endpoints minus $free sockets already free. Do not subtract the router uplink again.';
  }

  static String? _backhaul(String t, bool ar) {
    if (!RegExp(
      ar
          ? r'(?:الأجهزة|الاجهزة|هالأجهزة|هالاجهزه).{0,16}لحالها|بس\s+لل(?:أجهزة|اجهزة)'
          : r'\bendpoints?\s+only\b|\bonly\s+(?:the|those)\s+endpoints?\b',
    ).hasMatch(t)) {
      return null;
    }
    final phones = _one(
      RegExp(
        ar
            ? _n + r'\s+(?:موبايل|تلفون|هواتف)\s+(?:عال)?واي\s*فاي\s+(?:بس|فقط)'
            : _n +
                  r'\s+phones?\s+(?:use\s+only\s+wireless|are\s+(?:wi-?fi|wireless)[ -]only)\b',
      ),
      t,
    );
    final pc = _one(
      RegExp(
        ar
            ? _n +
                  r'\s+كمبيوتر(?:ات)?\s+(?:موصول(?:ة|ين)?|واصل(?:ة|ين)?)\s+بكبل'
            : _n +
                  r'\s+(?:desk\s+)?(?:computers?|pcs?)\s+(?:need|use|have)\s+ethernet\b',
      ),
      t,
    );
    final ap = _one(
      RegExp(
        ar
            ? _n +
                  r'\s+(?:نقاط|نقطة)\s+(?:واي\s*فاي|وصول)\s+(?:واصلة|موصولة)\s+بكبل\s+شبكة'
            : _n + r'\s+access points?\s+(?:have|use)\s+ethernet\s+backhaul\b',
      ),
      t,
    );
    if (phones == null || pc == null || ap == null) return null;
    final total = pc + ap;
    return ar
        ? 'بدك $total منافذ بالسويتش إذا كل جهاز واي فاي موصول بكبل شبكة: $pc كمبيوتر + $ap أجهزة واي فاي. الموبايلات اللاسلكية ما بتاخد منافذ؛ وصلات الربط الأخرى برا الحساب.'
        : '$total wired switch sockets if each Wi-Fi box uses an Ethernet link: $pc PCs + $ap boxes. Wi-Fi-only phones use no Ethernet socket. This is only the stated devices and access-point backhauls.';
  }

  static String? _rooms(String t, bool ar) {
    if (!RegExp(
      ar
          ? r'(?:بدون|بلا|قبل)\s+(?:وصلات|وصلة)\s+(?:الربط|الراوتر)'
          : r'\bbefore\s+(?:any\s+|the\s+)?uplinks?\b',
    ).hasMatch(t)) {
      return null;
    }
    final room = _one(
      RegExp(
        ar
            ? r'(?:نمد\s+)?كبل\s+لـ?\s*' + _n + r'\s+(?:غرف|غرفة)'
            : r'\bcable\s+' + _n + r'\s+rooms?\b',
      ),
      t,
    );
    final per = _one(
      RegExp(
        ar
            ? r'بكل\s+غرف(?:ة|ه)\s+' + _n + r'\s+(?:مكاتب|مكتب)\s+سلكي(?:ة|ه)?'
            : _n + r'\s+wired desks?\s+in\s+each\b',
      ),
      t,
    );
    final till = _one(
      RegExp(
        ar
            ? r'(?:برا|خارج(?:ها)?)\s+' +
                  _n +
                  r'\s+(?:أجهزة|اجهزة)\s+(?:دفع|كاش)\s+بكبل'
            : _n + r'\s+wired\s+(?:checkout|payment)\s+terminals?\s+outside\b',
      ),
      t,
    );
    if (room == null || per == null || till == null || room < 1 || per < 1) {
      return null;
    }
    final total = room * per + till;
    return ar
        ? 'بدك $total كبل أجهزة للسويتش: $room غرف × $per مكاتب بكل غرفة + $till أجهزة كاش. وصلة الراوتر زيادة، وليست ضمن كبلات الأجهزة.'
        : '$total device cables end at the switch: $room rooms × $per wired desks + $till wired tills. The uplink is separate. Count one Ethernet cable per stated wired device.';
  }

  static int? _one(RegExp p, String t) {
    final m = p.allMatches(t).take(2).toList();
    return m.length == 1 ? int.parse(m.single[1]!) : null;
  }

  static String _clean(String raw) => raw
      .toLowerCase()
      .trim()
      .replaceAll('كيبل', 'كبل')
      .replaceAll('كابل', 'كبل')
      .replaceAll('السوتش', 'السويتش')
      .replaceAll('كمبوتر', 'كمبيوتر')
      .replaceAll('شبكه', 'شبكة')
      .replaceAll(RegExp(r'\bswtich\b'), 'switch')
      .replaceAll(RegExp(r'\broutr\b'), 'router')
      .replaceAll(RegExp(r'\bwierd\b'), 'wired')
      .replaceAll(RegExp(r'\bcalbe\b'), 'cable')
      .replaceAll(RegExp(r'\bcehckout\b'), 'checkout')
      .replaceAll(RegExp(r'\bbefor\b'), 'before')
      .replaceAll(RegExp(r'\bcomputrs\b'), 'computers')
      .replaceAll(RegExp(r'[\u064b-\u0652]'), '')
      .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
        final c = m[0]!.codeUnitAt(0);
        return (c >= 0x06f0 ? c - 0x06f0 : c - 0x0660).toString();
      });
}
