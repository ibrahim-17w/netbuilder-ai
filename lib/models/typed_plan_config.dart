// Typed per-device / per-interface configuration.
//
// Today a plan states routing as one global string
// (`NetworkIntent.routing`, network_intent.dart:34) and security as
// singleton booleans on `SecurityIntent` (network_intent_security.dart),
// while the Cisco adapter hardcodes the rest: OSPF process 1 in area 0
// (cisco_adapter.dart:58,62), EIGRP AS 10 (:70), BGP AS 65001 (:105),
// EtherChannel `channel-group 1 mode ...` (:498), HSRP `standby 1 ...`
// (:570) and edge PAT overload (:1222). Two routers therefore cannot
// run different protocols, and a switch port cannot say which ACL it
// carries.
//
// These types are the per-device source of truth that replaces those
// globals. They are deliberately plain values with lenient JSON
// (missing keys become defaults, extra keys are ignored, like
// `NetNode.fromJson`), so the integrator can compile the legacy
// `routing` string and `SecurityIntent` fields FROM them and old
// saved plans keep working unchanged. Nothing here renders IOS; the
// adapters do that.

/// True when a service-rule / config key names a credential.
///
/// Mirrors the pattern `_copyServiceValue` already uses to strip
/// secrets from planner exports (network_intent_nodes.dart:84-88):
/// anything matching `password|secret|psk|token` (any case) is a
/// secret and must stay out of `includeSecrets: false` JSON.
bool isSecretKey(String key) =>
    RegExp(r'(password|secret|psk|token)', caseSensitive: false).hasMatch(key);

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String _text(dynamic value, [String fallback = '']) =>
    value == null ? fallback : value.toString();

String? _optionalText(dynamic value) => value?.toString();

int? _optionalInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

int _intOr(dynamic value, int fallback) => _optionalInt(value) ?? fallback;

bool _boolOr(dynamic value, bool fallback) => value is bool ? value : fallback;

List<String> _stringList(dynamic value) =>
    value is List ? [for (final e in value) e.toString()] : const <String>[];

List<int> _intList(dynamic value) => value is List
    ? [
        for (final e in value)
          if (_optionalInt(e) != null) _optionalInt(e)!,
      ]
    : const <int>[];

/// One interface's Layer-2 / gateway / NAT / ACL settings on one device.
///
/// Every field is optional except [device] and [iface]: a null field
/// means "not stated", and the adapter then applies its existing
/// default (or writes no line), exactly as it does for a legacy plan
/// today.
///
/// * [mode] is `'access'` or `'trunk'` (`switchport mode ...`,
///   cisco_adapter.dart:326,333).
/// * [channelGroup] is the group number as text (`channel-group 1`,
///   :498); [channelProtocol] is the family, `'lacp'` or `'pagp'`,
///   like `SecurityIntent.etherChannelProtocol`. The adapter still
///   picks active/passive or desirable/auto per side (:487-490).
/// * [standbyGroup] / [standbyPriority] / [standbyVirtualIp] are the
///   HSRP lines the adapter hardcodes today (`standby 1 ip ...`
///   :570, priorities 110/100 :556-558).
/// * [natSide] is `'inside'` or `'outside'` (`ip nat inside/outside`,
///   :1227,1231).
/// * [aclIn] / [aclOut] name the access list applied to this
///   interface. The adapter only ever writes `... out` today
///   (:751,786); `in` is kept so the typed form can say it.
class InterfaceConfig {
  final String device;
  final String iface;
  final String? mode; // 'access' | 'trunk' | null
  final int? accessVlan;
  final int? nativeVlan;
  final List<int> trunkAllowedVlans;
  final bool? shutdown;
  final String? description;
  final String? channelGroup;
  final String? channelProtocol; // 'lacp' | 'pagp' | null
  final int? standbyGroup;
  final int? standbyPriority;
  final String? standbyVirtualIp;
  final String? natSide; // 'inside' | 'outside' | null
  final String? aclIn;
  final String? aclOut;

