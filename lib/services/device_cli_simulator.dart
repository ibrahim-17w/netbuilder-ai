// Interactive Packet-Tracer-style device CLI, answered from a
// [NetworkIntent] plan. Pure service logic: no widgets are imported and no
// state lives outside the session, so the UI can drive it from a text field
// and persist [DeviceCliSession.intent] (or the [CliReply.updatedIntent]
// returned by an `ip address` command) through the existing edit flow.
//
// Reachability (`ping`) is never guessed here: it is the verdict of
// TopologyReasoner.explain over the same plan, rendered Packet-Tracer style.
// Interface-name canonicalisation replicates the small `ptCanonIface`
// helper from topology_canvas.dart locally (same prefix table, same
// punctuation stripping) so this service does not depend on the widget
// layer; `ptLinkEndState` reduces to the addressed / router-unaddressed
// rules used by the brief below. VLAN ids replicate the canvas's
// `vlanAssignments` grouping (first address per node, subnet = first three
// octets, ids by order of appearance) for the same reason.

import '../models/network_intent.dart';
import 'adapters/packet_tracer_adapter.dart';
import 'network_tools.dart';
import 'protocol_state.dart';
import 'topology_reasoner.dart';

/// The output of one typed command: the lines to print (the prompt itself
/// is the UI's job) and, when the command changed the plan (currently only
/// `ip address` / `no ip address`), the updated plan the UI should persist.
class CliReply {
  final List<String> lines;
  final NetworkIntent? updatedIntent;

  const CliReply(this.lines, {this.updatedIntent});
}

enum _CliMode { user, privileged, config, configIf }

/// One command pattern for the IOS abbreviation matcher: [words] is the
/// canonical (full) spelling, [extra] allows trailing argument tokens past
/// [words] (ping target, interface name, hostname, a route filter, ...),
/// and [modes] restricts where the command is offered (null = every mode).
/// Several patterns may share an [id]: they are aliases of one command, so
/// they never count as ambiguity against each other.
class _CmdPattern {
  final String id;
  final List<String> words;
  final bool extra;
  final Set<_CliMode>? modes;
  const _CmdPattern(this.id, this.words, {this.extra = false, this.modes});
}

/// One row of the shared interface union (see `_interfaceEntries`).
typedef _IfaceEntry = ({
  String display,
  InterfaceAddr? addr,
  bool linked,
  String? peer,
  String? peerIf,
});

/// One interactive CLI session on one plan device.
class DeviceCliSession {
  DeviceCliSession({required this.intent, required String deviceName})
    : _deviceName = deviceName,
      _hostname = _sanitizeHostname(deviceName);

  static String _sanitizeHostname(String raw) {
    final parts = raw.trim().split(RegExp(r'\s+'));
    for (final part in parts) {
      if (part.isNotEmpty) return part;
    }
    return 'Device';
  }

  /// The latest plan known to this session.
  NetworkIntent intent;

  // Mutable: a config-mode `hostname <name>` renames the plan node and both
  // spellings follow it (see [_hostnameCommand]).
  String _deviceName;
  String _hostname;
  _CliMode _mode = _CliMode.user;
  String? _currentIface;

  // Host DHCP session state (hosts only): /release zeroes the address,
  // /renew restores the planned static address or assigns a deterministic
  // lease from the plan's DHCP pool (see [_ipconfigLines]).
  bool _hostReleased = false;
  String? _hostLeaseIp;
  String? _hostLeaseMask;
  String? _hostLeaseGw;
  String? _hostLeaseDns;

  static const _invalidInput = "% Invalid input detected at '^' marker.";
  static const _hostTypes = {'pc', 'laptop', 'server'};

  /// Kinds Packet Tracer drives from a GUI tab, with (at most) a token CLI:
  /// APs/WLCs, printers/phones and the other end-device/edge kinds. Their
  /// sessions are not hosts (`isHost` false) but the command set is limited
  /// to show version / show running-config / ping / exit / help.
  static const _guiOnlyTypes = {
    'wireless',
    'access-point',
    'access point',
    'ap',
    'wlc',
    'wireless controller',
    'printer',
    'phone',
    'tablet',
    'smartphone',
    'tv',
    'iot',
    'wired-end-device',
    'wireless-end-device',
    'meraki-server',
    'cloud',
    'modem',
    'hub',
    'bridge',
    'repeater',
    'mcu',
    'sbc',
    'analog-phone',
    'voip-adapter',
    'cell-tower',
    'central-office',
    'power-distribution',
    'sniffer',
    'plc',
    'historian',
    'cyber-observer',
    'controller',
  };
  static const _routingTypes = {'router', 'firewall', 'wireless-router'};
  static const _switchTypes = {
    'switch',
    'multilayer switch',
    'layer 3 switch',
    'layer-3 switch',
  };

  /// IOS-style prompt for the current mode. Hosts (PC/laptop/server/…)
  /// never leave user mode, so theirs is always `<hostname>>`.
  String get prompt {
    if (isHost) return '$_hostname>';
    return switch (_mode) {
      _CliMode.user => '$_hostname>',
      _CliMode.privileged => '$_hostname#',
      _CliMode.config => '$_hostname(config)#',
      _CliMode.configIf => '$_hostname(config-if)#',
    };
  }

  /// True at privileged EXEC and in both config submodes.
  bool get privileged => !isHost && _mode != _CliMode.user;

  /// True in `(config)#` and `(config-if)#`.
  bool get configMode =>
      !isHost && (_mode == _CliMode.config || _mode == _CliMode.configIf);

  /// The plan-spelled, lower-cased device kind (`router`, `switch`, ...).
  String get _deviceType => _typeOf(_canonicalDevice);

  bool get _isFirewall => _deviceType == 'firewall' || _deviceType == 'asa';

  bool get _isSwitchLike => _switchTypes.contains(_deviceType);

  /// True for the GUI-configured kinds in [_guiOnlyTypes]. They are not
  /// hosts by the [isHost] definition, and their terminal answers only the
  /// limited command set in [_handleGuiOnly].
  bool get _isGuiOnly {
    final node = _deviceNode;
    if (node == null) return false;
    return _guiOnlyTypes.contains(node.type.trim().toLowerCase());
  }

  /// True when this device is configured through Desktop > IP
  /// Configuration instead of a CLI: pc/laptop/server kinds, or any
  /// ipConfig kind that is not one of the GUI-only kinds above (printers
  /// keep their PT IP-Configuration screen in the app's plan, but the task
  /// for this terminal groups them with the GUI-only devices, so the GUI
  /// check wins over the kind table here).
  bool get isHost {
    final node = _deviceNode;
    if (node == null) return false;
    final type = node.type.trim().toLowerCase();
    if (_guiOnlyTypes.contains(type)) return false;
    if (_hostTypes.contains(type)) return true;
    return deviceKindOf(type)?.ipConfig ?? false;
  }

  /// Feed one typed line. Empty input prints nothing.
  CliReply handle(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return const CliReply([]);
    final original = trimmed.split(RegExp(r'\s+'));
    final lower = [for (final t in original) t.toLowerCase()];
    final first = lower.first;

    // `cls`/`clr` clear the console. [CliReply] has no clear flag, so the
    // service answers no lines and the UI special-cases the typed word
    // (wired by the UI owner) before calling [handle] at all.
    if (first == 'cls' || first == 'clr') return const CliReply([]);

    if (isHost) return _handleHost(lower, original);
    if (_isGuiOnly) return _handleGuiOnly(lower, original);
    return _handleCli(lower, original);
  }

  // --- abbreviation matcher ------------------------------------------------
  //
  // IOS accepts any unambiguous abbreviation, word by word: `en`, `sh ip
  // int br`, `show run`, `conf t`, `show cdp neigh`. A typed token matches a
  // pattern word when the pattern word starts with the token. Resolution
  // tiers, best first: (0) exact words, same length; (1) prefix words, same
  // length; (2) prefix words with trailing arguments on an `extra` pattern
  // (longest pattern wins, so `show ip route ospf` beats the `extra` route
  // pattern); (3) incomplete - the input is a proper prefix of the pattern.
  // Aliases sharing one id are deduped before ambiguity is judged. More than
  // one id in the best tier is `% Ambiguous command`; a lone tier-3 id is
  // `% Incomplete command.`
  ({String? id, bool ambiguous, bool incomplete}) _resolveLower(
    List<String> lower,
    List<_CmdPattern> patterns,
  ) {
    var bestTier = 99;
    final bestIds = <String>{};
    var bestExtraWords = -1;
    for (final p in patterns) {
      if (lower.length > p.words.length && !p.extra) continue;
      final overlap = lower.length < p.words.length
          ? lower.length
          : p.words.length;
      var matches = true;
      var exact = lower.length == p.words.length;
      for (var j = 0; j < overlap; j++) {
        if (!p.words[j].startsWith(lower[j])) {
          matches = false;
          break;
        }
        if (p.words[j] != lower[j]) exact = false;
      }
      if (!matches) continue;
      final int tier;
      if (lower.length == p.words.length) {
        tier = exact ? 0 : 1;
      } else if (lower.length > p.words.length) {
        tier = 2;
      } else {
        tier = 3;
      }
      if (tier < bestTier) {
        bestTier = tier;
        bestIds
          ..clear()
          ..add(p.id);
        bestExtraWords = p.words.length;
      } else if (tier == bestTier) {
        if (tier == 2) {
          if (p.words.length > bestExtraWords) {
            bestIds
              ..clear()
              ..add(p.id);
            bestExtraWords = p.words.length;
          } else if (p.words.length == bestExtraWords) {
            bestIds.add(p.id);
          }
        } else {
          bestIds.add(p.id);
        }
      }
    }
    if (bestTier == 99) return (id: null, ambiguous: false, incomplete: false);
    if (bestIds.length > 1) {
      return (id: null, ambiguous: true, incomplete: bestTier == 3);
    }
    final only = bestIds.first;
    if (bestTier == 3) {
      return (id: null, ambiguous: false, incomplete: true);
    }
    return (id: only, ambiguous: false, incomplete: false);
  }

  /// Resolve against the patterns offered in the current mode first, then
  /// (only when nothing there matched at all) against the whole kind table,
  /// so a well-formed command typed in the wrong mode reaches its mode
  /// check in [_handleCli] and gets the mode error instead of
  /// "% Unrecognized command" (the original real-device bug report).
  ({String? id, bool ambiguous, bool incomplete}) _resolveCli(
    List<String> lower,
  ) {
    final patterns = _cliPatterns();
    final inMode = [
      for (final p in patterns)
        if (p.modes == null || p.modes!.contains(_mode)) p,
    ];
    final res = _resolveLower(lower, inMode);
    if (res.id == null && !res.ambiguous && !res.incomplete) {
      return _resolveLower(lower, patterns);
    }
    return res;
  }

  /// Display labels per command id, shared by `help` (which is generated
  /// from [_cliPatterns] through this table) and therefore always accurate.
  static const _cmdLabels = <String, String>{
    'help': 'help / ?',
    'enable': 'enable',
    'exit': 'exit / logout',
    'end': 'end',
    'configure': 'configure terminal (conf t)',
    'interface': 'interface <name>',
    'hostname': 'hostname <name>',
    'ip-address': 'ip address <ip> <mask>',
    'no-ip-address': 'no ip address',
    'shutdown': 'no shutdown / shutdown',
    'ping': 'ping <ip-or-hostname>',
    'traceroute': 'traceroute <ip-or-hostname>',
    'reload': 'reload',
    'copy': 'copy running-config startup-config (copy run start)',
    'erase': 'erase startup-config',
    'nameif': 'nameif <name> security-level <n>',
    'version': 'show version',
    'brief': 'show ip interface brief',
    'interfaces': 'show interfaces [name]',
    'interfaces-status': 'show interfaces status',
    'interfaces-trunk': 'show interfaces trunk',
    'interfaces-switchport': 'show interfaces switchport',
    'route': 'show ip route [ospf|static|connected]',
    'vlan-brief': 'show vlan brief',
    'ospf-neighbor': 'show ospf neighbor',
    'running-config': 'show running-config (show run)',
    'startup-config': 'show startup-config',
    'arp': 'show arp',
    'cdp-neighbors': 'show cdp neighbors [detail]',
    'mac-table': 'show mac address-table',
    'spanning-tree': 'show spanning-tree',
    'access-lists': 'show access-lists',
    'users': 'show users',
  };

