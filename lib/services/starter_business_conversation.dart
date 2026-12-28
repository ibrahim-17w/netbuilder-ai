import '../models/chat_message.dart';

/// Read-only requirements gathering for someone who has not asked for a lab.
/// A current user command is the only way this produces a local draft brief.
class StarterBusinessConversation {
  static const marker = 'Starter network:';
  static const _staffQuestion = 'How many people will work there?';
  static const _guestQuestion =
      'How many guests will use Wi-Fi at the busiest time?';
  static final _bareCount = RegExp(r'^[1-9][0-9]{0,6}[.]?$');
  static final _unclearConsent = RegExp(
    r'^(?:yes|sure|go ahead|build it|do it)[.!]?$',
  );
  static final _opening = RegExp(
    r"\b(?:i(?:'m| am) |we(?:'re| are) )?(?:starting|opening|setting up|getting started with)\b.{0,50}\b(company|business|office|shop|store|cafe|clinic|restaurant|salon)\b",
  );
  static final _asks = RegExp(
    r'\b(?:what (?:do (?:i|we)|stuff|gear|network(?:ing)?|equipment|hardware|should)|which (?:gear|equipment|hardware)|get online)\b',
  );
  static final _build = RegExp(
    r'^(?:(?:yes|okay|ok)[, ]+)?(?:please )?(?:build|make|create) (?:a|the|this) starter (?:plan|lab|design)[.!]?$',
  );
  static final _preview = RegExp(
    r'^(?:show(?: me)?|preview|outline) (?:a|the|this) (?:starter|basic) (?:plan|lab|design|layout)[.!?]?$',
  );
  static final _noBuild = RegExp(
    r"\b(?:keep it as advice|just advice|advice only|don't build|do not build|hold off|not ready to build)\b",
  );
  static final _staff = RegExp(
    r'\b(\d{1,7})\s+(?:employees?|staff|workers?|people|users?|desks?)\b',
  );
  static final _guests = RegExp(
    r'\b(\d{1,7})\s+(?:guests?|customers?|visitors?)\b',
  );
  static final _sites = RegExp(
    r'\b(one|two|three|four|five|\d{1,4})\s+(?:[a-z-]+\s+)?(?:offices?|locations?|sites?|branches?|shops?|cafes?|stores?|clinics?)\b',
  );
  static final _floors = RegExp(
    r'\b(one|two|three|four|five|\d{1,4})\s+(?:separate\s+)?floors?\b',
  );
  static final _guestMention = RegExp(r'\b(?:guest|visitor|customer)s?\b');
  static final _noGuestWifi = RegExp(
    r'\b(?:no|without|do not need|don.t need)\s+(?:guest|visitor|customer)s?\s+(?:wi-?fi|wireless)\b',
  );
  static final _perSite = RegExp(
    r'\b(\d{1,7})(?:\s+(?:people|employees|staff))?\s+(?:at|in|per)\s+(?:each\s+)?(?:office|site|branch|location)\b',
  );
  static final _privacy = RegExp(
    r'\b(?:till|cash register|payments?|checkout|pos)\b',
  );
  static final _wireless = RegExp(r'\b(?:wi-?fi|wireless)\b');
  static final _noWifi = RegExp(
    r'\b(?:no|without|do not need|don.t need)\s+(?:wi-?fi|wireless)\b',
  );
  static final _acks = RegExp(
    r'^(?:ok|okay|thanks|thank you|okay, thanks|ok, thanks)[.!]?$',
  );

  static String _clean(String text) =>
      text.trim().toLowerCase().replaceAll('’', "'").replaceAll('é', 'e');

  static String? _kind(String text) {
    final match = _opening.firstMatch(text);
    if (match == null || !_asks.hasMatch(text.substring(match.start))) {
      return null;
    }
    return match[1];
  }

