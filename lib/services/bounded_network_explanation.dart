/// Specific read-only concept and managed-access answers, never actions.
class BoundedNetworkExplanation {
  static String? answer(String raw, {required bool arabic}) {
    final t = raw.toLowerCase();
    bool has(String pattern) => RegExp(pattern).hasMatch(t);
    final oneQuestion = has(
      r'\bone (?:specific|targeted) question\b|\bask the (?:installer|person in charge)\b|سؤال (?:واحد|محدد)|اسأل المسؤول',
    );
    final concept = has(
      r'\b(?:difference between|differences between|how (?:is|does)|teach|explain|learn)\b|(?:الفرق|بشرح|بفهم|بيفيد|تشرح)',
    );
    final hub = has(r'\b(?:hub|hbu)\b|هب|هاب');
    final switchDevice = has(r'\b(?:switch\w*|swtich\w*)\b|سويتش|سوتش');
    final router = has(r'\b(?:router|routr|rouetr)\b|راوتر|رواتر');
    final office = has(
      r'\b(?:office|workplace|company|corporate)\b|مكتب|الشركة',
    );
    final home = has(
      r'\b(?:at home|from home|remote(?:ly)?)\b|بالبيت|من البيت|عن بعد',
    );
    final privateService = has(
      r'\b(?:private|internal|company network) (?:network|netwrok|only|service|only access)\b|\bprivate (?:network|netwrok)\b|الشبك[ةه] الخاصة|الشبك[ةه] الداخلية|الخدمة الداخلية',
    );
    // Treat only quoted action text as data; a separate real action is not this reply's scope.
    final unquoted = t
        .replaceAll(
          RegExp(
            r"\b(?:not to|do not|don't|never) (?:create|build|generate|export) (?:a|the|any) (?:simulator )?(?:file|plan)\b",
          ),
          ' ',
        )
        .replaceAll(
          RegExp(
            r'''[\u201C"\u00AB\u2018][^\u201D"\u00BB\u2019\n]+[\u201D"\u00BB\u2019]''',
          ),
          ' ',
        )
        .replaceAll(RegExp(r"\B'[^'\n]+'\B"), ' ');
    if (RegExp(
      r'\b(?:then|also|and) (?:please )?(?:build|export|generate|configure|create)\b|\b(?:please |now )?(?:build|export|generate|configure|create) (?:a|an|the|my|our|it)\b|(?:وبعدين|وكمان|هلأ) (?:صدّر|صدر|اعمل|ابني)',
    ).hasMatch(unquoted)) {
      return null;
    }
    if (office && home && privateService) {
      if (has(
        r'\b(?:bypass|evade|steal|without permission)\b|تجاوز الحماية|دون إذن',
      )) {
        return null;
      }
      if (oneQuestion) {
        return arabic
            ? 'هالخدمة ممكن تكون محصورة بشبكة الشركة الداخلية. اسأل مسؤول تقنية المعلومات: ما الـVPN الرسمي أو طريقة الوصول عن بُعد المعتمدة لهالخدمة من لابتوب الشركة؟'
            : 'The service may be limited to the company’s private network. Ask IT: Which approved company VPN or remote-access method should I use for this service from my company laptop?';
      }
      return arabic
          ? 'اشتغال الخدمة بالمكتب وظهور رسالة «الشبكة الخاصة» بالبيت بيرجّح إنها خدمة داخلية، مو إنّ الإنترنت بالبيت عطلان. راجع تعليمات الشركة أو اسأل مسؤول تقنية المعلومات عن الـVPN الرسمي أو بوابة الوصول المعتمدة، وتأكد إن حسابك وجهازك مخوّلين. ما تغيّر الإعدادات أو تستخدم VPN شخصي.'
          : 'Working at the office but showing “private network only” at home suggests an internal service, not a home internet fault. Check company instructions or ask IT which company-managed VPN or approved remote-access portal supports it, and whether your account and laptop are authorized. Don’t use a personal VPN or change settings.';
    }
    if (!concept || !switchDevice || (hub == router)) return null;
    if (hub) {
      final base = arabic
          ? 'الـHub بيكرّر الإشارة على كل المنافذ التانية. السويتش بيتعلّم عناوين MAC وبيوجّه البيانات للمنفذ المقصود لما يكون العنوان معروف. رسمة الهب بتنفع لشرح التوصيلات، بس ما بتشرح سلوك السويتش؛ راجع الرسم أو موديل الجهاز من الملصق الخارجي بدون تغيير الإعدادات.'
          : 'A hub repeats the signal out every other port. A switch learns MAC addresses and sends a known destination’s traffic only to its intended port. A hub diagram can teach wiring, not that switching behavior. Check the diagram legend or the existing device’s outside model label without changing settings.';
      if (!oneQuestion) return base;
      return arabic
          ? 'الهب بيكرّر الإشارة على كل المنافذ التانية؛ السويتش بيتعلّم عناوين MAC وبيوجّه البيانات للمنفذ المقصود. اسأل المسؤول: الجهاز بالرسم هب فعلي ولا سويتش بيتعلّم عناوين MAC؟'
          : 'A hub repeats traffic to every other port; a switch learns MAC addresses and forwards known destinations to their intended ports. Ask the installer: Is the device in the diagram a hub or a switch that learns MAC addresses?';
    }
    if (oneQuestion) {
      return arabic
          ? 'السويتش بيربط الأجهزة ضمن نفس الشبكة المحلية، والراوتر بيربط شبكات مختلفة. اسأل المسؤول: أي جهاز بالمكتب بيربط الشبكة المحلية بالإنترنت؟'
          : 'A switch connects devices within the same local network; a router connects separate networks. Ask the installer: Which device in our office connects the local network to the internet?';
    }
    return arabic
        ? 'السويتش بيربط أجهزة المكتب ضمن نفس الشبكة المحلية، متل الكمبيوترات والطابعة. الراوتر بيربط الشبكة المحلية بشبكة تانية، متل الإنترنت. الجهاز الواحد ممكن يجمع الوظيفتين؛ راجع الرسم أو الملصق بدون تغيير الإعدادات.'
        : 'A switch connects devices within the same local network, such as office computers and a printer. A router connects separate networks, such as that local network and the internet. One box can do both jobs. You can check the diagram or the labels without changing anything.';
  }
}
