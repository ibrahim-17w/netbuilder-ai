/// Arabic social words: greetings, thanks and acknowledgements.
///
/// Arabic is written with many one-letter look-alikes (ب/ت/ث, ح/ج/خ,
/// ر/ز, س/ش, ...), so a single wrong key turns "مرحبا" into "مرجبا".
/// The planner used to read that typo as a lab brief and invent a default
/// 1-router + 1-switch plan. This class repairs the common typos and
/// recognises the result as conversation, so a greeting stays a greeting.
///
/// The repair is deliberately narrow: only whole social words are matched,
/// and the fuzzy step only compares a word against a greeting word of the
/// same length. A real brief ("2 routers", "شبكة") never matches.
class ArabicSocialWords {
  const ArabicSocialWords._();

  /// Canonical greetings, already normalised (see [normalize]).
  static const Set<String> greetings = {
    'مرحبا',
    'مرحبتين',
    'اهلا',
    'هلا',
    'اهلين',
    'السلام عليكم',
    'السلام عليكم ورحمه الله',
    'السلام عليكم ورحمه الله وبركاته',
    'صباح الخير',
    'مساء الخير',
    'صباح النور',
    'مساء النور',
    'حياك',
    'حياكم',
    'هاي',
    'هالو',
    'تحياتي',
  };

  /// Canonical thanks and acknowledgements.
  static const Set<String> thanks = {
    'شكرا',
    'مشكور',
    'مشكوره',
    'يعطيك العافيه',
    'الله يعافيك',
    'تسلم',
    'تسلمين',
    'جزاك الله خير',
    'تمام',
    'تمام التمام',
    'اوكي',
    'اوك',
  };

  /// Whole-word repairs for the typos users actually type. Keys are
  /// normalised, so "مرحباً" and "مرحبا" share one entry.
  static const Map<String, String> _repairs = {
    'مرجبا': 'مرحبا',
    'مرجبه': 'مرحبا',
    'مرحبه': 'مرحبا',
    'مرخبا': 'مرحبا',
    'مرهبا': 'مرحبا',
    'مرحب': 'مرحبا',
    'مرحبتين': 'مرحبتين',
    'اهلن': 'اهلا',
    'اهلين': 'اهلا',
    'هلين': 'هلا',
    'هلاو': 'هلا',
    'السلام عليك': 'السلام عليكم',
    'شكرن': 'شكرا',
    'شكرا لك': 'شكرا',
    'مشكورين': 'مشكور',
    'يعطيك العافيه': 'يعطيك العافيه',
    'تسلمين': 'تسلمين',
  };

  /// Words that are too common to fuzzy-match safely.
  static const Set<String> _fuzzyBlocklist = {
    'مرحله',
    'مرض',
    'مرسل',
    'مركز',
    'هلال',
    'هلاك',
  };

  /// Social words that may sit next to a greeting or thanks without
  /// changing it: address forms ("يا شباب"), intensifiers ("والله") and
  /// softeners ("جزيلا"). "مرحبا يا شباب" and "شكرا جزيلا" used to parse as
  /// briefs because only the greeting word itself was known.
  static const Set<String> _socialFillers = {
    'يا',
    'بك',
    'بيك',
    'فيك',
    'والله',
    'بالله',
    'وسهلا',
    'جميعا',
    'جميعكم',
    'اجمعين',
    'شباب',
    'جماعه',
    'اخوان',
    'اخي',
    'اختي',
    'صديقي',
    'صديقتي',
    'حبيبي',
    'كابتن',
    'مدير',
    'استاذ',
    'استاذه',
    'فريق',
    'غالي',
    'خوي',
    'جزيلا',
    'التمام',
  };

  static final RegExp _diacritics = RegExp(r'[\u064B-\u0652\u0670\u0640]');
  static final RegExp _spaces = RegExp(r'\s+');
  static final RegExp _edgePunctuation = RegExp(
    r'^[\s.,!?؟،؛;:]+|[\s.,!?؟،؛;:]+$',
  );