  static String _asExpectedAnswer(String text, String? previousReply) {
    if (!_bareCount.hasMatch(text) ||
        previousReply?.startsWith(marker) != true) {
      return text;
    }
    final n = text.replaceFirst(RegExp(r'[.]$'), '');
    if (previousReply!.contains(_staffQuestion)) return '$n people';
    if (previousReply.contains(_guestQuestion)) return '$n guests';
    return text;
  }

  /// A direct request for a new business network can still be incomplete.
  /// Do not turn a staff count into a device count or offer a build action.
  static String? _missingStartupEquipment(String current) {
    if (current.length > 300 ||
        current.contains('\n') ||
        RegExp(
          r'\b(?:export|save|deploy|configure|cli|packet tracer|gns3)\b|احفظ|صدّر|اضبط|أوامر',
        ).hasMatch(current)) {
      return null;
    }
    const digits = r'[\d\u0660-\u0669\u06f0-\u06f9]';
    if (RegExp(
      digits +
          r'+\s+(?:wired\s+)?(?:computers?|pcs?|laptops?|devices?)\b|' +
          digits +
          r'+\s+(?:كمبيوتر|حاسوب|جهاز|أجهزة|آلات)',
    ).hasMatch(current)) {
      return null;
    }
    final enBuild = RegExp(
      r'^(?:please\s+)?(?:build|create|make|set up)\s+(?:(?:a|the|my|our)\s+)?(?:network|netwrk)\s+for\s+(?:(?:my|our|the|a|an|new|small)\s+){0,3}(?:shop|office|business|company|cafe|clinic)\b',
    ).hasMatch(current);
    final enUnclear = RegExp(
      r"\b(?:don['’]?t know|do not know|not sure|haven['’]?t counted)\b.{0,50}\b(?:computers?|pcs?|laptops?|devices?)\b",
    ).hasMatch(current);
    if (enBuild && enUnclear) {
      return 'The staff and room details help, but I won’t guess the equipment. What will connect, and roughly how many devices need a network cable? A rough list of computers, printers, or tills is enough to start. No plan was created.';
    }
    final arBuild = RegExp(
      r'^(?:اعملي|اعمل لي|اعمل|أنشئ|انشئ|صمم)\s+(?:لي\s+)?(?:الشبكة|الشبكه|شبكة)\s+(?:للمحل|للمكتب|للشركة|للمقهى|للعيادة)',
    ).hasMatch(current);
    final arUnclear = RegExp(
      r'(?:ما بعرف|مو عارف|ماني متأكد|ما منعرف).{0,55}(?:كمبيوتر|جهاز|أجهزة|آلات)',
    ).hasMatch(current);
    if (arBuild && arUnclear) {
      return 'عدد العاملين والغرف بيساعد، بس ما رح خمّن عدد الأجهزة. شو الأجهزة اللي بدها تتوصل، وقديش جهاز بدّه كبل شبكة؟ تقدير بسيط للكمبيوترات أو الطابعات أو الكاشات بيكفي كبداية. ما انعمل أي مخطط.';
    }
    return null;
  }

  static const _wiredAdviceMarker = 'Wired office advice:';
  static const _wiredAdviceMarkerAr = 'تجهيز المكتب السلكي:';
  static final _wiredPc = RegExp(
    r'\b([1-9]\d{0,2})\s+wired\s+(?:pcs?|computers?)\b|'
    r'([1-9]\d{0,2})\s+كمبيوتر(?:ات)?\s+(?:عالكبل|عالكابل|بكبل|بكابل|سلكي(?:ة|ات)?)',
  );
  static final _wiredGearQuestion = RegExp(
    r'\bwhat\s+(?:(?:network|netwrok|networking)\s+)?(?:gear|equipment|hardware)'
    r'\s+(?:(?:do|will)\s+(?:i|we)\s+need|should\s+(?:i|we)\s+buy)\s*\?|'
    r'شو\s+(?:ال)?معد(?:ات|ت)\s+(?:اللي|الي)\s+ب(?:حتاج|دي)ها\s*[؟?]',
  );
  static final _wiredShare = RegExp(
    r'\b(?:people|workers|staff|employees)\s+share\b|موظف\s+بيتشاركوا',
  );
  static final _wiredHold = RegExp(
    r"\b(?:don't|do not)\s+build\b|لا\s+(?:تعمل|تبني)\s+(?:مخطط|شبكة|الشبكة)",
  );
  static final _wiredCorrection = RegExp(r'^(?:small\s+)?correction\b|^تصحيح');
  static final _wiredConsent = RegExp(
    r'^(?:now\s+build\s+that|build\s+the\s+starter\s+plan|'
    r'هل[اأ]\s+اعمل\s+الشبكة\s+هيك)[.!]?$',
  );