  const InterfaceConfig({
    required this.device,
    required this.iface,
    this.mode,
    this.accessVlan,
    this.nativeVlan,
    this.trunkAllowedVlans = const [],
    this.shutdown,
    this.description,
    this.channelGroup,
    this.channelProtocol,
    this.standbyGroup,
    this.standbyPriority,
    this.standbyVirtualIp,
    this.natSide,
    this.aclIn,
    this.aclOut,
  });

  InterfaceConfig copyWith({
    String? device,
    String? iface,
    String? mode,
    int? accessVlan,
    int? nativeVlan,
    List<int>? trunkAllowedVlans,
    bool? shutdown,
    String? description,
    String? channelGroup,
    String? channelProtocol,
    int? standbyGroup,
    int? standbyPriority,
    String? standbyVirtualIp,
    String? natSide,
    String? aclIn,
    String? aclOut,
  }) => InterfaceConfig(
    device: device ?? this.device,
    iface: iface ?? this.iface,
    mode: mode ?? this.mode,
    accessVlan: accessVlan ?? this.accessVlan,
    nativeVlan: nativeVlan ?? this.nativeVlan,
    trunkAllowedVlans: trunkAllowedVlans ?? this.trunkAllowedVlans,
    shutdown: shutdown ?? this.shutdown,
    description: description ?? this.description,
    channelGroup: channelGroup ?? this.channelGroup,
    channelProtocol: channelProtocol ?? this.channelProtocol,
    standbyGroup: standbyGroup ?? this.standbyGroup,
    standbyPriority: standbyPriority ?? this.standbyPriority,
    standbyVirtualIp: standbyVirtualIp ?? this.standbyVirtualIp,
    natSide: natSide ?? this.natSide,
    aclIn: aclIn ?? this.aclIn,
    aclOut: aclOut ?? this.aclOut,
  );

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
    'device': device,
    'iface': iface,
    if (mode != null) 'mode': mode,
    if (accessVlan != null) 'accessVlan': accessVlan,
    if (nativeVlan != null) 'nativeVlan': nativeVlan,
    if (trunkAllowedVlans.isNotEmpty) 'trunkAllowedVlans': trunkAllowedVlans,
    if (shutdown != null) 'shutdown': shutdown,
    if (description != null) 'description': description,
    if (channelGroup != null) 'channelGroup': channelGroup,
    if (channelProtocol != null) 'channelProtocol': channelProtocol,
    if (standbyGroup != null) 'standbyGroup': standbyGroup,
    if (standbyPriority != null) 'standbyPriority': standbyPriority,
    if (standbyVirtualIp != null) 'standbyVirtualIp': standbyVirtualIp,
    if (natSide != null) 'natSide': natSide,
    if (aclIn != null) 'aclIn': aclIn,
    if (aclOut != null) 'aclOut': aclOut,
  };

  factory InterfaceConfig.fromJson(Map<String, dynamic> j) => InterfaceConfig(
    device: _text(j['device']),
    iface: _text(j['iface']),
    mode: _optionalText(j['mode']),
    accessVlan: _optionalInt(j['accessVlan']),
    nativeVlan: _optionalInt(j['nativeVlan']),
    trunkAllowedVlans: _intList(j['trunkAllowedVlans']),
    shutdown: j['shutdown'] is bool ? j['shutdown'] as bool : null,
    description: _optionalText(j['description']),
    channelGroup: _optionalText(j['channelGroup']),
    channelProtocol: _optionalText(j['channelProtocol']),
    standbyGroup: _optionalInt(j['standbyGroup']),
    standbyPriority: _optionalInt(j['standbyPriority']),
    standbyVirtualIp: _optionalText(j['standbyVirtualIp']),
    natSide: _optionalText(j['natSide']),
    aclIn: _optionalText(j['aclIn']),
    aclOut: _optionalText(j['aclOut']),
  );

  @override
  bool operator ==(Object other) =>
      other is InterfaceConfig &&
      other.device == device &&
      other.iface == iface &&
      other.mode == mode &&
      other.accessVlan == accessVlan &&
      other.nativeVlan == nativeVlan &&
      _listEquals(other.trunkAllowedVlans, trunkAllowedVlans) &&
      other.shutdown == shutdown &&
      other.description == description &&
      other.channelGroup == channelGroup &&
      other.channelProtocol == channelProtocol &&
      other.standbyGroup == standbyGroup &&
      other.standbyPriority == standbyPriority &&
      other.standbyVirtualIp == standbyVirtualIp &&
      other.natSide == natSide &&
      other.aclIn == aclIn &&
      other.aclOut == aclOut;

  @override
  int get hashCode => Object.hash(
    device,
    iface,
    mode,
    accessVlan,
    nativeVlan,
    Object.hashAll(trunkAllowedVlans),
    shutdown,
    description,
    channelGroup,
    channelProtocol,
    standbyGroup,
    standbyPriority,
    standbyVirtualIp,
    natSide,
    aclIn,
    aclOut,
  );
}

