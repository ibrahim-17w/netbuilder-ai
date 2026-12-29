import 'dart:io';

// What a submitted save proves, parsed into the facts a rubric reads.
//
// The audit stays the single decoder: this layer never decrypts anything of
// its own, so the bytes a grade is bound to are the bytes the codec read.
// Missing evidence is represented honestly - a device whose running config
// was not saved has `configObserved == false`, and checks that need it answer
// "not checked" instead of guessing a failure.

/// An IPv4 address and prefix length.
class LabIpv4 {
  final int address;
  final int prefix;

  const LabIpv4(this.address, this.prefix);

  int get mask => prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;

  int get network => address & mask;

  static LabIpv4? tryParse(String value) {
    final text = value.trim();
    if (text.isEmpty) return null;
    final slash = text.indexOf('/');
    final ipText = slash < 0 ? text : text.substring(0, slash);
    final parsed = InternetAddress.tryParse(ipText);
    if (parsed == null || parsed.type != InternetAddressType.IPv4) return null;
    final bytes = parsed.rawAddress;
    final address =
        (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
    if (slash >= 0) {
      final prefix = int.tryParse(text.substring(slash + 1));
      if (prefix == null || prefix < 0 || prefix > 32) return null;
      return LabIpv4(address, prefix);
    }
    return LabIpv4(address, 32);
  }

  /// Prefix length from a dotted mask, or null when the mask is discontiguous.
  static int? prefixOfMask(String mask) {
    final parsed = InternetAddress.tryParse(mask.trim());
    if (parsed == null || parsed.type != InternetAddressType.IPv4) return null;
    var bits = 0;
    var zeroSeen = false;
    for (final byte in parsed.rawAddress) {
      for (var bit = 7; bit >= 0; bit--) {
        final set = (byte & (1 << bit)) != 0;
        if (!set) {
          zeroSeen = true;
        } else if (zeroSeen) {
          return null;
        } else {
          bits++;
        }
      }
    }
    return bits;
  }

  /// "192.168.10.1/24" from a dotted address and mask, or null.
  static String? cidrOf(String ip, String mask) {
    final address = tryParse(ip);
    final prefix = prefixOfMask(mask);
    if (address == null || prefix == null || prefix == 0) return null;
    if (ip.trim() == '0.0.0.0') return null;
    return '${ip.trim()}/$prefix';
  }

  static bool sameSubnet(LabIpv4 a, LabIpv4 b) =>
      a.prefix == b.prefix && a.network == b.network;

  static bool covers(String network, String wildcard, int ip) {
    final net = InternetAddress.tryParse(network.trim());
    final wc = InternetAddress.tryParse(wildcard.trim());
    if (net == null || wc == null) return false;
    if (net.type != InternetAddressType.IPv4 ||
        wc.type != InternetAddressType.IPv4) {
      return false;
    }
    int value(List<int> bytes) =>
        (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
    final inverse = value(wc.rawAddress) & 0xFFFFFFFF;
    final mask = (~inverse) & 0xFFFFFFFF;
    return (ip & mask) == (value(net.rawAddress) & mask);
  }

  static String text(int address) =>
      '${(address >> 24) & 0xFF}.${(address >> 16) & 0xFF}.'
      '${(address >> 8) & 0xFF}.${address & 0xFF}';
}

/// One interface block from a saved running config.
class LabInterface {
  final String name;
  final List<String> lines;

  const LabInterface(this.name, this.lines);

  String? get _switchportMode {
    for (final line in lines.reversed) {
      final command = line.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      if (command == 'no switchport mode') return null;
      if (command.startsWith('switchport mode ')) {
        return command.substring('switchport mode '.length);
      }
    }
    return null;
  }

  bool get isTrunk => _switchportMode == 'trunk';

  bool get isAccessMode => _switchportMode == 'access';

  bool get isShutdown {
    for (final line in lines.reversed) {
      final command = line.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      if (command == 'shutdown') return true;
      if (command == 'no shutdown') return false;
    }
    return false;
  }

  /// IEEE 802.1Q native VLAN for this modeled IOS/Packet Tracer trunk.
  /// A malformed explicit setting is not evidence that VLAN 1 was selected.
  int? get nativeVlan {
    for (final line in lines.reversed) {
      final normalized = line.trim().toLowerCase().replaceAll(
        RegExp(r'\s+'),
        ' ',
      );
      if (normalized == 'no switchport trunk native vlan') return 1;
      if (!normalized.startsWith('switchport trunk native vlan')) continue;
      final value = int.tryParse(normalized.split(' ').last);
      return value != null && value >= 1 && value <= 4094 ? value : null;
    }
    return 1;
  }

  /// The explicit access VLAN, from `switchport access vlan N`.
  int? get accessVlan {
    for (final line in lines) {
      final match = RegExp(
        r'^switchport access vlan\s+(\d+)$',
        caseSensitive: false,
      ).firstMatch(line.trim());
      if (match != null) return int.tryParse(match.group(1)!);
    }
    return null;
  }

  /// The effective IOS/Packet Tracer allow-list. Null represents unrestricted
  /// on valid evidence; callers displaying it should check [trunkAllowListKnown].
  Set<int>? get trunkAllowed => _readTrunkAllowList().allowed;
  bool get trunkAllowListKnown => _readTrunkAllowList().known;

  static final _trunkCommand = RegExp(
    r'^switchport trunk allowed vlan(?:\s+(.*))?$',
  );
  static final _vlanRange = RegExp(r'^(\d{1,4})(?:-(\d{1,4}))?$');
  static Set<int> _allVlans() => {for (var n = 1; n <= 4094; n++) n};

  ({bool known, Set<int>? allowed}) _readTrunkAllowList() {
    Set<int>? allowed;
    var known = true;
    for (final raw in lines) {
      final line = raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      if (line == 'no switchport trunk allowed vlan') {
        known = true;
        allowed = null;
        continue;
      }
      final match = _trunkCommand.firstMatch(line);
      if (match == null) continue;
      final spec = match[1] ?? '';
      if (spec == 'all' || spec == 'none') {
        allowed = spec == 'all' ? null : <int>{};
        known = true;
        continue;
      }
      final space = spec.indexOf(' ');
      final first = space < 0 ? spec : spec.substring(0, space);
      final op = const {'add', 'remove', 'except'}.contains(first)
          ? first
          : 'replace';
      final list = op == 'replace' ? spec : spec.substring(space + 1);
      final ids = <int>{};
      var valid = true;
      for (final word in list.split(',')) {
        final range = _vlanRange.firstMatch(word.trim());
        if (range == null) {
          valid = false;
          break;
        }
        final low = int.parse(range[1]!);
        final high = int.parse(range[2] ?? range[1]!);
        if (low < 1 || high > 4094 || low > high) {
          valid = false;
          break;
        }
        for (var n = low; n <= high; n++) {
          ids.add(n);
        }
      }
      if (!valid) {
        known = false;
        allowed = null;
      } else if (op == 'replace' || op == 'except') {
        known = true;
        allowed = op == 'except' ? _allVlans().difference(ids) : ids;
      } else if (known && op == 'remove') {
        allowed = (allowed ?? _allVlans()).difference(ids);
      } else if (known && op == 'add' && allowed != null) {
        allowed.addAll(ids);
      }
    }
    return (known: known, allowed: allowed);
  }

  /// Does this port carry [vlan]? Null when the saved lines do not decide.
  ({bool? carries, String detail}) carries(int vlan) {
    if (isShutdown) {
      return (
        carries: false,
        detail: 'interface is administratively shut down',
      );
    }
    if (isTrunk) {
      final policy = _readTrunkAllowList();
      if (!policy.known) {
        return (
          carries: null,
          detail: 'saved trunk allow-list is not readable',
        );
      }
      final allowed = policy.allowed;
      if (allowed == null) {
        return (
          carries: true,
          detail: 'trunk, no allowed-vlan list (carries all VLANs)',
        );
      }
      return (
        carries: allowed.contains(vlan),
        detail: 'trunk, allowed ${_vlanList(allowed)}',
      );
    }
    if (isAccessMode || accessVlan != null) {
      return (
        carries: false,
        detail: accessVlan == null
            ? 'access mode, no access VLAN assigned'
            : 'access port in VLAN $accessVlan',
      );
    }
    return (
      carries: false,
      detail: 'not configured as a trunk (no `switchport mode trunk`)',
    );
  }

  /// The first IPv4 address in the block, as a CIDR.
  String? get ipCidr {
    for (final line in lines) {
      final match = RegExp(
        r'^ip address\s+(\d{1,3}(?:\.\d{1,3}){3})\s+'
        r'(\d{1,3}(?:\.\d{1,3}){3})$',
        caseSensitive: false,
      ).firstMatch(line.trim());
      if (match == null) continue;
      return LabIpv4.cidrOf(match.group(1)!, match.group(2)!);
    }
    for (final line in lines) {
      final match = RegExp(
        r'^ip address\s+(\d{1,3}(?:\.\d{1,3}){3}/\d{1,2})$',
        caseSensitive: false,
      ).firstMatch(line.trim());
      if (match != null) return match.group(1);
    }
    return null;
  }

  static String _vlanList(Set<int> ids) {
    if (ids.length == 4094) return 'all';
    if (ids.length > 4080) {
      return 'all except ${_allVlans().difference(ids).join(",")}';
    }
    final sorted = ids.toList()..sort();
    if (sorted.length > 24) {
      return '${sorted.take(24).join(",")} (${sorted.length} VLANs total)';
    }
    return sorted.isEmpty ? 'none' : sorted.join(',');
  }
}

/// One `network ... area ...` statement.
class LabOspfNetwork {
  final String network;
  final String wildcard;
  final int area;

  const LabOspfNetwork(this.network, this.wildcard, this.area);

  bool covers(int address) => LabIpv4.covers(network, wildcard, address);
}

/// Commands that belong inside a `router ospf` block.
///
/// Packet Tracer's own saved running-config separates blocks with `!` and
/// often omits `exit`; this app's generated files use explicit `exit` lines.
/// Reading a block up to its terminator, and only accepting a `network`
/// statement while the block is open, keeps the statement attached to the
/// process that owns it instead of to whatever line came before.
const _ospfSubcommands = <String>{
  'network',
  'area',
  'auto-cost',
  'authentication',
  'bfd',
  'capability',
  'compatible',
  'default-information',
  'default-metric',
  'distance',
  'dn-bit',
  'ignore',
  'log-adjacency-changes',
  'max-lsa',
  'max-metric',
  'maximum-paths',
  'mpls',
  'nsf',
  'passive-interface',
  'queue-depth',
  'redistribute',
  'router-id',
  'shutdown',
  'snmp-server',
  'summary-address',
  'timers',
  'traffic-share',
  'ttl-security',
};

final _ospfNetworkLine = RegExp(
  r'^network\s+(\d{1,3}(?:\.\d{1,3}){3})\s+'
  r'(\d{1,3}(?:\.\d{1,3}){3})\s+area\s+(\d+)$',
  caseSensitive: false,
);

/// A saved running config, parsed once.
class LabConfig {
  final Map<String, LabInterface> interfaces;
  final Set<int> declaredVlans;
  final List<LabOspfNetwork> ospfNetworks;
  final int ospfProcesses;
  final Map<int, List<String>> ospfPassiveRules;

  const LabConfig(
    this.interfaces,
    this.declaredVlans,
    this.ospfNetworks,
    this.ospfProcesses, {
    this.ospfPassiveRules = const {},
  });

  static const empty = LabConfig({}, {}, [], 0);

  /// Logical interfaces live in saved IOS configuration, not physical
  /// Packet Tracer port records. Retain the actual encapsulation VLAN:
  /// the numeric suffix is a local name and need not equal the VLAN ID.
  List<Map<String, dynamic>> get routerVlanInterfaces {
    final encapsulation = RegExp(
      r'^encapsulation\s+dot1q\s+(\d+)(\s+native)?$',
      caseSensitive: false,
    );
    final address = RegExp(
      r'^ip\s+address\s+(\S+)\s+(\S+)$',
      caseSensitive: false,
    );
    final rows = <Map<String, dynamic>>[];
    for (final iface in interfaces.values) {
      final name = canonicalInterface(iface.name);
      final parentName = RegExp(r'^(.+/\d+)\.\d+$').firstMatch(name)?.group(1);
      if (parentName == null) continue;
      var shutdown = false;
      RegExpMatch? vlan;
      RegExpMatch? ipLine;
      for (final line in iface.lines) {
        final lower = line.toLowerCase();
        if (lower == 'shutdown') shutdown = true;
        if (lower == 'no shutdown') shutdown = false;
        if (lower.startsWith('no encapsulation dot1q')) vlan = null;
        if (lower == 'no ip address' || lower == 'ip address dhcp') {
          ipLine = null;
        }
        vlan = encapsulation.firstMatch(line) ?? vlan;
        ipLine = address.firstMatch(line) ?? ipLine;
      }
      if (vlan == null || shutdown) continue;
      final vlanId = int.tryParse(vlan.group(1)!);
      if (vlanId == null || vlanId < 1 || vlanId > 4094) continue;
      final ip = ipLine?.group(1);
      final mask = ipLine?.group(2);
      final validIp =
          ip != null &&
          ip != '0.0.0.0' &&
          mask != null &&
          LabIpv4.cidrOf(ip, mask) != null;
      rows.add({
        'name': iface.name,
        'parentPort': parentName,
        'dot1qVlan': vlanId,
        'dot1qNative': vlan.group(2) != null,
        if (validIp) ...{'ip': ip, 'mask': mask},
      });
    }
    return rows;
  }

  LabInterface? interfaceNamed(String? name) {
    if (name == null || name.trim().isEmpty) return null;
    return interfaces[canonicalInterface(name)];
  }

  factory LabConfig.parse(String text, {bool mergeInterfaceStanzas = false}) {
    final interfaces = <String, LabInterface>{};
    final vlans = <int>{};
    final networks = <LabOspfNetwork>[];
    var processes = 0;
    String? currentName;
    var currentLines = <String>[];
    int? ospfProcess;
    final passiveRules = <int, List<String>>{};

    void closeInterface() {
      if (currentName == null) return;
      final name = canonicalInterface(currentName!);
      final earlier = mergeInterfaceStanzas ? interfaces[name] : null;
      interfaces[name] = LabInterface(currentName!, [
        if (earlier != null) ...earlier.lines,
        ...currentLines,
      ]);
      currentName = null;
      currentLines = <String>[];
    }

    /// A `!`, an `exit`, or a new block ends whatever block is open.
    void closeBlocks() {
      closeInterface();
      ospfProcess = null;
    }

    for (final raw in text.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line == '!') {
        // A `!` line is a real block boundary in a native PT save, not just
        // punctuation: without this, an interface block never closes and the
        // `router ospf` section after it is read as interface commands.
        closeBlocks();
        continue;
      }
      final lower = line.toLowerCase();
      final iface = RegExp(
        r'^interface\s+(\S+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (iface != null) {
        closeBlocks();
        currentName = iface.group(1)!;
        continue;
      }
      if (lower == 'exit' || lower == 'end') {
        closeBlocks();
        continue;
      }
      if (currentName != null) {
        currentLines.add(line);
        continue;
      }
      final ospf = RegExp(r'^router ospf\s+(\d+)$').firstMatch(lower);
      if (ospf != null) {
        closeBlocks();
        processes++;
        final processId = int.tryParse(ospf[1]!);
        ospfProcess = processId;
        if (processId != null) passiveRules.putIfAbsent(processId, () => []);
        continue;
      }
      if (ospfProcess != null) {
        if (RegExp(r'^(?:no\s+)?passive-interface\s+\S+$').hasMatch(lower)) {
          passiveRules[ospfProcess]!.add(lower);
          continue;
        }
        final network = _ospfNetworkLine.firstMatch(line);
        if (network != null) {
          final area = int.tryParse(network.group(3)!);
          if (area != null) {
            networks.add(
              LabOspfNetwork(network.group(1)!, network.group(2)!, area),
            );
          }
          continue;
        }
        // Only an OSPF sub-command keeps the process block open. Any other
        // global command belongs to a different block, so a later `network`
        // line cannot borrow this process' identity.
        if (_ospfSubcommands.contains(lower.split(RegExp(r'\s+')).first)) {
          continue;
        }
        ospfProcess = null;
      }
      final vlan = RegExp(
        r'^vlan\s+(\d+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (vlan != null) {
        final id = int.tryParse(vlan.group(1)!);
        if (id != null && id >= 1 && id <= 4094) vlans.add(id);
        continue;
      }
    }
    closeBlocks();
    return LabConfig(
      interfaces,
      vlans,
      networks,
      processes,
      ospfPassiveRules: passiveRules,
    );
  }
}

/// `FastEthernet0/1`, `Fa0/1` and `f0/1` are one port; nothing else is.
String canonicalInterface(String raw) {
  var name = raw.toLowerCase().replaceAll(' ', '');
  const replacements = {
    'fastethernet': 'fa',
    'gigabitethernet': 'gi',
    'ethernet': 'et',
    'serial': 'se',
    'port-channel': 'po',
    'tengigabitethernet': 'te',
  };
  replacements.forEach((from, to) {
    if (name.startsWith(from)) {
      name = to + name.substring(from.length);
    }
  });
  if (name.length > 2 && RegExp(r'^(?:fa|gi|et|se|po|te)\d').hasMatch(name)) {
    name = name[0] + name.substring(2);
  }
  return name;
}

/// A DHCP pool, from a server panel or an IOS `ip dhcp pool` block.
class LabDhcpPool {
  final String name;
  final String network;
  final String mask;
  final String gateway;
  final String startIp;
  final String? enabled;
  final String source;

