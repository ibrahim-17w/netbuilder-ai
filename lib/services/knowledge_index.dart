import 'dart:math' as math;

import 'concept_knowledge.dart';
import 'diagnostic_playbooks.dart';
import 'fuzzy_match.dart';
import 'networking_catalog.dart';
import 'networking_facts.dart';

/// What kind of corpus entry a [KnowledgeHit] points at.
enum KnowledgeKind { topic, playbook, fact }

/// One entry the [KnowledgeIndex] found for a question.
class KnowledgeHit {
  const KnowledgeHit({
    required this.kind,
    required this.id,
    required this.title,
    required this.score,
    required this.named,
    required this.coverage,
    this.phrase = '',
  });

  final KnowledgeKind kind;
  final String id;
  final String title;

  /// Weighted overlap with the question, on the corpus's own scale. It is
  /// comparable between the hits of one search, not across questions.
  final double score;

  /// A name, technology, symptom or aspect phrase of the entry is present in
  /// the question in full, every word of it. The entry is then something the
  /// user named, not merely a neighbour of what they said.
  final bool named;

  /// The share of the question's distinctive words this entry accounts for.
  /// A question that mostly talks about something else stays a question.
  final double coverage;

  /// The phrase that named the entry, for tests and for the reply's wording.
  final String phrase;

  NetworkTech? get topic => kind == KnowledgeKind.topic
      ? networkCatalog.where((t) => t.id == id).firstOrNull
      : null;

  DiagnosticPlaybook? get playbook => kind == KnowledgeKind.playbook
      ? diagnosticPlaybooks.where((p) => p.id == id).firstOrNull
      : null;

  /// The fact book entry, for a [KnowledgeKind.fact] hit.
  NetworkingFact? get fact => kind == KnowledgeKind.fact
      ? networkingFacts.where((f) => f.id == id).firstOrNull
      : null;

  @override
  String toString() =>
      '${kind.name}:$id score=${score.toStringAsFixed(1)} '
      'named=$named coverage=${coverage.toStringAsFixed(2)}';
}

/// Ranked retrieval over the whole knowledge corpus.
///
/// The exact readers match a phrase and take the first entry that fits. That
/// is right when the user's wording is the corpus's wording, and blind when
/// it is not: one plural, one hyphen or one everyday word and the entry may
/// as well not exist. This index is the second opinion. Every catalog topic
/// and every playbook is filed under the words that make it the right answer
/// (names, technologies, symptoms, aspects), and a question is ranked
/// against all of them at once by how much of the question each entry
/// explains. A word every entry contains weighs almost nothing; a word only a
/// few entries contain decides.
///
/// It never overrides an exact match. Callers consult it when the exact
/// readers returned nothing, and [KnowledgeHit.named] is what separates
/// "this is the thing you named" from "this sits next to it".
class KnowledgeIndex {
  const KnowledgeIndex._();

  // --- weights -------------------------------------------------------------
  // A word weighs by where it sits in the entry. A name or an alias is the
  // entry's identity; an aspect is what it is still the answer to; prose is
  // context that only counts when the question has nothing better.

  static const double _alias = 3;
  static const double _signal = 2.5;
  static const double _subject = 2;
  static const double _aspect = 2;
  static const double _title = 2;
  static const double _prose = 0.5;

  /// The share of a phrase's weight its words earn when only some of them are
  /// in the question. "ttl" alone is a third of "ttl security", not all of it.
  static const double _partial = 0.35;

  /// Stems that name so many entries that they name none of them.
  static const Set<String> _generic = {
    'port',
    'network',
    'device',
    'switch',
    'router',
    'cisco',
    'packet',
    'ip',
    'address',
    'server',
    'pc',
    'security',
    'config',
    'interface',
    'link',
    'connection',
    'traffic',
    'user',
    'problem',
    'issue',
    'error',
    'protocol',
  };