/// One `ip route <prefix>/<length> <nextHop> [<distance>]` line.
///
/// The adapter derives these from the topology today
/// (cisco_adapter.dart:265) and never writes a distance, so
/// [administrativeDistance] stays null unless a plan states one.
/// [prefixLength] defaults to 24, the adapter's own fallback when a
/// CIDR carries no length (:261).
class StaticRouteConfig {
  final String prefix;
  final int prefixLength;
  final String nextHop;
  final int? administrativeDistance;

  /// Retains the user's IPv4 prefix spelling for CLI display only.
  final bool displayPrefixInCidr;

  const StaticRouteConfig({
    required this.prefix,
    this.prefixLength = 24,
    required this.nextHop,
    this.administrativeDistance,
    this.displayPrefixInCidr = false,
  });

  StaticRouteConfig copyWith({
    String? prefix,
    int? prefixLength,
    String? nextHop,
    int? administrativeDistance,
    bool? displayPrefixInCidr,
  }) => StaticRouteConfig(
    prefix: prefix ?? this.prefix,
    prefixLength: prefixLength ?? this.prefixLength,
    nextHop: nextHop ?? this.nextHop,
    administrativeDistance:
        administrativeDistance ?? this.administrativeDistance,
    displayPrefixInCidr: displayPrefixInCidr ?? this.displayPrefixInCidr,
  );

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
    'prefix': prefix,
    'prefixLength': prefixLength,
    'nextHop': nextHop,
    if (administrativeDistance != null)
      'administrativeDistance': administrativeDistance,
    if (displayPrefixInCidr) 'displayPrefixInCidr': true,
  };

  factory StaticRouteConfig.fromJson(Map<String, dynamic> j) =>
      StaticRouteConfig(
        prefix: _text(j['prefix']),
        prefixLength: _intOr(j['prefixLength'], 24),
        nextHop: _text(j['nextHop']),
        administrativeDistance: _optionalInt(j['administrativeDistance']),
        displayPrefixInCidr: j['displayPrefixInCidr'] == true,
      );

  @override
  bool operator ==(Object other) =>
      other is StaticRouteConfig &&
      other.prefix == prefix &&
      other.prefixLength == prefixLength &&
      other.nextHop == nextHop &&
      other.administrativeDistance == administrativeDistance &&
      other.displayPrefixInCidr == displayPrefixInCidr;

  @override
  int get hashCode => Object.hash(
    prefix,
    prefixLength,
    nextHop,
    administrativeDistance,
    displayPrefixInCidr,
  );
}

