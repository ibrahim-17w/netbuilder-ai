part of 'network_intent.dart';

/// The plan's building blocks: one device ([NetNode]) and one cable
/// ([NetLink]), with their JSON forms. Moved verbatim out of
/// network_intent.dart; still one library, so nothing else changed.

class NetNode {
  final String name;
  final String type; // router, switch, pc, server, firewall, cloud
  final String? model; // e.g. c3725, 2960
  final bool exactModel;
  final List<String> modules;

  /// Exact bundled hardware variant selected by the user. Preserve the key
  /// verbatim: module sets alone cannot identify a physical slot layout.
  /// Null retains the legacy model/module-inclusion selection behavior.
  final String? variantKey;
  final String? mgmtIp;

  /// Explicit site ownership when the source brief scopes this device to a
  /// named or repeated site. Null means the source did not identify a site.
  final String? siteId;

  /// Server roles for Services-tab automation: dhcp, dns, http, aaa,
  /// email, ftp, ntp, tftp, syslog. Empty for all other types.
  final List<String> services;

  /// Optional, target-neutral rules for the requested server services.
  /// Examples: {'dns': {'records': [...]}} or
  /// {'email': {'domain': 'lab.local', 'users': [...]}}.
  /// Password-like values are removed from planner/export context.
  final Map<String, dynamic> serviceRules;

  const NetNode({
    required this.name,
    required this.type,
    this.model,
    this.exactModel = false,
    this.modules = const [],
    this.variantKey,
    this.mgmtIp,
    this.siteId,
    this.services = const [],
    this.serviceRules = const {},
  });

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
    'name': name,
    'type': type,
    if (model != null) 'model': model,
    if (exactModel) 'exactModel': true,
    if (modules.isNotEmpty) 'modules': modules,
    if (variantKey != null) 'variantKey': variantKey,
    if (mgmtIp != null) 'mgmtIp': mgmtIp,
    if (siteId != null) 'siteId': siteId,
    if (services.isNotEmpty) 'services': services,
    if (serviceRules.isNotEmpty)
      'serviceRules': _copyServiceValue(serviceRules, includeSecrets),
  };

  factory NetNode.fromJson(Map<String, dynamic> j) => NetNode(
    name: j['name'] as String? ?? '',
    type: j['type'] as String? ?? '',
    model: j['model'] as String?,
    exactModel: j['exactModel'] == true,
    modules: List<String>.from(j['modules'] ?? const []),
    variantKey: j['variantKey'] as String?,
    mgmtIp: j['mgmtIp'] as String?,
    siteId: j['siteId'] as String?,
    services: ((j['services'] as List?) ?? [])
        .map((e) => e.toString())
        .toList(),
    serviceRules: Map<String, dynamic>.from(
      (j['serviceRules'] as Map?) ?? const {},
    ),
  );
}

dynamic _copyServiceValue(dynamic value, bool includeSecrets) {
  if (value is Map) {
    final out = <String, dynamic>{};
    for (final entry in value.entries) {
      final key = entry.key.toString();
      if (!includeSecrets &&
          RegExp(
            r'(password|secret|psk|token)',
            caseSensitive: false,
          ).hasMatch(key)) {
        continue;
      }
      out[key] = _copyServiceValue(entry.value, includeSecrets);
    }
    return out;
  }
  if (value is List) {
    return value
        .map((item) => _copyServiceValue(item, includeSecrets))
        .toList();
  }
  return value;
}

class NetLink {
  final String a;
  final String aIf;
  final String b;
  final String bIf;

  /// Cable kind the executor must pick: 'copper' (default), 'copper-cross',
  /// 'serial', 'serial-dce', 'serial-dte', 'fiber', 'console'.  A link whose
  /// interfaces are Serial ports is wired as serial whatever this says - the
  /// field exists for the pairs the interface names cannot express.
  final String? cable;
  final bool exactPorts;

  /// Which endpoint supplies the clock on a serial link: 'a', 'b', or a
  /// device name.  Null leaves the executor's deterministic default ('a'),
  /// and this same side is the one whose interface config gets `clock rate`.
  final String? dce;

  const NetLink({
    required this.a,
    required this.aIf,
    required this.b,
    required this.bIf,
    this.cable,
    this.exactPorts = false,
    this.dce,
  });

  /// True when either end sits on a Serial port.
  bool get isSerial =>
      RegExp(
        r'^(?:s|se|ser|serial)\d',
        caseSensitive: false,
      ).hasMatch(aIf.replaceAll(' ', '')) ||
      RegExp(
        r'^(?:s|se|ser|serial)\d',
        caseSensitive: false,
      ).hasMatch(bIf.replaceAll(' ', '')) ||
      (cable ?? '').toLowerCase().startsWith('serial');

  /// The endpoint that clocks this link ('a' unless stated otherwise).
  ///
  /// The hint may be the side ('a'/'b') or the device name the brief named
  /// as the clocking end ("R1 is the only DCE end"), and either end can be
  /// the one that was named - so both sides are compared, not just 'b'.
  String get dceEnd {
    final hint = (dce ?? '').trim().toLowerCase();
    if (hint == 'b' || hint == b.toLowerCase()) return 'b';
    if (hint.isEmpty && cable == 'serial-dte') return 'b';
    return 'a';
  }

  Map<String, dynamic> toJson() => {
    'a': a,
    'aIf': aIf,
    'b': b,
    'bIf': bIf,
    if (cable != null) 'cable': cable,
    if (exactPorts) 'exactPorts': true,
    if (dce != null) 'dce': dce,
  };

  factory NetLink.fromJson(Map<String, dynamic> j) => NetLink(
    a: j['a'] as String,
    aIf: j['aIf'] as String,
    b: j['b'] as String,
    bIf: j['bIf'] as String,
    cable: j['cable'] as String?,
    exactPorts: j['exactPorts'] == true,
    dce: j['dce'] as String?,
  );

  /// Device kinds whose port is a SWITCH port - the port a straight-through
  /// copper cable exists for.
  ///
  /// A hub, a cloud and a modem are the same shape: several Ethernet ports
  /// bridged together. Everything else (a router, a firewall, a PC, a server,
  /// a phone, an access point) presents a host/DTE-style port.
  static const Set<String> _switchLike = {
    'switch',
    'hub',
    'bridge',
    'cloud',
    'modem',
    'wlc',
  };

  /// True when a copper link between these two device kinds needs a CROSSOVER
  /// cable rather than the default straight-through.
  ///
  /// The rule is "crossover when both ends are the same shape" - router to
  /// router, switch to switch, PC to PC, and a host plugged straight into a
  /// router all put transmit on the pin the other end transmits on, which is
  /// exactly what a straight-through cable cannot carry. A straight-through is
  /// only correct between a switch port and something that is not another
  /// switch port.
  ///
  /// This is not cosmetic. Packet Tracer holds such a link DOWN: both ports
  /// stay down, the cable is drawn red, and every packet that has to cross it
  /// is dropped in simulation - so a generated two-router lab's whole transit
  /// network was dead on arrival while the file itself looked perfect.
  static bool pairNeedsCrossover(String typeA, String typeB) {
    final a = typeA.trim().toLowerCase();
    final b = typeB.trim().toLowerCase();
    return _switchLike.contains(a) == _switchLike.contains(b);
  }
}