  const LabDhcpPool({
    required this.name,
    required this.network,
    required this.mask,
    required this.gateway,
    required this.startIp,
    required this.enabled,
    required this.source,
  });

  /// The pool's subnet as a CIDR, derived from the network/mask or the start
  /// address when the panel only saved a start address.
  String? get cidr {
    if (network.isNotEmpty && mask.isNotEmpty) {
      return LabIpv4.cidrOf(network, mask);
    }
    final start = LabIpv4.tryParse(startIp);
    final prefix = LabIpv4.prefixOfMask(mask);
    if (start == null || prefix == null || prefix == 0) return null;
    return '${LabIpv4.text(start.network)}/$prefix';
  }
}

/// One saved device.
class LabDevice {
  final String name;
  final String type;
  final String model;
  final String config;
  final bool configObserved;
  final LabConfig parsed;
  final List<int> vlanIds;
  final List<LabDhcpPool> dhcpPools;
  final List<Map<String, dynamic>> ports;
  final Map<String, bool?> serviceStates;

  const LabDevice({
    required this.name,
    required this.type,
    required this.model,
    required this.config,
    required this.configObserved,
    required this.parsed,
    required this.vlanIds,
    required this.dhcpPools,
    required this.ports,
    required this.serviceStates,
  });

  String get kind => type.trim().toLowerCase();

