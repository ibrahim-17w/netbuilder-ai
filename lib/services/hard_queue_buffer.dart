import 'dart:math' as math;

class HardQueueBuffer {
  static String? answer(String raw, {required bool arabic}) {
    const digits = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    final t = raw.replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (m) => (digits.indexOf(m[0]!) % 10).toString(),
    );
    if (!(arabic
        ? t.contains('من دون هدر والطابور فاضي بالبداية، قديش ميغابايت عشري')
        : RegExp(
            r'ignoring overhead and starting empty,\s*how many decimal MB accumulate in (?:its|the) (?:queue|qeue)',
            caseSensitive: false,
          ).hasMatch(t))) {
      return null;
    }
    if (RegExp(r'\bMB[Pp][Ss]\b|\b(?:MiB|GiB|binary)\b|ثنائي').hasMatch(t)) {
      return null;
    }
    const n = r'(\d+(?:\.\d+)?)';
    final d = RegExp(
      arabic ? 'الخرج ثابت $n ميغا?بت بالثانية' : 'drain $n Mbps continuously',
      caseSensitive: false,
    ).allMatches(t).toList();
    final b = RegExp(
      arabic
          ? 'لمدة $n ثانية الدخل $n ميغا?بت'
          : 'for $n seconds input is $n Mbps',
      caseSensitive: false,
    ).allMatches(t).toList();
    if (d.length != 1 || b.length != 1) return null;
    final drain = double.parse(d.single[1]!);
    final sec = double.parse(b.single[1]!);
    final input = double.parse(b.single[2]!);
    if ([drain, sec, input].any((v) => !v.isFinite || v > 1e7) || sec <= 0) {
      return null;
    }
    final mb = math.max(0.0, input - drain) * sec / 8;
    if (mb > 0 && mb < 0.001) return null;
    final v = mb.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    final qualifier = mb == double.parse(v)
        ? ''
        : (arabic ? 'حوالي ' : 'About ');
    return arabic
        ? '$qualifier$v ميغابايت عشري بيتراكم بالطابور. الحساب هو زيادة الدخل على الخرج × المدة ÷ 8، حسب الافتراضات المذكورة، مو ضمانة ضد ضياع الحزم.'
        : '$qualifier$v decimal MB accumulates in the queue. Use excess input over drain × duration ÷ 8, floored at zero. This is modeled backlog, not a guarantee against real packet loss.';
  }
}