  /// Words that carry the shape of a question and never its topic.
  static const Set<String> _stop = {
    // question scaffolding
    'a', 'an', 'the', 'this', 'that', 'these', 'those', 'it', 'its', 'itself',
    'is', 'are', 'was', 'were', 'be', 'been', 'being', 'am', 'do', 'does',
    'did', 'done', 'doing', 'have', 'has', 'had', 'having', 'i', 'im', 'ive',
    'me', 'my', 'we', 'our', 'us', 'you', 'your', 'he', 'she', 'they', 'them',
    'their', 'there', 'here', 'what', 'which', 'who', 'whom', 'whose', 'when',
    'where', 'why', 'how', 'can', 'could', 'should', 'would', 'will', 'shall',
    'may', 'might', 'must', 'if', 'then', 'than', 'so', 'of', 'to', 'in', 'on',
    'at', 'by', 'for', 'with', 'from', 'into', 'and', 'or', 'but', 'not',
    'no', 'yes', 'any', 'some', 'all', 'each', 'other', 'another', 'such',
    'own', 'same', 'also', 'just', 'only', 'even', 'still', 'again', 'now',
    'one', 'two', 'three', 'many', 'much', 'more', 'most', 'less', 'least',
    'very', 'too', 'quite', 'rather', 'about', 'between', 'through', 'during',
    'after', 'before', 'above', 'below', 'up', 'out', 'off', 'over', 'under',
    'per',
    // verbs that ask
    'need', 'needs', 'needed', 'want', 'wants', 'wanted', 'make', 'makes',
    'made', 'use', 'uses', 'used', 'using', 'get', 'gets', 'got', 'getting',
    'give', 'gives', 'given', 'take', 'takes', 'taken', 'tell', 'tells',
    'told', 'explain', 'explains', 'explained', 'show', 'shows', 'showed',
    'shown', 'see', 'sees', 'seen', 'work', 'works', 'worked', 'working',
    'mean', 'means', 'meant', 'happen', 'happens', 'happened', 'know', 'knows',
    'knew', 'known', 'think', 'thinks', 'try', 'tries', 'tried', 'trying',
    'help', 'helps', 'helped', 'helping', 'let', 'lets', 'keep', 'keeps',
    'kept', 'go', 'goes', 'went', 'gone', 'come', 'comes', 'came', 'look',
    'looks', 'looked', 'find', 'finds', 'found', 'stop', 'stops', 'stopped',
    'start', 'starts', 'started', 'change', 'changed', 'changes', 'add',
    'added', 'adds', 'remove', 'removed', 'removes', 'set', 'put',
    'configure', 'configured', 'configures', 'configuring', 'config',
    'setup', 'install', 'installed', 'installs', 'enable', 'enabled',
    'enables', 'disable', 'disabled', 'disables', 'check', 'checked',
    'checks', 'test', 'tested', 'tests', 'verify', 'verified', 'verifies',
    'best', 'better', 'good', 'bad', 'right', 'wrong', 'way', 'thing',
    'things', 'thingy', 'stuff', 'something', 'anything', 'nothing',
    'everything', 'someone', 'anyone', 'everyone', 'people', 'somebody',
    'everybody', 'purpose', 'reason', 'difference', 'differences', 'example',
    'examples', 'bit', 'lot', 'kind', 'sort', 'type', 'please', 'pls', 'plz',
    'thanks', 'thank', 'thx', 'bro', 'dude', 'man', 'lol', 'idk', 'hey',
    'hi', 'hello',
  };

  /// Core protocol/technology words that always participate in typo correction
  /// even if they happen to share a spelling with an everyday English word.
  static const Set<String> _baseCorrectable = {
    'ospf',
    'eigrp',
    'trunk',
    'dhcp',
    'rstp',
    'subnet',
    'cidr',
    'router',
    'switch',
    'syslog',
    'snmp',
    'pppoe',
    'vrrp',
    'hsrp',
    'glbp',
    'icmp',
    'lldp',
    'ipsec',
    'vlan',
    'wlan',
    'ssid',
    'vxlan',
    'mpls',
    'https',
    'tftp',
    'sftp',
    'isis',
    'gateway',
    'loopback',
    'etherchannel',
    'broadcast',
    'password',
    'wireless',
    'hostname',
    'spanning',
    'netmask',
    'wildcard',
    'overload',
    'keepalive',
    'duplex',
    'crossover',
    'routing',
    'static',
    'connect',
    'pruning',
    'checksum',
    'bridge',
    'tunnel',
    'jitter',
    'latency',
    'firewall',
    'wireguard',
    'wireshark',
    'tcpdump',
    'traceroute',
    'switchport',
    'subinterface',
    'portfast',
    'bpduguard',
    'multicast',
    'unicast',
    'anycast',
    'mikrotik',
    'fortigate',
    'pfsense',
    'juniper',
    'ubiquiti',
  };