  bool get isSwitch => kind.contains('switch');

  bool get isRouter => kind.contains('router');

  bool get isHost {
    final k = kind;
    return k == 'pc' || k == 'laptop' || k == 'server' || k == 'printer';
  }

  /// The saved configuration can be read, so its lines are evidence.
  bool get configurationUsable => configObserved;

  Iterable<LabInterface> get trunkInterfaces =>
      parsed.interfaces.values.where((iface) => iface.isTrunk);

  /// True only when this switch itself creates [vlan]: an entry in the saved
  /// VLAN database or an explicit `vlan N` block in the running config.
  ///
  /// A trunk allow-list entry, an access-port assignment or an SVI is evidence
  /// for its own objective, not proof the VLAN exists. IOS and Packet Tracer
  /// both keep `switchport access vlan 20` or `switchport trunk allowed vlan
  /// 20` on a switch where VLAN 20 was never created, so treating those lines
  /// as creation would pass a save that has no VLAN 20 at all.
  bool definesVlan(int vlan) =>
      vlanIds.contains(vlan) || parsed.declaredVlans.contains(vlan);

  bool hasAccessVlan(int vlan) {
    for (final iface in parsed.interfaces.values) {
      if (iface.accessVlan == vlan && !iface.isTrunk) return true;
    }
    return false;
  }