  /// Every command this device kind offers, with the modes each belongs to.
  /// Switch-only shows (status/trunk/switchport/MAC/STP) and the ASA
  /// spellings (route/nameif) are gated here so a router never falls into
  /// a switch show by accident.
  List<_CmdPattern> _cliPatterns() {
    final isSwitch = _isSwitchLike;
    final isFw = _isFirewall;
    return [
      _CmdPattern('help', ['help']),
      _CmdPattern('help', ['?']),
      _CmdPattern(
        'enable',
        ['enable'],
        modes: {_CliMode.user, _CliMode.privileged},
      ),
      _CmdPattern('exit', ['exit']),
      _CmdPattern('exit', ['logout']),
      _CmdPattern('exit', ['quit']),
      _CmdPattern('end', ['end'], modes: {_CliMode.config, _CliMode.configIf}),
      _CmdPattern(
        'configure',
        ['configure', 'terminal'],
        modes: {_CliMode.user, _CliMode.privileged},
      ),
      _CmdPattern(
        'interface',
        ['interface'],
        extra: true,
        modes: {_CliMode.config, _CliMode.configIf},
      ),
      _CmdPattern(
        'hostname',
        ['hostname'],
        extra: true,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'ip-address',
        ['ip', 'address'],
        extra: true,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'no-ip-address',
        ['no', 'ip', 'address'],
        modes: {_CliMode.configIf},
      ),
      _CmdPattern('shutdown', ['shutdown'], modes: {_CliMode.configIf}),
      _CmdPattern('shutdown', ['no', 'shutdown'], modes: {_CliMode.configIf}),
      _CmdPattern('ping', ['ping'], extra: true),
      _CmdPattern('traceroute', ['traceroute'], extra: true),
      _CmdPattern('reload', ['reload'], modes: {_CliMode.privileged}),
      _CmdPattern(
        'copy',
        ['copy', 'running-config', 'startup-config'],
        modes: {_CliMode.privileged},
      ),
      _CmdPattern(
        'copy',
        ['copy', 'run', 'start'],
        modes: {_CliMode.privileged},
      ),
      _CmdPattern(
        'erase',
        ['erase', 'startup-config'],
        modes: {_CliMode.privileged},
      ),
      if (isFw)
        _CmdPattern(
          'nameif',
          ['nameif'],
          extra: true,
          modes: {_CliMode.config, _CliMode.configIf},
        ),
      if (isFw)
        _CmdPattern(
          'nameif',
          ['security-level'],
          extra: true,
          modes: {_CliMode.config, _CliMode.configIf},
        ),
      _CmdPattern('version', ['show', 'version']),
      _CmdPattern('brief', ['show', 'ip', 'interface', 'brief']),
      _CmdPattern('brief', ['show', 'ip', 'interfaces', 'brief']),
      _CmdPattern('brief', ['show', 'interface', 'brief']),
      _CmdPattern('brief', ['show', 'interfaces', 'brief']),
      if (isFw) _CmdPattern('brief', ['show', 'interface', 'ip', 'brief']),
      if (isFw) _CmdPattern('brief', ['show', 'interfaces', 'ip', 'brief']),
      _CmdPattern('interfaces', ['show', 'interfaces'], extra: true),
      _CmdPattern('interfaces', ['show', 'interface'], extra: true),
      if (isSwitch)
        _CmdPattern('interfaces-status', ['show', 'interfaces', 'status']),
      if (isSwitch)
        _CmdPattern('interfaces-status', ['show', 'interface', 'status']),
      if (isSwitch)
        _CmdPattern('interfaces-trunk', [
          'show',
          'interfaces',
          'trunk',
        ], extra: true),
      if (isSwitch)
        _CmdPattern('interfaces-trunk', [
          'show',
          'interface',
          'trunk',
        ], extra: true),
      if (isSwitch)
        _CmdPattern('interfaces-switchport', [
          'show',
          'interfaces',
          'switchport',
        ], extra: true),
      if (isSwitch)
        _CmdPattern('interfaces-switchport', [
          'show',
          'interface',
          'switchport',
        ], extra: true),
      _CmdPattern('route', ['show', 'ip', 'route'], extra: true),
      _CmdPattern('route', ['show', 'ip', 'routes'], extra: true),
      _CmdPattern('route', ['show', 'ip', 'route', 'ospf']),
      _CmdPattern('route', ['show', 'ip', 'route', 'static']),
      _CmdPattern('route', ['show', 'ip', 'route', 'connected']),
      if (isFw) _CmdPattern('route', ['show', 'route'], extra: true),
      if (isFw) _CmdPattern('route', ['show', 'routes'], extra: true),
      _CmdPattern('vlan-brief', ['show', 'vlan', 'brief']),
      _CmdPattern('ospf-neighbor', ['show', 'ospf', 'neighbor']),
      _CmdPattern('ospf-neighbor', ['show', 'ospf', 'neighbors']),
      _CmdPattern('running-config', ['show', 'running-config']),
      _CmdPattern('running-config', ['show', 'running', 'config']),
      _CmdPattern('startup-config', ['show', 'startup-config']),
      _CmdPattern('arp', ['show', 'arp']),
      _CmdPattern('arp', ['show', 'ip', 'arp']),
      _CmdPattern('cdp-neighbors', ['show', 'cdp', 'neighbors'], extra: true),
      _CmdPattern('cdp-neighbors', ['show', 'cdp', 'neighbor'], extra: true),
      _CmdPattern('cdp-neighbors', ['show', 'cdp', 'neighbors', 'detail']),
      if (isSwitch) _CmdPattern('mac-table', ['show', 'mac', 'address-table']),
      if (isSwitch) _CmdPattern('mac-table', ['show', 'mac-address-table']),
      if (isSwitch) _CmdPattern('spanning-tree', ['show', 'spanning-tree']),
      if (isSwitch) _CmdPattern('spanning-tree', ['show', 'spanning', 'tree']),
      _CmdPattern('access-lists', ['show', 'access-lists']),
      _CmdPattern('access-lists', ['show', 'access-list']),
      _CmdPattern('users', ['show', 'users']),
    ];
  }

  CliReply _handleCli(List<String> lower, List<String> original) {
    final res = _resolveCli(lower);
    if (res.ambiguous) return const CliReply(['% Ambiguous command']);
    if (res.incomplete) return const CliReply(['% Incomplete command.']);
    final id = res.id;
    if (id == null) return CliReply([_unrecognized(original.first)]);

    switch (id) {
      case 'help':
        return CliReply(_cliHelpLines());
      case 'enable':
        if (_mode == _CliMode.user) _mode = _CliMode.privileged;
        return const CliReply([]);
      case 'exit':
        _stepOut();
        return const CliReply([]);
      case 'end':
        if (configMode) {
          _mode = _CliMode.privileged;
          _currentIface = null;
        }
        return const CliReply([]);
      case 'configure':
        if (!privileged) return const CliReply([_invalidInput]);
        // Already in config (or config-if): PT stays where it is.
        if (_mode == _CliMode.privileged) _mode = _CliMode.config;
        return const CliReply([]);
      case 'interface':
        if (!configMode) {
          return const CliReply([
            '% not in config mode - use "configure terminal" first',
          ]);
        }
        if (original.length < 2) return const CliReply([_invalidInput]);
        _currentIface = original[1];
        _mode = _CliMode.configIf;
        return const CliReply([]);
      case 'hostname':
        return _hostnameCommand(original);
      case 'ip-address':
        return _ipAddress(original);
      case 'no-ip-address':
        return _noIpAddress();
      case 'shutdown':
        // The plan has no shutdown field, so this is accepted silently and
        // changes nothing - exactly what a student needs to learn next:
        // the brief shows the interface up because it is addressed.
        if (_mode == _CliMode.configIf) return const CliReply([]);
        return const CliReply([_invalidInput]);
      case 'ping':
        return _ping(original);
      case 'traceroute':
        return _traceroute(original, windows: false);
      case 'reload':
        if (_mode == _CliMode.user) return const CliReply([_invalidInput]);
        _mode = _CliMode.user;
        _currentIface = null;
        return const CliReply([
          'Reload simulated - session reset to user mode',
        ]);
      case 'copy':
        if (_mode == _CliMode.user) return const CliReply([_invalidInput]);
        return const CliReply(['Building configuration... [OK]']);
      case 'erase':
        if (_mode == _CliMode.user) return const CliReply([_invalidInput]);
        return const CliReply([
          '% Erase simulated startup-config is disabled - use the app to '
              'edit the plan',
        ]);
      case 'nameif':
        // ASA `nameif <name> security-level <n>` (and a bare
        // `security-level <n>` in interface config): accepted silently and
        // stores nothing - the plan has no nameif field, so inventing one
        // would be worse than ignoring the line.
        if (!configMode) return const CliReply([_invalidInput]);
        return const CliReply([]);
      case 'version':
        return CliReply(_showVersion());
      case 'brief':
        return CliReply(_showInterfaceBrief());
      case 'interfaces':
        return CliReply(
          _showInterfacesDetailed(
            filter: original.length > 2 ? original[2] : null,
          ),
        );
      case 'interfaces-status':
        return CliReply(_showInterfacesStatus());
      case 'interfaces-trunk':
        return CliReply(
          _showInterfacesTrunk(
            filter: original.length > 3 ? original[3] : null,
          ),
        );
      case 'interfaces-switchport':
        return CliReply(
          _showInterfacesSwitchport(
            filter: original.length > 3 ? original[3] : null,
          ),
        );
      case 'route':
        return CliReply(_showIpRoute(filter: _routeFilterOf(lower)));
      case 'vlan-brief':
        return CliReply(_showVlanBrief());
      case 'ospf-neighbor':
        return CliReply(_showOspfNeighbor());
      case 'running-config':
      case 'startup-config':
        return CliReply(_showRunningConfig());
      case 'arp':
        return CliReply(_showArp());
      case 'cdp-neighbors':
        return CliReply(_showCdpNeighbors(detail: lower.contains('detail')));
      case 'mac-table':
        return CliReply(_showMacAddressTable());
      case 'spanning-tree':
        return CliReply(_showSpanningTree());
      case 'access-lists':
        return CliReply(_showAccessLists());
      case 'users':
        return CliReply(_showUsers());
      default:
        return CliReply([_unrecognized(original.first)]);
    }
  }

  /// The `ospf`/`static`/`connected` filter token of a route show, if any
  /// (prefix spellings included: `sh ip ro osp` filters to OSPF).
  String? _routeFilterOf(List<String> lower) {
    for (final t in lower) {
      for (final target in const ['ospf', 'static', 'connected']) {
        if (target.startsWith(t)) return target;
      }
    }
    return null;
  }

  /// GUI-only devices (AP/WLC/printer/phone/TV/IoT/...): the terminal exists
  /// but PT configures these through the GUI Config tab, so only version,
  /// running-config, ping, exit and help answer; anything else gets the
  /// GUI note instead of falling into the router shows.
  CliReply _handleGuiOnly(List<String> lower, List<String> original) {
    final patterns = <_CmdPattern>[
      _CmdPattern('help', ['help']),
      _CmdPattern('help', ['?']),
      _CmdPattern('exit', ['exit']),
      _CmdPattern('exit', ['logout']),
      _CmdPattern('exit', ['quit']),
      _CmdPattern('ping', ['ping'], extra: true),
      _CmdPattern('version', ['show', 'version']),
      _CmdPattern('running-config', ['show', 'running-config']),
      _CmdPattern('running-config', ['show', 'running', 'config']),
    ];
    final res = _resolveLower(lower, patterns);
    if (res.ambiguous) return const CliReply(['% Ambiguous command']);
    if (res.incomplete) return const CliReply(['% Incomplete command.']);
    switch (res.id) {
      case 'help':
        return CliReply(_guiHelpLines());
      case 'exit':
        return const CliReply([]);
      case 'ping':
        return _ping(original);
      case 'version':
        return CliReply(_showVersion());
      case 'running-config':
        final generated = _generatedConfigText();
        if (generated != null && generated.trim().isNotEmpty) {
          return CliReply(_configTextLines(generated));
        }
        return CliReply([_guiNoteLine]);
      default:
        return CliReply([_guiNoteLine]);
    }
  }

