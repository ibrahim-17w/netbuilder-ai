import 'network_tools.dart';

/// Reads explicit DHCPv4 packet summaries, not live captures or configurations.
abstract final class DhcpRelayEvidence {
  static final _header = RegExp(
    r'^DHCPv4 (client-link|server-link) ([\w.-]{1,48}):$',
    caseSensitive: false,
  );
  static final _packet = RegExp(
    r'^(?:DHCP)?(DISCOVER|OFFER)(?:\s+(.*))?$',
    caseSensitive: false,
  );
  static final _field = RegExp(r'^(xid|chaddr|giaddr|server-id|yiaddr)=(\S+)$');
  static final _xid = RegExp(r'^0x[0-9a-f]{1,8}$');
  static final _mac = RegExp(r'^[0-9a-f]{2}(?::[0-9a-f]{2}){5}$');
  static final _ipv4 = RegExp(r'^(?:\d{1,3}\.){3}\d{1,3}$');
  static final _intro = RegExp(
    r'^(?:please\s+)?(?:compare|check|read|interpret)\b.{0,110}\bdhcp\b',
    caseSensitive: false,
  );

  static _DhcpPacket? _readPacket(String line) {
    final m = _packet.firstMatch(line);
    if (m == null || m[2] == null) return null;
    final fields = <String, String>{};
    for (final token in m[2]!.toLowerCase().split(RegExp(r'\s+'))) {
      final field = _field.firstMatch(token);
      if (field == null || fields.containsKey(field[1])) return null;
      fields[field[1]!] = field[2]!;
    }
    final offer = m[1]!.toUpperCase() == 'OFFER';
    final xid = fields['xid'], mac = fields['chaddr'], relay = fields['giaddr'];
    final server = fields['server-id'], ip = fields['yiaddr'];
    if (xid == null ||
        !_xid.hasMatch(xid) ||
        mac == null ||
        !_mac.hasMatch(mac) ||
        relay == null ||
        !_ipv4.hasMatch(relay) ||
        NetworkTools.ipToInt(relay) == null ||
        (offer
            ? server == null ||
                  ip == null ||
                  !_hostAddress(server) ||
                  !_hostAddress(ip)
            : server != null || ip != null)) {
      return null;
    }
    return (
      offer: offer,
      xid: int.parse(xid.substring(2), radix: 16),
      mac: mac,
      giaddr: relay,
      server: server,
      yiaddr: ip,
    );
  }