  /// Lazily auto-built typo dictionary merging [_baseCorrectable] with all
  /// safe 4+ letter single-word terms across [networkCatalog],
  /// [diagnosticPlaybooks], and [ConceptKnowledge.specs].
  static final Set<String> _allCorrectable = _buildCorrectable();

  static Set<String> _buildCorrectable() {
    final words = <String>{..._baseCorrectable};
    void consider(String raw) {
      for (final token in raw.toLowerCase().split(RegExp(r'[^a-z]+'))) {
        if (token.length < 5) continue;
        if (_neverCorrect.contains(token) || _stop.contains(token)) continue;
        if (FuzzyMatch.isRealWord(token) && !_baseCorrectable.contains(token)) {
          continue;
        }
        words.add(token);
      }
    }

    for (final tech in networkCatalog) {
      consider(tech.name);
      for (final alias in tech.aliases) {
        consider(alias);
      }
    }
    for (final playbook in diagnosticPlaybooks) {
      for (final subject in playbook.subjects) {
        consider(subject);
      }
    }
    for (final spec in ConceptKnowledge.specs.values) {
      consider(spec.label);
      for (final alias in spec.aliases) {
        consider(alias);
      }
    }
    // The shared guard's own terms are correctable here too, seeded
    // through the same filters as corpus words so the lists cannot drift.
    for (final term in FuzzyMatch.terms.keys) {
      consider(term);
    }
    return Set.unmodifiable(words);
  }

  /// Real words that sit one edit from a correctable term and must stay
  /// themselves: "lack of bandwidth" is not LACP and "as I said" is not an
  /// SSID.
  static const Set<String> _neverCorrect = {
    'lack',
    'said',
    'void',
    'cast',
    'truck',
    'part',
    'slack',
    'cafe',
  };

  static final RegExp _token = RegExp(r'[a-z]+(?:\d+)?|\d+(?:\.\d+)*[a-z]*');

  /// A device label or an interface name: letters then digits, and too short
  /// to be a technology (`pc3`, `r1`, `gi0`, `vlan10`). `ipv6` and `wpa2` are
  /// the same shape and are vocabulary, so the vocabulary is checked before
  /// one is dropped.
  static final RegExp _label = RegExp(r'^[a-z]{1,4}\d+$');

  static final RegExp _letters = RegExp(r'^[a-z]+$');

  static final RegExp _digits = RegExp(r'^[\d.]+$');

  // --- the index ------------------------------------------------------------

  static final List<_Entry> _entries = _build();
  static final Map<String, int> _df = _countDocuments(_entries);
  static final double _maxIdf = math.log(_entries.length + 1);
  static final double _avgSize =
      _entries.map((e) => e.size).fold(0.0, (a, b) => a + b) / _entries.length;

  /// Every word the corpus files anything under, unstemmed: names, aliases,
  /// aspects, signals and subjects. A token in this set is a term.
  static final Set<String> _vocabulary = {
    for (final entry in _entries)
      for (final phrase in entry.phrases) ...phrase.words,
  };

  /// The corpus's own terms, for callers deciding whether a word is one.
  static Set<String> get vocabulary => _vocabulary;

  /// True when [word] is common question scaffolding rather than a domain term.
  static bool isStopWord(String word) => _stop.contains(word);