  String get _guiNoteLine =>
      '% $_hostname is configured through the Packet Tracer GUI (Config '
      'tab) - this CLI is limited to show version, show running-config, '
      'ping, exit and help';

  void _stepOut() {
    switch (_mode) {
      case _CliMode.configIf:
        _mode = _CliMode.config;
        _currentIface = null;
      case _CliMode.config:
        _mode = _CliMode.privileged;
      case _CliMode.privileged:
        _mode = _CliMode.user;
      case _CliMode.user:
        break;
    }
  }

  CliReply _handleHost(List<String> lower, List<String> original) {
    final first = lower.first;
    // Exact historical line, now also for IOS abbreviations of `show`
    // (`sh`, `sho`, ...): hosts simply have no show commands.
    if ('show'.startsWith(first)) {
      return const CliReply([
        "% 'show' is not a host command here - try ipconfig",
      ]);
    }
    final patterns = <_CmdPattern>[
      _CmdPattern('help', ['help']),
      _CmdPattern('help', ['?']),
      _CmdPattern('ipconfig', ['ipconfig'], extra: true),
      _CmdPattern('ping', ['ping'], extra: true),
      _CmdPattern('tracert', ['tracert'], extra: true),
      _CmdPattern('tracert', ['traceroute'], extra: true),
      _CmdPattern('arp', ['arp'], extra: true),
      _CmdPattern('exit', ['exit']),
      _CmdPattern('exit', ['logout']),
      _CmdPattern('exit', ['quit']),
    ];
    final res = _resolveLower(lower, patterns);
    if (res.ambiguous) return const CliReply(['% Ambiguous command']);
    if (res.incomplete) return const CliReply(['% Incomplete command.']);
    switch (res.id) {
      case 'help':
        return CliReply(_hostHelpLines());
      case 'ipconfig':
        if (lower.contains('/release')) return CliReply(_ipconfigRelease());
        if (lower.contains('/renew')) return CliReply(_ipconfigRenew());
        return CliReply(_ipconfigLines(all: lower.contains('/all')));
      case 'ping':
        return _ping(original);
      case 'tracert':
        return _traceroute(original, windows: true);
      case 'arp':
        return CliReply(_hostArpLines());
      case 'exit':
        return const CliReply([]);
      default:
        return CliReply([_unrecognized(original.first)]);
    }
  }

  String _unrecognized(String firstWord) =>
      "% Unrecognized command: '$firstWord'";

  // --- shared interface entries --------------------------------------------
  //
  // Union of addressing interfaces and link interfaces, in first appearance
  // order (addressing rows first, so an addressed interface keeps the
  // plan's addressing spelling, e.g. Gi0/0), each with its cable peer.
  // Shared by the brief, the detailed/status/trunk/switchport shows and the
  // MAC table so they can never disagree about which ports exist.

  List<_IfaceEntry> _interfaceEntries(String device) {
    final byCanon = <String, _IfaceEntry>{};
    for (final row in _addressingFor(device)) {
      byCanon.putIfAbsent(
        _canonIface(row.iface),
        () => (
          display: row.iface,
          addr: row,
          linked: false,
          peer: null,
          peerIf: null,
        ),
      );
    }
    for (final link in intent.links) {
      String? iface;
      String? peer;
      String? peerIf;
      if (link.a.toLowerCase() == device.toLowerCase()) {
        iface = link.aIf;
        peer = link.b;
        peerIf = link.bIf;
      } else if (link.b.toLowerCase() == device.toLowerCase()) {
        iface = link.bIf;
        peer = link.a;
        peerIf = link.aIf;
      }
      if (iface == null || iface.isEmpty) continue;
      final key = _canonIface(iface);
      final existing = byCanon[key];
      byCanon[key] = existing == null
          ? (
              display: iface,
              addr: null,
              linked: true,
              peer: peer,
              peerIf: peerIf,
            )
          : (
              display: existing.display,
              addr: existing.addr,
              linked: true,
              peer: peer,
              peerIf: peerIf,
            );
    }
    return byCanon.values.toList();
  }

  /// Status/protocol for one entry: addressed -> up/up; router-like and
  /// unaddressed -> administratively down (the `ptLinkEndState` rule the
  /// brief has always used); switch/host port with a cable -> up/up.
  ({String status, String protocol}) _ifaceLineState(_IfaceEntry entry) {
    if (_validIp(entry.addr) != null) {
      return (status: 'up', protocol: 'up');
    }
    if (_routingTypes.contains(_deviceType)) {
      return (status: 'administratively down', protocol: 'down');
    }
    if (entry.linked) return (status: 'up', protocol: 'up');
    return (status: 'down', protocol: 'down');
  }

  // --- show commands -------------------------------------------------------

  List<String> _showInterfaceBrief() {
    const header =
        'Interface              IP-Address      OK? Method Status                Protocol';
    final lines = [header];
    for (final entry in _interfaceEntries(_canonicalDevice)) {
      final ip = _validIp(entry.addr);
      final addressed = ip != null;
      final ok = addressed ? 'YES' : 'NO';
      final method = addressed ? 'manual' : 'none';
      final state = _ifaceLineState(entry);
      lines.add(
        '${entry.display.padRight(22)} ${(ip ?? 'unassigned').padRight(16)} '
        '${ok.padRight(4)}${method.padRight(7)}'
        '${state.status.padRight(22)} ${state.protocol}',
      );
    }
    return lines;
  }

  List<String> _showIpRoute({String? filter}) {
    const codes = 'Codes: L - local, C - connected, O - OSPF, S - static';
    final device = _canonicalDevice;
    final ownRows = [
      for (final r in _addressingFor(device))
        if (_validIp(r) != null) r,
    ];
    final ownSubnets = <String>{};
    final connected = <({int netInt, int prefix, int order, String line})>[];
    var order = 0;
    for (final row in ownRows) {
      final info = NetworkTools.subnet(row.ipCidr);
      if (info == null) continue;
      final key = '${info.network}/${info.prefix}';
      ownSubnets.add(key);
      final netInt = NetworkTools.ipToInt(info.network) ?? 0;
      final ip = row.ipCidr.split('/').first.trim();
      connected.add((
        netInt: netInt,
        prefix: info.prefix,
        order: order++,
        line: 'C    $key is directly connected, ${row.iface}',
      ));
      connected.add((
        netInt: netInt,
        prefix: 32,
        order: order++,
        line: 'L    $ip/32 is directly connected, ${row.iface}',
      ));
    }
    connected.sort((a, b) {
      final byNet = a.netInt.compareTo(b.netInt);
      if (byNet != 0) return byNet;
      final byPrefix = a.prefix.compareTo(b.prefix);
      return byPrefix != 0 ? byPrefix : a.order.compareTo(b.order);
    });
    final lines = [codes, for (final c in connected) c.line];

    // Remote subnets are only a router/firewall's to hold, and only when
    // the plan declares routing: OSPF -> O, static -> S (EIGRP/BGP/RIP get
    // their PT letters). `none` declares no routes, so none are invented.
    if (!_routingTypes.contains(_typeOf(device))) {
      return _filterRouteLines(lines, filter);
    }
    final label = switch (intent.routing.trim().toLowerCase()) {
      'ospf' => 'O',
      'static' => 'S',
      'eigrp' => 'D',
      'bgp' => 'B',
      'rip' => 'R',
      _ => null,
    };
    if (label == null) return _filterRouteLines(lines, filter);

    final (reachableLower, parent, canonicalOf) = _bfsFrom(device);
    // Unique remote subnet -> first owner (in addressing order) among the
    // reachable nodes, so the next hop is deterministic.
    final ownerBySubnet = <String, String>{};
    final subnetInfoByKey = <String, SubnetInfo>{};
    for (final row in intent.addressing) {
      if (_validIp(row) == null) continue;
      if (row.node.toLowerCase() == device.toLowerCase()) continue;
      if (!reachableLower.contains(row.node.toLowerCase())) continue;
      final info = NetworkTools.subnet(row.ipCidr);
      if (info == null) continue;
      final key = '${info.network}/${info.prefix}';
      if (ownSubnets.contains(key)) continue;
      ownerBySubnet.putIfAbsent(key, () => row.node);
      subnetInfoByKey[key] = info;
    }
    final remoteKeys = ownerBySubnet.keys.toList()
      ..sort((a, b) {
        final ia = subnetInfoByKey[a]!;
        final ib = subnetInfoByKey[b]!;
        final byNet = (NetworkTools.ipToInt(ia.network) ?? 0).compareTo(
          NetworkTools.ipToInt(ib.network) ?? 0,
        );
        if (byNet != 0) return byNet;
        final byPrefix = ia.prefix.compareTo(ib.prefix);
        return byPrefix != 0 ? byPrefix : a.compareTo(b);
      });
    for (final key in remoteKeys) {
      final ownerLower = ownerBySubnet[key]!.toLowerCase();
      final nextHop = _nextHopName(ownerLower, parent, canonicalOf, device);
      final via =
          _sharedSubnetIp(fromRows: ownRows, nextHop: nextHop) ?? nextHop;
      lines.add('$label    $key via $via');
    }
    return _filterRouteLines(lines, filter);
  }

  /// `show ip route ospf|static|connected`: keep only rows whose PT code
  /// letter matches the filter suffix (the Codes header always stays).
  List<String> _filterRouteLines(List<String> lines, String? filter) {
    if (filter == null) return lines;
    final keep = switch (filter) {
      'ospf' => {'O'},
      'static' => {'S'},
      'connected' => {'C', 'L'},
      _ => const <String>{},
    };
    return [
      lines.first,
      for (final l in lines.skip(1))
        if (l.trim().isNotEmpty && keep.contains(l.trim()[0])) l,
    ];
  }

  /// BFS over `wiredLinks` (device-name graph). Returns the reachable set
  /// (lower-cased names), each node's BFS parent, and a lower-case ->
  /// plan-spelled name lookup.
  (Set<String>, Map<String, String?>, Map<String, String>) _bfsFrom(
    String device,
  ) {
    final canonicalOf = <String, String>{
      for (final n in intent.nodes) n.name.toLowerCase(): n.name,
    };
    final start = device.toLowerCase();
    final parent = <String, String?>{start: null};
    final queue = <String>[start];
    while (queue.isNotEmpty) {
      final cur = queue.removeAt(0);
      for (final link in intent.wiredLinks) {
        String? other;
        if (link.a.toLowerCase() == cur) {
          other = link.b.toLowerCase();
        } else if (link.b.toLowerCase() == cur) {
          other = link.a.toLowerCase();
        }
        if (other == null || parent.containsKey(other)) continue;
        parent[other] = cur;
        canonicalOf.putIfAbsent(
          other,
          () => link.a.toLowerCase() == other ? link.a : link.b,
        );
        queue.add(other);
      }
    }
    return ({for (final k in parent.keys) k}, parent, canonicalOf);
  }

  String _nextHopName(
    String ownerLower,
    Map<String, String?> parent,
    Map<String, String> canonicalOf,
    String device,
  ) {
    final start = device.toLowerCase();
    var cur = ownerLower;
    if (cur == start) return device;
    var hops = 0;
    while (parent[cur] != null && parent[cur] != start && hops++ < 10000) {
      cur = parent[cur]!;
    }
    return canonicalOf[cur] ?? cur;
  }

