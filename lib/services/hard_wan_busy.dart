class HardWanBusy {
  static String? answer(String raw, {required bool arabic}) {
    const digits = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (m) => (digits.indexOf(m[0]!) % 10).toString(),
    );
    if (RegExp(r'\bMB[Pp][Ss]\b').hasMatch(raw)) return null;
    final found =
        (arabic
                ? RegExp(
                    r'الرفع المقاس (\d+) ميغا?بت بالثانية\.\s*كاميرتين كل وحد[ةه] (\d+) والنسخ الاحتياطي (\d+) والكاش (\d+) وعم يشتغلوا بنفس الوقت',
                  )
                : RegExp(
                    r'measured upload is (\d+) mbps\.\s*two (?:cameras|camras) consume (\d+) mbps each, backup (\d+) mbps and checkout (\d+) mbps at the same time',
                  ))
            .allMatches(t)
            .toList();
    if (found.length != 1 ||
        !(arabic
            ? t.contains('عن سعة الرفع قبل حساب أي هامش') &&
                  t.contains('لا توقف الكاش')
            : t.contains('over the measured upload ceiling') &&
                  t.contains('before allowing any overhead') &&
                  t.contains('keep checkout online'))) {
      return null;
    }
    final v = List.generate(4, (i) => int.tryParse(found.single[i + 1]!));
    if (v.any((n) => n == null || n > 1000000) || v.first == 0) return null;
    final load = 2 * v[1]! + v[2]! + v[3]!;
    final excess = load - v[0]!;
    final magnitude = excess.abs();
    if (arabic) {
      final result = excess > 0
          ? '$excess ميغابت/ث فوق سعة الرفع'
          : '$magnitude ميغابت/ث هامش متبقّي قبل أي حمل إضافي';
      return '$result. الرفع المتزامن المطلوب $load ميغابت/ث مقابل ${v[0]} مقاسةً. خلّي الكاش شغّال. إذا في عجز، ناقش جدولة النسخ الاحتياطي خارج وقت الذروة.';
    }
    final result = excess > 0
        ? '$excess Mbps over the measured upload ceiling'
        : '$magnitude Mbps of upload headroom';
    return '$result. Simultaneous upload is $load Mbps against ${v[0]} Mbps measured, before protocol overhead. Keep checkout online. If overloaded, consider scheduling backups outside the checkout peak.';
  }
}