  static List<_Entry> _build() {
    final entries = <_Entry>[];
    // The vocabulary is collected while the entries are built rather than
    // read back from the field: the field is derived from these entries.
    final known = <String>{};
    for (final tech in networkCatalog) {
      final entry = _Entry(KnowledgeKind.topic, tech.id, tech.name);
      for (final alias in [tech.name.toLowerCase(), ...tech.aliases]) {
        entry.addPhrase(alias, _alias);
      }
      for (final aspect in tech.aspects) {
        entry.addPhrase(aspect, _aspect);
      }
      known.addAll(entry.phrases.expand((phrase) => phrase.words));
      entry.addProse(
        '${tech.summary} ${tech.mechanism} ${tech.whenToUse} '
        '${tech.tradeoffs} ${tech.pitfalls} ${tech.verify}',
        known,
      );
      entries.add(entry);
    }
    for (final playbook in diagnosticPlaybooks) {
      final entry = _Entry(KnowledgeKind.playbook, playbook.id, playbook.title);
      for (final signal in playbook.signals) {
        entry.addPhrase(signal, _signal);
      }
      for (final subject in playbook.subjects) {
        entry.addPhrase(subject, _subject);
      }
      entry.addPhrase(playbook.title, _title);
      known.addAll(entry.phrases.expand((phrase) => phrase.words));
      entry.addProse('${playbook.meaning} ${playbook.causes.join(' ')}', known);
      entries.add(entry);
    }
    // The fact book's guide entries (they carry a title; the older facts are
    // reached through the exact readers). A fact needs EVERY group of its
    // phrases to be named, exactly as the fact book itself matches, so
    // "how do I open the CLI" does not name the guide for "give a PC an IP"
    // just because both mention a device.
    for (final fact in networkingFacts) {
      if (fact.title.isEmpty) continue;
      final entry = _Entry(KnowledgeKind.fact, fact.id, fact.title);
      var group = 0;
      for (final phrases in fact.requires) {
        for (final phrase in phrases) {
          entry.addPhrase(phrase, _signal, group: group);
        }
        group++;
      }
      entry.groups = group;
      if (fact.sample.isNotEmpty) entry.addPhrase(fact.sample, _title);
      known.addAll(entry.phrases.expand((phrase) => phrase.words));
      entries.add(entry);
    }
    return entries;
  }

  static Map<String, int> _countDocuments(List<_Entry> entries) {
    final df = <String, int>{};
    for (final entry in entries) {
      for (final stem in {...entry.strong, ...entry.prose}) {
        df[stem] = (df[stem] ?? 0) + 1;
      }
    }
    return df;
  }

  static double _idf(String stem) {
    final n = _df[stem];
    // A word no entry contains is the most distinctive word there is.
    if (n == null || n == 0) return _maxIdf;
    return math.log(1 + _entries.length / n);
  }

  // --- search ---------------------------------------------------------------