/// One device's routing instance: its protocol, its ID/AS, the areas
/// and networks it advertises, its static routes and its neighbours.
///
/// [protocol] is `'static' | 'ospf' | 'eigrp' | 'bgp' | 'rip'`. It
/// defaults to `'static'`, the same default `NetworkIntent.routing`
/// carries (network_intent.dart:59,307), so a legacy plan reads as
/// static routing until a typed instance says otherwise.
///
/// [processId] is the OSPF process (`router ospf 1`,
/// cisco_adapter.dart:58); [autonomousSystem] is the EIGRP AS (`router
/// eigrp 10`, :70) or the BGP AS (`router bgp 65001`, :105). RIP has
/// neither. [ospfAreas] holds the area numbers the adapter hardcodes
/// as `area 0` today (:62).
///
/// [networks] and [neighbors] are stored verbatim as strings: the
/// adapter derives network statements from addressing and BGP
/// neighbours from links today (:59-63,108-115), and a typed plan
/// either states them explicitly or leaves the lists empty for the
/// integrator to fill from those derivations. The type does not parse
/// them.
class RoutingInstanceConfig {
  final String device;
  final String protocol; // static | ospf | eigrp | bgp | rip
  final int? processId;
  final int? autonomousSystem;
  final List<int> ospfAreas;

  /// Explicit IPv4 OSPF area IDs by interface name.
  final Map<String, int> ospfInterfaceAreas;

  /// Per-interface OSPF hello policy; 'default' applies absent an override.
  final Map<String, bool> ospfPassive;
  final List<String> networks;
  final List<StaticRouteConfig> staticRoutes;
  final List<StaticRouteConfig> ipv6StaticRoutes;
  final List<String> neighbors;

  const RoutingInstanceConfig({
    required this.device,
    this.protocol = 'static',
    this.processId,
    this.autonomousSystem,
    this.ospfAreas = const [],
    this.ospfInterfaceAreas = const {},
    this.ospfPassive = const {},
    this.networks = const [],
    this.staticRoutes = const [],
    this.ipv6StaticRoutes = const [],
    this.neighbors = const [],
  });

