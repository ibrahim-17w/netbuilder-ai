/// Evidence-led advice for contrasting upload/download and simultaneous NAS
/// work. No credentials, settings changes, equipment sales, or measurements
/// claimed from the symptom text alone.
abstract final class TrafficPathObservation {
  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 640) return null;
    final t = raw
        .toLowerCase()
        .trim()
        .replaceAll('’', "'")
        .replaceAll('كيبل', 'كبل')
        .replaceAll('كابل', 'كبل')
        .replaceAll('كمبوتر', 'كمبيوتر')
        .replaceAll('الجهااز', 'الجهاز')
        .replaceAll('اعدادات', 'إعدادات')
        .replaceAll('الأنترنت', 'الإنترنت')
        .replaceAll(RegExp(r'\bwierd\b'), 'wired')
        .replaceAll(RegExp(r'\buploding\b'), 'uploading')
        .replaceAll(RegExp(r'[\u064b-\u0652]'), '');
    if (RegExp(
      arabic
          ? r'(?:^|[.!؟]\s*|وبعدين\s+)(?:أنشئ|ابني|اضبط|احذف|صدّر|اعمل\s+(?:شبكة|مخطط))|بدنا\s+(?:تطبّق|تبني|تنفذ)\s+'
          : r'(?:^|[.!?]\s*|\b(?:and|then|also)\s+)(?:please\s+)?(?:build|configure|deploy|export|generate|install|delete)\b|\b(?:want|need)\s+you\s+to\s+(?:build|configure|deploy|export|generate|install|delete)\b',
    ).hasMatch(t)) {
      return null;
    }
    final internet = _wiredUpload(t, arabic), local = _editingCopy(t, arabic);
    if (internet == local) return null;
    final askOnly = RegExp(
      arabic
          ? r'سؤال\s+واحد|اسأل(?:ه)?\s+(?:المسؤول|الفني)|اساله\s+للمسؤول'
          : r'\bone\s+(?:specific|targeted|clear)?\s*question\b|\bask the (?:installer|person in charge|network owner)\b',
    ).hasMatch(t);
    final liveWork = RegExp(
      arabic
          ? r'ممنوع نغير|ما فينا نوقف|ما حدا.{0,14}إذن|طالما الموظفين|بدون تغيير'
          : r'\b(?:without changing|must not change|can.t be interrupted|cannot interrupt|no permission|nobody gave permission|while staff use it)\b',
    ).hasMatch(t);
    if (internet) {
      if (askOnly) {
        return arabic
            ? 'اسأل المسؤول: وقت يكون الخط هادي وعلى جهاز سلكي مصرح، قديش سرعتي الرفع والتنزيل المقاسات مقارنة بسرعتي الرفع والتنزيل المكتوبتين باشتراك الإنترنت؟'
            : 'Ask the person in charge: What upload and download speeds do we measure on the same authorized wired computer when the line is idle, compared with the plan’s published upload and download speeds?';
      }
      if (liveWork) {
        return arabic
            ? 'من جهازك السلكي المصرح، راجع نتائج قياس الرفع والتنزيل الموجودة ووقت القياس، وقارن كل اتجاه بسرعته المكتوبة باشتراك الإنترنت. خلي المسؤول يعيد نفس القياس على نفس الجهاز والخادم بوقت يكون الخط هادي ومسموح بالفحص. لا تغيّر إعدادات، لا تدخل أجهزة الشبكة بلا إذن، ولا تشغّل اختبار يضغط على خط الشغل. الوصف لحاله ما بيثبت السبب.'
            : 'Use only your authorized wired computer. Review existing measured upload and download speeds and their times, and compare each direction with the matching rate in the subscribed plan. Ask the owner to repeat the same test from the same computer and server once the connection is idle and testing is approved. Don’t log into equipment, change settings, or load the line during work. The report alone does not establish the cause.';
      }
      return arabic
          ? 'باستخدام نفس الكمبيوتر الموصول بكبل ونفس خادم الاختبار، قارن سرعتي الرفع والتنزيل المقاسات بالرفع والتنزيل المكتوبين باشتراك الإنترنت. إذا مسموح، سجّل النتيجة لما يكون الخط هادي من دون تغيير إعدادات أو شراء شي. إذا الاختبار العام طبيعي بس رفع ملف لنفس الوجهة بطيء، افحص الوجهة أو التطبيق قبل ما تلوم الشركة. ما عملنا قياس؛ هاد فحص مقترح.'
          : 'On the existing authorized wired computer, use the same speed-test server when the connection is idle. Record measured upload and download, then compare each with its own subscribed rate; the plan may provide different speeds in each direction. If the general upload test is normal but one service remains slow, look at that destination or app before blaming the ISP. No settings changes or purchases are needed. Nothing has been measured here.';
    }

    if (askOnly) {
      return arabic
          ? 'اسأل مسؤول التخزين: هل نفس نسخ الملف إلى نفس جهاز التخزين المحلي بيبطؤ وقت المونتاج من نفس الجهاز مقارنة بوقت يخلص المونتير شغله بشكل طبيعي؟'
          : 'Ask the storage owner: Does copying the same test file to the same on-site storage box on the local network slow down during editing compared with when the editor is naturally idle?';
    }
    if (liveWork) {
      return arabic
          ? 'إذا التخزين محلي، ممكن مسار الشبكة المحلية أو قرص التخزين يكون مشغول بالمونتاج والنسخ مع بعض، بس الوصف ما بيثبت السبب. من جهازك المصرح راجع بيانات نسخ مكتملة لنفس الملف والوجهة، مرة وقت المونتاج ومرة بوقت هادي، أو اطلب من المسؤول يقارنها. لا توقف شغل المونتير، لا تعمل نسخ اختبار وقت الشغل، ولا تدخل إعدادات الشبكة أو تغيّرها. ترقية الإنترنت ما بتسرع نسخة بتضل داخل الشبكة المحلية.'
          : 'If the shared box is on-site, the local network or storage disk may be busy with both editing and copying; the report does not prove which. From your authorized device, compare records of equivalent completed copies to the same destination while the editor was busy and naturally idle, or ask the storage owner for those records. Leave the editor’s work running and don’t log into settings or launch a disruptive copy. A faster internet plan does not speed up a copy that stays on the local network.';
    }
    return arabic
        ? 'تأكد أول شي إن التخزين محلي مو مجلد عم يزامن عالسحابة. ممكن النسخ والمونتاج يتشاركوا مسار الشبكة المحلية أو قرص التخزين، بس مو سبب مؤكد. بوقت اختبار متفق عليه ومن دون إيقاف شغل حدا، قارن نفس الملف التجريبي الصغير من نفس الجهاز لنفس الوجهة وقت المونتاج وبوقت يكون هادي طبيعي. خلي مسؤول التخزين يقارن نشاط القرص والشبكة. ما بدها شراء تجهيزات أو تغيير إعدادات؛ ترقية الإنترنت ما بتفيد النسخ المحلي.'
        : 'First confirm the destination is on-site storage, not a cloud-synced folder. Local network or disk contention is a possibility, not a confirmed cause. During an approved quiet test, compare copying the same small non-sensitive test file from the same computer to the same storage destination while editing is active and when it has naturally finished. Don’t pause the editor or change settings. Ask the owner to compare disk and local link activity; buying faster internet won’t speed an entirely local copy.';
  }

  static bool _wiredUpload(String t, bool ar) {
    final download = RegExp(
      ar
          ? r'(?:تنزيل|التحميل|تحميل).{0,36}(?:سريع|تمام|طبيعي|منيح)'
          : r'\bdownload(?:s|ing)?\b.{0,45}\b(?:fast|quick(?:ly)?|fine|normal)\b',
    ).hasMatch(t);
    final upload = RegExp(
      ar
          ? r'(?:رفع|الرفع).{0,70}(?:وقت كتير|وقت طويل|بطيء|بطئ|بيطول|بيتأخر)'
          : r'\bupload(?:s|ing)?\b.{0,65}\b(?:takes? forever|takes? a long time|takes? too long|slow|crawls?|stall(?:s|ing)?)\b',
    ).hasMatch(t);
    final wired = RegExp(
      ar
          ? r'(?:كمبيوتر|حاسوب|لابتوب|جهاز).{0,22}(?:بكبل|سلكي|ايثرنت|إيثرنت)'
          : r'\b(?:wired|ethernet|cabled)\b.{0,19}\b(?:computer|pc|laptop|workstation)\b|\b(?:computer|pc|laptop)\b.{0,22}\b(?:on ethernet|wired in)\b',
    ).hasMatch(t);
    return download &&
        upload &&
        wired &&
        !RegExp(
          ar
              ? r'نسخ محلي|قرص تخزين|ناس محلي'
              : r'\b(?:nas|local file server|local storage box)\b',
        ).hasMatch(t);
  }

  static bool _editingCopy(String t, bool ar) {
    final copies = RegExp(
      ar
          ? r'(?:ينسخ|عم ينسخ|نسخ).{0,35}(?:تخزين|قرص|ناس|سيرفر ملفات)'
          : r'\b(?:copy|copies|copying)\b.{0,40}\b(?:storage|nas|file server|shared drive)\b',
    ).hasMatch(t);
    final concurrent = RegExp(
      ar
          ? r'(?:مونتاج|المونتير|تحرير الفيديو).{0,85}(?:نفس الجهاز|نفس القرص|نفس التخزين)|(?:نفس الجهاز|نفس التخزين).{0,35}(?:مونتاج|تحرير)'
          : r'\b(?:while editing|editing while|edit(?:s|ing)?.{0,18}and copy(?:ing)?)\b.{0,45}\b(?:the same|same)\s+(?:box|storage|nas|server|drive)\b',
    ).hasMatch(t);
    return copies &&
        concurrent &&
        !RegExp(
          ar
              ? r'تخزين سحابي|خادم بعيد'
              : r'\b(?:cloud storage|cloud drive|remote file server|internet upload)\b',
        ).hasMatch(t);
  }
}
