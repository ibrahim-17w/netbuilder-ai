class HardWifiAirtime {
  static String? answer(String raw, {required bool arabic}) {
    const digits = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (m) => (digits.indexOf(m[0]!) % 10).toString(),
    );
    final rows =
        (arabic
                ? RegExp(
                    r'ميزانية زمن إرسال (\d+) ملي ثانية\. البث بياخد (\d+) ملي وال[أا]جهزة القديمة (\d+) وكل واحد من (\d+) تابلت بياخد (\d+) ملي بنفس الفترة',
                  )
                : RegExp(
                    r'(\d+) ms airtime (?:budget|budegt)\. a live stream consumes (\d+) ms, older clients (\d+) ms, and each of the (\d+) school tablets takes (\d+) ms in the same window',
                  ))
            .allMatches(t)
            .toList();
    if (rows.length != 1 ||
        !(arabic
            ? RegExp(r'كم ملي ثانية بتضل').hasMatch(t)
            : RegExp(r'how many milliseconds of airtime remain').hasMatch(t))) {
      return null;
    }
    final v = List.generate(5, (i) => int.tryParse(rows.single[i + 1]!));
    if (v.any((n) => n == null || n > 1000000) || v[0] == 0) return null;
    final used = v[1]! + v[2]! + v[3]! * v[4]!;
    final left = v[0]! - used;
    final usage = '${v[1]} + ${v[2]} + ${v[3]} × ${v[4]} = $used';
    if (arabic) {
      final result = left < 0
          ? '${-left} ملي ثانية فوق الميزانية'
          : '$left ملي ثانية متبقية';
      return '$result. الاستهلاك بالحسبة: $usage ملي ثانية. هاد نموذج مبسّط بنفس الفترة، مو قياس سرعة الواي فاي الفعلية.';
    }
    final result = left < 0
        ? '${-left} ms over budget'
        : '$left ms of airtime remains';
    return '$result. Modeled airtime used: $usage ms. This is a simplified same-window estimate, not measured Wi-Fi throughput.';
  }
}
