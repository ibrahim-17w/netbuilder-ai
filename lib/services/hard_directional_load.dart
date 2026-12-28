/// Calculates one stated directional link, not a network design.
class HardDirectionalLoad {
  static String? answer(String raw, {required bool arabic}) {
    const native = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (m) => (native.indexOf(m[0]!) % 10).toString(),
    );
    final match =
        (arabic
                ? RegExp(
                    r'(?:السويتش|السوتش) ([a-z]) في (\d+) كاميرا.{0,34}?(\d+) (?:ميغا?بت|ميجابت).{0,42}?(?:السويتش|السوتش)\s+([a-z])',
                  )
                : RegExp(
                    r'(\d+)\s+(?:cameras|camras) on (?:switch|swtich) ([a-z]) each send (\d+) mbps to (?:a |the )?recorder on (?:switch|swtich) ([a-z])',
                  ))
            .firstMatch(t);
    final cap =
        (arabic
                ? RegExp(
                    r'الوصل[ةه] الوحيدة.{0,30}?(\d+)\s+(غيغابت|ميغابت)\s+عشري',
                  )
                : RegExp(
                    r'the only inter-switch link is (\d+)\s+(gbps|mbps) decimal',
                  ))
            .firstMatch(t);
    if (match == null ||
        cap == null ||
        !(arabic
            ? t.contains('محلية') && t.contains('النقص')
            : t.contains('stay local') && t.contains('shortfall'))) {
      return null;
    }
    final from = match[arabic ? 1 : 2]!.toUpperCase();
    final to = match[4]!.toUpperCase();
    if (from == to) return null;
    final count = int.tryParse(match[arabic ? 2 : 1]!);
    final rate = int.tryParse(match[3]!);
    final size = int.tryParse(cap[1]!);
    if (count == null ||
        rate == null ||
        size == null ||
        count < 1 ||
        count > 100000 ||
        rate < 1 ||
        rate > 100000 ||
        size < 1 ||
        size > 100000) {
      return null;
    }
    final capacity =
        size * (const {'gbps', 'غيغابت'}.contains(cap[2]) ? 1000 : 1);
    final total = count * rate;
    final shortfall = total > capacity ? total - capacity : 0;
    return arabic
        ? 'اتجاه حركة الكاميرات من $from إلى $to: $count × $rate = $total ميغابت/ث. حركة السكانر محلية وما بتنحسب. سعة الوصلة $capacity ميغابت/ث؛ النقص الأدنى $shortfall ميغابت/ث بهذا الاتجاه، بدون احتساب حمل إضافي.'
        : 'Camera traffic from switch $from to $to is $count × $rate = $total Mbps. The scanners stay local, so exclude them. Link capacity is $capacity Mbps; minimum shortfall in that direction is $shortfall Mbps, before overhead.';
  }
}
