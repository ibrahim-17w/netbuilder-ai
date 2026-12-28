import '../models/chat_message.dart';

/// Physical endpoint count, never a build or a switch purchase recommendation.
abstract final class SharedDeskPorts {
  static const _number =
      r'(\d{1,4}|zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|both|صفر|واحد(?:ة)?|اثنين|اتنين|ثنين|ثلاث(?:ة)?|تلات(?:ة)?|أربع(?:ة)?|اربع(?:ة)?|خمس(?:ة)?|ست(?:ة)?|سبع(?:ة)?|ثمان(?:ية)?|تماني(?:ة)?|تسع(?:ة)?|عشر(?:ة)?)';
  static const _enDesk =
      r'(?:hot[\s-]*|fixed\s+|shared\s+|wired\s+|physical\s+)*desks?';
  static const _arDesk = r'(?:مكتب|مكاتب)';
  static final _act = RegExp(
    r'\b(?:build|configure|deploy|export|install|delete|replace|unplug|assign|purchase|order|generate)\b|'
    r'ابني|أنشئ|اعمل\s+(?:شبكة|مخطط)|عدل الشبكة|اضبط|صدّر|احذف|استبدل|افصل|اشتري',
  );

  static String? answer(
    String raw, {
    required bool arabic,
    required Iterable<ChatMessage> history,
    DateTime? now,
  }) {
    final t = _clean(raw);
    if (t.length > 560 ||
        _act.hasMatch(t) ||
        RegExp(
          arabic
              ? r'فرع\s+(?:تاني|ثاني)|موقع\s+(?:تاني|ثاني)|مكتب\s+مختلف'
              : r'\b(?:other|another|different|new)\s+(?:site|office|depot|location|branch)\b',
        ).hasMatch(t)) {
      return null;
    }
    final requestedCount = RegExp(
      arabic
          ? r'(?:كم|قديش|مين بياخد|احسب|مجموع).{0,44}(?:منافذ|منفذ|فتحات)'
          : r'\b(?:how many|hwo many|total|count|number of|classify)\b.{0,60}\b(?:sockets?|ports?)\b',
    ).hasMatch(t);
    if (!requestedCount) return null;
    final fixed = _fixedComputers(t, arabic);
    if (fixed != null) return fixed;
    final direct = _shared(t, arabic);
    final past = history.toList(growable: false);
    final end =
        past.lastOrNull?.isUser == true && past.last.text.trim() == raw.trim()
        ? past.length - 1
        : past.length;
    final last = past.take(end).where((m) => m.isUser).lastOrNull;
    final mayRefer = RegExp(
      arabic
          ? r'(?:تأكدت|معلومات.{0,10}فوق|المكاتب.{0,12}فوق|هالمكاتب|المعلومات السابقة)'
          : r'\b(?:those|the same|these)\s+desks?\b|\b(?:i checked|using that information|use that information|from above)\b',
    ).hasMatch(t);
    if (!direct) {
      if (!mayRefer || last == null) return null;
      final when = DateTime.tryParse(last.createdAt);
      final age = when == null
          ? null
          : (now ?? DateTime.now()).difference(when);
      if (age != null &&
          (age.isNegative || age > const Duration(minutes: 30))) {
        return null;
      }
      if (!_shared(
        _clean(last.text),
        RegExp(r'[\u0600-\u06ff]').hasMatch(last.text),
      )) {
        return null;
      }
    }

    final wirePerDesk = RegExp(
      arabic
          ? r'(?:كل\s+(?:واحد|مكتب)|لكل\s+مكتب).{0,28}(?:كبل\s+(?:شبكة|ايثرنت)|ايثرنت).{0,10}واحد|(?:كبل\s+شبكة\s+واحد|ايثرنت\s+واحد).{0,12}لكل\s+مكتب'
          : r'\b(?:one|a single|1)\s+(?:ethernet|network)\s+(?:lead|cable|connection|jack)\s+(?:per|for each)\s+desk\b|\beach\s+(?:have|has|uses?)\s+(?:one|a single|1)\s+(?:ethernet|network)\s+(?:lead|cable|connection|jack)\b',
    ).hasMatch(t);
    final deskBound = RegExp(
      _number +
          (arabic
              ? r'\s+' + _arDesk
              : r'\s+(?:of\s+(?:these|those|the)\s+)?' + _enDesk + r'\b'),
    );
    final desks = _one(deskBound, t);
    if (desks == null ||
        !wirePerDesk ||
        RegExp(
          arabic
              ? r'(?:تقريبا|حوالي|أو|او)\s+\d|(?:صفين|غرفتين|مكاتب مختلفة)'
              : r'\b(?:about|roughly|maybe|between|up to)\b.{0,16}\b(?:desks?|workstations?)\b|(?:\d|\b(?:one|two|three|four|five|six|seven|eight|nine|ten)\b)\s+(?:or|to)\s+(?:\d|one|two|three|four|five|six|seven|eight|nine|ten)',
        ).hasMatch(t)) {
      return arabic
          ? 'ما منحسب الموظفين أو الورديات كمنافذ. كم مكتب سلكي فعلي رح يضل موصول بنفس الوقت، وكم جهاز مشترك موصول بالشبكة بكبل Ethernet؟'
          : 'How many physical wired desks will be connected at the same time, and how many shared devices plug into Ethernet? Staff on different shifts do not each need a switch port.';
    }
    final deskCount = _count(desks[1]!, arabic);
    if (deskCount == null || deskCount < 0) return null;
    final atoms = t.split(RegExp(r'[.!?؟،,;؛]|\s+and\s+|\s+but\s+|\s+وفي\s+'));
    var network = 0, usb = 0, groups = 0;
    var inferredWired = false;
    for (final part in atoms) {
      if (!RegExp(arabic ? r'طابع' : r'\bprinters?\b').hasMatch(part)) continue;
      final mention = _one(
        RegExp(
          arabic
              ? _number + r'\s+طابع(?:ة|ات)|طابعت(?:ين|ان)(?=$|[\s،,.!?؟])'
              : _number +
                    r'\s+(?:(?:usb(?:-only)?|wired|wierd|ethernet|network|label|shared|networked)\s+){0,4}printers?\b',
        ),
        part,
      );
      if (mention == null) {
        continue; // "desk/printer sockets" is a question label, not another device.
      }
      final n = mention[1] == null ? 2 : _count(mention[1]!, arabic);
      if (n == null || n < 0) continue;
      groups++;
      final onlyUsb = RegExp(
        arabic ? r'\busb\b|يو\s*اس\s*بي|عبر وصلة يو' : r'\busb\b',
      ).hasMatch(part);
      final explicitNetwork = RegExp(
        arabic
            ? r'(?:كبل\s+شبكة|عال(?:شبكة|سويتش)|بال(?:شبكة|سويتش)|ايثرنت)'
            : r'\bethernet\b|\bwired network\b|\bnetworked\b|\binto the switch\b',
      ).hasMatch(part);
      final wired = RegExp(
        arabic ? r'(?:موصول(?:ين|ة)?\s+)?بكبل' : r'\b(?:wired|wierd)\b',
      ).hasMatch(part);
      if (onlyUsb && !explicitNetwork) {
        usb += n;
      } else if (onlyUsb &&
          !explicitNetwork &&
          RegExp(
            arabic
                ? r'بس|فقط|مو عالشبكة'
                : r'usb.only|only\s+(?:by\s+)?usb|not\s+(?:on\s+)?ethernet',
          ).hasMatch(part)) {
        usb += n;
      } else if (!onlyUsb && (explicitNetwork || wired)) {
        network += n;
        inferredWired = inferredWired || !explicitNetwork;
      } else {
        return _clarifyPrinter(arabic);
      }
    }
    if (groups == 0 ||
        groups > 2 ||
        RegExp(
          arabic
              ? r'كامير|نقط(?:ة|ات) وصول|سيرفر|خادم'
              : r'\b(?:cameras?|servers?|access points?|bridges?)\b',
        ).hasMatch(t)) {
      return _clarifyPrinter(arabic);
    }
    final hasPhones = RegExp(
      arabic ? r'تلفون|هاتف|هواتف|موبايل' : r'\bphones?\b',
    ).hasMatch(t);
    final phonesWirelessOnly = RegExp(
      arabic
          ? r'(?:تلفون|هاتف|هواتف|موبايل).{0,30}(?:واي\s*فاي|لاسلكي).{0,9}(?:بس|فقط)'
          : r'\bphones?\b.{0,28}\b(?:wi[\s-]?fi|wireless)[\s-]+only\b|\b(?:wi[\s-]?fi|wireless)[\s-]+only\b.{0,15}\bphones?\b',
    ).hasMatch(t);
    if (hasPhones && !phonesWirelessOnly) {
      return arabic
          ? 'هل التلفونات واي فاي فقط أم موصولة بكبل شبكة؟ لازم نعرف قبل ما نحسب العدد النهائي للمنافذ.'
          : 'Are those phones Wi-Fi only or connected by Ethernet? Their connection type changes the final socket count.';
    }
    final total = deskCount + network;
    final condition = inferredWired
        ? (arabic
              ? ' إذا المقصود بكبل USB فقط، ما بتنحسب الطابعة.'
              : ' This assumes “wired” means Ethernet; a USB-only printer uses no switch socket.')
        : '';
    final usbNote = usb > 0
        ? (arabic
              ? ' طابعات USB: $usb بلا منفذ سويتش.'
              : ' The $usb USB-only printers do not use switch sockets.')
        : '';
    return arabic
        ? 'بدك $total منفذ للأجهزة: $deskCount مكتب سلكي + $network طابعة على الشبكة. ما منحسب عدد الموظفين أو تلفونات الواي فاي، ووصلة الراوتر برا هالمجموع.$usbNote$condition'
        : '$total device sockets: $deskCount physical wired desks + $network Ethernet printers. Staff sharing desks, Wi-Fi-only phones and the router uplink are not part of that count.$usbNote$condition';
  }