  /// The port a link names, or the only trunk when the save names no port.
  LabInterface? portFor(String port) {
    final direct = parsed.interfaceNamed(port);
    if (direct != null) return direct;
    if (port.trim().isEmpty && trunkInterfaces.length == 1) {
      return trunkInterfaces.first;
    }
    return null;
  }

  /// A host port row by the port a link names.
  Map<String, dynamic>? savedPort(String port) {
    final wanted = canonicalInterface(port);
    for (final row in ports) {
      if (canonicalInterface('${row['name'] ?? ''}') == wanted) return row;
    }
    return null;
  }

  bool? get dhcpClient {
    for (final row in ports) {
      if (row['dhcp'] is bool) return row['dhcp'] as bool;
    }
    return null;
  }

  String? get primaryAddress {
    for (final iface in parsed.interfaces.values) {
      final cidr = iface.ipCidr;
      if (cidr != null) return cidr;
    }
    return null;
  }

  List<String> get addresses => [
    for (final iface in parsed.interfaces.values)
      if (iface.ipCidr case final cidr?) '${iface.name} $cidr',
  ];
}

/// A saved cable.
class LabLink {
  final String a;
  final String b;
  final String aIf;
  final String bIf;
  final String cable;

  const LabLink({
    required this.a,
    required this.b,
    required this.aIf,
    required this.bIf,
    required this.cable,
  });
}

/// Everything the rubric can know about one submitted save.
class LabEvidence {
  final bool decoded;
  final bool inventoryComplete;
  final List<LabDevice> devices;
  final List<LabLink> links;
  final String artifactHash;

