/// Safe, read-only advice for ordinary workplace wording. Specific intent
/// must be evident; everything else goes through the existing advisors.
class BeginnerNetworkAdvice {
  /// Beginner first aid for concurrent wireless and printing symptoms.
  static ({String text, String? question})? wifiPrinting(
    String raw, {
    required bool arabic,
    String? previousUser,
  }) {
    final t = raw.trim().toLowerCase();
    if (t.isEmpty ||
        t.length > 280 ||
        t.contains('\n') ||
        RegExp(
          r'\b(?:build|configure|export|delete|reset|factory reset)\b|أنشئ|اضبط|احذف',
        ).hasMatch(t)) {
      return null;
    }
    bool incident(String value) =>
        RegExp(
          r'\b(?:wi[ -]?fi|wiif|wireless)\b|واي\s*فاي|وايفاي',
        ).hasMatch(value) &&
        RegExp(
          r'\b(?:drops?|dropping|disconnects?|cuts out)\b|يقطع|بيقطع|عم يقطع|عم يقطع',
        ).hasMatch(value) &&
        RegExp(r'\bprint(?:er|ing)?\b|طبع|طابع').hasMatch(value);
    final prior = previousUser?.toLowerCase() ?? '';
    final wiredWorks = RegExp(
      r'(?:\b(?:wired|plugged in|ethernet|cabled)\b.{0,32}\b(?:works?|working|stays online)\b|(?:بالسلك|عالسلك|بالكبل).{0,18}(?:شغّال|شغال|عم يشتغل))',
    ).hasMatch(t);
    if (incident(prior) &&
        wiredWorks &&
        RegExp(
          r'\b(?:every|all)\b.{0,18}\b(?:phones?|laptops?)\b|عكل\s+(?:الموبايلات|الأجهزة)|كل\s+(?:الموبايلات|الأجهزة)',
        ).hasMatch(t)) {
      return (
        text: arabic
            ? 'بما إن الكمبيوتر عالسلك شغّال والموبايلات كلها عم تقطع، بلّش بفحص الواي فاي قبل ما تشتري شي. جرّب موبايل جنب جهاز النت بنفس الوقت اللي بتقطع فيه الإشارة. إذا شغّال جنب الجهاز بس، المشكلة غالباً بالتغطية. وإذا بيقطع حتى جنبه، افحص الجهاز أو نقطة الواي فاي. بعد ما يثبت الاتصال، جرّب ورقة من الكمبيوتر السلكي لتعرف إذا الطابعة إلها مشكلة لحالها.'
            : 'Since every phone drops out but the plugged-in computer works, check the Wi-Fi before buying anything. Try one phone right next to the internet box during a dropout. If it works there but not farther away, focus on coverage; if it also drops right there, check the Wi-Fi box or access point. Try a test page from the plugged-in computer to see whether printing is a separate problem.',
        question: null,
      );
    }
    if (!incident(t)) return null;
    final askInstaller = RegExp(
      arabic
          ? r'(?:السؤال|اسأله).{0,28}(?:ركبها|ركّبها|ركب الجهاز)'
          : r'\b(?:ask|question)\b.{0,40}\b(?:set it up|installed it|installer)\b',
    ).hasMatch(t);
    if (askInstaller) {
      final q = arabic
          ? 'وقت يقطع الواي فاي، الجهاز الموصّل بكبل بيضل بيفتح مواقع وبيقدر يطبع صفحة اختبار عالطابعة؟'
          : 'During a Wi-Fi drop, can a computer plugged in by cable still open a website and print a test page?';
      return (
        text: arabic
            ? 'اسأل اللي ركّبها: $q هالفحص بيفرّق بين مشكلة الواي فاي والطابعة من دون ما تفصل شي.'
            : 'Ask the installer: $q This checks whether printing also fails on the wired side, without changing settings.',
        question: q,
      );
    }
    final question = arabic
        ? 'وقت يقطع الواي فاي، الكمبيوتر الموصّل بسلك بيضل عنده نت؟'
        : 'When Wi-Fi drops, can a computer plugged in by cable still open a website?';
    return (
      text: arabic
          ? 'لا تشتري شي هلأ. وقت يقطع الواي فاي، افحص كمبيوتر موصّل بكبل: إذا بيفتح موقع، جرّب منه صفحة اختبار عالطابعة. هيك بتفرّق بين ضعف الواي فاي ومشكلة الطابعة. وإذا ما عندك كمبيوتر عالكبل، جرّب موبايل جنب جهاز النت. خليك تارك الإعدادات متل ما هي. $question'
          : 'Don’t buy anything yet. During the next Wi-Fi drop, check a plugged-in computer: if it can open a website, try one printer test page from that computer. That separates a Wi-Fi drop from a printer problem. If no computer is plugged in, use a phone beside the internet box. Leave the settings alone. $question',
      question: question,
    );
  }

