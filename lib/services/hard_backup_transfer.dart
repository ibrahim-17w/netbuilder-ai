/// Ideal duration under explicitly decimal size and effective payload rate.
class HardBackupTransfer {
  static String? answer(String raw, {required bool arabic}) {
    if (!arabic && RegExp(r'\bMB[Pp][Ss]\b').hasMatch(raw)) return null;
    const digits = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (m) => (digits.indexOf(m[0]!) % 10).toString(),
    );
    if (arabic
        ? !RegExp(r'استرجاع نسخة|استعادة نسخة').hasMatch(t) ||
              !RegExp(r'ثاني[ةه] مثالي[ةه]|ثواني مثالي[ةه]').hasMatch(t)
        : !RegExp(r'\b(?:restore|recovery|restoring|backup)\b').hasMatch(t) ||
              !RegExp(
                r'\b(?:ideal seconds|how many seconds|time in seconds)\b',
              ).hasMatch(t)) {
      return null;
    }
    if (RegExp(
      r'\b(?:gib|mib|binary|line rate)\b|ثنائي|سرعة الخط المعلنة',
    ).hasMatch(t)) {
      return null;
    }
    final rateMatches =
        (arabic
                ? RegExp(
                    r'سرعة بيانات\s+(\d+(?:\.\d+)?)\s+ميغا?بت\s+بالثاني[ةه]',
                  )
                : RegExp(
                    r'(?<![\d.,+-])(\d+(?:\.\d+)?)\s*mbps\s+pay(?:load|laod)\s+rate\b',
                  ))
            .allMatches(t)
            .toList();
    final sizeMatches =
        (arabic
                ? RegExp(r'حجم\s+(\d+(?:\.\d+)?)\s+(?:غيغا|جيجا)بايت\s+عشري')
                : RegExp(r'(?<![\d.,+-])(\d+(?:\.\d+)?)\s+decimal\s+gb\b'))
            .allMatches(t)
            .toList();
    if (rateMatches.length != 1 || sizeMatches.length != 1) return null;
    final rate = double.tryParse(rateMatches.single[1]!);
    final size = double.tryParse(sizeMatches.single[1]!);
    if (rate == null ||
        size == null ||
        !rate.isFinite ||
        !size.isFinite ||
        rate <= 0 ||
        size <= 0 ||
        rate > 1e9 ||
        size > 1e9) {
      return null;
    }
    final seconds = size * 8000 / rate;
    if (!seconds.isFinite || seconds > 1e12 || seconds < 0.001) return null;
    final elapsed = seconds
        .toStringAsFixed(3)
        .replaceFirst(RegExp(r'\.?0+$'), '');
    final approx = seconds == double.parse(elapsed)
        ? ''
        : (arabic ? 'حوالي ' : 'About ');
    final math = '${sizeMatches.single[1]} × 8000 ÷ ${rateMatches.single[1]}';
    return arabic
        ? '$approx$elapsed ثانية مثالية لنقل الملف ($math). الاسترجاع الحقيقي قد يستغرق وقتاً أطول بسبب التحقق وقراءة أو كتابة التخزين، أو إذا لم تبقَ سرعة البيانات ثابتة.'
        : '$approx$elapsed ideal seconds for the transfer ($math). Actual recovery can take longer because of verification, storage reads or writes, or reduced payload rate.';
  }
}