  static String? reply(
    String raw, {
    required bool arabic,
    void Function(
      ({
        int xid,
        String mac,
        Set<String> clientDiscovers,
        Set<String> serverDiscovers,
        Set<(String?, String?, String)> serverOffers,
        Set<(String?, String?, String)> matchedOffers,
      }),
    )?
    onObserved,
  }) {
    if (raw.length > 8192) return null;
    final lines = raw
        .split('\n')
        .map((line) => line.trim())
        .where(
          (line) => line.isNotEmpty && !line.startsWith('\u0060\u0060\u0060'),
        )
        .toList();
    if (lines.length > 1 &&
        !_header.hasMatch(lines.first) &&
        _header.hasMatch(lines[1]) &&
        lines.first.length <= 130 &&
        (_intro.hasMatch(lines.first) ||
            lines.first.endsWith('?') ||
            lines.first.endsWith('\u061f'))) {
      lines.removeAt(0);
    }
    if (lines.isEmpty || !_header.hasMatch(lines.first)) return null;
    final format = arabic
        ? '\u0623\u0631\u0633\u0644 \u0645\u0642\u062a\u0637\u0641\u064a\u0646 \u0643\u0627\u0645\u0644\u064a\u0646 \u0645\u0646 \u062c\u0647\u0629 \u0627\u0644\u0639\u0645\u064a\u0644 \u0648\u062c\u0647\u0629 \u0627\u0644\u062e\u0627\u062f\u0645. \u0623\u062f\u0631\u062c xid \u0648chaddr \u0648giaddr \u0644\u0643\u0644 \u0631\u0633\u0627\u0644\u0629\u060c \u0648\u0645\u0639\u0631\u0651\u0641 \u0627\u0644\u062e\u0627\u062f\u0645 \u0648\u0639\u0646\u0648\u0627\u0646 \u0627\u0644\u0639\u0631\u0636 \u0644\u0643\u0644 OFFER.'
        : 'Supply one named DHCPv4 client-link section and one server-link '
              'section from the same capture window. Include xid, chaddr and '
              'giaddr per packet, plus server-id and yiaddr for each OFFER.';
    final scopes = <String, ({String name, List<_DhcpPacket> rows})>{};
    String? active;
    for (final line in lines) {
      final header = _header.firstMatch(line);
      if (header != null) {
        active = header[1]!.toLowerCase();
        if (scopes.containsKey(active)) return format;
        scopes[active] = (name: header[2]!, rows: []);
        continue;
      }
      final packet = _readPacket(line);
      if (active == null || packet == null) return format;
      scopes[active]!.rows.add(packet);
    }
    final client = scopes['client-link'], server = scopes['server-link'];
    if (client == null ||
        server == null ||
        client.name.toLowerCase() == server.name.toLowerCase() ||
        client.rows.isEmpty ||
        server.rows.isEmpty) {
      return format;
    }
    final packets = [...client.rows, ...server.rows];
    final identities = {for (final row in packets) (row.xid, row.mac)};
    if (identities.length != 1) {
      return arabic
          ? '\u0627\u0644\u0645\u0642\u062a\u0637\u0641\u0627\u0646 \u0644\u0627 \u064a\u062b\u0628\u062a\u0627\u0646 \u0623\u0646\u0647\u0645\u0627 \u0644\u0644\u0645\u0639\u0627\u0645\u0644\u0629 \u0648\u0627\u0644\u0639\u0645\u064a\u0644 \u0646\u0641\u0633\u064a\u0647\u0645\u0627\u061b \u0644\u0627 \u062a\u0631\u0628\u0637 \u0627\u0644\u0631\u0633\u0627\u0626\u0644 \u0645\u0646 xid \u0648\u062d\u062f\u0647.'
          : 'These snippets do not establish the same DHCPv4 client and '
                'transaction. Match both xid and chaddr; an xid alone can collide.';
    }
    final discoversA = {
      for (final p in client.rows)
        if (!p.offer) p.giaddr,
    };
    final discoversB = {
      for (final p in server.rows)
        if (!p.offer) p.giaddr,
    };
    final offersA = {
      for (final p in client.rows)
        if (p.offer) (p.server, p.yiaddr, p.giaddr),
    };
    final offersB = {
      for (final p in server.rows)
        if (p.offer) (p.server, p.yiaddr, p.giaddr),
    };
    final matched = offersA.intersection(offersB);
    final missing = offersB.difference(offersA);
    final identity = identities.single;
    onObserved?.call((
      xid: identity.$1,
      mac: identity.$2,
      clientDiscovers: Set.unmodifiable(discoversA),
      serverDiscovers: Set.unmodifiable(discoversB),
      serverOffers: Set.unmodifiable(offersB),
      matchedOffers: Set.unmodifiable(matched),
    ));
    final out = <String>[];
    if (discoversA.isNotEmpty && discoversB.isNotEmpty) {
      out.add(
        arabic
            ? '\u0638\u0647\u0631 DISCOVER \u0627\u0644\u0645\u0637\u0627\u0628\u0642 \u0641\u064a \u0627\u0644\u0645\u0642\u062a\u0637\u0641\u064a\u0646.'
            : 'The matching DISCOVER appears at both capture points.',
      );
      if (discoversA.length == 1 && discoversB.length == 1) {
        out.add(
          'giaddr: ${client.name} ${discoversA.single}; ${server.name} ${discoversB.single}.',
        );
      }
    }
    if (matched.isNotEmpty) {
      out.add(
        arabic
            ? '\u0638\u0647\u0631 OFFER \u0627\u0644\u0645\u0637\u0627\u0628\u0642 \u0641\u064a \u0645\u0642\u062a\u0637\u0641\u064a \u0627\u0644\u062e\u0627\u062f\u0645 \u0648\u0627\u0644\u0639\u0645\u064a\u0644. \u0647\u0630\u0627 \u0644\u064a\u0633 \u062f\u0644\u064a\u0644\u0627\u064b \u0639\u0644\u0649 \u0627\u0633\u062a\u0644\u0627\u0645 ACK \u0623\u0648 \u062a\u062b\u0628\u064a\u062a \u0627\u0644\u0639\u0646\u0648\u0627\u0646.'
            : 'The matching OFFER appears in both snippets (same server identifier '
                  'offered address and relay address). That does not prove ACK or a bound lease.',
      );
    }
    if (missing.isNotEmpty) {
      out.add(
        arabic
            ? '\u0638\u0647\u0631 OFFER \u0641\u064a \u0645\u0642\u062a\u0637\u0641 \u0627\u0644\u062e\u0627\u062f\u0645 \u0648\u0644\u0645 \u064a\u0638\u0647\u0631 \u0639\u0631\u0636\u0647 \u0627\u0644\u0645\u0637\u0627\u0628\u0642 \u0641\u064a \u0645\u0642\u062a\u0637\u0641 \u0627\u0644\u0639\u0645\u064a\u0644. \u0627\u0641\u062d\u0635 \u0627\u0644\u0627\u0644\u062a\u0642\u0627\u0637 \u0639\u0644\u0649 \u0648\u0627\u062c\u0647\u062a\u064a \u0627\u0644\u0645\u0631\u062d\u0651\u0644 \u0636\u0645\u0646 \u0627\u0644\u0641\u062a\u0631\u0629 \u0646\u0641\u0633\u0647\u0627 \u0642\u0628\u0644 \u062a\u063a\u064a\u064a\u0631 \u0627\u0644\u0625\u0639\u062f\u0627\u062f\u0627\u062a.'
            : 'A server-side OFFER has no matching OFFER in the client-side snippet. '
                  'Compare that transaction at both relay interfaces in the same '
                  'time window before changing the relay or the pool.',
      );
      for (final offer in missing) {
        out.add(
          'OFFER: server-id ${offer.$1}; yiaddr ${offer.$2}; giaddr ${offer.$3}.',
        );
      }
    } else if (matched.isEmpty) {
      out.add(
        arabic
            ? '\u0627\u0644\u0645\u0642\u062a\u0637\u0641\u0627\u062a \u0644\u0627 \u062a\u062b\u0628\u062a \u0648\u0635\u0648\u0644 \u0639\u0631\u0636 \u0645\u0637\u0627\u0628\u0642 \u0625\u0644\u0649 \u0627\u0644\u0639\u0645\u064a\u0644. \u062a\u062d\u0642\u0651\u0642 \u0645\u0646 \u0646\u0642\u0627\u0637 \u0627\u0644\u0627\u0644\u062a\u0642\u0627\u0637 \u0648\u0641\u062a\u0631\u0627\u062a\u0647\u0627.'
            : 'These snippets do not establish that a matching OFFER reached the '
                  'client-side capture point. Verify the capture points and window.',
      );
    }
    out.add(
      arabic
          ? '\u0627\u0644\u0646\u062a\u064a\u062c\u0629 \u062a\u062e\u0635 \u0627\u0644\u0645\u0642\u062a\u0637\u0641\u0627\u062a \u0641\u0642\u0637\u060c \u0648\u0644\u0627 \u062a\u062b\u0628\u062a \u0625\u0633\u0642\u0627\u0637 \u0627\u0644\u062d\u0632\u0645\u0629 \u0623\u0648 \u0627\u0644\u0633\u0628\u0628 \u0627\u0644\u062c\u0630\u0631\u064a.'
          : 'This comparison describes the pasted snippets only; it does not '
                'establish packet loss or a root cause.',
    );
    return out.join('\n');
  }

  static bool _hostAddress(String ip) {
    if (!_ipv4.hasMatch(ip)) return false;
    final parsed = NetworkTools.ipToInt(ip);
    if (parsed == null) return false;
    final octet = parsed >> 24;
    return octet > 0 && octet != 127 && octet < 224;
  }
}

typedef _DhcpPacket = ({
  bool offer,
  int xid,
  String mac,
  String giaddr,
  String? server,
  String? yiaddr,
});