  /// Advice-only intake for a novice opening an office or buying the first box.
  static ({String text, List<String> questions})? openingOffice(
    String raw, {
    required bool arabic,
    String? previousUser,
    bool onlyTentativeOrInstallerIntake = false,
  }) {
    final t = raw.toLowerCase().trim();
    // “Boxes” may mean packaging. This only opens a conditional
    // connectivity conversation, never a network build.
    bool unresolvedBoxes(String x) =>
        RegExp(r'\brooms?\b').hasMatch(x) &&
        RegExp(r'\bwhat boxes to buy(?: or how many)?\b').hasMatch(x) &&
        !RegExp(
          r'\b(?:shipping|packag(?:e|ing)|cardboard|moving boxes)\b',
        ).hasMatch(x);
    bool noviceOffice(String x) {
      final place = RegExp(
        r'\b(?:office|comp(?:a)?ny|business|shop|clinic|caf[eé])\b|شركة|مكتب|محل|عيادة',
      ).hasMatch(x);
      final setup = RegExp(
        r'\b(?:opening|starting|setting up|new office|get (?:everyone|everybody|people) online)\b|(?:عم |بدي )افت(?:ح|تح)|المكتب الجديد|الكل يشبك',
      ).hasMatch(x);
      final ask = RegExp(
        r'\b(?:what (?:do (?:i|we) need|(?:equipment|box|gear|stuff)|should (?:we|i) buy)|which (?:box|equipment)|how do (?:we|i) start)\b|شوو?\s|أي جهاز|شو لازم|من وين بلش',
      ).hasMatch(x);
      return place && setup && (ask || unresolvedBoxes(x));
    }

    bool excluded(String x) => RegExp(
      r'\b(?:configure|packet tracer|gns3|export|generate|topology|cisco|cli|vlan|ospf|subnet|build(?: me)? (?:a|an|the|my|our|this|that|it))\b|باكيت تريسر|أنشئ|اضبط|مخطط|أوامر',
    ).hasMatch(x);
    if (t.isEmpty || t.length > 290 || t.contains('\n') || excluded(t)) {
      return null;
    }
    final asksInstaller = RegExp(
      arabic
          ? r'(?:السؤال|اسأله).{0,28}(?:ركبها|ركّبها)'
          : r'\b(?:question|ask)\b.{0,45}\b(?:set it up|installed it|installer)\b',
    ).hasMatch(t);
    if (onlyTentativeOrInstallerIntake &&
        !unresolvedBoxes(t) &&
        !asksInstaller) {
      return null;
    }
    final last = previousUser?.toLowerCase() ?? '';
    final lastIsNoviceOffice = noviceOffice(last) && !excluded(last);
    if (lastIsNoviceOffice &&
        RegExp(
          r'\b(?:internet company|provider|isp)\b|شركة النت|مزود الإنترنت',
        ).hasMatch(t) &&
        RegExp(
          r'\b(?:already|gave us|only works|one room)\b|عطتنا|غرفة وحدة|غرفة واحدة',
        ).hasMatch(t)) {
      final q = arabic
          ? 'فيك تمد كبل شبكة من جهاز الشركة للغرفة البعيدة، أو في مأخذ شبكة موجود هنيك؟'
          : 'Can you run a network cable from that box to the weak room, or is there already a network socket there?';
      return (
        text: arabic
            ? 'ما تحتاج تشتري خط نت تاني بس لأن الإشارة ضعيفة بغرفة. جرّب الموبايل جنب جهاز الشركة وبالغرفة الضعيفة. إذا شغّال منيح جنبه، غالباً بدك توسّع تغطية الواي فاي؛ جهاز واي فاي موصول بكبل للغرفة خيار مناسب إذا الكبل ممكن. $q'
            : 'Don’t buy another internet line just because one room has weak Wi-Fi. Try your phone near the provider’s box and in the weak room. If it works well nearby, a wired Wi-Fi access point in the weak area is a better starting point than replacing the box. $q',
        questions: [q],
      );
    }
    if (lastIsNoviceOffice &&
        RegExp(r'\blaptops?\b|لابتوب|لابتوبات').hasMatch(t) &&
        RegExp(r'\b(?:print|guests?)\b|طبع|ضيوف').hasMatch(t)) {
      final q = arabic
          ? 'الطابعة موصولة بكبل أو عالواي فاي؟'
          : 'Does the printer plug in with a network cable or use Wi-Fi?';
      return (
        text: arabic
            ? 'بما إن أغلب الأجهزة لابتوبات، بلّش بتجربة الواي فاي بالغرف اللي رح يشتغلوا فيها. خلي الطابعة عشبكة الموظفين، وإذا بدك تعطي الضيوف نت خلي إلهم اتصال ضيوف منفصل ما بيوصل للطابعة. $q'
            : 'Since most people use laptops, start by checking Wi-Fi in the rooms they’ll work in. Keep the printer on the staff network, and if guests need internet, give them a separate guest connection that can’t reach it. $q',
        questions: [q],
      );
    }
    if (!noviceOffice(t)) return null;
    if (asksInstaller) {
      final question = arabic
          ? 'أي غرفة من غرف الشغل فيها اتصال شغّال من التجهيزات الموجودة، عالواي فاي أو من مأخذ كبل شغّال؟'
          : 'Which work rooms can already get online using the existing Wi-Fi or a working network socket?';
      return (
        text: arabic
            ? 'اسأل اللي ركّبها: $question'
            : 'Ask the installer: $question',
        questions: [question],
      );
    }

    final knowsPeople = RegExp(
      r'[\d\u0660-\u0669\u06f0-\u06f9]+\s+(?:people|employees?|staff|شخص|أشخاص|موظف)',
    ).hasMatch(t);
    final questions = arabic
        ? [
            'في خط نت وجهاز من شركة النت بالمكان هلأ؟',
            if (!knowsPeople) 'قديش شخص رح يستخدم النت بنفس الوقت؟',
          ]
        : [
            'Does the space already have internet and a box from the provider?',
            if (!knowsPeople)
              'How many people will be online at the same time?',
          ];
    final intro = arabic
        ? 'قبل ما تشتري شي، اسأل شو موجود وشو بيغطي. جهاز شركة النت ممكن يكفي كبداية. إذا في غرف ما بتوصلها الإشارة، منضيف جهاز واي فاي قريب منها. وإذا عدد الأجهزة السلكية أكبر من المخارج، منضيف جهاز بيوفّر مخارج كبلات أكتر.'
        : '${unresolvedBoxes(t) ? 'If you mean equipment to get those rooms online, first check ' : 'Before buying anything, check '}what the provider already supplies and where it works. Its box may be enough to start. Add a Wi-Fi access point only where coverage is weak, or a switch if wired devices need more sockets than the box has.';
    return (text: '$intro ${questions.join(' ')}', questions: questions);
  }

  /// Read-only way to distinguish a failed Internet path from local printing.
  static String? localPrintingOutage(
    String raw, {
    required bool arabic,
    bool onlyInternetPath = false,
  }) {
    final t = raw.toLowerCase().trim();
    if (t.isEmpty ||
        t.length > 290 ||
        t.contains('\n') ||
        RegExp(
          r'\b(?:build|configure|export|factory reset|delete|packet tracer|remote printer|at home|at another)\b|أنشئ|اضبط|احذف|ببيت|بفرع',
        ).hasMatch(t)) {
      return null;
    }
    final printWorks = RegExp(
      arabic
          ? r'(?:طابعة|طابعه).{0,24}(?:شغالة|شغاله|عم تطبع)'
          : r'\b(?:printer|pritner|printing)\b.{0,24}\b(?:works?|wroks|working)\b',
    );
    final nobodyBrowses = RegExp(
      arabic
          ? r'(?:ولا واحد|ما حدا).{0,35}(?:مواقع|موقع|النتت?)'
          : r'\b(?:nobody|no one|none of us)\b.{0,35}\b(?:websites?|browse|internet)\b',
    );
    final wired = RegExp(
      arabic
          ? r'عالكبل|بالكبل|عالسلك|بالسلك|سلكي'
          : r'\b(?:wired|wierd|ethernet|cable|plugged in)\b',
    );
    if (printWorks.hasMatch(t) &&
        nobodyBrowses.hasMatch(t) &&
        wired.hasMatch(t) &&
        RegExp(
          r'[?؟]|\b(?:check first|what|whta|how)\b|أول شي|اول شي|شوو?\s',
        ).hasMatch(t)) {
      final installer = arabic
          ? RegExp(r'(?:السؤال|اسأله).{0,28}(?:اسأله|ركبها|ركّبها)').hasMatch(t)
          : RegExp(
              r'\b(?:ask|question)\b.{0,45}\b(?:set it up|installed it|installer)\b',
            ).hasMatch(t);
      return arabic
          ? 'طالما الطابعة لسا شغالة بس المواقع ما بتفتح حتى عالكبل، قسم من الشبكة الداخلية لسا شغّال. أول شي شوف لمبة الإنترنت بجهاز شركة النت، من دون ما تفصل شي. إذا حمرا أو طافية، اسأل الشركة إذا في انقطاع. ضو اللمبة لحاله ما بيأكد إن العطل من الشركة.${installer ? '\n\nاسأل اللي ركّبها: هل جهاز النت شايف اتصال الشركة هلأ، مع إن الطابعة الداخلية بعدها شغالة؟' : ''}'
          : 'If printing still works but nobody can browse, even by cable, part of the local network is still up. First look at the Internet light on the provider’s box without changing settings. If it’s red or off, check the provider’s outage status. The light alone doesn’t prove the provider is at fault. Don’t factory-reset or unplug the box.${installer ? '\n\nAsk the installer: Does the internet box show an active provider connection even though local printing still works?' : ''}';
    }
    if (onlyInternetPath) return null;
    final outage = RegExp(
      arabic
          ? r'(?:انقطع|قطع|مقطوع).{0,10}(?:النتت?|الإنترنت|الانترنت)|(?:النتت?|الإنترنت|الانترنت).{0,12}(?:قطع|مقطوع|مو شغال)'
          : r'\binternet\s+(?:(?:is|went|goes|has gone)\s+)?(?:down|out|off)\b|\b(?:internet|isp) outage\b',
    );
    final sameLocal = RegExp(
      arabic
          ? r'(?:بنفس|على نفس)\s+(?:الشبكة|الشبكه)|طابع(?:ة|ه) محلي(?:ة|ه)'
          : r'\b(?:same (?:local )?(?:network|lan)|local printer)\b',
    );
    if (!outage.hasMatch(t) ||
        !sameLocal.hasMatch(t) ||
        !RegExp(r'\b(?:print(?:er|ing)?|pritner)\b|طبع|طابع').hasMatch(t)) {
      return null;
    }
    return arabic
        ? 'فيكن تضلّوا تطبعوا على نفس الشبكة حتى لو النت مقطوع، إذا الكمبيوتر والطابعة لسا موصولين بالشبكة الداخلية. جرّب صفحة اختبار من كمبيوتر موصول بالكبل والطابعة شغالة. إذا الطباعة بتمرّ عبر خدمة سحابية، ممكن توقف ليرجع النت.'
        : 'A printer on the same local network can still print when the internet is down, as long as both the printer and the computer can still use that network. Try a test page from a plugged-in computer. If the printer uses a cloud printing service, it may have to wait for the internet to return.';
  }

