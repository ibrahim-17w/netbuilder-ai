import 'network_tools.dart';

/// Evaluates one explicit IPv4 IOS/IOS XE IPv4-unicast outbound prefix-list
/// excerpt. It never infers a peer state, path selection, or live advertisement.
/// https://www.cisco.com/c/en/us/td/docs/ios/iproute_bgp/command/reference/irg_book/irg_bgp2.html
abstract final class BgpPrefixEvidence {
  static final _header = RegExp(
    r'^BGP export review:\s+peer=(\S+)\s+prefix=(\S+)$',
    caseSensitive: false,
  );
  static final _binding = RegExp(
    r'^neighbor (\S+) prefix-list ([A-Za-z0-9_-]{1,48}) out$',
  );
  static final _rule = RegExp(
    r'^ip prefix-list ([A-Za-z0-9_-]{1,48}) seq (\d{1,10}) '
    r'(permit|deny) (\S+)(?: ge (\d{1,2}))?(?: le (\d{1,2}))?$',
  );

  static ({String command, String text})? reply(
    String raw, {
    required bool arabic,
  }) {
    if (!raw.trimLeft().toLowerCase().startsWith('bgp export review:')) {
      return null;
    }
    String t(String en, String ar) => arabic ? ar : en;
    ({String command, String text}) answer(String text) =>
        (command: 'BGP IPv4 prefix-list evidence', text: text);
    final guide = t(
      'Use BGP export review: peer=192.0.2.9 prefix=198.51.100.0/24, then paste the peer outbound prefix-list binding and all numbered rules from the same IPv4 unicast configuration snapshot.',
      '\u0623\u0636\u0641 \u0639\u0646\u0648\u0627\u0646 \u0627\u0644\u0645\u0631\u0627\u062c\u0639\u0629 \u0628\u0627\u0644\u0635\u064a\u063a\u0629 \u0627\u0644\u0645\u0648\u0636\u062d\u0629\u060c \u062b\u0645 \u0623\u0644\u0635\u0642 \u0633\u0637\u0631 \u0631\u0628\u0637 \u0627\u0644\u0642\u0627\u0626\u0645\u0629 \u0627\u0644\u0635\u0627\u062f\u0631\u0629 \u0628\u0627\u0644\u062c\u0627\u0631 \u0648\u0643\u0644 \u0642\u0648\u0627\u0639\u062f \u0627\u0644\u0642\u0627\u0626\u0645\u0629 \u0627\u0644\u0645\u0631\u0642\u0645\u0629. \u0647\u0630\u0647 \u0645\u0631\u0627\u062c\u0639\u0629 \u0644\u0628\u0646\u064a\u0629 IPv4 \u0627\u0644\u0645\u0639\u0631\u0648\u0636\u0629 \u0641\u0642\u0637 \u0648\u0644\u064a\u0633\u062a \u0641\u062d\u0635\u064b\u0627 \u062d\u064a\u064b\u0627.',
    );
    final unknown = t(
      'Unknown. The excerpt did not establish one complete outbound IPv4 prefix-list for this peer, or contains another policy or an unsupported rule.',
      '\u0627\u0644\u0646\u062a\u064a\u062c\u0629 \u063a\u064a\u0631 \u0645\u0624\u0643\u062f\u0629. \u0644\u0645 \u064a\u062a\u0645 \u0625\u062b\u0628\u0627\u062a \u0642\u0627\u0626\u0645\u0629 IPv4 \u0635\u0627\u062f\u0631\u0629 \u0648\u0627\u062d\u062f\u0629 \u0643\u0627\u0645\u0644\u0629 \u0644\u0647\u0630\u0627 \u0627\u0644\u062c\u0627\u0631\u060c \u0623\u0648 \u062a\u0648\u062c\u062f \u0633\u064a\u0627\u0633\u0629 \u0625\u0636\u0627\u0641\u064a\u0629 \u0623\u0648 \u0642\u0627\u0639\u062f\u0629 \u063a\u064a\u0631 \u0645\u062f\u0639\u0648\u0645\u0629.',
    );
    if (raw.length > 16000) return answer(guide);
    final lines = raw.trim().split('\n').map((s) => s.trim()).toList();
    final scope = _header.firstMatch(lines.first);
    if (scope == null) return answer(guide);
    final peer = scope[1]!;
    final peerAddress = NetworkTools.ipToInt(peer);
    final target = _prefix(scope[2]!);
    if (peerAddress == null ||
        NetworkTools.intToIp(peerAddress) != peer ||
        target == null) {
      return answer(guide);
    }

    final bindings = <String>[];
    final rows = <RegExpMatch>[];
    for (final line in lines.skip(1)) {
      if (line.isEmpty || line == '!') continue;
      final binding = _binding.firstMatch(line);
      if (binding != null && binding[1] == peer) {
        bindings.add(binding[2]!);
        continue;
      }
      final row = _rule.firstMatch(line);
      if (row != null) {
        rows.add(row);
        continue;
      }
      // Keep the scope deliberately narrow. Mixed address families, peer
      // templates, route maps, deletions and custom matches require a full
      // policy evaluator rather than a best guess.
      return answer(unknown);
    }
    if (bindings.length != 1 || rows.isEmpty) return answer(unknown);
    final name = bindings.single;
    final rules = <int, ({bool allow, int addr, int base, int min, int max})>{};
    for (final row in rows) {
      if (row[1] != name) return answer(unknown);
      final seq = int.parse(row[2]!);
      final prefix = _prefix(row[4]!);
      final ge = int.tryParse(row[5] ?? '');
      final le = int.tryParse(row[6] ?? '');
      if (prefix == null ||
          seq < 1 ||
          seq > 4294967294 ||
          rules.containsKey(seq)) {
        return answer(unknown);
      }
      final base = prefix.length;
      final min = ge ?? base;
      final max = le ?? (ge == null ? base : 32);
      if (min < base || max > 32 || max < min) return answer(unknown);
      rules[seq] = (
        allow: row[3] == 'permit',
        addr: prefix.address,
        base: base,
        min: min,
        max: max,
      );
    }
    final caveat = t(
      'This is a judgment of the provided list only. It does not verify peer state, actual advertisements, or acceptance by the peer.',
      '\u0647\u0630\u0627 \u062d\u0643\u0645 \u0627\u0644\u0642\u0627\u0626\u0645\u0629 \u0627\u0644\u0645\u0639\u0631\u0648\u0636\u0629 \u0641\u0642\u0637\u060c \u0648\u0644\u0627 \u064a\u062b\u0628\u062a \u0623\u0646 \u0627\u0644\u062c\u0644\u0633\u0629 \u0645\u062a\u0635\u0644\u0629 \u0623\u0648 \u0623\u0646 \u0627\u0644\u0645\u0633\u0627\u0631 \u0623\u064f\u0639\u0644\u0646 \u0641\u0639\u0644\u064b\u0627 \u0623\u0648 \u0642\u0628\u0644\u0647 \u0627\u0644\u062c\u0627\u0631.',
    );
    for (final seq in rules.keys.toList()..sort()) {
      final r = rules[seq]!;
      if (target.length < r.min ||
          target.length > r.max ||
          (target.address & _mask(r.base)) != r.addr) {
        continue;
      }
      final result = r.allow
          ? t(
              'Permit by rule',
              '\u062a\u0633\u0645\u062d \u0627\u0644\u0642\u0627\u0639\u062f\u0629',
            )
          : t(
              'Deny by rule',
              '\u062a\u0631\u0641\u0636 \u0627\u0644\u0642\u0627\u0639\u062f\u0629',
            );
      return answer('$result $name seq $seq (${scope[2]}). $caveat');
    }
    return answer(
      t(
        'Implicit deny: no displayed rule matches the prefix. $caveat',
        '\u0631\u0641\u0636 \u0636\u0645\u0646\u064a: \u0639\u0631\u0636 \u0627\u0644\u0642\u0627\u0626\u0645\u0629 \u0644\u0627 \u064a\u062d\u062a\u0648\u064a \u0642\u0627\u0639\u062f\u0629 \u0645\u0637\u0627\u0628\u0642\u0629. $caveat',
      ),
    );
  }

  static int _mask(int bits) =>
      bits == 0 ? 0 : (0xffffffff << (32 - bits)) & 0xffffffff;

  static ({int address, int length})? _prefix(String raw) {
    final match = RegExp(
      r'^(\d+\.\d+\.\d+\.\d+)/(0|[1-9]\d?)$',
    ).firstMatch(raw);
    if (match == null) return null;
    final ip = NetworkTools.ipToInt(match[1]!);
    final bits = int.parse(match[2]!);
    if (ip == null ||
        bits > 32 ||
        NetworkTools.intToIp(ip) != match[1] ||
        (ip & _mask(bits)) != ip) {
      return null;
    }
    return (address: ip, length: bits);
  }
}