  const LabEvidence({
    required this.decoded,
    required this.inventoryComplete,
    required this.devices,
    required this.links,
    required this.artifactHash,
  });

  static const empty = LabEvidence(
    decoded: false,
    inventoryComplete: false,
    devices: [],
    links: [],
    artifactHash: '',
  );

  factory LabEvidence.fromAudit(Map<String, dynamic> audit) {
    if (audit['unreadable'] == true) return empty;
    final devices = <LabDevice>[];
    for (final raw in (audit['devices'] as List? ?? const <dynamic>[])) {
      if (raw is! Map) continue;
      final row = Map<String, dynamic>.from(raw);
      final config = '${row['config'] ?? ''}';
      final pools = <LabDhcpPool>[];
      for (final pool in (row['dhcpPools'] as List? ?? const <dynamic>[])) {
        if (pool is! Map) continue;
        pools.add(
          LabDhcpPool(
            name: '${pool['name'] ?? ''}',
            network: '${pool['network'] ?? ''}',
            mask: '${pool['mask'] ?? ''}',
            gateway: '${pool['gateway'] ?? ''}',
            startIp: '${pool['startIp'] ?? ''}',
            enabled: pool['enabled'] == null ? null : '${pool['enabled']}',
            source: '${pool['source'] ?? ''}',
          ),
        );
      }
      final states = <String, bool?>{};
      if (row['serviceStates'] is Map) {
        (row['serviceStates'] as Map).forEach((key, value) {
          states['$key'] = value is bool ? value : null;
        });
      }
      devices.add(
        LabDevice(
          name: '${row['name'] ?? ''}',
          type: '${row['type'] ?? ''}',
          model: '${row['model'] ?? ''}',
          config: config,
          configObserved: row['configObserved'] == true,
          parsed: LabConfig.parse(config),
          vlanIds: [
            for (final id in (row['vlans'] as List? ?? const <dynamic>[]))
              if (id is num) id.toInt(),
          ],
          dhcpPools: pools,
          ports: [
            for (final port in (row['ports'] as List? ?? const <dynamic>[]))
              if (port is Map) Map<String, dynamic>.from(port),
            for (final port
                in (row['interfaces'] as List? ?? const <dynamic>[]))
              if (port is Map) Map<String, dynamic>.from(port),
          ],
          serviceStates: states,
        ),
      );
    }
    final links = <LabLink>[];
    for (final raw in (audit['links'] as List? ?? const <dynamic>[])) {
      if (raw is! Map) continue;
      final row = Map<String, dynamic>.from(raw);
      links.add(
        LabLink(
          a: '${row['a'] ?? ''}',
          b: '${row['b'] ?? ''}',
          aIf: '${row['aIf'] ?? ''}',
          bIf: '${row['bIf'] ?? ''}',
          cable: '${row['cable'] ?? ''}',
        ),
      );
    }
    return LabEvidence(
      decoded: true,
      inventoryComplete: audit['inventoryComplete'] == true,
      devices: devices,
      links: links,
      artifactHash: '${audit['artifactHash'] ?? ''}',
    );
  }

