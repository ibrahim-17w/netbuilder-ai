/// Read-only triage for cameras that lose cable power.
abstract final class CameraPoeTriage {
  static String? answer(String raw, {required bool arabic}) {
    final t = raw
        .toLowerCase()
        .trim()
        .replaceAll('السوتش', 'السويتش')
        .replaceAll('الكيبل', 'الكبل')
        .replaceAll('الكابل', 'الكبل')
        .replaceAll(RegExp(r'\bcamras?\b'), 'camera')
        .replaceAll(RegExp(r'\bswtich\b'), 'switch')
        .replaceAll(RegExp(r'\bpwoered\b'), 'powered');
    if (t.length > 500 ||
        !RegExp(r'[?؟]').hasMatch(t) ||
        RegExp(r'[0-9٠-٩۰-۹]\s*(?:w\b|watts?\b|واط|وات)').hasMatch(t) ||
        RegExp(
          r'^\s*(?:please\s+)?(?:build|configure|generate|export|assign|install)\b|\b(?:and|then|also)\s+(?:build|configure|generate|export)\b|أنشئ|اضبط|وبعدين اعمل',
        ).hasMatch(t)) {
      return null;
    }
    final camera = RegExp(
      arabic ? r'كامير[اةهت]' : r'\bcameras?\b',
    ).hasMatch(t);
    final symptom = RegExp(
      arabic
          ? r'بتطفي|بتنطفي|بتفصل|ما (?:بتشتغل|بتقلع|عم تشتغل)|تتوقف'
          : r'\b(?:go(?:es)? dark|(?:shut|turn|switch)(?:s|es)? off|lose(?:s)? power|(?:will not|won.t|doesn.t|stopped) (?:power up|turn on|boot|start)|dead|keeps? rebooting)\b',
    ).hasMatch(t);
    final cablePower = RegExp(
      arabic
          ? r'poe|(?:كهربا|طاقة|تغذي[ةه]).{0,22}(?:الكبل|السويتش)'
          : r'\bpoe\b|\bpower(?:ed)? (?:over|through|via|from) (?:the |an? )?(?:network cable|ethernet|cable)\b|\bpowered camera\b',
    ).hasMatch(t);
    if (!camera || !symptom || !cablePower) return null;
    final asksInstaller = RegExp(
      arabic
          ? r'(?:السؤال|اسأل|اسال|أسأل|اسأله|ركبها)'
          : r'\b(?:question|ask|installer|person who set)\b',
    ).hasMatch(t);
    final noInterrupt = RegExp(
      arabic
          ? r'بدون تعديل|ما فيني وقف|بدون تغيير|بلا توقف'
          : r'\b(?:without changing|cannot interrupt|can.t interrupt|business hours|no downtime)\b',
    ).hasMatch(t);
    if (asksInstaller) {
      return arabic
          ? 'اسأل اللي ركّبها: «شو بيعرض السويتش بحالة PoE لهالمنفذ وقت توصل الكاميرا: المنفذ ما بيدعم نوع تغذيتها، ولا ميزانية الواط الكلية خلصت؟» وجود فتحات فاضية ما بيعني إنها بتعطي كهربا مناسبة.'
          : 'Ask the installer: “What does the switch report for this port when the camera goes dark: an unsupported PoE type or not enough watts left in the shared budget?” An empty socket does not guarantee compatible power.';
    }
    if (noInterrupt) {
      return arabic
          ? 'افحص حالة PoE لهالمنفذ من صفحة السويتش بدون تعديل الإعدادات: هل المنفذ عم يعطي كهربا، أو في رفض تغذية؟ قارن نوع وقدرة المنفذ المطلوبة للكاميرا وميزانية الواط المتبقية لكل السويتش. لا تفصل شي شغّال أثناء الدوام.'
          : 'Inspect the affected port in the switch status page without changing anything. Check for a denied or absent PoE allocation, compare the camera’s required PoE type and port limit, and read the remaining total switch power budget. Leave working devices connected during business hours.';
    }
    return arabic
        ? 'أول شي افحص حالة PoE لهالمنفذ: الفتحة الفاضية مو دليل إنها بتعطي كهربا. قارن نوع وقدرة التغذية المطلوبة للكاميرا مع حد المنفذ وميزانية الواط المتبقية بالسويتش. إذا الكاميرا أصلاً مفصولة عن الخدمة، جرّب كبل شبكة مضمون ومنفذ فاضي ومتوافق، عامل واحد بكل مرة، بدون فصل شي شغّال.'
        : 'First check PoE status for the affected port: an empty socket does not guarantee power. Compare the camera’s required PoE type and watts with the per-port limit and the switch’s remaining total power budget. If the camera is already out of service, try a known-good network cable and an unused compatible port, one change at a time. Leave working devices connected.';
  }
}