  /// The next hop's addressed IP on a subnet this device also sits in, or
  /// null when the neighbour is unaddressed on every shared subnet.
  String? _sharedSubnetIp({
    required List<InterfaceAddr> fromRows,
    required String nextHop,
  }) {
    for (final mine in fromRows) {
      for (final theirs in _addressingFor(nextHop)) {
        final ip = _validIp(theirs);
        if (ip == null) continue;
        if (NetworkTools.sameSubnet(mine.ipCidr, theirs.ipCidr)) return ip;
      }
    }
    return null;
  }

  List<String> _showVlanBrief() {
    final device = _canonicalDevice;
    if (_typeOf(device) != 'switch') {
      return const ['% show vlan brief is solely for switches'];
    }
    final (nodeVlan, displayForDerived) = _localVlanAssignments();
    final List<int> vlanIds;
    if (intent.vlans.isNotEmpty) {
      vlanIds = intent.vlans.toSet().toList()..sort();
    } else {
      vlanIds = nodeVlan.values.where((v) => v > 0).toSet().toList()..sort();
    }
    // Switch ports only: a cable from this switch to a pc/server/laptop,
    // listed under the remote host's derived VLAN (mapped onto the plan's
    // explicit vlan ids by order of appearance when it declares some).
    final portsByVlan = <int, List<String>>{};
    for (final link in intent.links) {
      String? switchIface;
      String? remote;
      if (link.a.toLowerCase() == device.toLowerCase()) {
        switchIface = link.aIf;
        remote = link.b;
      } else if (link.b.toLowerCase() == device.toLowerCase()) {
        switchIface = link.bIf;
        remote = link.a;
      }
      if (switchIface == null || remote == null) continue;
      final remoteType = _typeOf(remote);
      if (remoteType != 'pc' &&
          remoteType != 'laptop' &&
          remoteType != 'server') {
        continue;
      }
      final derived = nodeVlan[remote.toLowerCase()] ?? 0;
      if (derived <= 0) continue;
      final display = displayForDerived[derived] ?? derived;
      portsByVlan.putIfAbsent(display, () => []).add(switchIface);
    }

    final lines = [
      'VLAN Name                             Status    Ports',
      for (final id in vlanIds)
        '${id.toString().padRight(5)}${(id == 1 ? 'default' : '').padRight(32)}'
            'active    ${(portsByVlan[id] ?? const <String>[]).join(', ')}',
    ];
    return lines;
  }

  /// The canvas's vlanAssignments grouping, replicated locally: first
  /// address per node; subnet key = first three octets; ids 1..n by order
  /// of appearance in the addressing list (0 = unassigned). Also returns
  /// the display id per derived id when the plan declares explicit vlans.
  (Map<String, int>, Map<int, int>) _localVlanAssignments() {
    final subnets = <String, int>{};
    final firstAddress = <String, InterfaceAddr>{};
    for (final a in intent.addressing) {
      final nodeKey = a.node.toLowerCase();
      firstAddress.putIfAbsent(nodeKey, () => a);
      if (!a.ipCidr.contains('/')) continue;
      final p = a.ipCidr.split('.').take(3).join('.');
      subnets.putIfAbsent(p, () => subnets.length + 1);
    }
    final nodeVlan = <String, int>{};
    for (final n in intent.nodes) {
      final addr = firstAddress[n.name.toLowerCase()]?.ipCidr ?? '';
      if (addr.isEmpty) {
        nodeVlan[n.name.toLowerCase()] = 0;
        continue;
      }
      final p = addr.split('.').take(3).join('.');
      nodeVlan[n.name.toLowerCase()] = subnets[p] ?? 0;
    }
    final displayForDerived = <int, int>{};
    for (final derived in subnets.values) {
      if (intent.vlans.isNotEmpty && derived - 1 < intent.vlans.length) {
        displayForDerived[derived] = intent.vlans[derived - 1];
      } else {
        displayForDerived[derived] = derived;
      }
    }
    return (nodeVlan, displayForDerived);
  }

  List<String> _showOspfNeighbor() {
    const header =
        'Neighbor ID     Pri   State          Dead Time   Address         Interface';
    if (intent.routing.trim().toLowerCase() != 'ospf') {
      return const ['% OSPF is not running on this device in this plan'];
    }
    final device = _canonicalDevice;
    final rows = <({String ip, String iface, String line})>[];
    final mismatches = <String>[];
    for (final link in intent.links) {
      String? localIface;
      String? remoteIface;
      String? remote;
      if (link.a.toLowerCase() == device.toLowerCase()) {
        localIface = link.aIf;
        remoteIface = link.bIf;
        remote = link.b;
      } else if (link.b.toLowerCase() == device.toLowerCase()) {
        localIface = link.bIf;
        remoteIface = link.aIf;
        remote = link.a;
      }
      if (localIface == null || remoteIface == null || remote == null) {
        continue;
      }
      if (!_routingTypes.contains(_typeOf(remote))) continue;
      final localAddr = _addressForIface(device, localIface);
      final remoteAddr = _addressForIface(remote, remoteIface);
      final localIp = _validIp(localAddr);
      final remoteIp = _validIp(remoteAddr);
      if (localIp == null || remoteIp == null) continue;
      if (!NetworkTools.sameSubnet(localAddr!.ipCidr, remoteAddr!.ipCidr)) {
        mismatches.add('% OSPF: no adjacency - subnet mismatch on $localIface');
        continue;
      }
      // Deterministic 2-router rule (PT's highest router-id wins): the
      // higher addressed IP (string compare, per spec) is the DR.
      final state = remoteIp.compareTo(localIp) > 0 ? 'FULL/DR' : 'FULL/BDR';
      rows.add((
        ip: remoteIp,
        iface: localIface,
        line:
            '${remoteIp.padRight(16)}${'1'.padRight(6)}$state'
            '${'00:00:38'.padRight(15)}${remoteIp.padRight(16)}$localIface',
      ));
    }
    rows.sort((a, b) {
      final byIp = a.ip.compareTo(b.ip);
      return byIp != 0 ? byIp : a.iface.compareTo(b.iface);
    });
    mismatches.sort();
    final lines = [header, for (final r in rows) r.line, ...mismatches];
    if (lines.length == 1) lines.add('% OSPF: no neighbors');
    return lines;
  }