  RoutingInstanceConfig copyWith({
    String? device,
    String? protocol,
    int? processId,
    int? autonomousSystem,
    List<int>? ospfAreas,
    Map<String, int>? ospfInterfaceAreas,
    Map<String, bool>? ospfPassive,
    List<String>? networks,
    List<StaticRouteConfig>? staticRoutes,
    List<StaticRouteConfig>? ipv6StaticRoutes,
    List<String>? neighbors,
  }) => RoutingInstanceConfig(
    device: device ?? this.device,
    protocol: protocol ?? this.protocol,
    processId: processId ?? this.processId,
    autonomousSystem: autonomousSystem ?? this.autonomousSystem,
    ospfAreas: ospfAreas ?? this.ospfAreas,
    ospfInterfaceAreas: ospfInterfaceAreas ?? this.ospfInterfaceAreas,
    ospfPassive: ospfPassive ?? this.ospfPassive,
    networks: networks ?? this.networks,
    staticRoutes: staticRoutes ?? this.staticRoutes,
    ipv6StaticRoutes: ipv6StaticRoutes ?? this.ipv6StaticRoutes,
    neighbors: neighbors ?? this.neighbors,
  );

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
    'device': device,
    'protocol': protocol,
    if (processId != null) 'processId': processId,
    if (autonomousSystem != null) 'autonomousSystem': autonomousSystem,
    if (ospfPassive.isNotEmpty) 'ospfPassive': ospfPassive,
    if (ospfAreas.isNotEmpty) 'ospfAreas': ospfAreas,
    if (ospfInterfaceAreas.isNotEmpty) 'ospfInterfaceAreas': ospfInterfaceAreas,
    if (networks.isNotEmpty) 'networks': networks,
    if (ipv6StaticRoutes.isNotEmpty)
      'ipv6StaticRoutes': [for (final r in ipv6StaticRoutes) r.toJson()],
    if (staticRoutes.isNotEmpty)
      'staticRoutes': [
        for (final r in staticRoutes) r.toJson(includeSecrets: includeSecrets),
      ],
    if (neighbors.isNotEmpty) 'neighbors': neighbors,
  };

  factory RoutingInstanceConfig.fromJson(Map<String, dynamic> j) =>
      RoutingInstanceConfig(
        device: _text(j['device']),
        protocol: _text(j['protocol'], 'static'),
        processId: _optionalInt(j['processId']),
        autonomousSystem: _optionalInt(j['autonomousSystem']),
        ospfPassive: {
          if (j['ospfPassive'] is Map)
            for (final e in (j['ospfPassive'] as Map).entries)
              if (e.key is String && e.value is bool)
                e.key as String: e.value as bool,
        },
        ospfAreas: _intList(j['ospfAreas']),
        ospfInterfaceAreas: {
          if (j['ospfInterfaceAreas'] is Map)
            for (final entry in (j['ospfInterfaceAreas'] as Map).entries)
              if (entry.key is String &&
                  entry.value is int &&
                  (entry.value as int) >= 0 &&
                  (entry.value as int) <= 4294967295)
                entry.key as String: entry.value as int,
        },
        networks: _stringList(j['networks']),
        ipv6StaticRoutes: [
          if (j['ipv6StaticRoutes'] is List)
            for (final e in j['ipv6StaticRoutes'] as List)
              if (e is Map)
                StaticRouteConfig.fromJson(Map<String, dynamic>.from(e)),
        ],
        staticRoutes: j['staticRoutes'] is List
            ? [
                for (final e in j['staticRoutes'] as List)
                  if (e is Map)
                    StaticRouteConfig.fromJson(Map<String, dynamic>.from(e)),
              ]
            : const [],
        neighbors: _stringList(j['neighbors']),
      );

  @override
  bool operator ==(Object other) =>
      other is RoutingInstanceConfig &&
      other.device == device &&
      other.protocol == protocol &&
      other.processId == processId &&
      other.autonomousSystem == autonomousSystem &&
      ospfPassive.length == other.ospfPassive.length &&
      ospfPassive.entries.every((e) => other.ospfPassive[e.key] == e.value) &&
      _listEquals(other.ospfAreas, ospfAreas) &&
      other.ospfInterfaceAreas.length == ospfInterfaceAreas.length &&
      ospfInterfaceAreas.entries.every(
        (entry) => other.ospfInterfaceAreas[entry.key] == entry.value,
      ) &&
      _listEquals(other.networks, networks) &&
      _listEquals(other.ipv6StaticRoutes, ipv6StaticRoutes) &&
      _listEquals(other.staticRoutes, staticRoutes) &&
      _listEquals(other.neighbors, neighbors);

  @override
  int get hashCode => Object.hash(
    device,
    protocol,
    processId,
    autonomousSystem,
    Object.hashAll(ospfAreas),
    Object.hashAllUnordered(
      ospfPassive.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAllUnordered(
      ospfInterfaceAreas.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAll(networks),
    Object.hashAll(staticRoutes),
    Object.hashAll(ipv6StaticRoutes),
    Object.hashAll(neighbors),
  );
}

/// One line of an access list: an action, an optional protocol, the
/// source and destination operands, and an optional `eq` port.
///
/// [action] is `'permit'` or `'deny'`; [source] and [destination] are
/// stored verbatim (`any`, `host 10.0.0.5`, `192.168.2.0 0.0.0.255`)
/// because the adapter renders exactly those shapes today
/// (cisco_adapter.dart:741-748). [protocol] is null for the bare
/// `permit <source> <destination>` form, and [eqPort] is the `eq`
/// operand (`eq 80`, :742) kept as text.
class AclRule {
  final String action; // permit | deny
  final String? protocol;
  final String source;
  final String destination;
  final String? eqPort;

  const AclRule({
    required this.action,
    this.protocol,
    required this.source,
    required this.destination,
    this.eqPort,
  });

  AclRule copyWith({
    String? action,
    String? protocol,
    String? source,
    String? destination,
    String? eqPort,
  }) => AclRule(
    action: action ?? this.action,
    protocol: protocol ?? this.protocol,
    source: source ?? this.source,
    destination: destination ?? this.destination,
    eqPort: eqPort ?? this.eqPort,
  );

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
    'action': action,
    if (protocol != null) 'protocol': protocol,
    'source': source,
    'destination': destination,
    if (eqPort != null) 'eqPort': eqPort,
  };

  factory AclRule.fromJson(Map<String, dynamic> j) => AclRule(
    action: _text(j['action']),
    protocol: _optionalText(j['protocol']),
    source: _text(j['source']),
    destination: _text(j['destination']),
    eqPort: _optionalText(j['eqPort']),
  );

  @override
  bool operator ==(Object other) =>
      other is AclRule &&
      other.action == action &&
      other.protocol == protocol &&
      other.source == source &&
      other.destination == destination &&
      other.eqPort == eqPort;

  @override
  int get hashCode =>
      Object.hash(action, protocol, source, destination, eqPort);
}