  static String _localWiredDigits(String t) =>
      t.replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (m) {
        final digit = m[0]!.codeUnitAt(0);
        return (digit >= 0x06f0 ? digit - 0x06f0 : digit - 0x0660).toString();
      });

  static int? _wiredCount(String text) {
    final m = _wiredPc.firstMatch(text);
    return int.tryParse(m?[1] ?? m?[2] ?? '');
  }

  static ({String? reply, String? buildBrief, List<String> actions})?
  _knownWiredAdvice(
    String current,
    List<ChatMessage> turns,
    bool hasStandingPlan,
  ) {
    final clean = _localWiredDigits(current);
    var count = _wiredCount(clean);
    final start =
        count != null &&
        _wiredShare.hasMatch(clean) &&
        _wiredGearQuestion.hasMatch(clean) &&
        !RegExp(
          r'\b(?:build|generate|export|create|draw)\b|اعمل\s+الشبكة|صدّر',
        ).hasMatch(clean);
    final last = turns.lastOrNull;
    final priorAr =
        last != null &&
        !last.isUser &&
        last.text.startsWith(_wiredAdviceMarkerAr);
    final ongoing =
        priorAr ||
        (last != null &&
            !last.isUser &&
            last.text.startsWith(_wiredAdviceMarker));
    final correction =
        ongoing &&
        _wiredCorrection.hasMatch(clean) &&
        _wiredHold.hasMatch(clean) &&
        count != null;
    final consent = ongoing && _wiredConsent.hasMatch(clean);
    if (!start && !correction && !consent) return null;
    final ar = priorAr || RegExp(r'[\u0600-\u06ff]').hasMatch(clean);
    if (consent) {
      final prior = turns.reversed.where((t) => t.isUser).firstOrNull;
      if (prior != null) {
        count = _wiredCount(_localWiredDigits(_clean(prior.text)));
      }
      if (count == null || hasStandingPlan) {
        return (
          reply: ar
              ? 'المخطط الحالي ما تغيّر. حدّد إذا بدك مخطط جديد بوضوح.'
              : 'I left the current plan unchanged. Tell me if you want a separate plan.',
          buildBrief: null,
          actions: const [],
        );
      }
      return (
        reply: null,
        buildBrief:
            'Build an office network with $count PCs, one switch and one router.',
        actions: const [],
      );
    }
    final ports = count! + 1;
    return (
      reply: ar
          ? '$_wiredAdviceMarkerAr احسب على $count كمبيوتر عالكبل. بدك راوتر للإنترنت وسويتش فيه '
                '$ports منافذ على الأقل للأجهزة ووصلة الراوتر، قبل الطابعات والواي فاي. ما عملت مخطط.'
          : '$_wiredAdviceMarker Size from the $count wired PCs, not the staff count. Allow at least $ports '
                'switch ports for the PCs and router uplink, before any printers or Wi-Fi access points. No network or file was created.',
      buildBrief: null,
      actions: const [],
    );
  }

  static ({String? reply, String? buildBrief, List<String> actions})? handle({
    required String text,
    required Iterable<ChatMessage> history,
    required bool hasStandingPlan,
  }) {
    final current = _clean(text);
    final opener = _kind(current);
    final turns = history.toList();
    final wired = _knownWiredAdvice(current, turns, hasStandingPlan);
    if (wired != null) return wired;
    final last = turns.lastOrNull;
    final continuing =
        last != null && !last.isUser && last.text.startsWith(marker);
    if (opener == null && !continuing) {
      if (hasStandingPlan) return null;
      final clarification = _missingStartupEquipment(current);
      return clarification == null
          ? null
          : (reply: clarification, buildBrief: null, actions: const []);
    }

    final notes = _StarterFacts();
    if (opener != null) {
      notes.kind = opener;
    } else {
      final start = turns.lastIndexWhere(
        (m) => m.isUser && _kind(_clean(m.text)) != null,
      );
      if (start < 0 || turns.length - start > 24) return null;
      notes.kind = _kind(_clean(turns[start].text))!;
      String? priorReply;
      for (final msg in turns.skip(start)) {
        if (msg.isUser) {
          notes.read(_asExpectedAnswer(_clean(msg.text), priorReply));
          priorReply = null;
        } else {
          priorReply = msg.text;
        }
      }
    }
    final changed = notes.read(
      _asExpectedAnswer(current, opener == null ? last?.text : null),
    );
    final preview =
        _preview.hasMatch(current) || _unclearConsent.hasMatch(current);
    final build = _build.hasMatch(current);
    if (opener == null &&
        !changed &&
        !preview &&
        !build &&
        !_noBuild.hasMatch(current) &&
        !_acks.hasMatch(current)) {
      return null;
    }
    if (_noBuild.hasMatch(current) || _acks.hasMatch(current)) {
      return (
        reply:
            '$marker We can keep this as advice. No network or file was created.',
        buildBrief: null,
        actions: const [],
      );
    }

    if (build && hasStandingPlan) {
      return (
        reply:
            '$marker Your existing plan is unchanged. Start a separate chat to make a new starter plan.',
        buildBrief: null,
        actions: const [],
      );
    }
    if (build &&
        notes.isSingleSite &&
        notes.staff != null &&
        notes.staff! > 0 &&
        notes.staff! <= 400 &&
        (notes.floors == null || (notes.floors! > 0 && notes.floors! <= 40)) &&
        !notes.guestFocused &&
        !notes.privateTill) {
      // Do not forward user prose as instructions; serialize only recognized
      // bounded facts. "Plan" is not consent to export a file.
      return (
        reply: null,
        buildBrief:
            'Build a ${notes.kind} network for ${notes.staff} employees on ${notes.floors ?? 1} floors.'
            ' ${notes.wifi == false ? 'No Wi-Fi.' : ''}',
        actions: const [],
      );
    }
    final basic = notes.guestFocused
        ? 'Start with an internet router and wired wi-fi access points. Keep the guest Wi-Fi separate from the till, printers, and staff devices; add a managed switch if those devices or access points need wired connections.'
        : 'Start with an internet connection and a router/firewall. Add a switch for wired desks and shared printers. ${notes.wifi == false ? 'With no Wi-Fi requested, leave access points out.' : 'Add wired Wi-Fi access points only where staff or guests need wireless coverage.'}';
    final facts = <String>[
      if (notes.staff != null) '${notes.staff} staff',
      if (notes.guests != null) '${notes.guests} guests',
      if (notes.sites != null)
        notes.isSingleSite
            ? 'one physical location'
            : '${notes.sites} offices/sites',
      if (notes.floors != null)
        '${notes.floors} floors at the stated locations',
      if (notes.perSite != null) '${notes.perSite} per office stated',
    ];
    final followups = <String>[
      if (notes.sites != null && !notes.isSingleSite)
        'For multiple offices, confirm the headcount at each office, whether each has its own internet, and whether they must connect. I won’t guess a one-office plan.'
      else if (notes.sites == null)
        'Will this be in one physical location or several?',
      if (notes.guestFocused && notes.guests == null)
        _guestQuestion
      else if (!notes.guestFocused && notes.staff == null)
        _staffQuestion,
      if ((notes.staff != null && notes.staff! > 400) ||
          (notes.floors != null && notes.floors! > 40))
        'Split this larger layout by office or team before choosing a starter design.',
      if (build && (notes.guestFocused || notes.privateTill))
        'Before building a guest or payment network, list the staff and payment devices and confirm what guests may reach. The safe starter layout is advice only.',
    ];
    final ready =
        notes.staff != null &&
        notes.staff! > 0 &&
        notes.staff! <= 400 &&
        (notes.floors == null || (notes.floors! > 0 && notes.floors! <= 40)) &&
        notes.isSingleSite &&
        !notes.guestFocused &&
        !notes.privateTill &&
        !hasStandingPlan;
    final reply = [
      '$marker $basic',
      if (facts.isNotEmpty) 'What I have so far: ${facts.join(', ')}.',
      ...followups,
      if (ready)
        'I can draft a local lab next with one example PC per employee.',
      'No network or file was created.',
    ].join('\n\n');
    return (
      reply: reply,
      buildBrief: null,
      actions: [if (ready) 'Build the starter plan'],
    );
  }
}

