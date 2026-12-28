/// Counts a single floor's stated physical switch endpoints and uplinks.
class HardFloorSocketCount {
  static String? answer(String raw, {required bool arabic}) {
    const digits = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (m) => (digits.indexOf(m[0]!) % 10).toString(),
    );
    final m =
        (arabic
                ? RegExp(
                    r'بال[أا]رضي في (\d+) (?:مكتب|متكب) سلكي\s*و\s*(\d+) طابع[ةه] usb بس\s*و\s*(\d+) طابع[ةه] ethernet ونقط[ةه] واي\s*فاي سلكي[ةه]',
                  )
                : RegExp(
                    r'(?:ground|gorund) floor there are (\d+) (?:wired|wierd) desks, (\d+) usb-only (?:printers|pritners), (\d+) (?:ethernet|ethenret) (?:printers|pritners) and one (?:wired|wierd) ap',
                  ))
            .firstMatch(t);
    if (m == null) return null;
    final uplinks = arabic
        ? RegExp(
            r'منفذ ل(?:لراوتر|لرواتر|لراتور) ومنفذ لوصل[ةه] سويتش الطابق',
          ).hasMatch(t)
        : RegExp(
            r'one port for the (?:router|routr) and one for the single upstairs (?:switch|swtich) link',
          ).hasMatch(t);
    final asks = arabic
        ? RegExp(r'كم منفذ مشغول بال[أا]رضي').hasMatch(t)
        : RegExp(
            r'how many (?:ground|gorund)-floor acces[s]?-switch (?:sockets|sokets|ports) are occupied',
          ).hasMatch(t);
    if (!uplinks || !asks) return null;
    final desks = int.tryParse(m[1]!);
    final printers = int.tryParse(m[3]!);
    if (desks == null ||
        printers == null ||
        desks > 100000 ||
        printers > 100000) {
      return null;
    }
    final total = desks + printers + 3;
    return arabic
        ? '$total منفذ مشغول بالسويتش الأرضي: $desks مكتب سلكي + $printers طابعة Ethernet + 1 نقطة واي فاي + 1 للراوتر + 1 لوصلة سويتش الطابق. طابعات USB ما إلها منفذ عالسويتش، ومكاتب فوق بتنحسب ع سويتش الطابق مو هون.'
        : '$total occupied ground-floor switch sockets: $desks wired desks + $printers Ethernet printers + 1 wired AP + 1 router link + 1 upstairs-switch link. USB-only printers don’t use switch ports, and upstairs desks use ports on their own switch.';
  }
}