  /// The generated CLI text for this device from the PT adapter, or null
  /// when the adapter renders none for this kind/session.
  String? _generatedConfigText() {
    try {
      final configs = PacketTracerAdapter.deviceConfigs(intent);
      for (final entry in configs.entries) {
        if (entry.key.toLowerCase() == _canonicalDevice.toLowerCase() ||
            entry.key.toLowerCase() == _hostname.toLowerCase()) {
          return entry.value;
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  List<String> _configTextLines(String text) {
    final lines = [for (final l in text.split('\n')) l.replaceAll('\r', '')];
    while (lines.isNotEmpty && lines.last.trim().isEmpty) {
      lines.removeLast();
    }
    return lines;
  }

  List<String> _showRunningConfig() {
    final generated = _generatedConfigText();
    if (generated != null && generated.trim().isNotEmpty) {
      final lines = _configTextLines(generated);
      if (lines.isNotEmpty) return lines;
    }
    // Fallback endpoint summary: the adapter generates no CLI config for
    // this kind (e.g. a firewall), so state the addressed interfaces.
    final rows = _addressingFor(_canonicalDevice);
    if (rows.isNotEmpty) {
      return [
        'hostname $_hostname',
        for (final row in rows) ...[
          'interface ${row.iface}',
          ' ip address ${row.ipCidr.split('/').first} '
              '${NetworkTools.prefixToMask(NetworkTools.parseCidr(row.ipCidr)?.$2 ?? 24)}',
          'exit',
        ],
      ];
    }
    return const ['% No configuration generated for this device'];
  }

  List<String> _showArp() {
    const header =
        'Protocol  Address          Age (min)  Hardware Addr   Type  Interface';
    final device = _canonicalDevice;
    final mine = [
      for (final r in _addressingFor(device))
        if (_validIp(r) != null) r,
    ];
    final seen = <String>{};
    final rows = <({int ipInt, String iface, String line})>[];
    for (final src in mine) {
      for (final other in intent.addressing) {
        final ip = _validIp(other);
        if (ip == null) continue;
        if (other.node.toLowerCase() == device.toLowerCase()) continue;
        if (!NetworkTools.sameSubnet(src.ipCidr, other.ipCidr)) continue;
        if (!seen.add('$ip|${src.iface}')) continue;
        rows.add((
          ipInt: NetworkTools.ipToInt(ip) ?? 0,
          iface: src.iface,
          // No MAC is invented: the plan carries none, so the hardware
          // and age columns are honest dashes beside a dynamic type.
          line:
              '${'Internet'.padRight(10)}${ip.padRight(20)}'
              '${'-'.padRight(13)}${'-'.padRight(16)}'
              '${'dynamic'.padRight(9)}${src.iface}',
        ));
      }
    }
    rows.sort((a, b) {
      final byIp = a.ipInt.compareTo(b.ipInt);
      return byIp != 0 ? byIp : a.iface.compareTo(b.iface);
    });
    return [header, for (final r in rows) r.line];
  }

  // --- version / interfaces / switch shows ---------------------------------
  //
  // The plan carries no IOS version and no MAC addresses, so the two are
  // simulated deterministically and documented as such: the version is the
  // fixed generic 15.1 line (ASA: 9.12), and every MAC below derives from
  // an FNV-1a hash of the device/interface (or peer) name with the
  // locally-administered bit set - stable for a given plan, never claimed
  // to be the device's burned-in address.

  static String _simulatedMac(String seed) {
    var h = 0x811c9dc5;
    final bytes = <int>[];
    for (var i = 0; i < 6; i++) {
      for (final c in '$seed|$i'.codeUnits) {
        h ^= c;
        h = (h * 0x01000193) & 0xFFFFFFFF;
      }
      bytes.add((h >> (8 * (i % 3))) & 0xFF);
    }
    bytes[0] = (bytes[0] & 0xFE) | 0x02; // locally administered, unicast
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(':');
  }

  String _macForIface(String display) => _simulatedMac(
    '${_canonicalDevice.toLowerCase()}|${_canonIface(display)}',
  );

  List<String> _showVersion() {
    final model = (_deviceNode?.model ?? '').trim();
    if (_isFirewall) {
      return [
        'Cisco Adaptive Security Appliance Software Version 9.12(2) '
            '(simulated)',
        '$_hostname - Cisco ASA ${model.isEmpty ? '5506' : model} (simulated)',
      ];
    }
    if (_isGuiOnly) {
      return [
        'Cisco IOS Software, Version 15.1(4)M4 (simulated)',
        '$_hostname - ${model.isEmpty ? _deviceType : model} (simulated)',
        _guiNoteLine,
      ];
    }
    return [
      'Cisco IOS Software, Version 15.1(4)M4 (simulated from this plan)',
      '$_hostname - ${model.isEmpty ? _deviceType : 'Cisco $model'}',
    ];
  }

  String _hwTypeOf(String display) {
    final d = display.trim().toLowerCase();
    if (d.startsWith('te') || d.startsWith('tengig')) {
      return 'TenGigabitEthernet';
    }
    if (d.startsWith('gi') || d.startsWith('gigabit') || d.startsWith('g')) {
      return 'GigabitEthernet';
    }
    if (d.startsWith('fa') || d.startsWith('fast')) return 'FastEthernet';
    if (d.startsWith('se') || d.startsWith('serial') || d.startsWith('s')) {
      return 'Serial';
    }
    return 'Ethernet';
  }

  List<String> _showInterfacesDetailed({String? filter}) {
    var entries = _interfaceEntries(_canonicalDevice);
    if (filter != null && filter.isNotEmpty) {
      final wanted = _canonIface(filter);
      entries = [
        for (final e in entries)
          if (_canonIface(e.display) == wanted ||
              e.display.toLowerCase() == filter.toLowerCase())
            e,
      ];
      if (entries.isEmpty) return ['% Invalid interface: $filter'];
    }
    if (entries.isEmpty) {
      return const ['% No interfaces for this device in this plan'];
    }
    final lines = <String>[];
    for (final e in entries) {
      final state = _ifaceLineState(e);
      lines.add(
        '${e.display} is ${state.status}, line protocol is ${state.protocol}',
      );
      lines.add(
        '  Hardware is ${_hwTypeOf(e.display)}, '
        'MAC address is ${_macForIface(e.display)}',
      );
      final ip = _validIp(e.addr);
      if (ip != null) {
        final prefix = NetworkTools.parseCidr(e.addr!.ipCidr)?.$2 ?? 24;
        lines.add('  Internet address is $ip/$prefix');
      }
      lines.add('  MTU 1500 bytes, BW 1000000 Kbit/sec');
    }
    return lines;
  }

  /// VLAN shown for a peer port: the peer's derived VLAN id (the same
  /// assignment replication as the canvas), defaulting to 1 when the peer
  /// has no addressed subnet to derive one from.
  int _peerDisplayVlan(String? peer) {
    if (peer == null) return 1;
    final (nodeVlan, displayForDerived) = _localVlanAssignments();
    final derived = nodeVlan[peer.toLowerCase()] ?? 0;
    if (derived <= 0) return 1;
    return displayForDerived[derived] ?? derived;
  }

  bool _peerIsUplink(String? peer) {
    if (peer == null) return false;
    final t = _typeOf(peer);
    return _routingTypes.contains(t) || _switchTypes.contains(t);
  }

  String _speedOf(String display, {required bool connected}) {
    if (!connected) return 'auto';
    final d = display.trim().toLowerCase();
    if (d.startsWith('gi') || d.startsWith('gigabit')) return 'a-1000';
    if (d.startsWith('te') || d.startsWith('tengig')) return 'a-10000';
    if (d.startsWith('fa') || d.startsWith('fast')) return 'a-100';
    return 'auto';
  }

  List<String> _showInterfacesStatus() {
    const header = 'Name       Status    Vlan  Duplex Speed Type';
    final lines = [header];
    for (final e in _interfaceEntries(_canonicalDevice)) {
      final connected = e.linked;
      final vlan = !connected
          ? '1'
          : _peerIsUplink(e.peer)
          ? 'trunk'
          : '${_peerDisplayVlan(e.peer)}';
      lines.add(
        '${e.display.padRight(11)}'
        '${(connected ? 'connected' : 'notconnect').padRight(12)}'
        '${vlan.padRight(6)}'
        '${(connected ? 'a-full' : 'auto').padRight(7)}'
        '${_speedOf(e.display, connected: connected)}',
      );
    }
    return lines;
  }

  /// Trunk ports parsed from the generated config (`switchport mode trunk`
  /// blocks), with allowed-vlan text when the config states it.
  ({Set<String> canon, Map<String, String> allowed}) _parseTrunkPorts() {
    final canon = <String>{};
    final allowed = <String, String>{};
    final text = _generatedConfigText();
    if (text == null) return (canon: canon, allowed: allowed);
    String? current;
    for (final raw in text.split('\n')) {
      final t = raw.trim();
      if (t.startsWith('interface ')) {
        final rest = t.substring('interface '.length).trim();
        final name = rest.split(RegExp(r'\s+')).first;
        current = _canonIface(name);
      } else if (current != null && t == 'switchport mode trunk') {
        canon.add(current);
      } else if (current != null &&
          t.startsWith('switchport trunk allowed vlan ')) {
        allowed[current] = t
            .substring('switchport trunk allowed vlan '.length)
            .trim();
      }
    }
    return (canon: canon, allowed: allowed);
  }

  /// Trunk canon set: the parsed config when it declares any, else the
  /// documented fallback - uplinks to routers/firewalls are trunks.
  Set<String> _canonTrunkPorts() {
    final parsed = _parseTrunkPorts().canon;
    if (parsed.isNotEmpty) return parsed;
    return {
      for (final e in _interfaceEntries(_canonicalDevice))
        if (_routingTypes.contains(_typeOf(e.peer ?? '')))
          _canonIface(e.display),
    };
  }

  List<String> _showInterfacesTrunk({String? filter}) {
    var entries = _interfaceEntries(_canonicalDevice);
    final trunk = _canonTrunkPorts();
    final parsedAllowed = _parseTrunkPorts().allowed;
    entries = [
      for (final e in entries)
        if (trunk.contains(_canonIface(e.display))) e,
    ];
    if (filter != null && filter.isNotEmpty) {
      final wanted = _canonIface(filter);
      entries = [
        for (final e in entries)
          if (_canonIface(e.display) == wanted) e,
      ];
    }
    const header =
        'Port        Mode         Encapsulation  Status        Native vlan';
    if (entries.isEmpty) return [header, '(no trunk ports)'];
    final lines = [
      header,
      for (final e in entries)
        '${e.display.padRight(12)}on           802.1q         '
            'trunking      1',
      'Port      Vlans allowed on trunk',
      for (final e in entries)
        '${e.display.padRight(10)}'
            '${parsedAllowed[_canonIface(e.display)] ?? (intent.vlans.isNotEmpty ? intent.vlans.join(',') : '1-4094')}',
    ];
    return lines;
  }

  List<String> _showInterfacesSwitchport({String? filter}) {
    var entries = _interfaceEntries(_canonicalDevice);
    if (filter != null && filter.isNotEmpty) {
      final wanted = _canonIface(filter);
      entries = [
        for (final e in entries)
          if (_canonIface(e.display) == wanted) e,
      ];
      if (entries.isEmpty) return ['% Invalid interface: $filter'];
    }
    if (entries.isEmpty) {
      return const ['% No switch ports for this device in this plan'];
    }
    final trunk = _canonTrunkPorts();
    final lines = <String>[];
    for (final e in entries) {
      final isTrunk = trunk.contains(_canonIface(e.display));
      final mode = isTrunk ? 'trunk' : 'access';
      lines.add('Name: ${e.display}');
      lines.add('Switchport: Enabled');
      lines.add('Administrative Mode: $mode');
      lines.add('Operational Mode: ${isTrunk ? 'trunking' : 'up'}');
      lines.add(
        isTrunk
            ? 'Trunking Native Mode VLAN: 1 (default)'
            : 'Access Mode VLAN: ${_peerDisplayVlan(e.peer)} (default)',
      );
    }
    return lines;
  }

  String _cdpCapability(String type) => switch (type) {
    'router' || 'wireless-router' => 'R',
    'switch' || 'multilayer switch' => 'S',
    'firewall' => 'F',
    _ => 'H',
  };

  String _cdpCapabilityWord(String type) => switch (type) {
    'router' || 'wireless-router' => 'Router',
    'switch' || 'multilayer switch' => 'Switch',
    'firewall' => 'Firewall',
    _ => 'Host',
  };

  List<String> _showCdpNeighbors({bool detail = false}) {
    final device = _canonicalDevice;
    final rows =
        <
          ({
            String peer,
            String peerIf,
            String localIf,
            String platform,
            String type,
          })
        >[];
    for (final link in intent.links) {
      String? localIf;
      String? peer;
      String? peerIf;
      if (link.a.toLowerCase() == device.toLowerCase()) {
        localIf = link.aIf;
        peer = link.b;
        peerIf = link.bIf;
      } else if (link.b.toLowerCase() == device.toLowerCase()) {
        localIf = link.bIf;
        peer = link.a;
        peerIf = link.aIf;
      }
      if (localIf == null || peer == null || peerIf == null) continue;
      final peerNode = _nodeByName(peer);
      rows.add((
        peer: peer,
        peerIf: peerIf,
        localIf: localIf,
        platform: (peerNode?.model ?? '').trim().isNotEmpty
            ? peerNode!.model!
            : (peerNode?.type ?? ''),
        type: _typeOf(peer),
      ));
    }
    if (detail) {
      final lines = <String>[];
      for (final r in rows) {
        final ips = [
          for (final a in _addressingFor(r.peer))
            if (_validIp(a) != null) _validIp(a)!,
        ];
        lines.addAll([
          '-------------------------',
          'Device ID: ${r.peer}',
          'Entry address(es): ${ips.isEmpty ? '-' : ips.join(' ')}',
          'Platform: ${r.platform},  Capabilities: '
              '${_cdpCapabilityWord(r.type)}',
          'Interface: ${r.localIf},  Port ID (outgoing port): ${r.peerIf}',
          'Holdtime : 140 sec',
        ]);
      }
      return lines;
    }
    const header =
        'Device ID        Local Intrfce     Holdtme    Capability  '
        'Platform  Port ID';
    return [
      header,
      for (final r in rows)
        '${r.peer.padRight(17)}${r.localIf.padRight(18)}'
            '${'140'.padRight(11)}${_cdpCapability(r.type).padRight(12)}'
            '${r.platform.padRight(10)}${r.peerIf}',
    ];
  }

  List<String> _showMacAddressTable() {
    final lines = [
      '          Mac Address Table',
      '-------------------------------------------',
      'Vlan    Mac Address       Type        Ports',
      '------- ---------------  ------------ -----------',
    ];
    for (final e in _interfaceEntries(_canonicalDevice)) {
      if (!e.linked || e.peer == null) continue;
      // Simulated MAC (the plan carries none): deterministic hash of the
      // peer name, the same seed `arp -a` uses on hosts.
      final mac = _simulatedMac(e.peer!.toLowerCase());
      lines.add(
        '${_peerDisplayVlan(e.peer).toString().padRight(8)}'
        '${mac.padRight(18)}${'DYNAMIC'.padRight(13)}${e.display}',
      );
    }
    return lines;
  }

  /// Root bridge of this switch's layer-2 component, by the same election
  /// `computeStpRoles` documents (lowest device name in the component).
  String? _stpRootName() {
    const l2 = {'switch', 'multilayer switch', 'hub', 'bridge'};
    final device = _canonicalDevice;
    final canonicalOf = {
      for (final n in intent.nodes) n.name.toLowerCase(): n.name,
    };
    final start = device.toLowerCase();
    final visited = <String>{start};
    final queue = <String>[start];
    while (queue.isNotEmpty) {
      final cur = queue.removeAt(0);
      for (final link in intent.wiredLinks) {
        String? other;
        if (link.a.toLowerCase() == cur) {
          other = link.b.toLowerCase();
        } else if (link.b.toLowerCase() == cur) {
          other = link.a.toLowerCase();
        }
        if (other == null || visited.contains(other)) continue;
        if (!l2.contains(_typeOf(canonicalOf[other] ?? other))) continue;
        if (!l2.contains(_typeOf(canonicalOf[cur] ?? cur))) continue;
        visited.add(other);
        queue.add(other);
      }
    }
    final names = [for (final k in visited) canonicalOf[k] ?? k]
      ..sort((a, b) {
        final c = a.toLowerCase().compareTo(b.toLowerCase());
        return c != 0 ? c : a.compareTo(b);
      });
    return names.isEmpty ? null : names.first;
  }

  List<String> _showSpanningTree() {
    final device = _canonicalDevice;
    final roles = computeStpRoles(intent);
    final mine = <({String iface, String role, String status})>[];
    for (final entry in roles.entries) {
      if (entry.key.$1.toLowerCase() != device.toLowerCase()) continue;
      final (role, status) = switch (entry.value) {
        StpPortRole.root => ('Root', 'FWD'),
        StpPortRole.designated => ('Desg', 'FWD'),
        StpPortRole.alternate => ('Altr', 'BLK'),
      };
      mine.add((iface: entry.key.$2, role: role, status: status));
    }
    mine.sort((a, b) => a.iface.compareTo(b.iface));
    final root = _stpRootName();
    final lines = [
      'Spanning tree enabled protocol '
          '${intent.security.spanningTree ? 'rstp' : 'pvst'} '
          '(simulated from plan)',
      if (root != null && root.toLowerCase() == device.toLowerCase())
        'This bridge is the root bridge'
      else
        'Root ID  Priority 32768  Bridge: ${root ?? 'unknown'}',
    ];
    if (mine.isEmpty) {
      lines.add(
        '% No spanning-tree port roles (no switch-to-switch links in '
        'this plan)',
      );
    } else {
      lines.add('Interface  Role  Status');
      for (final m in mine) {
        lines.add('${m.iface.padRight(11)}${m.role.padRight(6)}${m.status}');
      }
    }
    return lines;
  }

  List<String> _showAccessLists() {
    final text = _generatedConfigText();
    if (text == null || text.trim().isEmpty) {
      return const ['(no access-lists)'];
    }
    // ASA configs spell each ACE `access-list ...`; IOS named-ACL configs
    // spell `ip access-list ...` headers followed by indented ACEs. Both
    // are extracted verbatim from the generated text.
    final out = <String>[];
    var inIpBlock = false;
    for (final raw in text.split('\n')) {
      final t = raw.trim();
      if (t.startsWith('access-list')) {
        out.add(t);
        inIpBlock = false;
      } else if (t.startsWith('ip access-list')) {
        out.add(t);
        inIpBlock = true;
      } else if (inIpBlock &&
          (t.startsWith('permit ') ||
              t.startsWith('deny ') ||
              t.startsWith('remark '))) {
        out.add(t);
      } else if (t.isNotEmpty) {
        inIpBlock = false;
      }
    }
    return out.isEmpty ? const ['(no access-lists)'] : out;
  }

  List<String> _showUsers() {
    final sec = intent.security;
    final hasVtySecurity =
        sec.aaa ||
        sec.telnet ||
        sec.ssh ||
        sec.managerIp != null ||
        sec.enableSecret != null ||
        sec.consolePassword;
    if (!hasVtySecurity) return const ['User Mode.'];
    final user = sec.aaaUsername;
    return [
      'Line        User',
      for (var i = 0; i < 2; i++)
        '  $i vty $i${user == null || user.isEmpty ? '' : '     $user'}',
    ];
  }

  // --- hostname ------------------------------------------------------------

  /// `hostname <name>` in global config: renames the plan node and every
  /// reference to it, mirroring the mapping `TopologyEditService.editDevice`
  /// performs (nodes, link ends and DCE hints, addressing rows, canvas
  /// layout key, and the security fields that name a device). The edit
  /// service itself is not reused: it requires a primary-IPv4 rewrite and
  /// would drop a first addressing row passed an empty one, which a pure
  /// rename must never do. A name another node already owns is refused.
  CliReply _hostnameCommand(List<String> original) {
    if (_mode != _CliMode.config) {
      return const CliReply([_invalidInput]);
    }
    if (original.length < 2) return const CliReply([_invalidInput]);
    final newName = original[1].trim();
    if (newName.isEmpty) return const CliReply([_invalidInput]);
    final current = _canonicalDevice;
    final currentLower = current.toLowerCase();
    final newLower = newName.toLowerCase();
    for (final n in intent.nodes) {
      if (n.name.toLowerCase() == newLower &&
          n.name.toLowerCase() != currentLower) {
        return CliReply([
          "% Hostname '$newName' is already used by another device",
        ]);
      }
    }
    if (newLower == currentLower) return const CliReply([]);

    final nodes = [
      for (final n in intent.nodes)
        if (n.name.toLowerCase() == currentLower)
          NetNode(
            name: newName,
            type: n.type,
            model: n.model,
            exactModel: n.exactModel,
            modules: n.modules,
            variantKey: n.variantKey,
            mgmtIp: n.mgmtIp,
            siteId: n.siteId,
            services: n.services,
            serviceRules: n.serviceRules,
          )
        else
          n,
    ];
    final links = [
      for (final l in intent.links)
        NetLink(
          a: l.a.toLowerCase() == currentLower ? newName : l.a,
          aIf: l.aIf,
          b: l.b.toLowerCase() == currentLower ? newName : l.b,
          bIf: l.bIf,
          cable: l.cable,
          exactPorts: l.exactPorts,
          dce: (l.dce ?? '').toLowerCase() == currentLower ? newName : l.dce,
        ),
    ];
    final addressing = [
      for (final a in intent.addressing)
        if (a.node.toLowerCase() == currentLower)
          InterfaceAddr(
            node: newName,
            iface: a.iface,
            ipCidr: a.ipCidr,
            ip6Cidr: a.ip6Cidr,
          )
        else
          a,
    ];
    final layout = {...intent.layout};
    if (layout.containsKey(current)) {
      layout[newName] = layout.remove(current);
    } else {
      for (final key in layout.keys.toList()) {
        if (key.toLowerCase() == currentLower) {
          layout[newName] = layout.remove(key);
          break;
        }
      }
    }
    final secJson = intent.security.toJson();
    for (final field in const [
      'aaaServer',
      'aaaRouter',
      'vpnPeerA',
      'vpnPeerB',
    ]) {
      final v = secJson[field];
      if (v is String && v.toLowerCase() == currentLower) {
        secJson[field] = newName;
      }
    }
    intent = intent.copyWith(
      nodes: nodes,
      links: links,
      addressing: addressing,
      layout: layout,
      security: SecurityIntent.fromJson(secJson),
    );
    _deviceName = newName;
    _hostname = newName;
    return CliReply(const [], updatedIntent: intent);
  }

  // --- ip address ----------------------------------------------------------

  CliReply _ipAddress(List<String> original) {
    if (_mode != _CliMode.configIf || _currentIface == null) {
      return const CliReply([
        '% ip address can only be configured in interface config mode',
      ]);
    }
    if (original.length < 4) return const CliReply([_invalidInput]);
    final ipInt = NetworkTools.ipToInt(original[2]);
    final prefix = _prefixFromMask(original[3]);
    if (ipInt == null || prefix == null) {
      return const CliReply([_invalidInput]);
    }
    final cidr = '${NetworkTools.intToIp(ipInt)}/$prefix';
    final nodeName = _canonicalDevice;
    final iface = _currentIface!;
    final next = [...intent.addressing];
    final index = next.indexWhere(
      (a) =>
          a.node.toLowerCase() == nodeName.toLowerCase() &&
          _canonIface(a.iface) == _canonIface(iface),
    );
    final replacement = InterfaceAddr(
      node: nodeName,
      iface: iface,
      ipCidr: cidr,
      ip6Cidr: index >= 0 ? next[index].ip6Cidr : null,
    );
    if (index >= 0) {
      next[index] = replacement;
    } else {
      next.add(replacement);
    }
    intent = intent.copyWith(addressing: next);
    return CliReply(const [], updatedIntent: intent);
  }

  CliReply _noIpAddress() {
    if (_mode != _CliMode.configIf || _currentIface == null) {
      return const CliReply([
        '% ip address can only be configured in interface config mode',
      ]);
    }
    final nodeName = _canonicalDevice;
    final iface = _currentIface!;
    final next = [
      for (final a in intent.addressing)
        if (!(a.node.toLowerCase() == nodeName.toLowerCase() &&
            _canonIface(a.iface) == _canonIface(iface)))
          a,
    ];
    if (next.length == intent.addressing.length) {
      return const CliReply([]);
    }
    intent = intent.copyWith(addressing: next);
    return CliReply(const [], updatedIntent: intent);
  }

  int? _prefixFromMask(String mask) {
    final value = NetworkTools.ipToInt(mask);
    if (value == null) return null;
    var prefix = 0;
    var seenZero = false;
    for (var i = 31; i >= 0; i--) {
      final bit = (value >> i) & 1;
      if (bit == 1) {
        if (seenZero) return null; // non-contiguous mask
        prefix++;
      } else {
        seenZero = true;
      }
    }
    return prefix;
  }

  // --- ping ----------------------------------------------------------------

  /// This device's own first usable IPv4, or null when unaddressed.
  String? _ownDisplayIp() {
    for (final row in _addressingFor(_canonicalDevice)) {
      final ip = _validIp(row);
      if (ip != null) return ip;
    }
    return null;
  }

  /// True when [arg] names this device itself (by node/host name) or is one
  /// of its own addressed IPs. Checked before the reasoner, whose
  /// same-device verdict is a plan question, not a loopback ping.
  bool _isSelfTarget(String arg) {
    final deviceLower = _canonicalDevice.toLowerCase();
    final node = _nodeByName(arg);
    if (node != null && node.name.toLowerCase() == deviceLower) return true;
    if (arg.trim().toLowerCase() == _hostname.toLowerCase()) return true;
    final ipInt = NetworkTools.ipToInt(arg);
    if (ipInt == null) return false;
    for (final row in _addressingFor(_canonicalDevice)) {
      if (NetworkTools.ipToInt(row.ipCidr.split('/').first.trim()) == ipInt) {
        return true;
      }
    }
    return false;
  }

  /// The node addressing [ipInt], or null. The reasoner walks
  /// device-to-device, so an owned IP literal resolves to its owner here.
  String? _ownerByIpInt(int ipInt) {
    for (final row in intent.addressing) {
      final ip = _validIp(row);
      if (ip != null && NetworkTools.ipToInt(ip) == ipInt) return row.node;
    }
    return null;
  }

  /// Documented choice for an IP literal no node owns: when the address
  /// sits inside a subnet the plan addresses (any valid addressing row's
  /// CIDR), the subnet exists but the host does not - ARP gets no answer,
  /// so the ping is Request timed out with `no device owns <ip>`. When the
  /// subnet is unknown to the plan entirely, the first gateway in the
  /// source subnet (if this device is addressed) answers Destination host
  /// unreachable, exactly like a router with no route; an unaddressed
  /// source can only time out.
  ({bool owned, bool knownSubnet}) _classifyIpLiteral(String arg) {
    final ipInt = NetworkTools.ipToInt(arg)!;
    if (_ownerByIpInt(ipInt) != null) {
      return (owned: true, knownSubnet: true);
    }
    final canonical = NetworkTools.intToIp(ipInt);
    for (final row in intent.addressing) {
      if (_validIp(row) == null) continue;
      if (NetworkTools.contains(row.ipCidr, canonical)) {
        return (owned: false, knownSubnet: true);
      }
    }
    return (owned: false, knownSubnet: false);
  }

  List<String> _pingSelfLines(String displayIp) => [
    'Pinging $displayIp with 32 bytes of data:',
    for (var i = 0; i < 4; i++)
      'Reply from $displayIp: bytes=32 time<1ms TTL=255',
    '',
    'Ping statistics for $displayIp:',
    '    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss),',
    'Approximate round trip times in milli-seconds:',
    '    Minimum = 0ms, Maximum = 0ms, Average = 0ms',
  ];

  List<String> _pingUnownedLines(
    String displayIp, {
    required bool knownSubnet,
  }) {
    final lines = <String>['Pinging $displayIp with 32 bytes of data:'];
    final String replyLine;
    final String failure;
    if (knownSubnet) {
      replyLine = 'Request timed out.';
      failure = 'Failure: Addressing: no device owns $displayIp';
    } else {
      final gateway = _gatewayIpInSourceSubnet();
      replyLine = gateway == null
          ? 'Request timed out.'
          : 'Reply from $gateway: Destination host unreachable.';
      failure = 'Failure: Routing: no device owns $displayIp in a known subnet';
    }
    for (var i = 0; i < 4; i++) {
      lines.add(replyLine);
    }
    lines.addAll([
      '',
      'Ping statistics for $displayIp:',
      '    Packets: Sent = 4, Received = 0, Lost = 4 (100% loss),',
      failure,
    ]);
    return lines;
  }

  CliReply _ping(List<String> original) {
    if (original.length < 2) return const CliReply([_invalidInput]);
    final arg = original[1];
    final device = _canonicalDevice;
    final isIpLiteral = NetworkTools.ipToInt(arg) != null;

    // Loopback: a ping to this device by name or by any of its own IPs
    // always answers locally with TTL=255; never routed via the reasoner.
    if (_isSelfTarget(arg)) {
      final displayIp = isIpLiteral
          ? NetworkTools.intToIp(NetworkTools.ipToInt(arg)!)
          : (_ownDisplayIp() ?? arg);
      return CliReply(_pingSelfLines(displayIp));
    }

    // Resolve an IP literal to its owning device when the plan addresses
    // it, so the reasoner walks device-to-device; a name is handed over
    // as typed and the reasoner's own resolver canonicalises it. An
    // unowned literal is answered here (see [_classifyIpLiteral]).
    var explainTo = arg;
    if (isIpLiteral) {
      final ipInt = NetworkTools.ipToInt(arg)!;
      final owner = _ownerByIpInt(ipInt);
      if (owner == null) {
        final cls = _classifyIpLiteral(arg);
        return CliReply(
          _pingUnownedLines(
            NetworkTools.intToIp(ipInt),
            knownSubnet: cls.knownSubnet,
          ),
        );
      }
      explainTo = owner;
    } else {
      final node = _nodeByName(arg);
      if (node != null) explainTo = node.name;
    }

    final verdict = TopologyReasoner.explain(
      plan: intent,
      from: device,
      to: explainTo,
      target: 'can $device ping $arg',
    );
    final displayIp = _pingDisplayIp(arg, isIpLiteral, verdict);
    final hops = verdict.hopNodes.length - 1 < 0
        ? 0
        : verdict.hopNodes.length - 1;
    final ttl = 255 - hops;
    final lines = <String>['Pinging $displayIp with 32 bytes of data:'];

    if (verdict.reachable == true) {
      for (var i = 0; i < 4; i++) {
        lines.add('Reply from $displayIp: bytes=32 time<1ms TTL=$ttl');
      }
      lines.addAll([
        '',
        'Ping statistics for $displayIp:',
        '    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss),',
        'Approximate round trip times in milli-seconds:',
        '    Minimum = 0ms, Maximum = 0ms, Average = 0ms',
      ]);
      return CliReply(lines);
    }

    final step = _findingStep(verdict);
    final check = step?.check ?? 'Unknown';
    final detail = (step?.detail ?? 'No route to the target.')
        .split('\n')
        .first;

    if (verdict.reachable == null) {
      for (var i = 0; i < 4; i++) {
        lines.add('No reply - $detail');
      }
    } else {
      final String replyLine;
      if (check == 'Link' || check == 'Addressing') {
        replyLine = 'Request timed out.';
      } else {
        final gateway = _gatewayIpInSourceSubnet();
        replyLine = gateway == null
            ? 'Request timed out.'
            : 'Reply from $gateway: Destination host unreachable.';
      }
      for (var i = 0; i < 4; i++) {
        lines.add(replyLine);
      }
    }
    lines.addAll([
      '',
      'Ping statistics for $displayIp:',
      '    Packets: Sent = 4, Received = 0, Lost = 4 (100% loss),',
      'Failure: $check: $detail',
    ]);
    return CliReply(lines);
  }

  // --- traceroute / tracert --------------------------------------------------
  //
  // Hops come from the reasoner verdict's `hopNodes` (the walked cabled
  // path). A hop's printed IP is that node's addressed IP on the interface
  // facing the previous hop (the address the ICMP time-exceeded comes
  // from), falling back to the interface facing the next hop, then to any
  // addressed IP; a node with none (a pure L2 switch) is transparent and
  // prints no line, exactly as a switch does not answer traceroute probes.
  // For a blocked verdict, `hopEdges` marks the first failing edge: hops
  // before its head node print, then a timeout line and the ping-style
  // Failure line. (The reasoner's trace construction marks only the last
  // edge failed, so intermediate routers on a no-route path still print -
  // the structured signal available, documented rather than hidden.)

  String? _traceHopIp(String node, String? prev, String? next) {
    String? facing(String? other) {
      if (other == null) return null;
      for (final link in intent.links) {
        String? myIf;
        if (link.a.toLowerCase() == node.toLowerCase() &&
            link.b.toLowerCase() == other.toLowerCase()) {
          myIf = link.aIf;
        } else if (link.b.toLowerCase() == node.toLowerCase() &&
            link.a.toLowerCase() == other.toLowerCase()) {
          myIf = link.bIf;
        }
        if (myIf == null) continue;
        final ip = _validIp(_addressForIface(node, myIf));
        if (ip != null) return ip;
      }
      return null;
    }

    final first = facing(prev) ?? facing(next);
    if (first != null) return first;
    for (final row in _addressingFor(node)) {
      final ip = _validIp(row);
      if (ip != null) return ip;
    }
    return null;
  }

  String _traceHopLine(int n, String? ip, bool windows) {
    if (ip == null) return '  $n   * * * Request timed out.';
    return windows
        ? '  $n    <1ms    <1ms    <1ms  $ip'
        : '  $n   $ip  0 msec  0 msec  0 msec';
  }

  List<String> _traceHeader(String displayIp, bool windows) => windows
      ? ['Tracing route to $displayIp over a maximum of 30 hops', '']
      : [
          'Type escape sequence to abort.',
          'Tracing route to $displayIp over a maximum of 30 hops:',
        ];

  CliReply _traceroute(List<String> original, {required bool windows}) {
    if (original.length < 2) return const CliReply([_invalidInput]);
    final arg = original[1];
    final device = _canonicalDevice;
    final isIpLiteral = NetworkTools.ipToInt(arg) != null;

    if (_isSelfTarget(arg)) {
      final displayIp = isIpLiteral
          ? NetworkTools.intToIp(NetworkTools.ipToInt(arg)!)
          : (_ownDisplayIp() ?? arg);
      return CliReply([
        ..._traceHeader(displayIp, windows),
        _traceHopLine(1, displayIp, windows),
        'Trace complete.',
      ]);
    }

    var explainTo = arg;
    if (isIpLiteral) {
      final ipInt = NetworkTools.ipToInt(arg)!;
      final owner = _ownerByIpInt(ipInt);
      if (owner == null) {
        final displayIp = NetworkTools.intToIp(ipInt);
        final cls = _classifyIpLiteral(arg);
        final lines = _traceHeader(displayIp, windows);
        if (cls.knownSubnet) {
          lines.add(_traceHopLine(1, null, windows));
          lines.add('Failure: Addressing: no device owns $displayIp');
        } else {
          final gateway = _gatewayIpInSourceSubnet();
          if (gateway != null) {
            lines.add(_traceHopLine(1, gateway, windows));
            lines.add(_traceHopLine(2, null, windows));
          } else {
            lines.add(_traceHopLine(1, null, windows));
          }
          lines.add(
            'Failure: Routing: no device owns $displayIp in a known subnet',
          );
        }
        return CliReply(lines);
      }
      explainTo = owner;
    } else {
      final node = _nodeByName(arg);
      if (node != null) explainTo = node.name;
    }

    final verdict = TopologyReasoner.explain(
      plan: intent,
      from: device,
      to: explainTo,
      target: 'can $device ping $arg',
    );
    final displayIp = _pingDisplayIp(arg, isIpLiteral, verdict);
    final lines = _traceHeader(displayIp, windows);
    final nodes = verdict.hopNodes;

    if (verdict.reachable == true) {
      var n = 0;
      for (var i = 1; i < nodes.length; i++) {
        final isLast = i == nodes.length - 1;
        final ip = isLast
            ? displayIp
            : _traceHopIp(
                nodes[i],
                i > 0 ? nodes[i - 1] : null,
                i + 1 < nodes.length ? nodes[i + 1] : null,
              );
        if (ip == null) continue;
        n++;
        lines.add(_traceHopLine(n, ip, windows));
      }
      if (n == 0) lines.add(_traceHopLine(1, displayIp, windows));
      lines.add('Trace complete.');
      return CliReply(lines);
    }

    final step = _findingStep(verdict);
    final check = step?.check ?? 'Unknown';
    final detail = (step?.detail ?? 'No route to the target.')
        .split('\n')
        .first;
    if (nodes.length < 2) {
      lines.add(_traceHopLine(1, null, windows));
    } else {
      var blockedIdx = nodes.length;
      for (var i = 0; i < verdict.hopEdges.length; i++) {
        if (!verdict.hopEdges[i].ok) {
          blockedIdx = i + 1;
          break;
        }
      }
      var n = 0;
      for (var i = 1; i < blockedIdx && i < nodes.length; i++) {
        final ip = _traceHopIp(
          nodes[i],
          i > 0 ? nodes[i - 1] : null,
          i + 1 < nodes.length ? nodes[i + 1] : null,
        );
        if (ip == null) continue;
        n++;
        lines.add(_traceHopLine(n, ip, windows));
      }
      lines.add(_traceHopLine(n + 1, null, windows));
    }
    lines.add('Failure: $check: $detail');
    return CliReply(lines);
  }

  /// The blocking step, else the cannot-tell step, else the last step.
  ReasonStep? _findingStep(ReachabilityVerdict verdict) {
    for (final s in verdict.ladder.reversed) {
      if (s.blocked) return s;
    }
    for (final s in verdict.ladder.reversed) {
      if (s.cannotTell) return s;
    }
    return verdict.ladder.isEmpty ? null : verdict.ladder.last;
  }

  String _pingDisplayIp(
    String arg,
    bool isIpLiteral,
    ReachabilityVerdict verdict,
  ) {
    if (isIpLiteral) {
      return NetworkTools.intToIp(NetworkTools.ipToInt(arg)!);
    }
    final targetNode = _nodeByName(verdict.to) ?? _nodeByName(arg);
    if (targetNode == null) return arg;
    final target = targetNode.name;
    // Prefer the target's address on the interface facing the previous
    // hop of the walked path (a router's LAN address, not its transit).
    if (verdict.hopNodes.length >= 2 &&
        verdict.hopNodes.last.toLowerCase() == target.toLowerCase()) {
      final prev = verdict.hopNodes[verdict.hopNodes.length - 2];
      for (final link in intent.links) {
        String? targetIface;
        if (link.a.toLowerCase() == target.toLowerCase() &&
            link.b.toLowerCase() == prev.toLowerCase()) {
          targetIface = link.aIf;
        } else if (link.b.toLowerCase() == target.toLowerCase() &&
            link.a.toLowerCase() == prev.toLowerCase()) {
          targetIface = link.bIf;
        }
        if (targetIface == null) continue;
        final ip = _validIp(_addressForIface(target, targetIface));
        if (ip != null) return ip;
      }
    }
    for (final row in _addressingFor(target)) {
      final ip = _validIp(row);
      if (ip != null) return ip;
    }
    return arg;
  }

  /// First addressed router/firewall interface (in addressing order) that
  /// sits in one of this device's own subnets: the PT "Reply from" source
  /// for a destination-host-unreachable.
  String? _gatewayIpInSourceSubnet() {
    final device = _canonicalDevice;
    final mine = [
      for (final r in _addressingFor(device))
        if (_validIp(r) != null) r,
    ];
    if (mine.isEmpty) return null;
    for (final row in intent.addressing) {
      final ip = _validIp(row);
      if (ip == null) continue;
      if (!_routingTypes.contains(_typeOf(row.node))) continue;
      for (final src in mine) {
        if (NetworkTools.sameSubnet(src.ipCidr, row.ipCidr)) return ip;
      }
    }
    return null;
  }

  // --- host ipconfig -------------------------------------------------------

  Map<String, String> _endpointCfg() {
    try {
      return PacketTracerAdapter.endpointIpConfig(intent, _canonicalDevice);
    } catch (_) {
      return const {'ip': '0.0.0.0', 'mask': '0.0.0.0', 'gw': '0.0.0.0'};
    }
  }

  NetNode? _dhcpServerNode() {
    for (final n in intent.nodes) {
      if (n.type.trim().toLowerCase() == 'server' &&
          n.services.any((s) => s.trim().toLowerCase() == 'dhcp')) {
        return n;
      }
    }
    return null;
  }

  String? _dhcpServerIp() {
    final server = _dhcpServerNode();
    if (server == null) return null;
    for (final row in _addressingFor(server.name)) {
      final ip = _validIp(row);
      if (ip != null) return ip;
    }
    return null;
  }

  /// Effective host IPv4 view after session state: released -> all zeros
  /// with DHCP Enabled Yes; leased -> the renew assignment; otherwise the
  /// plan's endpoint config (static address, or 0.0.0.0 for a DHCP host
  /// that has not renewed in this session).
  ({String ip, String mask, String gw, String? dns, bool dhcp}) _hostView() {
    final cfg = _endpointCfg();
    final plannedIp = cfg['ip'] ?? '0.0.0.0';
    final dhcpServerExists = _dhcpServerNode() != null;
    if (_hostReleased) {
      return (
        ip: '0.0.0.0',
        mask: '0.0.0.0',
        gw: '0.0.0.0',
        dns: null,
        dhcp: true,
      );
    }
    if (_hostLeaseIp != null) {
      return (
        ip: _hostLeaseIp!,
        mask: _hostLeaseMask ?? '0.0.0.0',
        gw: _hostLeaseGw ?? '0.0.0.0',
        dns: _hostLeaseDns,
        dhcp: true,
      );
    }
    final dhcp =
        cfg['dhcp'] == 'true' || (plannedIp == '0.0.0.0' && dhcpServerExists);
    final dns = cfg['dns'];
    return (
      ip: plannedIp,
      mask: cfg['mask'] ?? '0.0.0.0',
      gw: cfg['gw'] ?? '0.0.0.0',
      dns: (dns != null && dns.isNotEmpty && dns != '0.0.0.0') ? dns : null,
      dhcp: dhcp,
    );
  }

  /// `ipconfig /release`: uniform simulated behaviour for every host -
  /// the address drops to 0.0.0.0 and DHCP Enabled reads Yes until renew,
  /// even for a statically planned host (documented simplification; PT
  /// only meaningfully releases DHCP hosts).
  List<String> _ipconfigRelease() {
    _hostReleased = true;
    _hostLeaseIp = null;
    _hostLeaseMask = null;
    _hostLeaseGw = null;
    _hostLeaseDns = null;
    return const [];
  }

  /// `ipconfig /renew`: a statically planned host gets its planned address
  /// back. A DHCP host (no planned address) gets a deterministic lease
  /// from the first pool `serverServices` derives for the plan's DHCP
  /// server: pool startIp plus a name-hash offset bounded by maxUsers and
  /// clamped inside the pool subnet - stable for a given plan and device
  /// name, and exactly the pool the adapter would configure on the server.
  /// With no DHCP server/pool in the plan the renew fails with the
  /// unavailable line and the host stays released.
  List<String> _ipconfigRenew() {
    final cfg = _endpointCfg();
    final plannedIp = cfg['ip'] ?? '0.0.0.0';
    final isDhcpHost =
        cfg['dhcp'] == 'true' ||
        (plannedIp == '0.0.0.0' && _dhcpServerNode() != null);
    if (!isDhcpHost) {
      _hostReleased = false;
      _hostLeaseIp = null;
      return const [];
    }
    final server = _dhcpServerNode();
    Map<String, dynamic>? pool;
    if (server != null) {
      try {
        final pools = PacketTracerAdapter.serverServices(
          intent,
          server.name,
        )['dhcp']?['pools'];
        if (pools is List && pools.isNotEmpty && pools.first is Map) {
          pool = Map<String, dynamic>.from(pools.first as Map);
        }
      } catch (_) {
        pool = null;
      }
    }
    final startIp = pool?['startIp']?.toString();
    final startInt = startIp == null ? null : NetworkTools.ipToInt(startIp);
    if (pool == null || startInt == null) {
      return const [
        'DHCP server unavailable - no DHCP server or pool in this plan. '
            'Request timed out.',
      ];
    }
    final mask = pool['mask']?.toString() ?? cfg['mask'] ?? '255.255.255.0';
    final gateway = pool['gateway']?.toString() ?? cfg['gw'] ?? '0.0.0.0';
    final dnsText = pool['dnsServer']?.toString();
    var maxUsers = int.tryParse(pool['maxUsers']?.toString() ?? '') ?? 100;
    if (maxUsers < 1) maxUsers = 1;
    if (maxUsers > 1000) maxUsers = 1000;
    var hash = 0x811c9dc5;
    for (final c in _canonicalDevice.toLowerCase().codeUnits) {
      hash ^= c;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    var leaseInt = startInt + (hash % maxUsers);
    final prefix = _prefixFromMask(mask);
    if (prefix != null && gateway != '0.0.0.0') {
      final info = NetworkTools.subnet('$gateway/$prefix');
      final lastInt = info == null ? null : NetworkTools.ipToInt(info.lastHost);
      if (info != null && lastInt != null && leaseInt > lastInt) {
        leaseInt = lastInt;
      }
    }
    _hostLeaseIp = NetworkTools.intToIp(leaseInt);
    _hostLeaseMask = mask;
    _hostLeaseGw = gateway;
    _hostLeaseDns = (dnsText != null && dnsText != '0.0.0.0') ? dnsText : null;
    _hostReleased = false;
    return const [];
  }

  List<String> _ipconfigLines({bool all = false}) {
    final view = _hostView();
    if (!all) {
      final lines = [
        'DHCP Enabled. . . . . . . . . . . : ${view.dhcp ? 'Yes' : 'No'}',
        'IP Address. . . . . . . . . . . . : ${view.ip}',
        'Subnet Mask . . . . . . . . . . . : ${view.mask}',
        'Default Gateway . . . . . . . . . : ${view.gw}',
      ];
      if (view.dns != null) {
        lines.add('DNS Server . . . . . . . . . . . . : ${view.dns}');
      }
      return lines;
    }
    final mac = _simulatedMac(
      _canonicalDevice.toLowerCase(),
    ).replaceAll(':', '-');
    final lines = <String>[
      'Host Name . . . . . . . . . . . . : $_hostname',
      'Node Type . . . . . . . . . . . . : Hybrid',
      'IP Routing Enabled. . . . . . . . : No',
      'WINS Proxy Enabled. . . . . . . . : No',
      '',
      'Ethernet adapter Ethernet0:',
      '   Physical Address. . . . . . . . : $mac',
      '   DHCP Enabled. . . . . . . . . . . : ${view.dhcp ? 'Yes' : 'No'}',
      '   IP Address. . . . . . . . . . . . : ${view.ip}',
      '   Subnet Mask . . . . . . . . . . . : ${view.mask}',
      '   Default Gateway . . . . . . . . . : ${view.gw}',
    ];
    if (view.dns != null) {
      lines.add('   DNS Server . . . . . . . . . . . . : ${view.dns}');
    }
    final dhcpIp = _dhcpServerIp();
    if (view.dhcp && !_hostReleased && dhcpIp != null) {
      lines.add('   DHCP Server . . . . . . . . . . . : $dhcpIp');
    }
    return lines;
  }

  /// `arp -a` on a host: same-subnet addressed neighbours (excluding self)
  /// with the same simulated peer-name MACs the switch MAC table prints.
  List<String> _hostArpLines() {
    final view = _hostView();
    final ipInt = NetworkTools.ipToInt(view.ip);
    if (_hostReleased || ipInt == null || view.ip == '0.0.0.0') {
      return const [
        'No ARP entries - this host has no IPv4 address (see ipconfig).',
      ];
    }
    final prefix = _prefixFromMask(view.mask) ?? 24;
    final srcCidr = '${view.ip}/$prefix';
    final lines = [
      'Interface: ${view.ip} --- 0x2',
      '  Internet Address      Physical Address      Type',
    ];
    final seen = <String>{};
    for (final row in intent.addressing) {
      final ip = _validIp(row);
      if (ip == null) continue;
      if (row.node.toLowerCase() == _canonicalDevice.toLowerCase()) continue;
      if (!NetworkTools.sameSubnet(srcCidr, row.ipCidr)) continue;
      if (!seen.add(ip)) continue;
      final mac = _simulatedMac(row.node.toLowerCase()).replaceAll(':', '-');
      lines.add('  ${ip.padRight(22)}${mac.padRight(22)}dynamic');
    }
    return lines;
  }

  // --- help ----------------------------------------------------------------

  /// Generated from [_cliPatterns] through [_cmdLabels] so the list can
  /// never drift from what the matcher accepts: one section per mode, with
  /// mode-less commands (the shows, ping, ...) listed under User and
  /// Privileged EXEC, where IOS offers them.
  List<String> _cliHelpLines() {
    final patterns = _cliPatterns();
    List<String> section(Set<_CliMode> modes) {
      final seen = <String>{};
      final out = <String>[];
      for (final p in patterns) {
        final offered = p.modes ?? {_CliMode.user, _CliMode.privileged};
        if (offered.intersection(modes).isNotEmpty && seen.add(p.id)) {
          out.add('  ${_cmdLabels[p.id] ?? p.id}');
        }
      }
      return out;
    }

    return [
      'Available commands:',
      'User EXEC:',
      ...section({_CliMode.user}),
      'Privileged EXEC:',
      ...section({_CliMode.privileged}),
      'Global configuration:',
      ...section({_CliMode.config}),
      'Interface configuration:',
      ...section({_CliMode.configIf}),
      'Abbreviations: any unambiguous prefix works (en, sh ip int br, conf t).',
    ];
  }

  List<String> _guiHelpLines() => [
    'Available commands:',
    '  show version',
    '  show running-config',
    '  ping <ip-or-hostname>',
    '  exit',
    '  help',
    _guiNoteLine,
  ];

  List<String> _hostHelpLines() => const [
    'Available commands:',
    '  ipconfig',
    '  ipconfig /all',
    '  ipconfig /release',
    '  ipconfig /renew',
    '  ping <ip-or-hostname>',
    '  tracert <ip-or-hostname>',
    '  arp -a',
    '  cls',
    '  exit',
    '  help',
  ];

  // --- lookups -------------------------------------------------------------

  String get _canonicalDevice {
    final full = _deviceName.trim().toLowerCase();
    for (final n in intent.nodes) {
      if (n.name.toLowerCase() == full) return n.name;
    }
    final short = _hostname.toLowerCase();
    for (final n in intent.nodes) {
      if (n.name.toLowerCase() == short) return n.name;
    }
    return _hostname;
  }

  NetNode? get _deviceNode => _nodeByName(_canonicalDevice);

  NetNode? _nodeByName(String name) {
    if (name.trim().isEmpty) return null;
    for (final n in intent.nodes) {
      if (n.name.toLowerCase() == name.toLowerCase()) return n;
    }
    return null;
  }

  String _typeOf(String nodeName) =>
      _nodeByName(nodeName)?.type.trim().toLowerCase() ?? '';

  List<InterfaceAddr> _addressingFor(String nodeName) => [
    for (final a in intent.addressing)
      if (a.node.toLowerCase() == nodeName.toLowerCase()) a,
  ];

  InterfaceAddr? _addressForIface(String nodeName, String iface) {
    final wanted = _canonIface(iface);
    for (final a in _addressingFor(nodeName)) {
      if (_canonIface(a.iface) == wanted) return a;
    }
    return null;
  }

  /// The usable IPv4 of a row, or null for `0.0.0.0`/unparsable/empty rows
  /// (the placeholder the adapters leave for an unconfigured interface).
  String? _validIp(InterfaceAddr? row) {
    if (row == null) return null;
    final ip = row.ipCidr.split('/').first.trim();
    if (ip.isEmpty || ip == '0.0.0.0') return null;
    if (NetworkTools.parseCidr(row.ipCidr) == null) return null;
    return ip;
  }

  /// Local replication of topology_canvas' `ptCanonIface` (same prefix
  /// table and punctuation stripping) to keep the widget layer out of
  /// this service: `GigabitEthernet0/1`, `Gi0/1` and `gi0/1` compare
  /// equal.
  static String _canonIface(String raw) {
    var s = raw.trim().toLowerCase().replaceAll(' ', '');
    const prefixes = {
      'tengigabitethernet': 'te',
      'gigabitethernet': 'gi',
      'fastethernet': 'fa',
      'ethernet': 'eth',
      'serial': 'se',
      'loopback': 'lo',
      'port-channel': 'po',
    };
    for (final e in prefixes.entries) {
      if (s.startsWith(e.key)) {
        s = e.value + s.substring(e.key.length);
        break;
      }
    }
    return s.replaceAll(RegExp(r'[^a-z0-9]'), '');
  }
}