  /// Strips diacritics and tatweel, and folds the alef/ta/ya variants so
  /// "مرحباً", "مرحبا" and "مرحبـا" compare equal. Surrounding punctuation
  /// goes too, so "مرحبا!!!" is the same word as "مرحبا".
  static String normalize(String text) {
    var t = text.replaceAll(_diacritics, '');
    t = t
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي');
    var folded = t.trim().replaceAll(_spaces, ' ');
    // A held key repeats the last letter: "مرحباااا" is still "مرحبا".
    folded = folded.replaceAllMapped(RegExp(r'(.)\1{2,}'), (m) => m[1]!);
    folded = folded.replaceAll(_edgePunctuation, '');
    return _repairs[folded] ?? folded;
  }

  /// Removes social fillers, and the word that follows "يا".
  static String _dropFillers(String normalized) {
    final words = normalized.split(' ');
    final kept = <String>[];
    var skipNext = false;
    for (final word in words) {
      if (skipNext) {
        skipNext = false;
        continue;
      }
      if (word == 'يا') {
        // "يا هلا" opens with the address word; the greeting follows it.
        if (kept.isNotEmpty) skipNext = true;
        continue;
      }
      if (_socialFillers.contains(word)) continue;
      kept.add(word);
    }
    return kept.join(' ');
  }

  /// True when the whole message is a greeting, with or without a typo.
  ///
  /// Each word may be one edit away from the greeting word in the same
  /// place, so "مرجبا", "مرحباا" and "صباح الخيرر" all count. A message
  /// with more words than the greeting is not a greeting: it usually
  /// carries a request ("مرحبا، أريد شبكة").
  static bool isGreeting(String text) {
    final t = _dropFillers(normalize(text));
    if (t.isEmpty) return false;
    if (greetings.contains(t)) return true;
    final repaired = _repairs[t];
    if (repaired != null && greetings.contains(repaired)) return true;
    final words = t.split(' ');
    if (words.length > 3) return false;
    if (words.length == 1 && _fuzzyBlocklist.contains(words.first)) {
      return false;
    }
    for (final greeting in greetings) {
      final gw = greeting.split(' ');
      if (gw.length != words.length) continue;
      var ok = true;
      for (var i = 0; i < gw.length; i++) {
        if (gw[i] == words[i]) continue;
        if (words[i].length < 3 || !_distanceAtMostOne(gw[i], words[i])) {
          ok = false;
          break;
        }
      }
      if (ok) return true;
    }
    return false;
  }

  /// True when the whole message is thanks or an acknowledgement.
  static bool isThanks(String text) {
    final t = _dropFillers(normalize(text));
    if (t.isEmpty) return false;
    if (thanks.contains(t)) return true;
    final repaired = _repairs[t];
    return repaired != null && thanks.contains(repaired);
  }

  /// True when the message is only conversation: a greeting, thanks, or a
  /// short combination of the two ("مرحبا شكرا").
  static bool isSocialOnly(String text) {
    final t = _dropFillers(normalize(text));
    if (t.isEmpty) return false;
    if (isGreeting(t) || isThanks(t)) return true;
    final words = t.split(' ');
    if (words.length > 3) return false;
    return words.every((w) => isGreeting(w) || isThanks(w));
  }

  /// Levenshtein distance <= 1, without building the full matrix.
  static bool _distanceAtMostOne(String a, String b) {
    if (a == b) return true;
    final la = a.length;
    final lb = b.length;
    if ((la - lb).abs() > 1) return false;
    var i = 0;
    while (i < la && i < lb && a[i] == b[i]) {
      i++;
    }
    if (la == lb) {
      // One substitution: the rest must match.
      return a.substring(i + 1) == b.substring(i + 1);
    }
    // One insertion/deletion: skip the extra character in the longer word.
    if (la > lb) return a.substring(i + 1) == b.substring(i);
    return a.substring(i) == b.substring(i + 1);
  }
}