  static String? _fixedComputers(String t, bool ar) {
    final shared = RegExp(
      ar
          ? r'(?:بيتشارك|يتشارك|بيستخدموا|يستخدموا).{0,16}نفس'
          : r'\b(?:share|sharing|use)\s+(?:the\s+)?same\b',
    ).hasMatch(t);
    final shifts = RegExp(ar ? r'ورديات|مناوبات' : r'\bshifts?\b').hasMatch(t);
    final excludesUplinks = RegExp(
      ar
          ? r'(?:بلا|بدون|قبل|غير)\s+(?:وصلات|وصلة)\s+(?:الربط|الراوتر)'
          : r'\b(?:excluding|before|not counting)\s+(?:the\s+)?(?:router\s+)?(?:uplinks?|links?)\b',
    ).hasMatch(t);
    if (!shared ||
        !shifts ||
        !excludesUplinks ||
        RegExp(
          ar
              ? r'كامير|نقطة وصول|سيرفر|خادم|كاش|تلفون|موبايل|أو\s+\d'
              : r'\b(?:cameras?|servers?|access points?|bridges?|tills?|phones?|or|maybe|around|roughly)\b',
        ).hasMatch(t)) {
      return null;
    }
    final pc = _one(
      RegExp(
        ar
            ? r'نفس\s+' +
                  _number +
                  r'\s+كمب(?:ي)?وتر(?:ات)?\s+(?:بكبل|موصول(?:ة|ين)?\s+بكبل|سلكي(?:ة)?)'
            : r'\bsame\s+' +
                  _number +
                  r'\s+ethernet\s+(?:pcs?|computers?|workstations?)\b',
      ),
      t,
    );
    if (pc == null) return null;
    final tail = t.substring(pc.end);
    final print = _one(
      RegExp(
        ar
            ? r'نفس\s+' +
                  _number +
                  r'\s+طابع(?:ة|ات)(?:\s+(?:سلكي(?:ة)?|(?:موصول(?:ة|ين)?\s+)?بكبل|usb|ايثرنت))?'
            : r'\bsame\s+' +
                  _number +
                  r'\s+(?:(?:cabled|wired|ethernet|network|usb(?:-only)?|shared)\s+){0,3}printers?\b',
      ),
      tail,
    );
    if (print == null ||
        RegExp(r'(?<![a-z0-9])\d+(?![a-z0-9])').allMatches(t).length > 3 ||
        RegExp(ar ? r'طابع' : r'\bprinters?\b').allMatches(tail).length != 1) {
      return _clarifyPrinter(ar);
    }
    final computers = _count(pc[1]!, ar);
    final printers = _count(print[1]!, ar);
    if (computers == null || printers == null || computers < 1) return null;
    final printerText = print[0]!;
    final usb = RegExp(r'\busb\b').hasMatch(tail);
    final network = RegExp(
      ar ? r'ايثرنت|شبكة' : r'\b(?:ethernet|network)\b',
    ).hasMatch(printerText);
    final cable = RegExp(
      ar ? r'سلكي|بكبل' : r'\b(?:wired|cabled)\b',
    ).hasMatch(printerText);
    if (usb && network || (!usb && !network && !cable)) {
      return _clarifyPrinter(ar);
    }
    final wiredPrinters = usb ? 0 : printers;
    final total = computers + wiredPrinters;
    final conditional = cable && !network && !usb
        ? (ar
              ? ' هذا إذا الكبل للشبكة، مو USB.'
              : ' This assumes the printer cables are Ethernet, not USB.')
        : '';
    return ar
        ? 'بدك $total منافذ للأجهزة السلكية: $computers كمبيوتر + $wiredPrinters طابعات. الموظفون بيتشاركوا نفس الأجهزة، ووصلات الربط مو محسوبة. طابعات USB ما إلها منفذ سويتش.$conditional'
        : 'The shared devices need $total wired switch ports: $computers computers + $wiredPrinters printers. Staff share those same devices, and link ports are not included. USB-only printers do not take a switch port.$conditional';
  }

