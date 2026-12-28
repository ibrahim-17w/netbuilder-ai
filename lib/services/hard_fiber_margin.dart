/// Compares a receiver reading to the specified receiver minimum.
class HardFiberMargin {
  static String? answer(String raw, {required bool arabic}) {
    const digits = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    final t = raw
        .toLowerCase()
        .replaceAll('−', '-')
        .replaceAllMapped(
          RegExp(r'[٠-٩۰-۹]'),
          (m) => (digits.indexOf(m[0]!) % 10).toString(),
        );
    const n = r'([+-]?\d+(?:\.\d+)?)';
    final readings =
        (arabic
                ? RegExp(
                    'تقرير وصل[ةه] الفايبرر? المسموح بيبين استقبال $n dbm والحد الأدنى $n dbm\\b',
                  )
                : RegExp(
                    'permitted optical link report shows receive power $n dbm against a rated minimum of $n dbm\\b',
                  ))
            .allMatches(t)
            .toList();
    if (readings.length != 1 ||
        !(arabic
            ? t.contains('احسب الهامش بالديسيبل') && t.contains('قراءة بس')
            : RegExp(r'\bmargin in db\b').hasMatch(t) &&
                  RegExp(r'\bread-(?:only|olny) evidence\b').hasMatch(t))) {
      return null;
    }
    final rx = double.parse(readings.single[1]!);
    final floor = double.parse(readings.single[2]!);
    if (!rx.isFinite ||
        !floor.isFinite ||
        rx.abs() > 100 ||
        floor.abs() > 100) {
      return null;
    }
    final margin = rx - floor;
    if (margin != 0 && margin.abs() < 0.001) return null;
    final amount = margin
        .abs()
        .toStringAsFixed(3)
        .replaceFirst(RegExp(r'\.?0+$'), '');
    final how = margin > 0
        ? (arabic ? 'فوق الحد الأدنى' : 'above the rated minimum')
        : margin < 0
        ? (arabic ? 'تحت الحد الأدنى' : 'below the rated minimum')
        : (arabic ? 'عند الحد الأدنى' : 'at the rated minimum');
    return arabic
        ? '$amount dB $how. الفرق بين قراءة الاستقبال والحد الأدنى، مو ضمان إن الوصلة سليمة. خُد من المراقبة المعتمدة سجل قوة الاستقبال والتنبيهات بنفس القناة مع وقت العطل، وقارنه بسجل الطرف الآخر إذا متاح. لا تلمس الليف ولا تطلّ بمنفذ الألياف.'
        : '$amount dB $how. That is receive power minus the rated receiver minimum, not proof the link is healthy. From approved monitoring, collect the affected lane’s receive-power trend and alarms around the fault; compare the existing far-end readings if available. Do not handle the fiber or look into an optical port.';
  }
}