  /// The entries nearest to [text], best first. At most [limit] are returned,
  /// only entries of [kind] when one is given, and only ones with evidence.
  static List<KnowledgeHit> search(
    String text, {
    int limit = 4,
    KnowledgeKind? kind,
  }) {
    final question = _Question.read(text);
    if (question.scored.isEmpty || limit < 1) return const [];
    final total = question.scored.values.fold(0.0, (sum, idf) => sum + idf);
    final hits = <KnowledgeHit>[];
    for (final entry in _entries) {
      if (kind != null && entry.kind != kind) continue;
      // The best weight each matched word earned, from wherever it earned it:
      // a word named by an alias is not also counted again as prose.
      final earned = <String, double>{};
      _Phrase? namedBy;
      final groupsNamed = <int>{};
      for (final phrase in entry.phrases) {
        final present = phrase.stems.where(question.scored.containsKey);
        if (present.isEmpty) continue;
        final whole = phrase.stems.every(question.present.contains);
        final weight = phrase.weight * (whole ? 1 : _partial);
        for (final stem in present) {
          if (weight > (earned[stem] ?? 0)) earned[stem] = weight;
        }
        // A phrase whose every word is in the question is the entry being
        // named - provided the phrase says something. The 2 in "ssh version 2"
        // does not name the 2-WAY playbook.
        final saysSomething = phrase.stems.any(
          (stem) =>
              stem.length >= 3 &&
              !_digits.hasMatch(stem) &&
              !_generic.contains(stem),
        );
        if (whole && saysSomething && phrase.group >= 0) {
          groupsNamed.add(phrase.group);
        }
        if (whole &&
            saysSomething &&
            phrase.group < 0 &&
            (namedBy == null || phrase.stems.length > namedBy.stems.length)) {
          namedBy = phrase;
        }
      }
      // A fact is named by all of its groups together, never by one of them.
      final named = entry.groups == 0
          ? namedBy != null
          : groupsNamed.length == entry.groups;
      for (final stem in entry.prose) {
        if (question.scored.containsKey(stem) && !earned.containsKey(stem)) {
          earned[stem] = _prose;
        }
      }
      if (earned.isEmpty) continue;
      var score = 0.0;
      earned.forEach(
        (stem, weight) => score += weight * question.scored[stem]!,
      );
      // An entry with many phrases meets more questions by accident, so a
      // long entry is discounted towards the corpus average.
      score /= 0.5 + 0.5 * entry.size / _avgSize;
      final explained = earned.keys.fold(
        0.0,
        (sum, stem) => sum + question.scored[stem]!,
      );
      hits.add(
        KnowledgeHit(
          kind: entry.kind,
          id: entry.id,
          title: entry.title,
          score: score,
          named: named,
          coverage: total > 0 ? explained / total : 0,
          phrase: namedBy?.text ?? '',
        ),
      );
    }
    hits.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byCoverage = b.coverage.compareTo(a.coverage);
      if (byCoverage != 0) return byCoverage;
      return a.id.compareTo(b.id);
    });
    return hits.take(limit).toList();
  }

  /// The entry the question names, when it clearly names one.
  ///
  /// Clear means: a phrase of the entry is present in full, the entry is not
  /// a near tie with another named one, and it accounts for most of what is
  /// distinctive in the question. Anything less is a suggestion ([suggest]),
  /// never an answer.
  ///
  /// A question that reports a fault may be answered by a playbook. A plain
  /// how-to or definition question is matched against topics only: "what is a
  /// trunk port" is not a fault, whatever playbooks mention trunks.
  static KnowledgeHit? named(String text, {bool fault = false}) {
    // Only entries the question names are candidates: a fact or a playbook
    // that merely shares a word can sit above the entry that was named, and
    // must not hide it.
    final hits = search(text, limit: 10)
        .where(
          (hit) => hit.named && (fault || hit.kind != KnowledgeKind.playbook),
        )
        .take(2)
        .toList();
    if (hits.isEmpty) return null;
    final best = hits.first;
    if (best.score < 5 || best.coverage < 0.6) return null;
    final second = hits.length > 1 ? hits[1] : null;
    if (second != null && second.named && second.score > best.score * 0.8) {
      return null;
    }
    return best;
  }

  /// Up to [limit] entries worth offering for a question nothing answered.
  /// Only entries the question names, or explains half of, are offered: a
  /// neighbour is useful, a stranger is noise.
  static List<KnowledgeHit> suggest(String text, {int limit = 3}) {
    final hits = search(text, limit: 12).where((hit) {
      if (hit.named) return true;
      return hit.score >= 6 && hit.coverage >= 0.5;
    });
    return hits.take(limit).toList();
  }

  // --- tokenising -----------------------------------------------------------

  /// A tolerant singular: plurals, the past tense and a trailing "e" fold, so
  /// "acls", "addresses", "interfaces" and "interface" each meet their entry.
  /// Words of three letters or fewer are left alone - "ip" must never become
  /// "i".
  static String _stem(String word) {
    if (word.length < 4 || !_letters.hasMatch(word)) return word;
    var w = word;
    if (w.endsWith('ies') && w.length > 4) {
      w = '${w.substring(0, w.length - 3)}y';
    } else if (w.endsWith('es') && w.length > 5) {
      w = w.substring(0, w.length - 2);
    } else if (w.endsWith('s') && !w.endsWith('ss')) {
      w = w.substring(0, w.length - 1);
    }
    if (w.endsWith('e') && w.length > 4) w = w.substring(0, w.length - 1);
    return w;
  }

  // --- typo correction ------------------------------------------------------

  static final RegExp _word = RegExp(r'^[a-z]+$');

  /// Corrects a misspelled protocol or technology word, and nothing else.
  ///
  /// The hand tables in `CasualEnglish` list the typos someone has already
  /// typed; this covers the ones nobody has typed yet. A word is corrected
  /// only when it is four letters or more, is not an English word, is not a
  /// term the corpus knows, starts with the same letter as exactly one
  /// correctable term, and sits one edit (substitution, insertion, deletion
  /// or transposition) from it. "cdir" becomes "cidr"; "plan" stays "plan".
  ///
  /// Only a whole token of letters is ever touched. The letters of a token
  /// that carries a digit are not a word: "ospfv3" is not "ospfv" with a 3
  /// on the end, and splitting it turned a known term into "ospf3".
  /// Per-run collector for corrections applied by [correctTypos], set only
  /// by `TextNormalizationPipeline` around one synchronous run and cleared
  /// in its finally block.
  static List<(String, String)>? fuzzyCorrectionSink;

  static String correctTypos(String text) {
    if (!_mayContainTypo(text)) return text;
    return text.replaceAllMapped(_token, (match) {
      final word = match[0]!;
      if (!_word.hasMatch(word)) return word;
      final fixed = _correct(word);
      if (fixed != null && fixed != word) {
        fuzzyCorrectionSink?.add((word, fixed));
      }
      return fixed ?? word;
    });
  }

  static bool _mayContainTypo(String text) {
    for (final match in _token.allMatches(text)) {
      final word = match[0]!;
      if (!_word.hasMatch(word)) continue;
      if (word.length >= 4 &&
          !_stop.contains(word) &&
          !_vocabulary.contains(word) &&
          !_allCorrectable.contains(word) &&
          !_neverCorrect.contains(word) &&
          !FuzzyMatch.isRealWord(word)) {
        return true;
      }
    }
    return false;
  }

  static String? _correct(String word) {
    if (word.length < 4 || !_word.hasMatch(word)) return null;
    if (_stop.contains(word) || _neverCorrect.contains(word)) return null;
    if (_vocabulary.contains(word) || _allCorrectable.contains(word)) {
      return null;
    }
    if (FuzzyMatch.isRealWord(word)) return null;
    final target = _stem(word);
    String? best;
    var found = 0;
    for (final candidate in _allCorrectable) {
      if (candidate[0] != word[0]) continue;
      if ((candidate.length - target.length).abs() > 1) continue;
      if (_withinOneEdit(target, candidate)) {
        best = candidate;
        found++;
      }
    }
    // Two terms one edit away are a coin flip, and a guess is worse than the
    // typo.
    return found == 1 ? best : null;
  }

  /// True when [a] turns into [b] with one substitution, insertion, deletion
  /// or adjacent transposition - the four ways a hand slips on a keyboard.
  static bool _withinOneEdit(String a, String b) {
    if (a == b) return false;
    if (a.length == b.length) {
      final diff = <int>[];
      for (var i = 0; i < a.length; i++) {
        if (a.codeUnitAt(i) != b.codeUnitAt(i)) diff.add(i);
      }
      if (diff.length == 1) return true;
      return diff.length == 2 &&
          diff[1] == diff[0] + 1 &&
          a[diff[0]] == b[diff[1]] &&
          a[diff[1]] == b[diff[0]];
    }
    final longer = a.length > b.length ? a : b;
    final shorter = a.length > b.length ? b : a;
    var i = 0;
    var j = 0;
    var skipped = false;
    while (i < longer.length && j < shorter.length) {
      if (longer[i] == shorter[j]) {
        i++;
        j++;
        continue;
      }
      if (skipped) return false;
      skipped = true;
      i++;
    }
    return true;
  }

  // --- samples --------------------------------------------------------------

  /// A short question that reaches [hit] again, for a chip the user can tap.
  /// Every sample is checked by test to route to a real answer, so a tap is
  /// never a dead end.
  static String sampleQuestion(KnowledgeHit hit) {
    if (hit.kind == KnowledgeKind.playbook) return hit.title;
    if (hit.kind == KnowledgeKind.fact) {
      final sample = hit.fact?.sample ?? '';
      return sample.isNotEmpty ? sample : 'what is ${hit.title.toLowerCase()}';
    }
    final tech = hit.topic;
    if (tech == null) return 'what is ${hit.title}';
    final foundation = DevicePrimer.sampleFor(tech.id);
    if (foundation != null) return foundation;
    final sample = tech.sample;
    if (sample.isNotEmpty) return sample;
    final words = tech.name.split(RegExp(r'\s+'));
    final subject = words.length <= 3
        ? tech.name.toLowerCase()
        : tech.aliases.first;
    return 'what is $subject';
  }
}

