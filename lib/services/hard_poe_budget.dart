/// Separates measured PoE draw from data-port use.
class HardPoeBudget {
  static String? answer(String raw, {required bool arabic}) {
    const digits = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (m) => (digits.indexOf(m[0]!) % 10).toString(),
    );
    if (!(arabic
        ? t.contains('منفذ بيانات بس') &&
              t.contains('ناقص') &&
              t.contains('الاستهلاك الكامل')
        : t.contains('wall-powered') &&
              t.contains('data port only') &&
              t.contains('simultaneous full draw'))) {
      return null;
    }
    final budget =
        (arabic
                ? RegExp(r'ميزانية poe تبع (?:السويتش|السوتش) (\d+) واط')
                : RegExp(
                    r'(?:switch|swtich) (?:budget|budegt) is (\d+) w across all poe ports',
                  ))
            .firstMatch(t);
    final cameras =
        (arabic
                ? RegExp(
                    r'(\d+) كاميرا.{0,18} كل وحد[ةه] (\d+) واط|(\d+) كاميرا كل وحد[ةه] (\d+) واط',
                  )
                : RegExp(r'(\d+) (?:cameras|camras) at (\d+) w'))
            .firstMatch(t);
    final aps =
        (arabic
                ? RegExp(r'نقطتين واي\s*فاي كل وحد[ةه] (\d+)')
                : RegExp(r'two aps at (\d+) w each'))
            .firstMatch(t);
    if (budget == null || cameras == null || aps == null) return null;
    final cap = int.tryParse(budget[1]!);
    final count = int.tryParse((cameras[1] ?? cameras[3])!);
    final cameraW = int.tryParse((cameras[2] ?? cameras[4])!);
    final apW = int.tryParse(aps[1]!);
    if ([
      cap,
      count,
      cameraW,
      apW,
    ].any((n) => n == null || n < 1 || n > 10000)) {
      return null;
    }
    final total = count! * cameraW! + 2 * apW!;
    final short = total > cap! ? total - cap : 0;
    return arabic
        ? 'استهلاك PoE الكامل: $count × $cameraW + 2 × $apW = $total واط. الميزانية $cap واط، النقص $short واط. الجهاز اللي بيتغذّى من الحيط إله منفذ بيانات بس، وما بينحسب ضمن الواط. عدد المنافذ المتاحة وتوافق كل منفذ فحص منفصل.'
        : 'Simultaneous PoE draw is $count × $cameraW + 2 × $apW = $total W. Against a $cap W budget, the shortfall is $short W. The wall-powered device uses a data port but draws no PoE watts. Check available physical ports and per-port support separately.';
  }
}
