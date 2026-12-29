import 'package:uuid/uuid.dart';

import 'session_state.dart';

/// Names a conversation from the first thing the user asked.
///
/// Deliberately deterministic and offline: a title is needed the moment the
/// first answer lands, it must never be the reason a turn is slow, and a model
/// hallucinating a subject for the chat is worse than a plain one. The result
/// is short and specific - "PC1 Gateway Problem", "OSPF Troubleshooting",
/// "office-network Network Analysis" - because that is what a person scans a
/// list for. The user can always rename it.
class ConversationTitles {
  const ConversationTitles._();

  /// Raw conversation ids are storage keys ("chat 0:1228"), not names. A
  /// conversation the user has not sent anything to yet - or a legacy one
  /// that never got a title - displays as "New conversation" everywhere a
  /// human reads it: sidebar, pane header, welcome subtitle.
  static final RegExp _rawId = RegExp(r'^chat (?:\d+:\d+|[0-9a-f-]{36})$');

  static String newId() => 'chat ${const Uuid().v4()}';

  /// The name a person should see for [title].
  static String display(String title) {
    final t = title.trim();
    if (t.isEmpty || t.toLowerCase() == 'default' || _rawId.hasMatch(t)) {
      return 'New conversation';
    }
    return t;
  }

  /// True when [project] is a raw storage id rather than a real name - the
  /// welcome subtitle must not say "This conversation is about chat 0:1228".
  static bool isRawId(String project) => _rawId.hasMatch(project.trim());

  /// What the chat is about, when the wording says so. Order matters: the
  /// first match wins, so the more specific protocol names come before the
  /// broader ones.
  static const _topics = <String, String>{
    'ospf': 'OSPF',
    'eigrp': 'EIGRP',
    'bgp': 'BGP',
    'rip': 'RIP',
    'vlan': 'VLAN',
    'vlans': 'VLAN',
    'trunk': 'Trunking',
    'etherchannel': 'EtherChannel',
    'lacp': 'EtherChannel',
    'spanning-tree': 'Spanning-Tree',
    'spanning tree': 'Spanning-Tree',
    'stp': 'Spanning-Tree',
    'hsrp': 'HSRP',
    'acl': 'ACL',
    'nat': 'NAT',
    'dhcp': 'DHCP',
    'dns': 'DNS',
    'aaa': 'AAA',
    'tacacs': 'AAA',
    'radius': 'AAA',
    'ipsec': 'IPsec VPN',
    'vpn': 'VPN',
    'ssh': 'SSH',
    'telnet': 'Telnet',
    'ipv6': 'IPv6',
    'subnet': 'Subnetting',
    'gateway': 'Gateway',
    'ping': 'Connectivity',
    'unreachable': 'Connectivity',
    'traceroute': 'Connectivity',
    'wireless': 'Wireless',
    'firewall': 'Firewall',
  };

  /// The most useful title this first message can produce.
  static String generate(String firstMessage) {
    final raw = firstMessage.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (raw.isEmpty) return 'New chat';

    final lower = raw.toLowerCase();
    final devices = SessionState.devicesIn(raw);
    final topic = _topicIn(lower);
    final project = _projectIn(raw);

    if (project != null) {
      return '$project Network Analysis';
    }
    // The brief names the network the plan will carry: "Build the enterprise
    // network for company Contoso", "a campus network named campus-core".
    // Titled from those words, ten enterprise labs no longer all read as
    // their first troubleshooting topic.
    final named = _namedNetworkIn(lower);
    if (named != null) return _title(named);
    if (topic != null && devices.isNotEmpty) {
      return '${devices.first} $topic Problem';
    }
    if (topic != null) return '$topic Troubleshooting';
    if (devices.isNotEmpty) {
      return devices.length == 1
          ? '${devices.first} Problem'
          : '${devices.take(2).join(' and ')} Problem';
    }
    return _fallback(raw);
  }

  /// The network name in a brief: "network named X", "network for company
  /// X", "lab named X". Null when the words carry no name.
  ///
  /// A name needs its cue word. Without one, "a network with 2 routers"
  /// read the inventory as the name - which titled the conversation (and
  /// would name the file) "with 2 routers and 4 switches".
  static final RegExp _namedNetwork = RegExp(
    r'(?:network|lab|project|topology)\s+'
    r'(?:for\s+(?:company|client|customer|us|me)\s+|named\s+|called\s+)'
    r'([A-Za-z][A-Za-z0-9_. -]{1,38}?)(?:\.|,|;|\s+with\s+|\s+at\s+'
    r'|\s+running\s+|\s+HQ\b|$)',
    caseSensitive: false,
  );

  /// The name the brief gives the network, in the spelling the user wrote.
  ///
  /// This is what the plan is named and what the generated file is called: a
  /// lab asked for as "release-validation" must not arrive as `chat.pkt`. The
  /// patterns are deliberately explicit ("named", "called", "network for
  /// company") so ordinary prose such as "build a network with 2 routers"
  /// never turns into a name.
  static String? requestedNetworkName(String raw) {
    for (final m in _namedNetwork.allMatches(raw)) {
      final name = (m.group(1) ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
      if (name.isEmpty) continue;
      if (const [
        'the',
        'a',
        'an',
        'this',
        'that',
        'company',
        'client',
      ].contains(name.toLowerCase())) {
        continue;
      }
      return name;
    }
    return null;
  }

  static String? _namedNetworkIn(String lower) {
    final name = requestedNetworkName(lower);
    return name == null ? null : _title(name);
  }

  static String? _topicIn(String lower) {
    String? best;
    var bestAt = 1 << 30;
    _topics.forEach((word, label) {
      final at = lower.indexOf(word);
      if (at >= 0 && at < bestAt) {
        bestAt = at;
        best = label;
      }
    });
    return best;
  }

  /// A `.pkt`/project name in the sentence, e.g. "analyze office-network.pkt".
  static String? _projectIn(String raw) {
    final match = RegExp(
      r'([A-Za-z0-9][A-Za-z0-9_.\- ]{1,40})\.pkt\b',
      caseSensitive: false,
    ).firstMatch(raw);
    if (match == null) return null;
    final name = match.group(1)!.trim();
    return name.isEmpty ? null : _title(name);
  }

  /// No structure to lean on: the user's own words, cut at a word boundary.
  static String _fallback(String raw) {
    var text = raw;
    for (final opener in const [
      'please ',
      'can you ',
      'could you ',
      'i want to ',
      'i need to ',
      'help me ',
      'tell me ',
      'show me ',
      'how do i ',
      'what is ',
      'what are ',
    ]) {
      if (text.toLowerCase().startsWith(opener)) {
        text = text.substring(opener.length);
        break;
      }
    }
    text = text.replaceAll(RegExp(r'[.?!]+$'), '').trim();
    if (text.length > 44) {
      final cut = text.substring(0, 44);
      final space = cut.lastIndexOf(' ');
      text = '${space > 20 ? cut.substring(0, space) : cut}...';
    }
    return _title(text);
  }

  static String _title(String text) {
    if (text.isEmpty) return 'New chat';
    return text[0].toUpperCase() + text.substring(1);
  }
}
