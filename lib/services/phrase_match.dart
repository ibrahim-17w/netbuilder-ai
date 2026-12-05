/// Phrase matching shared by the playbook and fact layers.
///
/// Plain phrases match on word boundaries so 'bgp' cannot match inside
/// another word and '16' cannot match inside '1600'. The text may spell the
/// phrase three harmless ways: with a hyphen for a space ("err disable" is
/// also written "err-disable"), with a plural ("vlan" / "vlans") and with a
/// past tense ("err disable" / "err disabled"). A one-letter spelling
/// difference is the whole distance between "keeps going into err-disable"
/// and the err-disable playbook, and the user's wording is never the
/// corpus's wording.
///
/// Phrases that contain other punctuation (***, 802.1q) keep their literal
/// reading, because a word boundary does not exist there.
class PhraseMatch {
  const PhraseMatch._();

  /// The corpus holds a few thousand phrases and every question walks all of
  /// them, so each one is compiled once.
  static final Map<String, RegExp> _patterns = <String, RegExp>{};

  static final RegExp _plainWord = RegExp(r'^[a-z]+$');

  static bool has(String text, String phrase) {
    if (phrase.isEmpty) return false;
    if (RegExp(r'[^a-z0-9\s-]').hasMatch(phrase) && text.contains(phrase)) {
      return true;
    }
    return (_patterns[phrase] ??= _compile(phrase)).hasMatch(text);
  }

  static RegExp _compile(String phrase) {
    final words = phrase.split(RegExp(r'[\s\-]+'));
    final b = StringBuffer();
    var first = true;
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (word.isEmpty) continue;
      if (!first) b.write(r'[\s\-]+');
      first = false;
      final isLastWord = !words.skip(i + 1).any((w) => w.isNotEmpty);
      // A short phrase keeps an optional plural so "vlan" still matches
      // "vlans" and "switch" matches "switches", and a past tense so "time
      // out" also reads "timed out". Phrases of three characters or fewer
      // stay exact, so "ip" never becomes "ips".
      if (isLastWord &&
          phrase.length >= 4 &&
          word.length >= 3 &&
          _plainWord.hasMatch(word)) {
        b.write(RegExp.escape(word));
        b.write(r'(?:s|es|d|ed)?');
      } else {
        b.write(RegExp.escape(word));
      }
    }
    return RegExp('(?:^|[^a-z0-9])$b(?:[^a-z0-9]|\$)');
  }
}
