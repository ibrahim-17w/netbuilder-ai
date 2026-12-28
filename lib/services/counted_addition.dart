/// A deliberately small grammar for a single additive network edit.
/// It never treats a description, a question, or a total as an addition.
abstract final class CountedAddition {
  static const _words = {
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'اثنين': 2,
    'اتنين': 2,
    'تنين': 2,
    'ثلاثة': 3,
    'تلاتة': 3,
    'اربعة': 4,
    'خمسة': 5,
  };
  static const _kinds = {
    'pc': 'pc',
    'pcs': 'pc',
    'computer': 'pc',
    'computers': 'pc',
    'كمبيوتر': 'pc',
    'كمبيوترات': 'pc',
    'حاسوب': 'pc',
    'حواسيب': 'pc',
    'switch': 'switch',
    'switches': 'switch',
    'سويتش': 'switch',
    'سويتشات': 'switch',
    'مبدل': 'switch',
    'مبدلات': 'switch',
    'router': 'router',
    'routers': 'router',
    'راوتر': 'router',
    'راوترات': 'router',
    'موجه': 'router',
    'موجهات': 'router',
    'server': 'server',
    'servers': 'server',
    'سيرفر': 'server',
    'سيرفرات': 'server',
    'خادم': 'server',
    'خوادم': 'server',
  };
  static String _fold(String s) => s
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064b-\u0652\u0640]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
        final u = m[0]!.codeUnitAt(0);
        return (u - (u >= 0x6f0 ? 0x6f0 : 0x660)).toString();
      })
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(RegExp(r'[.!]$'), '')
      .trim();
  static int? _count(String s) {
    final n =
        _words[s] ??
        (RegExp(r'^[1-9]\d{0,2}$').hasMatch(s) ? int.tryParse(s) : null);
    return n;
  }

  static final _command = RegExp(
    r'^(?:(?:please|لو سمحت|من فضلك) )?(?:add|ad|اضف|ضيف|زيد) (.+)$',
  );
  static ({int count, String? kind, bool arabic})? _read(String input) {
    final f = _fold(input);
    final match = _command.firstMatch(f);
    if (match == null) return null;
    final tail = match[1]!.replaceFirst(
      RegExp(r' (?:please|لو سمحت|من فضلك)$'),
      '',
    );
    final tok = tail.split(' ');
    final n = _count(tok.first);
    if (n == null) return null;
    final rest = tok.skip(1).join(' ');
    final ar = RegExp(r'[\u0600-\u06ff]').hasMatch(f);
    if (rest.isEmpty ||
        const {'more', 'more of them', 'كمان', 'زيادة'}.contains(rest)) {
      return (count: n, kind: null, arabic: ar);
    }
    final kind =
        _kinds[rest
            .replaceFirst(RegExp(r'^more '), '')
            .replaceFirst(RegExp(r' (?:more|كمان|اضافية|اضافيين)$'), '')];
    if (kind == null) return null;
    return (count: n, kind: kind, arabic: ar);
  }

  static ({String kind, bool arabic})? _missingCount(String text) {
    final folded = _fold(text);
    // The same trailing courtesy that a counted edit accepts must not turn
    // an uncounted plural into the legacy parser's implicit single add.
    final tail = _command
        .firstMatch(folded)
        ?.group(1)
        ?.replaceFirst(RegExp(r' (?:please|لو سمحت|من فضلك)$'), '');
    if (tail == null) return null;
    // Only explicit plurality: "add a router" remains an ordinary single add.
    final plural =
        RegExp(r'^(?:more|كمان) (.+)$').firstMatch(tail)?.group(1) ??
        RegExp(r'^(.+) (?:كمان|اضافية)$').firstMatch(tail)?.group(1);
    if (plural == null) return null;
    final kind = _kinds[plural];
    return kind == null
        ? null
        : (kind: kind, arabic: RegExp(r'[\u0600-\u06ff]').hasMatch(folded));
  }

  static String? clarification(String text) {
    final missing = _missingCount(text);
    if (missing != null) {
      const english = {
        'pc': 'PCs',
        'switch': 'switches',
        'router': 'routers',
        'server': 'servers',
      };
      const arabic = {
        'pc': 'الحواسيب',
        'switch': 'السويتشات',
        'router': 'الراوترات',
        'server': 'الخوادم',
      };
      return missing.arabic
          ? 'كم عدد ${arabic[missing.kind]} التي تريد إضافتها؟ لم تتغير الشبكة.'
          : 'How many ${english[missing.kind]} should I add? The network has not changed.';
    }
    final c = _read(text);
    if (c == null || c.kind != null) return null;
    return c.arabic
        ? 'ما نوع الأجهزة التي تريد إضافتها؟ العدد: ${c.count}. اختر حواسيب أو سويتشات أو راوترات أو خوادم. لم تتغير الشبكة.'
        : 'Which devices should I add? Quantity: ${c.count}. Reply with PCs, switches, routers, or servers. The network has not changed.';
  }

  static String? canonical(
    String text,
    String previousQuestion,
    String previousAnswer,
  ) {
    final c = _read(text);
    if (c != null && c.kind != null) return 'add ${c.count} ${c.kind}';
    final filledCount = _count(_fold(text));
    if (filledCount != null) {
      final missing = _missingCount(previousQuestion);
      if (missing != null &&
          previousAnswer.trim() == clarification(previousQuestion)) {
        return 'add $filledCount ${missing.kind}';
      }
    }
    final kind = _kinds[_fold(text)];
    if (kind == null) return null;
    final prior = _read(previousQuestion);
    if (prior == null ||
        prior.kind != null ||
        previousAnswer.trim() != clarification(previousQuestion)) {
      return null;
    }
    return 'add ${prior.count} $kind';
  }

  static int? quantity(String text) => _count(_fold(text));

  static bool isSlotReply(String text) =>
      quantity(text) != null || _kinds.containsKey(_fold(text));

  static const canceledEnglish =
      'Addition canceled. The network has not changed.';
  static const canceledArabic = 'تم إلغاء الإضافة. لم تتغير الشبكة.';

  static bool wasCanceled(String answer) =>
      const {canceledEnglish, canceledArabic}.contains(answer.trim());

  static bool reviewRequested(String text) =>
      const {'review addition', 'راجع الاضافة'}.contains(_fold(text));

  static bool cancelRequested(String text) => const {
    'cancel',
    'cancel addition',
    'never mind',
    'الغ',
    'الغاء الاضافة',
  }.contains(_fold(text));

  static bool usesArabic(String text) =>
      RegExp(r'[\u0600-\u06ff]').hasMatch(text);

  static ({int? count, String? kind})? previewDraft(String text) {
    final read = _read(text);
    if (read != null) return (count: read.count, kind: read.kind);
    final missing = _missingCount(text);
    return missing == null ? null : (count: null, kind: missing.kind);
  }

  static ({int? count, String? kind})? pendingDraft(
    String question,
    String answer,
  ) {
    if (answer.trim().isEmpty || answer.trim() != clarification(question)) {
      return null;
    }
    return previewDraft(question);
  }

  static bool arabicRepeat(String text) => RegExp(
    r'^(?:(?:لو سمحت|من فضلك) )?(?:(?:عيد|اعد|كرر|ترجم|اشرح)(?: (?:الجواب|الشرح|هالشرح|جوابك|كلامك|الكلام))? )?(?:بالعربي|بالعربية)(?: (?:لو سمحت|من فضلك))?[؟?]?$',
  ).hasMatch(_fold(text));
}