  /// Compare coverage locations without changing the network or buying gear.
  static ({String text, String? question})? roomCoverage(
    String raw, {
    required bool arabic,
  }) {
    final t = raw.toLowerCase().trim();
    if (t.isEmpty ||
        t.length > 330 ||
        t.contains('\n') ||
        RegExp(
          r'\b(?:build|configure|deploy|factory reset|install|packet tracer|gns3|vlan|ospf|export)\b|أنشئ|اضبط|احذف|ركّب لي|باكيت تريسر',
        ).hasMatch(t)) {
      return null;
    }
    final questionShape = RegExp(
      arabic ? r'[؟?]|(?:شو|شوو|كيف)\s' : r'\?|\b(?:what|whta|how|hwo)\s',
    ).hasMatch(t);
    if (!questionShape) return null;
    final providerBox = RegExp(
      arabic
          ? r'شركة\s+(?:النتت?|الإنترنت|الانترنت).{0,24}(?:علبتها|جهازها|الراوتر)'
          : r'\b(?:internet comp(?:a)?ny|internet provider|isp)\b.{0,28}\b(?:box|router)\b',
    ).hasMatch(t);
    final twoPlaces = RegExp(
      arabic
          ? r'بغرف(?:ة|ه)\s+وحد(?:ة|ه).{0,95}(?:بباقي الغرف|بالغرف الثانية|بالغرف التانية|الغرف التانية)'
          : r'\bone r(?:oo|o)m\b.{0,100}\b(?:other r(?:oo|o)ms|rest of the rooms|back r(?:oo|o)m)\b',
    ).hasMatch(t);
    final nearGood = RegExp(
      arabic
          ? r'(?:النتت?|الواي\s*فاي)\s+(?:تمام|منيح|شغال|شغّال)\s+جنب'
          : r'\b(?:internet|wi[ -]?fi|wifi)\s+(?:works?|wroks)\s+(?:next to|near|by)\b',
    ).hasMatch(t);
    final farBad = RegExp(
      arabic
          ? r'(?:بآخر غرف(?:ة|ه)|الغرف(?:ة|ه) البعيدة).{0,45}(?:بيقطع|عم يقطع|ضعيف)'
          : r'\b(?:drops?|cuts out|fails|is weak)\s+in\s+the\s+(?:back|far|other)\s+r(?:oo|o)m\b',
    ).hasMatch(t);
    if (!(providerBox && twoPlaces) && !(nearGood && farBad)) return null;
    final asksInstaller = RegExp(
      arabic
          ? r'(?:السؤال|اسأله).{0,27}(?:ركبها|ركّبها|ركب الجهاز)'
          : r'\b(?:ask|question)\b.{0,35}\b(?:set it up|installed it|installer)\b',
    ).hasMatch(t);
    final q = asksInstaller
        ? (arabic
              ? 'في كبل شبكة أو مأخذ شغّال واصل للغرفة البعيدة؟'
              : 'Is there a working network cable or socket in the room with weak Wi-Fi?')
        : null;
    final text = arabic
        ? 'قبل ما تشتري شي، جرّب نفس الموبايل عالواي فاي نفسه جنب جهاز النت وبالغرفة البعيدة وافتح نفس الموقع بالمكانين. إذا بيشتغل جنبه بس، غالباً المشكلة تغطية؛ إذا بيقطع بالمكانين لا تفترض إنها من الحيطان. ما تغيّر الإعدادات ولا تفصل شي بالشغل. إذا تأكد فرق التغطية، شوف إذا في مأخذ كبل شبكة بالغرفة.'
        : 'Before buying anything, try the same phone on the same Wi-Fi next to the box and in the far room, and open the same website in both places. If it works by the box but not in the far room, coverage is likely the issue. If it fails in both places, don’t assume it’s the walls. Leave the settings and equipment alone during work. If the problem is only in the far room, check whether there’s a network cable socket there.';
    return (
      text: q == null
          ? text
          : (arabic
                ? 'اسأل اللي ركّبها: $q $text'
                : 'Ask the installer: $q $text'),
      question: q,
    );
  }

