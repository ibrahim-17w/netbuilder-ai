import 'network_tools.dart';

/// Conservative calculations from explicit measurements, never edits a plan.
abstract final class ExplicitNetworkObservations {
  static final _action = RegExp(
    r'\b(?:build|configure|deploy|export|delete|rename|remove|install)\b|'
    r'أنشئ|انشئ|اضبط|احذف|صدّر',
  );
  static final _question = RegExp(
    r'[?؟]|\b(?:compute|calculate|determine|list|tell me)\b|'
    r'احسب|اذكر|أريد|اريد|ما (?:عنوان|حجم|مدى|معدل|هي)|كم',
  );
  static const _ms = r'(?:ms\b|milliseconds?\b|مللي\s*ثاني[ةه]|ملي\s*ثاني[ةه])';
  static const _seconds =
      r'(?:per\s+second\b|/\s*(?:s\b|sec\b)|في\s+الثاني[ةه])';
  static const _number = r'(\d{1,8}(?:\.\d{1,4})?)';
  static const _whole = r'(?<![\d.\/-])(\d{1,8})(?!\d|[./]\d)';
  static final _dotted = RegExp(
    r'(?<![\d.])((?:\d{1,3}\.){3}\d{1,3})(?![\d.]\d)',
  );
  static final _prefix = RegExp(r'/\s*(\d{1,2})\b');
  static final _range = RegExp(
    r'\brange\b|(?:slowest|largest|max(?:imum)?)\b.{0,30}(?:fastest|smallest|min(?:imum)?)\b|'
    r'المدى|الفرق بين',
  );
  static final _rtt = RegExp(
    r'\brtt\b|round[- ]trip|الذهاب والإياب|أزمنة\s+ping|زمن\s+ping',
  );
  static final _readings = RegExp(
    r'(?<![\d./-])\d{1,7}(?:\.\d{1,4})?'
    r'(?:\s*[,،]\s*\d{1,7}(?:\.\d{1,4})?){1,29}(?![\d./]\d)',
  );
  static final _counts = [
    RegExp(
      _whole +
          r'\s+(?:requests?|probes?|pings?|packets?)\b.{0,24}\b(?:received|got|returned|answered)\s+' +
          _whole,
    ),
    RegExp(
      _whole +
          r'\s+(?:repl(?:y|ies|ys)|responses?)\s+(?:from|out of|of)\s+' +
          _whole +
          r'\s+(?:probes?|requests?|pings?|packets?)\b',
    ),
    RegExp(
      r'(?:أرسل|ارسل|أرسلت|ارسلت).{0,22}' +
          _whole +
          r'.{0,38}(?:ووصل|واستقبل|واستلم)\s+' +
          _whole,
    ),
    RegExp(
      r'(?:وصل|استقبل|استلم)\s+' +
          _whole +
          r'\s+رد[ااً]?\s+من\s+(?:أصل|اصل)\s+' +
          _whole,
    ),
  ];
  static final _loss = RegExp(r'\b(?:lost|loss)\b|الفقد|الفقت|المفقود');
  static final _percent = RegExp(r'%|percent|نسب[ةه]|المئوي|بالمئ[ةه]');
  static final _frameRate = RegExp(
    _whole +
        r'\s+(?:frames?|إطارات|اطارات|إطار[ااً]?|اطار[ااً]?)\s*' +
        _seconds,
  );
  static final _bytes = RegExp(_whole + r'\s+(?:bytes?\b|بايت(?:ات)?)');
  static final _byteRate = RegExp(
    r'\b(?:bytes?\s+per\s+second|bytes?\s*/\s*s)\b|بايت(?:ات)?.{0,24}في\s+الثاني[ةه]',
  );
  static final _overhead = RegExp(
    r'\boverhea?d\b|إضافي|اضافي|الزيادة|زياد[ةه]',
  );
  static final _frameUnit = RegExp(
    r'\b(?:(?:per|each)\s+frame|each\s+(?:carries|contains|adds))|(?:كل|لكل)\s+(?:إطار|اطار)',
  );
  static String _display(double n) =>
      n.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');

  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 560) return null;
    final t = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F]'), '')
        .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
          final c = m[0]!.codeUnitAt(0);
          return (c - (c >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
        });
    if (_action.hasMatch(t) || !_question.hasMatch(t)) return null;

    if (RegExp(r'\b(?:broadcast|brodcast)\b|البث').hasMatch(t) &&
        RegExp(r'\b(?:network|netwrok|subnet)\b|الشبك[ةه]').hasMatch(t)) {
      final addresses = _dotted.allMatches(t).toList();
      final prefixes = _prefix.allMatches(t).toList();
      if (addresses.length == 1 &&
          prefixes.length == 1 &&
          prefixes.single.start >= addresses.single.end) {
        final info = NetworkTools.subnet(
          '${addresses.single[1]!}/${prefixes.single[1]!}',
        );
        if (info != null) {
          if (info.prefix >= 31) {
            return arabic
                ? 'بادئة /${info.prefix}: بداية الكتلة ${info.network}؛ لا يوجد عنوان بث مخصص.'
                : '/${info.prefix}: the block begins at ${info.network}; there is no reserved directed broadcast address.';
          }
          return arabic
              ? 'عنوان الشبكة: ${info.network}. عنوان البث: ${info.broadcast}.'
              : 'Network address: ${info.network}. Broadcast address: ${info.broadcast}.';
        }
      }
    }

    if (_rtt.hasMatch(t) && _range.hasMatch(t) && RegExp(_ms).hasMatch(t)) {
      final lists = _readings.allMatches(t).toList();
      if (lists.length == 1) {
        final values =
            RegExp(_number)
                .allMatches(lists.single[0]!)
                .map((m) => double.parse(m[1]!))
                .toList()
              ..sort();
        final low = _display(values.first), high = _display(values.last);
        final range = _display(values.last - values.first);
        return arabic
            ? 'المدى: $range مللي ثانية (الأكبر $high ناقص الأصغر $low).'
            : 'RTT range: $range ms ($high ms minus $low ms).';
      }
    }

    if (_loss.hasMatch(t) && _percent.hasMatch(t)) {
      for (var i = 0; i < _counts.length; i++) {
        final match = _counts[i].firstMatch(t);
        if (match == null) continue;
        final sent = int.parse(match[i.isEven ? 1 : 2]!);
        final received = int.parse(match[i.isEven ? 2 : 1]!);
        if (sent <= 0 || received > sent) {
          return arabic
              ? 'لا يمكن حساب نسبة الفقد من هذه العدادات: يلزم عدد إرسال موجب وعدد ردود لا يتجاوزه.'
              : 'Cannot calculate packet loss from those counts: sent must be positive and received cannot exceed sent.';
        }
        final lost = sent - received;
        final result = _display(lost * 100 / sent);
        return arabic
            ? 'نسبة فقد الحزم: $result% ($lost من أصل $sent).'
            : 'Packet loss: $result% ($lost of $sent probes).';
      }
    }

    if (_byteRate.hasMatch(t) &&
        _overhead.hasMatch(t) &&
        _frameUnit.hasMatch(t)) {
      final frameRates = _frameRate.allMatches(t).toList();
      final sizes = _bytes.allMatches(t).toList();
      if (frameRates.length == 1 && sizes.length == 1) {
        final rate = int.parse(frameRates.single[1]!);
        final perFrame = int.parse(sizes.single[1]!);
        final total = rate * perFrame;
        return arabic
            ? 'معدل الزيادة: $total بايت في الثانية ($rate إطارا × $perFrame بايت لكل إطار).'
            : 'Counted overhead: $total bytes per second ($rate frames/s × $perFrame bytes/frame).';
      }
    }
    return null;
  }
}
