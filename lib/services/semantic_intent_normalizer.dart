import 'casual_english.dart';
import 'fuzzy_match.dart';
import 'knowledge_index.dart';

/// Unified offline spelling, shorthand, and interface-token normalizer shared
/// across `.pkt` analysis/editing, plan capabilities, and the offline assistant.
///
/// Builds conservatively on [CasualEnglish.normalize] so IPv4/IPv6 addresses,
/// CIDRs, device labels (`R1`, `PC1-PC7`), and interface IDs (`Gi0/1`, `Fa0/24`)
/// pass through intact while mobile typos and conversational shorthand fold to
/// canonical forms.
class SemanticIntentNormalizer {
  const SemanticIntentNormalizer._();

  static final RegExp _dataToken = RegExp(r'[\d٠-٩۰-۹/@\\.:_+=-]');
  static final RegExp _mixedCase = RegExp(r'^(?=.*[a-z])(?=.*[A-Z]).*$');

  static const Map<String, String> _extraTokens = {
    'tou': 'you',
    'yuo': 'you',
    'eror': 'error',
    'erors': 'errors',
    'errror': 'error',
    'errrors': 'errors',
    'err': 'error',
    'errs': 'errors',
    'isue': 'issue',
    'isues': 'issues',
    'problm': 'problem',
    'problms': 'problems',
    'prolem': 'problem',
    'prolems': 'problems',
    'waring': 'warning',
    'warings': 'warnings',
    'warnng': 'warning',
    'warnngs': 'warnings',
    'mistak': 'mistake',
    'mistaks': 'mistakes',
    'shw': 'show',
    'lst': 'list',
    'chck': 'check',
    'chek': 'check',
    'chekc': 'check',
    'chng': 'change',
    'chnge': 'change',
    'chang': 'change',
    'modfy': 'modify',
    'modif': 'modify',
    'modiy': 'modify',
    'updt': 'update',
    'updat': 'update',
    'enble': 'enable',
    'enabl': 'enable',
    'enabel': 'enable',
    'disble': 'disable',
    'disabl': 'disable',
    'disabel': 'disable',
    'noshut': 'no shutdown',
    'no-shut': 'no shutdown',
    'no-shutdown': 'no shutdown',
    'shutdwn': 'shutdown',
    'shutdon': 'shutdown',
    'gtway': 'gateway',
    'gatway': 'gateway',
    'gwy': 'gateway',
    'gw': 'gateway',
    'ipaddr': 'ip address',
    'cnfg': 'config',
    'confg': 'config',
    'cfg': 'config',
    'remv': 'remove',
    'rmv': 'remove',
    'dlt': 'delete',
    'del': 'delete',
    'vlns': 'vlans',
    'poolz': 'pools',
    'dhcprelay': 'dhcp relay',
    'hlper': 'helper',
    'helpr': 'helper',
    'trnk': 'trunk',
    'trnkng': 'trunking',
    'statc': 'static',
    'dynamc': 'dynamic',
    'conected': 'connected',
    'conneted': 'connected',
    'connectd': 'connected',
    'routng': 'routing',
    'interfac': 'interface',
    'inteface': 'interface',
    'addrs': 'address',
    'addres': 'address',
    'adress': 'address',
    'adresses': 'addresses',
    'hw': 'how',
    'diff': 'difference',
    'pls': 'please',
    'netwrk': 'network',
    'remve': 'remove',
    'renme': 'rename',
    'delte': 'delete',
    'confgr': 'configure',
    'configr': 'configure',
    'ruter': 'router',
    'roter': 'router',
    'swich': 'switch',
    'servr': 'server',
    'subnt': 'subnet',
  };