  /// Browser failure on one device should not lead to changes for the whole network.
  static ({String text, String? question})? singleDeviceBrowsing(
    String raw, {
    required bool arabic,
    String? previousUser,
  }) {
    final t = raw.toLowerCase().trim();
    if (t.isEmpty ||
        t.length > 280 ||
        t.contains('\n') ||
        RegExp(
          r'\b(?:build|configure|export|delete|factory reset|malware|exploit)\b|أنشئ|اضبط|احذف',
        ).hasMatch(t)) {
      return null;
    }
    bool originalIssue(String s) =>
        RegExp(r'\b(?:wi[ -]?fi|wiif|wifi)\b|واي\s*فاي|وايفاي').hasMatch(s) &&
        RegExp(
          r'\b(?:printer|pritner)\b.{0,18}\b(?:works?|working)\b|(?:طابعة|طابعه).{0,12}(?:شغالة|شغّالة|شغاله)',
        ).hasMatch(s) &&
        RegExp(
          r"\b(?:can['’]?t|cannot|won['’]?t|no)\b.{0,28}\b(?:websites?|browse)\b|(?:المواقع|مواقع).{0,18}(?:ما عم تفتح|ما بتفتح)|ما عم (?:يفتح|تفتح) مواقع",
        ).hasMatch(s);
    final prior = previousUser?.toLowerCase() ?? '';
    final onlyLaptop = RegExp(
      arabic
          ? r'(?:بس لابتوب واحد|لابتوب واحد بس|بس لابتوب واحدا)'
          : r'\b(?:only fails? on (?:one|a single) laptop|only (?:one|a single) laptop|just one laptop)\b',
    ).hasMatch(t);
    final otherPhones = RegExp(
      arabic
          ? r'(?:الموبايلات|الموبيلات|التلفونات)\s+(?:شغالة|شغّالة|شغاله|بتفتح)'
          : r'\b(?:phones?|phons?)\b.{0,18}\b(?:can open|works?|are fine|are working)\b',
    ).hasMatch(t);
    if (originalIssue(prior) && onlyLaptop && otherPhones) {
      return (
        text: arabic
            ? 'بما إن الموبايلات بتفتح المواقع واللابتوب الوحيد اللي ما بيفتح، افحص اللابتوب أول. قارِن اسم الواي فاي عليه باسم الشبكة بالموبايل الشغّال. إذا مختلف، وصّله بنفس شبكة الموبايل وجرّب نفس الموقع. خليك تارك جهاز النت متل ما هو.'
            : 'Since the phones can browse and only one laptop can’t, check the laptop first. Compare its Wi-Fi name with the exact network name on a phone that works. If they differ, connect the laptop to that same network and try the same site. Leave the internet box settings alone.',
        question: null,
      );
    }
    if (!originalIssue(t)) return null;
    final q = arabic
        ? 'في موبايل على نفس الواي فاي بيقدر يفتح نفس الموقع؟'
        : 'Can a phone on the same Wi-Fi open the same website?';
    return (
      text: arabic
          ? 'كون الطابعة شغّالة بيعني إن بعض الاتصالات داخل المكان بعدها شغّالة. من دون ما تغيّر شي، خلّينا نعرف إذا المشكلة بجهاز واحد أو عند الكل: $q'
          : 'The printer working tells us some local connections still work. Before changing anything, let’s see whether only one device has the problem: $q',
      question: q,
    );
  }