class _StarterFacts {
  String kind = 'office';
  int? staff;
  int? guests;
  int? sites;
  int? perSite;
  int? floors;
  bool? wifi;
  bool wantsGuestWifi = false;
  bool privateTill = false;
  bool get isSingleSite => sites == 1;
  bool get guestFocused =>
      const {'cafe', 'restaurant'}.contains(kind) ||
      guests != null ||
      wantsGuestWifi ||
      privateTill;

  bool read(String text) {
    final headcount = StarterBusinessConversation._staff.firstMatch(text);
    final visitorCount = StarterBusinessConversation._guests.firstMatch(text);
    final siteCount = StarterBusinessConversation._sites.firstMatch(text);
    final floorCount = StarterBusinessConversation._floors.firstMatch(text);
    final perPlace = StarterBusinessConversation._perSite.firstMatch(text);
    final privacy =
        StarterBusinessConversation._privacy.hasMatch(text) &&
        RegExp(r'\b(?:private|separate|isolate|staff only)\b').hasMatch(text);
    final wireless = StarterBusinessConversation._wireless.hasMatch(text);
    // Questions are not facts: "what if we had 12 employees?" does not
    // silently authorize an estimate or replace a confirmed headcount.
    if (text.endsWith('?') ||
        StarterBusinessConversation._noBuild.hasMatch(text)) {
      return false;
    }
    if (headcount != null) staff = int.tryParse(headcount[1]!);
    if (visitorCount != null) guests = int.tryParse(visitorCount[1]!);
    if (siteCount != null) {
      sites =
          const {
            'one': 1,
            'two': 2,
            'three': 3,
            'four': 4,
            'five': 5,
          }[siteCount[1]] ??
          int.tryParse(siteCount[1]!);
    }
    if (perPlace != null) perSite = int.tryParse(perPlace[1]!);
    if (floorCount != null) {
      floors =
          const {
            'one': 1,
            'two': 2,
            'three': 3,
            'four': 4,
            'five': 5,
          }[floorCount[1]] ??
          int.tryParse(floorCount[1]!);
    }
    if (wireless && StarterBusinessConversation._guestMention.hasMatch(text)) {
      wantsGuestWifi = !StarterBusinessConversation._noGuestWifi.hasMatch(text);
    }
    if (wireless && !text.contains('not sure')) {
      wifi = !StarterBusinessConversation._noWifi.hasMatch(text);
    }
    privateTill = privateTill || privacy;
    return [
          headcount,
          visitorCount,
          siteCount,
          floorCount,
          perPlace,
        ].any((match) => match != null) ||
        wireless ||
        privacy;
  }
}