  /// Normalize casual typos and conversational shorthand while preserving
  /// network identifiers, addresses, and quoted values.
  static String normalize(String raw, {bool keepQuestionMark = false}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final hadQuestion = trimmed.endsWith('?');
    final casual = CasualEnglish.normalize(trimmed);
    if (casual.isEmpty) return hadQuestion && keepQuestionMark ? '?' : '';
    final tokens = casual.split(RegExp(r'\s+'));
    final out = <String>[];
    for (final token in tokens) {
      if (token.isEmpty) continue;
      if (_dataToken.hasMatch(token) || _mixedCase.hasMatch(token)) {
        // Map hyphenated no-shut / no-shutdown forms before preserving data tokens.
        final low = token.toLowerCase();
        if (low == 'no-shut' || low == 'no-shutdown') {
          out.add('no shutdown');
        } else {
          out.add(token);
        }
        continue;
      }
      final low = token.toLowerCase();
      final mapped = _extraTokens[low] ?? _fuzzyCorrect(low);
      out.add(mapped ?? token);
    }
    final joined = out
        .join(' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        // Fold the common ways people report a failed ping onto the phrasing
        // the troubleshooting readers already understand. Whole phrases only:
        // addresses and interface tokens were preserved above, so a command
        // like `ping 8.8.8.8` is never rewritten.
        .replaceAll(RegExp(r'\bno\s+ping\b'), 'cannot ping')
        .replaceAll(
          RegExp(r'\bping\s+(?:no|not)\s+(?:answer|reply|responding)\b'),
          'cannot ping',
        )
        .replaceAll(RegExp(r'\bnot\s+ping(?:ing)?\b'), 'cannot ping')
        // "y is my ping failing": the single letter that opens a question is
        // "why" typed short. Only at the start of the turn and only before a
        // question verb, so a bare "y" stays the yes that it is.
        .replaceFirst(
          RegExp(
            r'^y\s+(?=(?:is|are|was|were|do|does|did|can|could|will|would|'
            r'should|am|have|has|not|wont|dont|cant)\b)',
          ),
          'why ',
        );
    if (keepQuestionMark && hadQuestion && !joined.endsWith('?')) {
      return '$joined?';
    }
    return joined;
  }

  /// Canonicalize abbreviated Cisco / Packet Tracer interface names such as
  /// `g0/1`, `gi0/1`, `fa0/24`, `f0`, `se0/0/0`, `s0/0/0`, or `vl10`.
  static String normalizeInterfaceToken(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return '';
    final dot = clean.indexOf('.');
    final base = dot >= 0 ? clean.substring(0, dot) : clean;
    final sub = dot >= 0 ? clean.substring(dot) : '';
    final match = RegExp(
      r'^([A-Za-z-]+)\s*(\d+(?:/\d+)*)$',
    ).firstMatch(base.trim());
    if (match == null) return clean;
    final prefix = match.group(1)!.toLowerCase().replaceAll('-', '');
    final numPart = match.group(2)!;
    final canonicalBase = switch (prefix) {
      'g' ||
      'gi' ||
      'gig' ||
      'gige' ||
      'gigabit' ||
      'gigabitethernet' => 'GigabitEthernet',
      'f' || 'fa' || 'fast' || 'fastethernet' => 'FastEthernet',
      'e' || 'eth' || 'ethernet' => 'Ethernet',
      's' || 'se' || 'ser' || 'serial' => 'Serial',
      'vl' || 'vlan' => 'Vlan',
      'lo' || 'loop' || 'loopback' => 'Loopback',
      'po' || 'portchannel' => 'Port-channel',
      _ => match.group(1)!,
    };
    return '$canonicalBase$numPart$sub';
  }

  static const Set<String> _collisionStoplist = {
    'could',
    'would',
    'should',
    'about',
    'world',
    'first',
    'other',
    'their',
    'there',
    'where',
    'which',
    'start',
    'point',
    'short',
    'right',
    'ports',
    'hosts',
    'parts',
    'share',
    'clear',
    'print',
    'power',
    'state',
    'table',
    'value',
    'valid',
    'check',
    'click',
    'class',
    'close',
    'group',
    'grade',
    'frame',
    'front',
    'stage',
    'stack',
    'store',
    'scope',
    'since',
    'small',
    'smart',
    'sound',
    'space',
    'split',
    'still',
    'style',
    'suite',
    'super',
    'water',
    'watch',
    'write',
    'wrong',
    'route',
    'routes',
    'switch',
    'router',
    'server',
    'trust',
    'local',
    'quiet',
    'quick',
    'house',
    'floor',
    'after',
    'below',
    'above',
    'these',
    'those',
    'never',
    'using',
    'being',
    'spoofing',
    'roaming',
    'scanning',
    'broadband',
    'connector',
    'severity',
    'formatting',
    'neighbour',
    'neighbours',
    'megabytes',
    'megabits',
    'gigabytes',
    'gigabits',
    'kilobytes',
    'kilobits',
  };

  /// This stage's own additions; the working vocabulary below unions them
  /// with `FuzzyMatch.terms` so the stage lists cannot drift apart - a term
  /// the shared guard knows must be correctable-or-guarded here too.
  static const List<String> _sniExtraFuzzyWords = [
    'address',
    'addresses',
    'authentication',
    'bandwidth',
    'bpduguard',
    'broadcast',
    'broadcasts',
    'configure',
    'configured',
    'configures',
    'configuration',
    'connected',
    'connection',
    'connections',
    'difference',
    'differences',
    'disconnect',
    'disconnected',
    'encapsulation',
    'etherchannel',
    'ethernet',
    'fastethernet',
    'firewall',
    'firewalls',
    'forwarding',
    'gateway',
    'gateways',
    'gigabit',
    'gigabitethernet',
    'hostname',
    'hostnames',
    'interface',
    'interfaces',
    'loopback',
    'loopbacks',
    'management',
    'mismatch',
    'mismatches',
    'neighbor',
    'neighbors',
    'network',
    'networks',
    'overload',
    'password',
    'passwords',
    'portfast',
    'portsecurity',
    'reachability',
    'routing',
    'security',
    'shutdown',
    'snooping',
    'spanning',
    'switchport',
    'switchports',
    'troubleshoot',
    'troubleshooting',
    'unassigned',
    'username',
    'usernames',
    'wildcard',
    'wireless',
    'workstation',
    'workstations',
  ];

  static final List<String> _fuzzyVocabulary = [
    ...FuzzyMatch.terms.keys,
    for (final word in _sniExtraFuzzyWords)
      if (!FuzzyMatch.terms.containsKey(word)) word,
  ];

  static final Set<String> _vocabularySet = Set<String>.from(_fuzzyVocabulary);

  /// Per-run collector for fuzzy corrections applied by [_fuzzyCorrect],
  /// set only by `TextNormalizationPipeline` around one synchronous run and
  /// cleared in its finally block.
  static List<(String, String)>? fuzzyCorrectionSink;

  /// Conservative Damerau-Levenshtein typo correction over core networking and
  /// editing words only. Requires len >= 7, avoids collision words and exact
  /// domain words, avoids collapsing English inflections, limits edit distance
  /// by length, requires unique best match, and requires same initial character
  /// for distance 2.
  static String? _fuzzyCorrect(String low) {
    if (low.length < 7) return null;
    if (!RegExp(r'^[a-z]+$').hasMatch(low)) return null;
    if (_vocabularySet.contains(low) || _collisionStoplist.contains(low)) {
      return null;
    }
    if (KnowledgeIndex.vocabulary.contains(low) || FuzzyMatch.isRealWord(low)) {
      return null;
    }
    final maxDist = low.length >= 8 ? 2 : 1;
    String? best;
    var bestDist = maxDist + 1;
    var tied = false;

    for (final candidate in _fuzzyVocabulary) {
      if ((candidate.length - low.length).abs() > maxDist) continue;
      if (low == '${candidate}s' ||
          low == '${candidate}es' ||
          low == '${candidate}d' ||
          low == '${candidate}ed' ||
          low == '${candidate}ing' ||
          candidate == '${low}s' ||
          candidate == '${low}es' ||
          candidate == '${low}d' ||
          candidate == '${low}ed') {
        continue;
      }
      final d = _damerauLevenshtein(low, candidate, maxDist);
      if (d > maxDist) continue;
      if (d == 2 && low[0] != candidate[0]) continue;
      if (d < bestDist) {
        bestDist = d;
        best = candidate;
        tied = false;
      } else if (d == bestDist) {
        tied = true;
      }
    }
    final result = (!tied && best != null) ? best : null;
    if (result != null) {
      fuzzyCorrectionSink?.add((low, result));
    }
    return result;
  }

  static int _damerauLevenshtein(String a, String b, int maxDist) {
    final n = a.length;
    final m = b.length;
    if ((n - m).abs() > maxDist) return maxDist + 1;
    final d = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    for (var i = 0; i <= n; i++) {
      d[i][0] = i;
    }
    for (var j = 0; j <= m; j++) {
      d[0][j] = j;
    }
    for (var i = 1; i <= n; i++) {
      var rowMin = maxDist + 1;
      for (var j = 1; j <= m; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        var v = d[i - 1][j] + 1;
        if (d[i][j - 1] + 1 < v) v = d[i][j - 1] + 1;
        if (d[i - 1][j - 1] + cost < v) v = d[i - 1][j - 1] + cost;
        if (i > 1 &&
            j > 1 &&
            a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
            a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
          final trans = d[i - 2][j - 2] + 1;
          if (trans < v) v = trans;
        }
        d[i][j] = v;
        if (v < rowMin) rowMin = v;
      }
      if (rowMin > maxDist + 1) return maxDist + 1;
    }
    return d[n][m];
  }
}