/// A named access list on one device, extended or standard.
///
/// Replaces the adapter's hardcoded lists (`BRANCH_TO_HQ`,
/// `PROTECTED_SERVER`, `NAT_LANS`, cisco_adapter.dart:739,773,1213):
/// the name and rules move here, and [InterfaceConfig.aclIn] /
/// [aclOut] say where it is applied.
class AccessListConfig {
  final String device;
  final String name;
  final bool extended;
  final List<AclRule> rules;

  const AccessListConfig({
    required this.device,
    required this.name,
    this.extended = false,
    this.rules = const [],
  });

  AccessListConfig copyWith({
    String? device,
    String? name,
    bool? extended,
    List<AclRule>? rules,
  }) => AccessListConfig(
    device: device ?? this.device,
    name: name ?? this.name,
    extended: extended ?? this.extended,
    rules: rules ?? this.rules,
  );

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
    'device': device,
    'name': name,
    'extended': extended,
    if (rules.isNotEmpty)
      'rules': [
        for (final r in rules) r.toJson(includeSecrets: includeSecrets),
      ],
  };

  factory AccessListConfig.fromJson(Map<String, dynamic> j) => AccessListConfig(
    device: _text(j['device']),
    name: _text(j['name']),
    extended: _boolOr(j['extended'], false),
    rules: j['rules'] is List
        ? [
            for (final e in j['rules'] as List)
              if (e is Map) AclRule.fromJson(Map<String, dynamic>.from(e)),
          ]
        : const [],
  );

  @override
  bool operator ==(Object other) =>
      other is AccessListConfig &&
      other.device == device &&
      other.name == name &&
      other.extended == extended &&
      _listEquals(other.rules, rules);

  @override
  int get hashCode =>
      Object.hash(device, name, extended, Object.hashAll(rules));
}

/// One NAT translation rule on one device.
///
/// [kind] is `'static'`, `'dynamic'` or `'pat'`. [inside] and
/// [outside] name the interfaces (or, for a static rule, the inside /
/// outside addresses) the pair joins. [poolName], [poolNetwork] and
/// [poolPrefixLength] describe a dynamic pool; [overloadInterface] is
/// the PAT overload target. Today the adapter renders only the PAT
/// form (`ip nat inside source list ... interface ... overload`,
/// cisco_adapter.dart:1222-1224) plus ASA dynamic-interface NAT
/// (:1035); the pool fields exist so a typed plan can state the other
/// forms instead of leaving them unrepresentable.
class NatRuleConfig {
  final String device;
  final String kind; // static | dynamic | pat
  final String inside;
  final String outside;
  final String? poolName;
  final String? poolNetwork;
  final int? poolPrefixLength;
  final String? overloadInterface;

  const NatRuleConfig({
    required this.device,
    required this.kind,
    required this.inside,
    required this.outside,
    this.poolName,
    this.poolNetwork,
    this.poolPrefixLength,
    this.overloadInterface,
  });

