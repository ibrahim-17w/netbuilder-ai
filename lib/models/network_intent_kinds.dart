part of 'network_intent.dart';

/// Device kinds and the lookups over them ([DeviceKind],
/// [deviceKindOf], [deviceKindFor]), the parsed [Credential]s a brief
/// supplied, and one interface address ([InterfaceAddr]). Moved
/// verbatim out of network_intent.dart; still one library.

/// One device kind the planner can put on the canvas.
///
/// A single table instead of six scattered `if (type == ...)` ladders: the
/// planner reads the keywords, the adapters read `cli`/`ipConfig`/`wired`,
/// and the executor gets the interface name in `port`, so adding a device is
/// one entry rather than a change in five files.
/// One account a brief actually supplies, with where it was said.
///
/// [at] and [text] are what let a parser decide WHICH server the credential
/// belongs to: the account is found inside a sentence, and the node named
/// nearest in front of that sentence is the one it configures.
class Credential {
  final String username;
  final String password;

  /// Offset in the source text where the credential was written.
  final int at;

  /// The matched phrase, for the same ownership decision.
  final String text;

  const Credential(this.username, this.password, this.at, this.text);
}

/// A single table instead of six scattered `if (type == ...)` ladders: the
/// planner reads the keywords, the adapters read `cli`/`ipConfig`/`wired`,
/// and the executor gets the interface name in `port`, so adding a device is
/// one entry rather than a change in five files.
class DeviceKind {
  final String type;

  /// Words that request this kind.  Matched case-insensitively, longest
  /// phrase first, so 'wireless controller' never reads as 'wireless'.
  final List<String> keywords;

  /// Best-fit Packet Tracer models, preferred first.
  final List<String> models;

  /// The interface spec used when this device hangs off a switch.  Empty
  /// means the executor must not invent a cable for it.
  final String port;

  /// Has an IOS-style CLI in Packet Tracer (so it can be typed into).
  final bool cli;

  /// Configured through Desktop > IP Configuration.
  final bool ipConfig;

  /// Joins the network wirelessly (no cable; PT associates it with the AP).
  final bool wireless;

  const DeviceKind({
    required this.type,
    required this.keywords,
    required this.models,
    this.port = '',
    this.cli = false,
    this.ipConfig = false,
    this.wireless = false,
  });

  bool get wired => port.isNotEmpty;
}

/// Every device kind the offline planner understands.  Packet Tracer 9.x
/// names are used verbatim, because that is what the executor clicks.

/// Canonical node-name prefixes per device kind (FW1, AP1, ISP1, ...).

String devicePrefix(String type) => devicePrefixes[type] ?? type.toUpperCase();

/// The kind with this canonical type, or null.
DeviceKind? deviceKindOf(String type) {
  final t = type.trim().toLowerCase();
  for (final kind in deviceKinds) {
    if (kind.type == t) return kind;
  }
  return null;
}

/// The kind whose keyword matches this text first (longest keyword wins).
DeviceKind? deviceKindFor(String word) {
  final w = word.trim().toLowerCase();
  DeviceKind? best;
  var bestLen = 0;
  for (final kind in deviceKinds) {
    for (final k in kind.keywords) {
      if (k == w && k.length > bestLen) {
        best = kind;
        bestLen = k.length;
      }
    }
  }
  return best;
}

class InterfaceAddr {
  final String node;
  final String iface;
  final String ipCidr; // e.g. 192.168.1.1/24

  /// Optional IPv6 address for this interface, e.g. 2001:db8:1::1/64.
  /// Router interfaces get it spelled out; endpoints are left null and use
  /// SLAAC/autoconfig against the router advertisement instead.
  final String? ip6Cidr;

  const InterfaceAddr({
    required this.node,
    required this.iface,
    required this.ipCidr,
    this.ip6Cidr,
  });

  Map<String, dynamic> toJson() => {
    'node': node,
    'iface': iface,
    'ipCidr': ipCidr,
    if (ip6Cidr != null) 'ip6Cidr': ip6Cidr,
  };

  factory InterfaceAddr.fromJson(Map<String, dynamic> j) => InterfaceAddr(
    node: j['node'] as String,
    iface: j['iface'] as String,
    ipCidr: j['ipCidr'] as String,
    ip6Cidr: j['ip6Cidr'] is String && (j['ip6Cidr'] as String).isNotEmpty
        ? j['ip6Cidr'] as String
        : null,
  );
}