  static String _clarifyPrinter(bool ar) => ar
      ? 'أي طابعات أو أجهزة مشتركة موصولة بالسويتش بكبل شبكة، وأي منها USB فقط؟ ما بدي احسب منفذ لمجرد وجود كبل.'
      : 'Which shared devices actually plug into the switch over Ethernet, and which printers use USB only? I won’t count a switch socket just because a device has a cable.';

  static bool _shared(String t, bool ar) {
    return RegExp(ar ? r'مكاتب|مكتب' : r'\bdesks?\b').hasMatch(t) &&
        RegExp(
          ar
              ? r'ورديات|بيتناوب|بيتشارك|مشترك'
              : r'\b(?:shifts?|rotates?|hot[\s-]*desks?|share[ds]?)\b',
        ).hasMatch(t) &&
        RegExp(
          ar
              ? r'سلكي|كبل\s+شبكة|ايثرنت'
              : r'\b(?:wired|wierd|ethernet|network cable)\b',
        ).hasMatch(t);
  }

  static String _clean(String raw) => raw
      .trim()
      .toLowerCase()
      .replaceAll('’', "'")
      .replaceAll('كيبل', 'كبل')
      .replaceAll('كابل', 'كبل')
      .replaceAll('شبكه', 'شبكة')
      .replaceAll('مكاتتب', 'مكاتب')
      .replaceAll(RegExp(r'\blable\b'), 'label')
      .replaceAll(RegExp(r'\bcehcked\b'), 'checked')
      .replaceAll(RegExp(r'\bcomputrs?\b'), 'computers')
      .replaceAll(RegExp(r'\bpritners?\b'), 'printers')
      .replaceAll('الأجهزه', 'الأجهزة')
      .replaceAll('الاجهزة', 'الأجهزة')
      .replaceAll(RegExp(r'\bsokets?\b'), 'sockets')
      .replaceAll('إيثرنت', 'ايثرنت')
      .replaceAll(RegExp(r'[\u064b-\u0652]'), '')
      .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
        final c = m[0]!.codeUnitAt(0);
        return (c >= 0x06f0 ? c - 0x06f0 : c - 0x0660).toString();
      });
  static RegExpMatch? _one(RegExp re, String t) {
    final m = re.allMatches(t).take(2).toList();
    return m.length == 1 ? m.single : null;
  }

  static int? _count(String value, bool ar) {
    final n = int.tryParse(value);
    if (n != null) return n;
    if (!ar) {
      if (value == 'both') return 2;
      final n = const [
        'zero',
        'one',
        'two',
        'three',
        'four',
        'five',
        'six',
        'seven',
        'eight',
        'nine',
        'ten',
        'eleven',
        'twelve',
      ].indexOf(value);
      return n < 0 ? null : n;
    }
    final map = [
      r'صفر',
      r'واحد',
      r'اثنين|اتنين|ثنين',
      r'ثلاث|تلات',
      r'أربع|اربع',
      r'خمس',
      r'ست',
      r'سبع',
      r'ثمان|تماني',
      r'تسع',
      r'عشر',
    ];
    for (var i = 0; i < map.length; i++) {
      if (RegExp(map[i]).hasMatch(value)) return i;
    }
    return null;
  }
}
