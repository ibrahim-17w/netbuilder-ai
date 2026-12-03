import 'casual_english.dart';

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
      out.add(_extraTokens[low] ?? token);
    }
    final joined = out.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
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
}