  bool get hasTopology => devices.isNotEmpty;

  List<LabDevice> get switches => devices.where((d) => d.isSwitch).toList();

  List<LabDevice> get routers => devices.where((d) => d.isRouter).toList();

  List<LabDevice> get hosts => devices.where((d) => d.isHost).toList();

  LabDevice? device(String name) {
    for (final candidate in devices) {
      if (candidate.name == name) return candidate;
    }
    return null;
  }

  /// Cables that join two switches, with both devices resolved.
  List<({LabDevice a, LabDevice b, LabLink link})> get switchLinks {
    final out = <({LabDevice a, LabDevice b, LabLink link})>[];
    for (final link in links) {
      final a = device(link.a);
      final b = device(link.b);
      if (a == null || b == null || !a.isSwitch || !b.isSwitch) continue;
      out.add((a: a, b: b, link: link));
    }
    return out;
  }

  /// True when [host] has a cable path to a router, crossing only switches.
  ///
  /// Null when the saved cables do not establish a path either way - a cable
  /// whose endpoints could not be resolved is not evidence of a missing one.
  bool? reachesRouter(LabDevice host) {
    if (routers.isEmpty) return false;
    final visited = <String>{host.name};
    final queue = <String>[host.name];
    var unknown = false;
    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      for (final link in links) {
        final String other;
        if (link.a == current) {
          other = link.b;
        } else if (link.b == current) {
          other = link.a;
        } else {
          continue;
        }
        final peer = device(other);
        if (peer == null || peer.name.isEmpty) {
          unknown = true;
          continue;
        }
        if (peer.isRouter) return true;
        if (peer.isSwitch && visited.add(peer.name)) queue.add(peer.name);
      }
    }
    return unknown ? null : false;
  }

  /// "2 switches, 1 router, 4 hosts, 5 cables" - the audit in one line.
  String describe() {
    String plural(int n, String one, String many) =>
        '$n ${n == 1 ? one : many}';
    final parts = <String>[
      plural(switches.length, 'switch', 'switches'),
      plural(routers.length, 'router', 'routers'),
      plural(hosts.length, 'host', 'hosts'),
      plural(links.length, 'cable', 'cables'),
    ];
    return parts.join(', ');
  }
}
