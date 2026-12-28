/// Payload size from stated L3 budget and explicitly total overhead.
class HardMtuPayload {
  static String? answer(String raw, {required bool arabic}) {
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (m) => ('٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹'.indexOf(m[0]!) % 10).toString(),
    );
    final budgets =
        (arabic
                ? RegExp(r'mtu بطبقة الشبك[ةه] (\d+) بايت')
                : RegExp(r'\bl3 mtu of (\d+) bytes\b'))
            .allMatches(t)
            .toList();
    final costs =
        (arabic
                ? RegExp(r'تغليف ipv4/udp بياخد بالضبط (\d+) بايت ضمنها')
                : RegExp(
                    r'\bipv4/udp encapsulation uses (?:exactly|excatly) (\d+) bytes total (?:inside|insdie) that mtu\b',
                  ))
            .allMatches(t)
            .toList();
    if (budgets.length != 1 ||
        costs.length != 1 ||
        !(arabic
            ? t.contains('أكبر حمولة داخلية بالبايت بلا تجزئة') &&
                  t.contains('لا تحسب ترويسات الطبقة التانية')
            : RegExp(r'maximum inner pay(?:load|laod) in bytes').hasMatch(t) &&
                  t.contains('no fragmentation') &&
                  t.contains('ignore layer-2 headers'))) {
      return null;
    }
    final budget = int.tryParse(budgets.single[1]!);
    final overhead = int.tryParse(costs.single[1]!);
    if (budget == null ||
        overhead == null ||
        budget <= 0 ||
        budget > 65535 ||
        overhead > 65535) {
      return null;
    }
    final payload = budget - overhead;
    if (payload < 0) {
      return arabic
          ? 'التغليف لحاله ما بيساع ضمن الـMTU: $overhead بايت أكبر من $budget بايت. ما في حمولة ممكنة بلا تجزئة بهالحسبة.'
          : 'Even the overhead does not fit: $overhead bytes exceeds the $budget-byte L3 MTU. No payload fits without fragmentation under those assumptions.';
    }
    return arabic
        ? '$payload بايت هي أكبر حمولة داخلية بلا تجزئة بهالحسبة: $budget − $overhead. ما منطرح ترويسات الطبقة التانية لأنها خارج ميزانية الـL3.'
        : '$payload bytes is the maximum inner payload under the stated assumptions: $budget − $overhead. Layer-2 headers are outside this L3 budget.';
  }
}