/// A question as the index reads it: the words that are scored, and every
/// word that is present.
class _Question {
  const _Question(this.scored, this.present);

  /// Stem -> distinctiveness, for the question's topic words only.
  final Map<String, double> scored;

  /// The stem of every token, scaffolding and digits included. A phrase is
  /// present in full only when each of its words is here.
  final Set<String> present;

  static _Question read(String text) {
    final scored = <String, double>{};
    final present = <String>{};
    for (final match in KnowledgeIndex._token.allMatches(text.toLowerCase())) {
      final word = match[0]!;
      final stem = KnowledgeIndex._stem(word);
      present.add(stem);
      if (KnowledgeIndex._stop.contains(word)) continue;
      final known = KnowledgeIndex._vocabulary.contains(word);
      if (KnowledgeIndex._label.hasMatch(word) && !known) continue;
      // A time, a count or an address is evidence for a diagnosis, never a
      // topic. "only at 9am" is time-shaped and the triage layer reads it.
      if (!KnowledgeIndex._letters.hasMatch(word) && !known) continue;
      scored[stem] = KnowledgeIndex._idf(stem);
    }
    return _Question(scored, present);
  }
}

/// A phrase an entry is filed under, split into the stems it is matched by.
class _Phrase {
  _Phrase(String text, this.weight, {this.group = -1})
    : text = text,
      words = _words(text),
      stems = [for (final word in _words(text)) KnowledgeIndex._stem(word)];