  NatRuleConfig copyWith({
    String? device,
    String? kind,
    String? inside,
    String? outside,
    String? poolName,
    String? poolNetwork,
    int? poolPrefixLength,
    String? overloadInterface,
  }) => NatRuleConfig(
    device: device ?? this.device,
    kind: kind ?? this.kind,
    inside: inside ?? this.inside,
    outside: outside ?? this.outside,
    poolName: poolName ?? this.poolName,
    poolNetwork: poolNetwork ?? this.poolNetwork,
    poolPrefixLength: poolPrefixLength ?? this.poolPrefixLength,
    overloadInterface: overloadInterface ?? this.overloadInterface,
  );

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
    'device': device,
    'kind': kind,
    'inside': inside,
    'outside': outside,
    if (poolName != null) 'poolName': poolName,
    if (poolNetwork != null) 'poolNetwork': poolNetwork,
    if (poolPrefixLength != null) 'poolPrefixLength': poolPrefixLength,
    if (overloadInterface != null) 'overloadInterface': overloadInterface,
  };

  factory NatRuleConfig.fromJson(Map<String, dynamic> j) => NatRuleConfig(
    device: _text(j['device']),
    kind: _text(j['kind']),
    inside: _text(j['inside']),
    outside: _text(j['outside']),
    poolName: _optionalText(j['poolName']),
    poolNetwork: _optionalText(j['poolNetwork']),
    poolPrefixLength: _optionalInt(j['poolPrefixLength']),
    overloadInterface: _optionalText(j['overloadInterface']),
  );

  @override
  bool operator ==(Object other) =>
      other is NatRuleConfig &&
      other.device == device &&
      other.kind == kind &&
      other.inside == inside &&
      other.outside == outside &&
      other.poolName == poolName &&
      other.poolNetwork == poolNetwork &&
      other.poolPrefixLength == poolPrefixLength &&
      other.overloadInterface == overloadInterface;

  @override
  int get hashCode => Object.hash(
    device,
    kind,
    inside,
    outside,
    poolName,
    poolNetwork,
    poolPrefixLength,
    overloadInterface,
  );
}

/// One wireless profile (SSID) on one device.
///
/// [security] is `'open' | 'wep' | 'wpa2' | 'wpa3' | 'wpa2-eap'` and
/// defaults to `'open'`, the only profile that needs no secret.
/// [broadcast] defaults to true (the SSID is advertised). [vlan] is
/// the access VLAN the profile lands clients in when one is stated.
///
/// [psk] is a secret. Like `SecurityIntent`'s passwords
/// (network_intent_security.dart:227-229,242-243,254), it is written
/// only when `toJson(includeSecrets: true)`, so a planner export or a
/// `revision` hash built from `includeSecrets: false` JSON never
/// carries it.
class WirelessProfileConfig {
  final String device;
  final String ssid;
  final String security; // open | wep | wpa2 | wpa3 | wpa2-eap
  final String? psk;
  final int? vlan;
  final bool broadcast;

  const WirelessProfileConfig({
    required this.device,
    required this.ssid,
    this.security = 'open',
    this.psk,
    this.vlan,
    this.broadcast = true,
  });

  WirelessProfileConfig copyWith({
    String? device,
    String? ssid,
    String? security,
    String? psk,
    int? vlan,
    bool? broadcast,
  }) => WirelessProfileConfig(
    device: device ?? this.device,
    ssid: ssid ?? this.ssid,
    security: security ?? this.security,
    psk: psk ?? this.psk,
    vlan: vlan ?? this.vlan,
    broadcast: broadcast ?? this.broadcast,
  );

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
    'device': device,
    'ssid': ssid,
    'security': security,
    if (includeSecrets && psk != null) 'psk': psk,
    if (vlan != null) 'vlan': vlan,
    'broadcast': broadcast,
  };

  factory WirelessProfileConfig.fromJson(Map<String, dynamic> j) =>
      WirelessProfileConfig(
        device: _text(j['device']),
        ssid: _text(j['ssid']),
        security: _text(j['security'], 'open'),
        psk: _optionalText(j['psk']),
        vlan: _optionalInt(j['vlan']),
        broadcast: _boolOr(j['broadcast'], true),
      );

  @override
  bool operator ==(Object other) =>
      other is WirelessProfileConfig &&
      other.device == device &&
      other.ssid == ssid &&
      other.security == security &&
      other.psk == psk &&
      other.vlan == vlan &&
      other.broadcast == broadcast;

  @override
  int get hashCode => Object.hash(device, ssid, security, psk, vlan, broadcast);
}
