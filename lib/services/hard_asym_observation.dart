/// Explain a stated asymmetric path without making or probing live changes.
class HardAsymObservation {
  static String? answer(String raw, {required bool arabic}) {
    final t = raw.toLowerCase();
    bool has(String p) => RegExp(p).hasMatch(t);
    if (!(arabic
        ? has(r'جدار ناري بيتابع الجلسة') &&
              has(
                r'الرد بيرجع من (?:راوتر|راتور|رواتر) تاني ما بيشارك الحالة',
              ) &&
              has(r'tcp بيتصل مرة وبيفشل مرة') &&
              has(r'فحص (?:قراءة|قراية) مصرح')
        : has(r'\bstateful firewall\b') &&
              has(
                r'\b(?:server|sevrer) route sends replies back through another router not sharing firewall state\b',
              ) &&
              has(r'\btcp opens intermittently\b') &&
              has(r'\bauthorized read-(?:only|olny) confirmation\b'))) {
      return null;
    }
    return arabic
        ? 'مسار الرجعة غير متناظر: الرد بيرجع بطريق غير طريق الطلب، والجدار اللي تابع الجلسة ممكن ما يشوفه. جهاز تاني ما عنده حالة الجلسة ممكن يرفض الرد إذا عم يطبّق تتبّع الجلسات. هاد تفسير محتمل، مو إثبات. فحص قراءة واحد: قارن المسار الموجود للطلب والرد لنفس الاتصال المتأثر بسجلات التوجيه المعتمدة من المسؤول، من دون تغيير أي إعداد.'
        : 'An asymmetric return path is a plausible cause, not proof: the firewall that tracked the outgoing connection may not see the reply, and a stateful device on the return path may reject it if it has no matching session state. One authorized read-only check: compare the recorded forward and reverse next hops for the same affected connection using the approved routing records. Leave the firewall and routing settings unchanged.';
  }
}