  final String text;
  final double weight;
  final List<String> words;

  /// Every word of the phrase, stem form, small words included: "one vlan for
  /// everything" is present only when the question says all of it.
  final List<String> stems;

  /// For a fact entry, the AND-group the phrase belongs to (see
  /// [NetworkingFact.requires]); -1 for every other phrase.
  final int group;

  static List<String> _words(String text) => [
    for (final match in KnowledgeIndex._token.allMatches(text.toLowerCase()))
      match[0]!,
  ];
}

class _Entry {
  _Entry(this.kind, this.id, this.title);

  final KnowledgeKind kind;
  final String id;
  final String title;
  final List<_Phrase> phrases = [];
  final Set<String> strong = {};
  final Set<String> prose = {};

  /// How many AND-groups a fact entry has; 0 for every other entry.
  int groups = 0;

  /// How many phrases and prose words the entry carries, for the length
  /// discount.
  double get size => phrases.length + prose.length / 4;

  void addPhrase(String text, double weight, {int group = -1}) {
    final phrase = _Phrase(text, weight, group: group);
    if (phrase.stems.isEmpty) return;
    phrases.add(phrase);
    strong.addAll(phrase.stems);
  }

  void addProse(String text, Set<String> known) {
    for (final match in KnowledgeIndex._token.allMatches(text.toLowerCase())) {
      final word = match[0]!;
      if (KnowledgeIndex._stop.contains(word)) continue;
      // Prose is ordinary words only. A number or a dotted standard in the
      // prose of an entry says nothing about what the entry is an answer to.
      if (!KnowledgeIndex._letters.hasMatch(word) && !known.contains(word)) {
        continue;
      }
      final stem = KnowledgeIndex._stem(word);
      if (stem.length >= 3) prose.add(stem);
    }
  }
}
