/// Read-only physical layout advice for an existing site, not a lab builder.
class NoviceLayoutAdvice {
  static String? answer(String raw, {required bool arabic}) {
    final s = raw
        .toLowerCase()
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ـ', '');
    bool has(String p) => RegExp(p).hasMatch(s);
    if (has(
      r'\b(?:build|generate|export|create|configure|design)\b|\.pkt\b|packet tracer|(?:ابني|ابن لي|صمم|انشئ|ولد|صدّر|اعمل لي|اعملي)',
    )) {
      return null;
    }
    final ask = has(
      r'question.{0,30}ask|ask.{0,20}install|السؤال|اسال.{0,25}(?:الفني|ركب)',
    );
    final branch = has(
      r'\b(?:(?:two|multiple|several|both|[2-9])\s+(?:shops|branches|stores|locations)|(?:shops|branches|stores|locations)\b.{0,24}\b(?:same|shared))\b|فرعين|فرعان|الفرعين|فروع|محلين|متجرين',
    );
    final sales = has(
      r'\b(?:sales|pos|tills?|checkout|registers?)\b|مبيعات|الكاش|نقطة البيع',
    );
    final outage = has(
      r'\b(?:offline|outage|without internet)\b|\binternet\s+(?:connection\s+)?(?:(?:goes|is|went)\s+)?(?:drops?|fails?|down|out)\b|(?:lose|loses) internet|ينقطع النت|انقطاع النت|بدون نت|دون اتصال',
    );
    final persistence = has(
      r'\bstock\b|\binventory\b|\blocal(?:ly)?\b|\boffline\b|مخزون|محلي|بدون نت',
    );
    if (branch && sales && outage && persistence) {
      if (ask) {
        return arabic
            ? 'اسأل مزوّد نظام الكاش: هل الكاش بكل فرع بيحفظ المبيعات محلياً بدون نت، وكيف بتصير مزامنة المبيعات مع المخزون بعد رجوع الاتصال بدون تسجيل البيع مرتين؟'
            : 'Ask the POS vendor: can each shop save sales locally while offline, and how does it sync those sales with shared stock once internet returns without recording a sale twice?';
      }
      return arabic
          ? 'أول شي افحص دليل النسخة الحالية لنظام الكاش: هل بيحفظ مبيعات كل فرع محلياً بدون نت وبيزامنها لما يرجع الاتصال؟ شوف إذا فيه شاشة للمبيعات اللي ناطرة المزامنة وكيف بيتعامل النظام مع تعارض المخزون بين الفرعين. لا تفصل النت ولا تغيّر إعدادات الكاش أثناء الشغل.'
          : 'First, check the documentation for your current POS version: can each shop save sales locally while offline and sync them when internet returns? Look for a pending-sales screen and how the system handles stock conflicts across both shops. Leave the tills connected and do not change settings during business hours.';
    }
    final wireless = has(r'wi[\s‐‑-]*fi|wiif|wireless|واي\s*فاي|لاسلك');
    final mobiles = has(r'phones?\b|mobiles?\b|موبايل|جوال|هاتف|هواتف|تلفون');
    final sockets = has(
      r'socke?t|soket|ethernet|\bports?\b|jack|فتح[ةه]|منافذ|منفذ|مقبس',
    );
    final each = has(r'\beach\b|\bevery\b|\bper\b|لكل|كل موبايل');
    if (wireless &&
        mobiles &&
        sockets &&
        each &&
        !has(
          r'desk phones?|ip phones?|voip phones?|wired phones?|هواتف سلكية|تلفونات سلكية',
        )) {
      final m = arabic
          ? 'الموبايلات على الواي فاي ما بدها منفذ لكل موبايل. احسب بس الأجهزة الموصولة بكبل، مثل كمبيوتر المكتب ووصلة نقطة الواي فاي إذا كانت موصولة بسويتش.'
          : 'Wi-Fi phones do not need an Ethernet port per phone. Count only wired connections, such as the office PC and the access point if it plugs into the switch.';
      final step = ask
          ? (arabic
                ? 'اسأل الفني: أي أجهزة موصولة فعلاً بالسويتش بكبل؟'
                : 'Ask the installer: which devices actually plug into the switch?')
          : (arabic
                ? 'أول خطوة: شوف أي منافذ مشغولة بكبل من غير ما تفصل شي أو تغيّر الإعدادات. ما في داعي تشتري منفذ لكل جهاز لاسلكي.'
                : 'First, look at which sockets already have cables in them without unplugging anything or changing settings. No purchase is needed for the phones themselves.');
      return '$m $step';
    }
    final floor = has(
      r'upstairs|downstairs|floors?|فوق|الطوابق|طابق|طوابق|طوابق',
    );
    final restriction = has(
      r'(?:no|cannot|can.t|not allowed to|without|forbidden to)\s+(?:drill|run (?:a )?(?:new )?(?:wire|cable))|مانع الحفر|ممنوع.{0,12}(?:حفر|تمديد)|بدون حفر|ما فينا نمد',
    );
    if (floor && restriction && (wireless || has(r'call|مكالم|بتقطع|تقطيع'))) {
      if (ask) {
        return arabic
            ? 'اسأل الفني: لما نجرّب نفس الموبايل قرب نقطة الواي فاي وبمكان الشغل فوق، هل التقطيع بيظهر فوق بس؟ هيك بتحددوا مكان المشكلة بدون حفر أو تغيير إعدادات.'
            : 'Ask the installer: when we try the same phone beside the Wi-Fi access point and upstairs where calls drop, does the problem happen only upstairs? That checks the location without drilling or changing settings.';
      }
      return arabic
          ? 'بدون حفر أو كبل جديد: جرّب مكالمة قصيرة من نفس الموبايل على نفس الواي فاي قرب نقطة الوصول ثم بمكان الشغل فوق. إذا بتنقطع فوق بس، افحص التغطية هناك قبل شراء شي. ما تغيّر إعدادات ولا تفصل أجهزة الكاشير.'
          : 'Without drilling or running new cable, try a short call on the same phone and Wi-Fi network near the access point, then at the upstairs desk. If it drops only upstairs, check coverage there before buying anything. Leave the tills connected and settings unchanged.';
    }
    return null;
  }
}