  /// Compare load without creating it; distinguish two lines from two paths.
  static String? connectionTriage(String raw, {required bool arabic}) {
    final t = raw.toLowerCase().trim();
    bool has(String pattern) => RegExp(pattern).hasMatch(t);
    if (t.length > 360 ||
        t.contains('\n') ||
        !has(
          arabic ? r'[?؟]|شوو?|كيف|هل' : r'\?|\b(?:what|whta|how|will|could)\b',
        ) ||
        has(
          r'\b(?:build|configure|generate|export|deploy|cli)\b|^(?:please\s+)?(?:restart|reboot|enable|disable|unplug)\b|اعملي|صمم|صدّر|اوامر|أوامر',
        )) {
      return null;
    }
    final call = arabic
        ? has(r'(?:اجتماع|مكالم[ةه]).{0,14}(?:فيديو|الفيديو)') &&
              has(r'بيعل[قك]|بيجم[دذ]|بيقطع|بتعلق|بتجمد') &&
              has(
                r'(?:يرفع|نرفع|برفع|بيرفع|عم يرفع|رفع|الرفع).{0,18}(?:ملف|نسخ|فيديو)',
              )
        : has(r'\b(?:video\s+(?:meetings?|calls?)|zoom(?: calls?)?)\b') &&
              has(
                r'\b(?:freeze[sd]?|freezing|froze|lag[s]?|cut[s]? out|stutter[s]?)\b',
              ) &&
              has(r'\b(?:uploads?|uploading|uploding|backups?)\b') &&
              has(r'\b(?:when|whenever|while|during|every time|as soon as)\b');
    final shared = arabic
        ? has(r'خط(?:ين|ان).{0,6}(?:نت|انترنت|إنترنت)') &&
              has(r'(?:بنفس|نفس|علبة واحدة|علبة وحده|راوتر واحد|رواتر واحد)') &&
              has(r'(?:راوتر|رواتر|علبة|جهاز)') &&
              has(r'(?:كهرب|بينقطع|بيوقف|توقف)')
        : has(
                r'\b(?:two|2|both)\s+(?:internet|isp|wan)\s+(?:lines?|links?|connections?)\b',
              ) &&
              has(
                r'\b(?:same|one|single|shared|common)\s+(?:box|router|gateway)\b',
              ) &&
              has(
                r'\b(?:power|pwoer|offline|fail[s]?|stop[s]?|goes down|outage)\b',
              );
    if (!call && !shared) {
      return _localInternetTriage(t, arabic: arabic) ??
          _endpointTriage(t, arabic: arabic) ??
          _businessSiteTriage(t, arabic: arabic) ??
          _parallelLinkTriage(t, arabic: arabic) ??
          localPrintingOutage(raw, arabic: arabic, onlyInternetPath: true);
    }
    if (call && shared) return null;
    final installer = arabic
        ? has(r'(?:السؤال|اسأله).{0,28}(?:اسأله|ركبها|ركّبها)')
        : has(
            r'\b(?:question|ask)\b.{0,45}\b(?:installed|installer|set it up)\b',
          );
    final noInterruption = arabic
        ? has(r'(?:ما فيني وقف|بدون تعديل|خلال الشغل|بدون ما وقف)')
        : has(
            r'(?:cannot|can.t|without).{0,24}(?:interrupt|changing|stop)|\bbusiness hours\b',
          );
    if (call) {
      return arabic
          ? (noInterruption
                    ? 'بدون ما توقف شغل حدا أو تغيّر إعدادات، قارن نفس مكالمة الفيديو وقت الرفع شغّال ولما يخلص لحاله. إذا خفّ التقطيع بعده، ممكن الرفع عم يشغل سعة الخط؛ مو دليل إن المشكلة من الشركة.'
                    : 'جرّب نفس مكالمة الفيديو مرة والرفع شغّال ومرة بعد ما توقف رفع ملف من جهازك مؤقتاً، إذا فيك توقفه بأمان؛ وإلا انتظر ليخلص. إذا خفّ التقطيع بعدها، ممكن الرفع عم يشغل سعة الخط؛ مو دليل إن المشكلة من الشركة.') +
                (installer
                    ? '\n\nاسأل اللي ركّبها: قديش سرعة الرفع المتاحة وقت الفريق عم يرفع ملفات؟'
                    : '')
          : (noInterruption
                    ? 'Without changing settings or interrupting anyone, compare the same video call while the upload runs and after it finishes naturally. If the call improves, the upload may be using up the connection’s upload capacity; that alone does not identify an ISP fault.'
                    : 'Compare the same video call with the upload running and with one upload you control paused briefly, if safe. Otherwise wait for it to finish. If the call improves, the upload may be using up the connection’s upload capacity; that alone does not identify an ISP fault.') +
                (installer
                    ? '\n\nAsk the installer: How much upload capacity is available while the team is uploading files?'
                    : '');
    }
    return arabic
        ? 'إذا الخطين ماشيين عبر نفس الراوتر، انقطاع الكهربا عنه بيقطع الوصول للخطين من أجهزتكم، حتى لو الخطين نفسهم شغّالين. أول شي شوف لمبة الكهربا عالراوتر ولمبة الاتصال على كل خط بدون ما تفصل شي.${installer
              ? '\n\nاسأل اللي ركّبها: فينا نستخدم واحد من الخطين إذا الراوتر المشترك طفى؟'
              : noInterruption
              ? ' خليك عم تراقب اللمبات بس طالما الكاش شغّال.'
              : ' إذا كل خط إله جهاز منفصل وطريقة اختبار جاهزة ما بتأثر عالشغل، جرّب اتصال كل خط لحاله؛ غير هيك خبر اللي ركّبها شو مبين عاللمبات.'}'
        : 'If both lines depend on that same box, losing its power cuts access to both from your devices, even if the lines themselves are still up. First look at the shared box’s power light and each line’s status light without unplugging anything.${installer
              ? '\n\nAsk the installer: Can we still use either line if the shared box loses power?'
              : noInterruption
              ? ' Stick to checking the lights while the tills are in use.'
              : ' If each line already has a separate device and a test connection that won’t disrupt service, check each line independently. Otherwise just note what the lights show.'}';
  }

  static String? _parallelLinkTriage(String t, {required bool arabic}) {
    bool has(String pattern) => RegExp(pattern).hasMatch(t);
    final plugs = arabic
        ? has(
            r'ك(?:ب|يب)ل(?:ين|ان).{0,30}بين.{0,10}(?:العلبتين|السويتشين|السوتشين|الجهازين)',
          )
        : has(
            r'\b(?:both|two|2)\s+(?:ethernet\s+)?cables?\b.{0,36}\bbetween\s+(?:the\s+)?(?:same\s+)?(?:two|2|both)\s+(?:switches|boxes)\b',
          );
    final symptoms = arabic
        ? has(
            r'(?:الشبكة|الشبكه|النت|الأجهزة).{0,25}(?:تبط|بطي|بيعلق|بتعلق|بيوقف|بيقطع)|(?:تبط|بطي|بيعلق|بتعلق|بيوقف|بيقطع).{0,25}(?:الشبكة|الشبكه|النت|الأجهزة)',
          )
        : has(
            r'\b(?:slows? down|slows? (?:the|our|all)|goes slow|stalls?|freezes?|unreachable|drops? out)\b',
          );
    final correlate = arabic
        ? has(r'(?:بس|لما|وقت|كل ما).{0,24}(?:نوصل|نشبك|وصل|انشبك|ركب)')
        : has(
            r'\b(?:when|whenever|if|as soon as|once)\b.{0,48}\b(?:both|second|connect|plug)\b',
          );
    if (!(plugs && symptoms && correlate)) return null;
    final installer = arabic
        ? has(r'(?:السؤال|اسأله).{0,28}(?:اسأله|ركبها|ركّبها)')
        : has(
            r'\b(?:question|ask)\b.{0,45}\b(?:installed|installer|set it up)\b',
          );
    return arabic
        ? 'إذا الكبلين واصلين بين نفس السويتشين والبطء بيبلّش بس لما يوصلوا التنين، ممكن يكون في حلقة بالشبكة: نفس البيانات بتضل تلف. أول شي تتبّع الكبلين وسجّل رقم المنفذ عند كل طرف، بدون ما تفصل أو تعيد شبك شي. خلي المسؤول يتأكد إذا الرابطين مقصودين ومضبوطين يشتغلوا مع بعض.${installer ? '\n\nاسأل اللي ركّبها: الكبلين مضبوطين كرابط واحد أو في حماية من الحلقة؟' : ''}'
        : 'If both cables go between the same switches and the slowdown starts only when both are connected, suspect a network loop: traffic can circulate between them. First trace and label each cable and record its port at both ends without disconnecting or reconnecting anything. Have the network owner confirm whether those two links were intentionally set up to work together.${installer ? '\n\nAsk the installer: Were the two ports at each end configured as one supported link, or is loop protection supposed to keep one path inactive?' : ''}';
  }

  static String? _businessSiteTriage(String t, {required bool arabic}) {
    bool has(String pattern) => RegExp(pattern).hasMatch(t);
    final guest = arabic
        ? has(r'(?:ضيوف|الزباين|الزبائن|العملاء)') &&
              has(r'(?:واي\s*فاي|wifi|wi-fi)') &&
              has(r'(?:الكاش|الكاشير|طابع[ةه]|الدفع)') &&
              has(
                r'(?:ما بدي|ما بدنا|ما لازم|بدي امنع|من دون).{0,16}(?:يشو+ف|يوصل|يطلع|يدخل)',
              )
        : has(r'\b(?:guests?|customers?|visitors?)\b') &&
              has(r'\b(?:wi[ -]?fi|wifi|wiif)\b') &&
              has(r'\b(?:tills?|pos|checkout|printers?|payment terminal)\b') &&
              has(
                r"\b(?:do not|don't|dont|cannot|shouldn.t)\s+(?:want them to\s+)?(?:see|reach|access|connect to)\b|\bkeep (?:them|guests|customers) (?:away|separate)\b",
              );
    final move = arabic
        ? has(r'(?:ناقل محلي|ناقلين المحل|عم ننقل|عم انقل|نقل المحل)') &&
              has(
                r'(?:راوتر|رواتر|جهاز النت).{0,14}(?:تحت|بالطابق التحتاني)',
              ) &&
              has(r'(?:كاش|كاشير|طابع[ةه])')
        : has(
                r'\b(?:moving|relocating)\b.{0,20}\b(?:shop|store|office|business)\b',
              ) &&
              has(
                r'\b(?:internet box|router|provider box)\b.{0,18}\b(?:downstairs|on another floor|a floor below)\b',
              ) &&
              has(r'\b(?:tills?|printers?|payment terminals?|checkout)\b');
    if (guest == move) return null;
    final installer = arabic
        ? has(r'(?:السؤال|اسأله).{0,28}(?:اسأله|ركبها|ركّبها)')
        : has(
            r'\b(?:question|ask)\b.{0,45}\b(?:installed|installer|set it up)\b',
          );
    final busy = arabic
        ? has(r'(?:ما فيني وقف|بدون تعديل|خلال الشغل|بدون ما وقف)')
        : has(
            r'(?:cannot|can.t|without).{0,24}(?:interrupt|changing|stop)|\bbusiness hours\b',
          );
    if (guest) {
      return arabic
          ? 'خلّي واي فاي الزبائن على شبكة ضيوف منفصلة، للإنترنت بس، بدون وصول لشبكة الموظفين أو الكاش أو الطابعة. أول شي شوف بخيارات الراوتر إذا شبكة الضيوف موجودة، وتأكد إن خيار السماح بالوصول على الشبكة الداخلية مقفول؛ اختلاف الاسم أو كلمة السر لحاله مو دليل عزل.${installer
                ? '\n\nاسأل اللي ركّبها: شبكة الضيوف عنا معزولة عن شبكة الموظفين، أو بس إلها اسم مختلف؟'
                : busy
                ? ' وقت الشغل اكتفي بالمراجعة بدون تعديل أو تجربة على أجهزة الدفع.'
                : ' قبل ما تعطي الزبائن كلمة السر، خَلّي المسؤول يتأكد من العزل باستخدام جهاز اختبار مصرح، مو جهاز الكاش.'}'
          : 'Keep guest Wi-Fi on a separate, internet-only network; guests should not reach staff devices, the till, or the printer. First check whether the existing router has a guest network with access to the private network turned off. A different Wi-Fi name or password alone does not prove isolation.${installer
                ? '\n\nAsk the installer: Is the guest network blocked from the staff network, or does it only have a different name?'
                : busy
                ? ' While the tills are in use, inspect the setting without changing it or testing against payment devices.'
                : ' Before sharing the password, have the network owner verify isolation using an authorized test device, not the till.'}';
    }
    return arabic
        ? 'قبل ما تنقل الكاش والطابعة، شوف إذا في مأخذ كبل شبكة شغّال بمكانهن الجديد وواصل للراوتر اللي تحت. جرّب نفس الموبايل على الواي فاي، مو بيانات الموبايل، بمكان الكاش وباقي الغرف وافتح نفس الموقع؛ هيك بتعرف وين بدك تغطية أحسن قبل ما تشتري شي.${installer
              ? '\n\nاسأل اللي ركّبها: أي مأخذ كبل جنب الكاش والطابعة واصل فعلاً للراوتر اللي تحت؟'
              : busy
              ? ' ما تفصل أجهزة عم تشتغل؛ افحص الغرف بموبايلك واتفق على اختبار الكبل قبل النقلة.'
              : ' إذا الواي فاي منيح بس ما في كبل مناسب لأجهزة الكاش، تأكد أولاً شو الاتصال اللي بتحتاجه الأجهزة الموجودة.'}'
        : 'Before moving the tills and printer, check whether there is a working network cable socket at their new location that leads to the router downstairs. Take one phone around the rooms on Wi-Fi rather than mobile data and open the same website at each spot. That checks coverage before you buy anything.${installer
              ? '\n\nAsk the installer: Which network sockets by the new tills and printer actually feed back to the router downstairs?'
              : busy
              ? ' Don’t disconnect working devices during business hours; check with the phone and arrange a cable test before the move.'
              : ' If Wi-Fi is fine but there is no cable socket near the tills, check how your existing payment devices connect before buying equipment.'}';
  }

  static String? _endpointTriage(String t, {required bool arabic}) {
    bool has(String pattern) => RegExp(pattern).hasMatch(t);
    final laptopOnly = arabic
        ? has(
                r'(?:إلا|الا)\s+لابتوب|(?:بس|فقط)\s+لابتوب.{0,14}(?:ما عم|ما بيفتح|ما بيشتغل)',
              ) &&
              has(
                r'(?:موبايلي|موبيلي|تلفوني|الموبايل).{0,18}(?:شغال|بيفتح|بيشتغل)',
              ) &&
              has(r'(?:نفس|ذات)\s+(?:المكتب|المكبت|المكان|الطاولة|الشبكة)')
        : has(
                r'\b(?:works?|wroks)\s+except\s+(?:my|one|the)\s+laptop\b|\bonly (?:my|one|the) laptop\b.{0,24}\b(?:can.t|cannot|fails?)\b',
              ) &&
              has(r'\bphones?\b.{0,15}\b(?:works?|wroks|opens?|browses?)\b') &&
              has(r'\b(?:this|same) (?:desk|room|wi[ -]?fi|network)\b');
    final newRouter = arabic
        ? has(
                r'(?:شبك|وصل|ركّب|ركب).{0,22}(?:راوتر|رواتر).{0,10}(?:بيت|تاني|ثاني|جديد)',
              ) &&
              has(
                r'(?:بعض|كم|جهازين).{0,48}(?:بوابة|البوابة|gateway).{0,22}(?:مختلف|غير|تغي[رّ])',
              )
        : has(
                    r'\b(?:connect(?:ed)?|plugged|brought|added)\b.{0,45}\b(?:home|second|new) (?:home )?(?:router|routr)\b',
                  ) &&
                  has(
                    r'\b(?:different|changed|wrong|new)\s+(?:default\s+)?gateway\b',
                  ) ||
              has(
                    r'\b(?:home|second|new) (?:home )?(?:router|routr)\b.{0,32}\b(?:plugged|connected|added)\b',
                  ) &&
                  has(
                    r'\b(?:different|changed|wrong|new)\s+(?:default\s+)?gateway\b',
                  );
    if (laptopOnly == newRouter) return null;
    final installer = arabic
        ? has(r'(?:السؤال|اسأله).{0,28}(?:اسأله|ركبها|ركّبها)')
        : has(
            r'\b(?:question|ask)\b.{0,45}\b(?:installed|installer|set it up)\b',
          );
    if (laptopOnly) {
      if (has(
        r'\b(?:excel|spreadsheet|bluetooth|camera|microphone)\b|كاميرا|بلوتوث|ميكروفون',
      )) {
        return null;
      }
      return arabic
          ? 'بلّش من اللابتوب، مو من الراوتر. تأكد أول شي إذا الموبايل شغّال فعلاً عالواي فاي أو على بيانات الموبايل. إذا عالواي فاي، قارن اسم شبكة الواي فاي بالضبط على الجهازين وشوف إذا بيفتحوا نفس الموقع. بس راقب بدون تغيير الإعدادات.${installer ? '\n\nاسأل اللي ركّبها: شو اسم شبكة الواي فاي اللي لازم هاللابتوب يكون عليها؟' : ''}'
          : 'Start with the laptop, not the router. Check whether the phone is actually using Wi-Fi rather than mobile data. If so, compare the exact Wi-Fi name on both devices and see whether they can open the same site. Leave the network settings alone.${installer ? '\n\nAsk the installer: Which exact Wi-Fi name should this laptop be using?' : ''}';
    }
    return arabic
        ? 'إذا الجهازين مفروض يكونوا على نفس شبكة المكتب، قارن البوابة الافتراضية بإعدادات الاتصال بين جهاز شغّال وجهاز متأثر، بدون فصل أو تعديل. ممكن الراوتر التاني عم يوزّع إعدادات اتصال (DHCP)، بس اختلاف البوابة لحاله مو دليل؛ ممكن الجهازين على شبكتين مأذونين مختلفتين.${installer ? '\n\nاسأل اللي ركّبها: مين المفروض يوزّع العناوين والبوابة (DHCP) على هالشبكة؟' : ''}'
        : 'On the same intended office network, compare the default gateway in the connection details on one working device and one affected device, without unplugging the router or changing settings. The added router might be handing out different settings (DHCP), but a different gateway is not proof; different approved networks may intentionally have different gateways.${installer ? '\n\nAsk the installer: Which box should provide addresses and the default gateway (DHCP) on this network?' : ''}';
  }

  // Both diagnoses require contrasting observations, not a generic
  // reference to an IP, website name, storage server, or slow internet.
  static String? _localInternetTriage(String t, {required bool arabic}) {
    bool has(String pattern) => RegExp(pattern).hasMatch(t);
    final dns = arabic
        ? has(r'(?:موقع|صفحة|الشبكة الداخلية)') &&
              has(r'(?:بيفتح|بيشتغل|بفتح|بشتغل).{0,14}(?:الرقم|العنوان|ip)') &&
              has(
                r'(?:اسم(?:ه| الموقع)|الدومين).{0,30}(?:ما عم يفتح|ما بيفتح|ما بيشتغل|ما بيطلع|ما بيزبط)',
              )
        : has(r'\b(?:website|site|intranet|page)\b') &&
              has(
                r'\b(?:opens?|works?|loads?|reach(?:es|able)?)\b.{0,35}\b(?:ip(?: address)?|number|numeric address)\b[^.!?]{0,22}\b(?:but|while)\b',
              ) &&
              has(
                r'\b(?:hostname|name|domain)\b.{0,30}\b(?:not work|doesn.t work|fail[s]?|won.t load|won.t open|doesn.t load)\b',
              );
    final localCopy = arabic
        ? has(r'(?:تخزين|nas|سيرفر الملفات)') &&
              has(r'(?:جوات|داخل|محلي|بنفس)') &&
              has(r'(?:ملفات|نسخ|نسح)') &&
              has(r'(?:نت|الإنترنت|الانترنت).{0,8}أسرع|سرعة النت')
        : has(
                r'\b(?:storage (?:box|server|drive)|nas|shared drive|file server)\b',
              ) &&
              has(
                r'\b(?:locally|local|on.site|same (?:office|network|building)|inside)\b',
              ) &&
              has(r'\b(?:cop(?:y|ies|ying)|files?|transfer[s]?)\b') &&
              has(
                r'\b(?:faster internet|internet speed|upgrade (?:my |the |our )?internet)\b',
              );
    if (dns == localCopy) return null;
    final installer = arabic
        ? has(r'(?:السؤال|اسأله).{0,28}(?:اسأله|ركبها|ركّبها)')
        : has(
            r'\b(?:question|ask)\b.{0,45}\b(?:installed|installer|set it up)\b',
          );
    final quiet = arabic
        ? has(r'(?:ما فيني وقف|بدون تعديل|خلال الشغل|بدون ما وقف)')
        : has(
            r'(?:cannot|can.t|without).{0,24}(?:interrupt|changing|stop)|\bbusiness hours\b',
          );
    if (dns) {
      return arabic
          ? 'المشكلة ممكن تكون بترجمة اسم الموقع لرقمه (DNS)، مو بالضرورة بانقطاع النت. أول شي افحص اسم الموقع بالضبط من لابتوب متأثر باستخدام DNS الموجود بالمكتب بدون تغيير الإعدادات. سجّل إذا رجع عنوان أو طلع خطأ، وخلي المسؤول يقارن النتيجة بالعنوان المتوقع؛ لا تعتمد فتح الموقع بالرقم كحل.${installer ? '\n\nاسأل اللي ركّبها: لأي عنوان لازم يرجع اسم الموقع على شبكة المكتب؟' : ''}'
          : 'This could be a DNS name lookup problem rather than a lost internet connection. First, look up the exact hostname on one affected laptop using the DNS service already configured there, without changing settings. Record whether it returns an address or an error and ask the site owner what result is expected. Opening by number alone doesn’t prove the named site is healthy.${installer ? '\n\nAsk the installer: What should this hostname resolve to from the office network?' : ''}';
    }
    return arabic
        ? 'إذا الملفات فعلاً عم تننسخ على جهاز تخزين جوات المكتب عبر الشبكة المحلية، نت أسرع ما بيسرّع النسخ المحلي. تأكد أول شي إن وجهة النسخ هي الجهاز المحلي مو مجلد بيزامن مع السحابة.${quiet ? ' راجع وقت آخر نسخ خلص وشوف إذا جهاز النسخ كان على الواي فاي أو الكبل بدون ما تبدأ نسخ جديد أو تغيّر شي.' : ' إذا فيك تعمل اختبار خفيف بأمان، جرّب نفس الملف التجريبي الصغير من جهاز موصول بكبل أصلاً لنفس التخزين وقارن مع الواي فاي. إذا ضل بطيء، افحص سرعة الوصلة أو التخزين قبل أي شراء.'}${installer ? '\n\nاسأل اللي ركّبها: النسخ بيضل جوات الشبكة، وأي وصلة أبطأ بين الجهازين؟' : ''}'
        : 'If the copy is really going to an on-site storage box over the local network, a faster internet plan won’t speed it up. First check the destination is the local storage box, not a cloud-synced folder.${quiet ? ' Check the last completed transfer and whether the sender was on Wi-Fi or wired, without starting a new transfer or changing settings.' : ' If a small test won’t interrupt work, copy the same file to the same box from an already wired computer and compare with Wi-Fi. If both are slow, look at link speed or storage performance before paying for an internet upgrade.'}${installer ? '\n\nAsk the installer: Does the copy stay on the local network, and which device-to-storage link is slowest?' : ''}';
  }

  /// Local printer triage: contrast network membership or compare addresses.
  static ({String text, String? question})? printerTriage(
    String raw, {
    required bool arabic,
  }) {
    final t = raw.toLowerCase().trim();
    if (t.isEmpty ||
        t.length > 340 ||
        t.contains('\n') ||
        RegExp(
          r'\b(?:build|configure|export|generate|deploy)\b|^\s*(?:please\s+)?(?:enable|disable|delete|restart|reboot)\b|أنشئ|اضبط|احذف|عطّل',
        ).hasMatch(t) ||
        !RegExp(
          arabic ? r'[؟?]|شو+|كيف|قلّي' : r'\?|\b(?:what|whta|how|hwo)\b',
        ).hasMatch(t) ||
        !RegExp(
          arabic ? r'(?:طابع|طبع)' : r'\b(?:print(?:s|ing|ers?)?|pritner)\b',
        ).hasMatch(t)) {
      return null;
    }
    final installer = RegExp(
      arabic
          ? r'(?:السؤال|اسأله).{0,28}(?:ركبها|ركّبها|ركب الجهاز)'
          : r'\b(?:ask|question)\b.{0,40}\b(?:set it up|installed it|installer)\b',
    ).hasMatch(t);
    final guest = RegExp(
      arabic
          ? r'(?:الضيوف|الزوار)'
          : r'\bguest (?:wi[ -]?fi|wiif|wifi|network)\b',
    ).hasMatch(t);
    final cablePrint = RegExp(
      arabic
          ? r'(?:بكبل|بكيبل|بالكبل|بالسلك|عالسلك).{0,26}(?:يطبعوا|بيطبعوا|بيطبع|نطبع)'
          : r'\b(?:cables?|wired|wierd|ethernet|ethernt)\b.{0,32}\b(?:can print|print(?:s)? fine|can still print)\b',
    ).hasMatch(t);
    final guestBlocked = RegExp(
      arabic
          ? r'(?:الضيوف|الزوار).{0,23}(?:ما ب(?:ي|ت)طبع|ما عم يطبع|ما عم يقدر يطبع|ما فيهن يطبع)'
          : r"\bguest (?:wi[ -]?fi|wiif|wifi|network)\b.{0,40}\b(?:cannot|can['’]?t|won['’]?t|does not)\b",
    ).hasMatch(t);
    final guestInternet = RegExp(
      arabic
          ? r'(?:النتت? شغال|الإنترنت شغال|بيفتحوا المواقع)'
          : r'\b(?:browse(?:s)? fine|can browse|internet works|can open websites|internet is fine)\b',
    ).hasMatch(t);
    if (guest && cablePrint && guestBlocked && guestInternet) {
      final q = installer
          ? (arabic
                ? 'هل شبكة الضيوف معزولة عن طابعة الموظفين بشكل مقصود؟'
                : 'Was guest Wi-Fi intentionally isolated from the staff printer?')
          : null;
      final body = arabic
          ? 'إذا أجهزة الموظفين بتطبع عالكبل والضيوف عندهن نت بس ما بيطبعوا، ممكن يكون عزل شبكة الضيوف مقصود. تأكد من اسم الشبكة على الجهاز اللي ما بيطبع، وجرّب صفحة اختبار من جهاز موظف مسموح له يطبع. ما تعطّل العزل ولا تفتح الطابعة للضيوف لمجرد التجربة.'
          : 'If the wired staff computer can print while guests can browse but not print, guest isolation may be working as intended. Check the network name on the device that cannot print. Use an authorized staff device on the staff network for a test page. Don’t disable guest isolation or open the printer to guests just to test it.';
      return (
        text: q == null
            ? body
            : (arabic
                  ? 'اسأل اللي ركّبها: $q $body'
                  : 'Ask the installer: $q $body'),
        question: q,
      );
    }
    final restart = RegExp(
      arabic
          ? r'(?:نطفيها.{0,14}نشغلها|بعد.{0,12}(?:تشغيل|إعادة تشغيل|اعادة تشغيل|ما ترجع تشتغل))'
          : r'\b(?:restart(?:ing|s|ed)?|reboot(?:ing|s|ed)?|switching it off and on|turning it off and on|power(?:ed)? back on)\b',
    ).hasMatch(t);
    final addressChanged = RegExp(
      arabic
          ? r'(?:رقم العنوان|رقم العنون|عنوان الطابعة|رقم الطابعة).{0,22}(?:بيتغير|بتغير|يتغير|تغيّر)'
          : r'\b(?:displayed (?:number|nubmer)|(?:ip )?address|adress)\b.{0,24}\b(?:changes?|changed|is different|keeps changing)\b',
    ).hasMatch(t);
    if (!restart || !addressChanged) return null;
    final q = installer
        ? (arabic
              ? 'في حجز عنوان ثابت للطابعة، وهل الكمبيوترات بتطبع على عنوانها الحالي؟'
              : 'Is there an address reservation for the printer, and do the computers still point to its current address?')
        : null;
    final body = arabic
        ? 'أول شي شوف عنوان الطابعة الظاهر على شاشتها وقارنه بعنوان الطابعة المسجّل على كمبيوتر واحد، من دون ما تطفي شي أو تغيّر الإعدادات. إذا مختلفين، خلي المسؤول يراجع حجز عنوان ثابت للطابعة من جهاز الشبكة منعاً لتغيّره؛ لا تختار عنوان من عندك.'
        : 'First compare the address shown on the printer’s display with the address in the printer settings on one computer. Don’t reboot the printer or change settings during work. If they differ, ask the network owner to check or set an address reservation so the printer keeps a stable address; don’t guess a new address.';
    return (
      text: q == null
          ? body
          : (arabic
                ? 'اسأل اللي ركّبها: $q $body'
                : 'Ask the installer: $q $body'),
      question: q,
    );
  }

  static String? answer(String raw) {
    final t = raw
        .trim()
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll('é', 'e');
    if (!t.endsWith('?') || t.contains('\n')) return null;
    bool has(String re) => RegExp(re).hasMatch(t);
    if (has(
      r'\b(?:export|compile|save|generate)\b.{0,30}\b(?:file|pkt|topology)\b',
    )) {
      return null;
    }

    final guests = has(r'\b(?:guest|visitor|customer|waiting[- ]room)s?\b');
    final protected = has(
      r'\b(?:payment|till|cash register|checkout|staff|office printer|clinic|file shar|work laptops)',
    );
    if (guests && protected) {
      return 'Yes: keep guest Wi-Fi on its own guest network, separate from staff devices, printers and payment equipment. Give guests internet access only. Use a gateway/firewall that supports a guest network or VLAN, and confirm a guest device cannot see the private devices before opening it to visitors.';
    }

    if (has(r'\b(?:isp|provider)\b') &&
        has(r'\b(?:box|modem|gateway|router)\b') &&
        has(r'\b(?:enough|need a separate|replace|sufficient|as a router)\b')) {
      return 'Your internet provider’s box may be enough if it already acts as a router and can serve the office with the controls you need. Use it as the one router for a simple office, then add a switch for wired devices if needed. If you need a separate guest network or stronger controls, ask the ISP whether the box can pass the internet service to your own router without running two routers in a row.';
    }

    if (has(r'\bswitch(?:es)?\b') &&
        has(r'\b(?:spare|extra|free)\s+ports?\b')) {
      return 'Start by counting wired desks, printers, access points, phones that need their own network jack, and uplinks. Choose a switch with a few spare ports rather than buying exactly enough for today. If phones or access points draw power over Ethernet, count those ports and the switch’s power budget too.';
    }

    if (has(r'\b(?:ethernet|network)\s+cables?\b') &&
        has(r'\b(?:desk|desks|under|run|room)\b')) {
      return 'For wired desks, Cat6 Ethernet is a sensible default. For a permanent run, use cable rated for the installation space, terminate it neatly, label both ends, and keep it away from power interference. Short factory-made patch cables work well from wall jacks to desks.';
    }

    if (has(r'\boffices?\b|\bdesk(?:s)?\b') &&
        has(r'\bfloors?\b') &&
        has(r'\b(?:design|layout|cabinet|switch|run)\b')) {
      return 'Use one router at the internet handoff. A central switch is the simplest design if the Ethernet routes to every desk are practical. A switch on each floor can simplify cabling if the floor runs are long or crowded. Check routes between floors, desk count and wiring capacity before deciding; a second floor does not itself require a second router.';
    }

    if (has(r'\bprinters?\b') &&
        has(r'\b(?:shared?|sharing|all (?:office )?pcs|access from)\b') &&
        !has(r'\b(?:won.t|fails?|error|disconnected|not working)\b')) {
      return 'Wire the shared printer to the staff switch if you can. Give it a stable address, preferably a DHCP reservation, then add it from each staff computer using its supported network-printing method. Keep printing off guest Wi-Fi, and test one staff print job before rolling it out.';
    }

    if (has(r'\b(?:laptops?|computers?|devices?)\b') &&
        has(r'\b(?:ip )?address(?:es)?\b') &&
        has(
          r'\b(?:automatic(?:ally)?|without typing|without setting|without entering)\b',
        )) {
      return 'That is DHCP. Configure the router or another single DHCP service to lend IP addresses on that network. A new laptop set to obtain an address automatically can then get its IP address, subnet mask, default gateway and DNS settings without anyone typing them.';
    }
    return null;
  }
}
