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

import 'dart:ui' show Offset;
import 'network_studio.dart' show RadioPlan;
import 'ios_supplement.dart';
import 'dart:math' as math;

import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'adapters/packet_tracer_adapter.dart';
import 'device_cli_pt_help.dart';
import 'dhcp_pool_plan.dart';
import 'cli_dhcp_pool.dart';
import 'network_tools.dart';
import 'lab_static_routes.dart';
import 'ipv6_lab.dart';
import 'ipv6_tools.dart';
import 'packet_tracer/catalog.dart';
import 'packet_tracer/hardware_check.dart';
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

/// How the line being typed stands with the commands of the current mode.
enum CliTyping {
  /// Nothing typed yet.
  empty,

  /// A valid start of one or more commands that is not finished yet, such
  /// as `show ip`: not wrong, and pressing Enter would be too early.
  partial,

  /// A complete command of this mode with the arguments it needs.
  valid,

  /// No command of this mode starts like this.
  invalid,
}

/// One command offered in place of a wrong line.
class CliSuggestion {
  const CliSuggestion(this.command, this.description);

  /// Written out in full with its arguments: `show ip route`.
  final String command;
  final String description;
}

/// What the terminal can say about the line being typed. Everything comes
/// from the same table [DeviceCliSession.handle] answers from, so a line
/// that shows as [CliTyping.valid] is one the device accepts.
class CliAssist {
  const CliAssist({
    required this.state,
    this.command,
    this.description,
    this.nextWords = const [],
    this.suggestions = const [],
    this.problem,
  });

  const CliAssist.empty() : this(state: CliTyping.empty);

  final CliTyping state;

  /// The command the line is, or (when only one command can still come of
  /// it) will be, written out with its arguments: `ping <ip-or-hostname>`.
  final String? command;

  /// One line on what [command] does.
  final String? description;

  /// The words that can be added next, for a [CliTyping.partial] line.
  final List<String> nextWords;

  /// The closest commands of this mode to an [CliTyping.invalid] line, best
  /// first, and for a bad argument the same command with it corrected.
  final List<CliSuggestion> suggestions;

  /// Why an [CliTyping.invalid] line is wrong.
  final String? problem;
}

enum _CliMode {
  user,
  privileged,
  config,
  configIf,
  configVlan,
  configRouter,
  configLine,
  configDhcp,
  configAcl,
}

/// What a command's arguments are checked against while typing.
enum _ArgKind {
  /// Anything, such as a hostname to ping.
  any,

  /// An IPv4 address, or a hostname.
  address,

  /// An IPv4 address and then its mask.
  addressAndMask,

  /// The name of one of this device's interfaces.
  interface,
}

/// One command pattern for the IOS abbreviation matcher: [words] is the
/// canonical (full) spelling, [extra] allows trailing argument tokens past
/// [words] (ping target, interface name, hostname, a route filter, ...),
/// and [modes] restricts where the command is offered (null = every mode).
/// Several patterns may share an [id]: they are aliases of one command, so
/// they never count as ambiguity against each other.
///
/// [args], [argKind] and [argChoices] describe the arguments a complete
/// line needs. Only [DeviceCliSession.assess] reads them, to say whether a
/// line being typed is finished; [DeviceCliSession.handle] keeps checking
/// its arguments itself.
class _CmdPattern {
  final String id;
  final List<String> words;
  final bool extra;
  final Set<_CliMode>? modes;

  /// How many argument tokens have to follow [words] (a ping needs its
  /// target). Needs [extra].
  final int args;
  final _ArgKind argKind;

  /// The only arguments accepted, when they are a fixed set (`/all`).
  final Set<String>? argChoices;

  const _CmdPattern(
    this.id,
    this.words, {
    this.extra = false,
    this.modes,
    this.args = 0,
    this.argKind = _ArgKind.any,
    this.argChoices,
  });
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
  final bool sharedDraft;
  Map<String, Offset> drawing = const {};
  bool arabicReports = false;
  DeviceCliSession({
    required this.intent,
    required String deviceName,
    this.sharedDraft = false,
  }) : _deviceName = deviceName,
       _hostname = _sanitizeHostname(deviceName) {
    _initialIntent = intent;
    _initialDeviceName = deviceName;
    final rules = intent.nodes
        .where((n) => n.name == deviceName)
        .firstOrNull
        ?.serviceRules;
    final domain = rules?['iosDomain'];
    if (domain is String &&
        RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}$').hasMatch(domain)) {
      _sessionConfig.add('ip domain-name $domain');
    }
    final helpers = rules?['iosHelpers'];
    if (helpers is Map) {
      for (final e in helpers.entries) {
        if (e.value is List) {
          _ifaceSessionLines[_canonIface(e.key.toString())] = [
            for (final ip in (e.value as List).whereType<String>())
              if (NetworkTools.ipToInt(ip) != null) 'ip helper-address $ip',
          ];
        }
      }
    }
    for (final e in IosSupplement.read(rules?['iosExtra']).entries) {
      if (IosSupplement.isBlock(e.key)) continue;
      if (e.key.isNotEmpty) {
        final key = _canonIface(e.key);
        _ifaceDisplayByCanon[key] = e.key;
        _ifaceSessionLines
            .putIfAbsent(key, () => [])
            .addAll(e.value.map((l) => l.toLowerCase()));
      } else {
        _sessionConfig.addAll(e.value);
      }
    }
    // Capture the initial router startup output before the first edit.
    _initialStartup.length;
  }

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
  String? _currentPoolName;

  // True after `interface range ...`: the plan cannot address a range, so
  // `ip address` is refused instead of writing a fake interface name.
  bool _currentIfaceIsRange = false;
  List<String> _interfaceRange = const [];

  // The `ip access-list ...` header of the block being edited. Rule lines
  // are deduplicated inside this block only, so another ACL keeps its own
  // copy of the same rule.
  String? _currentAclHeader;

  // Commands this session applied, stored verbatim for `show running-config`
  // and cleared by their `no` form. Commands with a typed plan field (VLANs,
  // static routes, routing processes, ACLs, interface settings) also update
  // the plan through CliReply.updatedIntent; the rest (passwords, lines, DHCP
  // pool lines) stay session-only because the plan has no field for them.
  final List<String> _sessionConfig = [];
  // Active router process from `router ospf|eigrp|rip|bgp <id>` in
  // config-router mode, so its `network` statements land on the device's
  // typed routing instance.
  String? _lineScope;
  String? _routerProtocol;
  int? _routerProcessId;
  // Lower-cased config-if lines per canonical interface, so shows and
  // parsers keep the interface they were typed under even though the
  // interface header itself is not written to [_sessionConfig].
  final Map<String, List<String>> _ifaceSessionLines = {};
  final Map<String, String> _ifaceDisplayByCanon = {};
  // True after `copy run start` / `write memory`: `show startup-config`
  // has something to print. A fresh switch has no startup-config in PT, so
  // its show answers `startup-config is not present` until copied.
  late final _initialStartup = _isSwitchLike
      ? const ['startup-config is not present']
      : _compactStartupConfig();
  NetworkIntent? _bootIntent;
  String? _bootHostname;
  String? _bootDeviceName;
  late final String _initialDeviceName;
  final _bootConfig = <String>[];
  final _bootInterfaces = <String, List<String>>{};
  final _bootInterfaceLabels = <String, String>{};
  List<String>? _bootText;
  late final NetworkIntent _initialIntent;

  void _saveStartup() {
    _bootIntent = intent;
    _bootHostname = _hostname;
    _bootDeviceName = _deviceName;
    _bootText = List.of(
      _isSwitchLike ? _showRunningConfig() : _compactStartupConfig(),
    );
    _bootConfig
      ..clear()
      ..addAll(_sessionConfig);
    _bootInterfaces
      ..clear()
      ..addAll(
        _ifaceSessionLines.map((key, lines) => MapEntry(key, List.of(lines))),
      );
    _bootInterfaceLabels
      ..clear()
      ..addAll(_ifaceDisplayByCanon);
  }

  // Typed lines of this session, oldest first, capped at 20, so
  // `show history` can echo them (the line being asked is recorded before
  // it is dispatched, exactly as Packet Tracer lists it last).
  final List<String> _history = [];

  // Host DHCP session state (hosts only): /release zeroes the address,
  // /renew restores the planned static address or assigns a deterministic
  // lease from the plan's DHCP pool (see [_ipconfigLines]).
  bool _hostReleased = false;

  static const _invalidInput = "% Invalid input detected at '^' marker.";
  static const _ambiguous = '% Ambiguous command.';
  static const _incomplete = '% Incomplete command.';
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

  /// Packet Tracer configuration commands this simulator accepts and stores
  /// in the session running config without modelling them yet. Each entry is
  /// the command's first keyword per mode; the rest of the line is free text.
  /// The lists come from the PT 9.0.0 command reference measured by
  /// test/cli_coverage_gate_test.dart.
  static const _storedKeywords = <_CliMode, List<String>>{
    _CliMode.config: [
      'aaa',
      'bba-group',
      'boot',
      'cdp',
      'class-map',
      'clock',
      'config-register',
      'crypto',
      'default',
      'do',
      'flow',
      'ipv6',
      'key',
      'license',
      'lldp',
      'logging',
      'login',
      'mac-address-table',
      'ntp',
      'parameter-map',
      'parser',
      'policy-map',
      'port-channel',
      'priority-list',
      'privilege',
      'queue-list',
      'secure',
      'security',
      'snmp-server',
      'spanning-tree',
      'tacacs-server',
      'vpdn',
      'vpdn-group',
      'zone',
      'zone-pair',
    ],
    _CliMode.configIf: [
      'arp',
      'authentication',
      'bandwidth',
      'cdp',
      'clock',
      'crypto',
      'custom-queue-list',
      'delay',
      'dot1x',
      'duplex',
      'encapsulation',
      'fair-queue',
      'frame-relay',
      'hold-queue',
      'ipv6',
      'keepalive',
      'mac-address',
      'mdix',
      'mls',
      'mtu',
      'power',
      'ppp',
      'pppoe',
      'pppoe-client',
      'priority-group',
      'service-policy',
      'spanning-tree',
      'speed',
      'storm-control',
      'tx-ring-limit',
      'zone-member',
    ],
    _CliMode.configLine: [
      'access-class',
      'accounting',
      'databits',
      'default',
      'flowcontrol',
      'history',
      'ipv6',
      'logging',
      'motd-banner',
      'no',
      'parity',
      'privilege',
      'session-limit',
      'speed',
      'stopbits',
      'transport',
    ],
    _CliMode.configRouter: [
      'area',
      'auto-cost',
      'auto-summary',
      'bgp',
      'default-information',
      'distance',
      'eigrp',
      'log-adjacency-changes',
      'metric',
      'neighbor',
      'no',
      'redistribute',
      'shutdown',
      'synchronization',
      'timers',
      'variance',
      'version',
    ],
    _CliMode.configDhcp: ['no'],
    _CliMode.configAcl: ['default'],
    _CliMode.configVlan: ['no', 'remote-span'],
    _CliMode.privileged: [
      'auto',
      'clock',
      'debug',
      'delete',
      'dir',
      'guest-os',
      'iox',
      'mkdir',
      'more',
      'no',
      'rmdir',
      'send',
      'setup',
      'undebug',
      'vlan',
    ],
  };

  /// Words that would otherwise be a bare prefix of an existing command
  /// (`ip` inside `ip address`) get a two-word pattern, so typing the short
  /// word stays an incomplete command instead of becoming `ipv6`.
  static const _storedPatternWords = <String, List<List<String>>>{
    'ipv6': [
      ['ipv6', 'address'],
      ['ipv6', 'enable'],
      ['ipv6', 'unicast-routing'],
      ['ipv6', 'route'],
      ['ipv6', 'ospf'],
      ['ipv6', 'nd'],
    ],
  };

  static List<List<String>> _storedWordsFor(String word) =>
      _storedPatternWords[word] ??
      [
        [word],
      ];

  /// IOS-style prompt for the current mode. Hosts (PC/laptop/server/…)
  /// never leave user mode, so theirs is always `<hostname>>`.
  String get prompt {
    if (isHost) return '$_hostname>';
    return switch (_mode) {
      _CliMode.user => '$_hostname>',
      _CliMode.privileged => '$_hostname#',
      _CliMode.config => '$_hostname(config)#',
      _CliMode.configIf => '$_hostname(config-if)#',
      _CliMode.configVlan => '$_hostname(config-vlan)#',
      _CliMode.configRouter => '$_hostname(config-router)#',
      _CliMode.configLine => '$_hostname(config-line)#',
      _CliMode.configDhcp => '$_hostname(dhcp-config)#',
      _CliMode.configAcl => '$_hostname(config-acl)#',
    };
  }

  /// Beginner guidance derived from this console's live mode. Only commands
  /// accepted by this exact simulator context can be offered as drafts.
  List<({String command, String why})> get beginnerCommands {
    final choices = isHost
        ? const [
            (
              command: 'ipconfig /all',
              why: 'Inspect this host’s addressing and DNS.',
            ),
          ]
        : switch (_mode) {
            _CliMode.user => const [
              (
                command: 'show version',
                why: 'Inspect simulated device information.',
              ),
              (
                command: 'enable',
                why: 'Enter privileged mode to see more diagnostic commands.',
              ),
            ],
            _CliMode.privileged => const [
              (
                command: 'show ip interface brief',
                why: 'Check interfaces and their IP addresses.',
              ),
              (
                command: 'show vlan brief',
                why: 'Check switch VLAN membership.',
              ),
              (
                command: 'show running-config',
                why: 'Review the modeled configuration.',
              ),
              (
                command: 'configure terminal',
                why:
                    'Enter configuration mode. This does not configure an interface yet.',
              ),
            ],
            _CliMode.config => const [
              (
                command: 'end',
                why: 'Return to privileged mode to verify a configuration.',
              ),
            ],
            _ => const [
              (
                command: 'exit',
                why: 'Go back to the parent configuration mode.',
              ),
              (
                command: 'end',
                why:
                    'Return to privileged mode before running verification commands.',
              ),
            ],
          };
    return [
      for (final choice in choices)
        if (assess(choice.command).state == CliTyping.valid) choice,
    ];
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
    if (!RegExp(
      r'\b(password|passwd|secret|private-key|token|community|key|psk|passphrase|username)\b',
      caseSensitive: false,
    ).hasMatch(trimmed)) {
      _recordHistory(trimmed);
    }
    final original = trimmed.split(RegExp(r'\s+'));
    final lower = [for (final t in original) t.toLowerCase()];
    final first = lower.first;

    // `cls`/`clr` clear the console. [CliReply] has no clear flag, so the
    // service answers no lines and the UI special-cases the typed word
    // (wired by the UI owner) before calling [handle] at all.
    if (first == 'cls' || first == 'clr') return const CliReply([]);

    final query = lower.join(' ');
    if (query == 'show wireless clients' ||
        query == 'do show wireless clients' ||
        (isHost && query == 'netsh wlan show interfaces')) {
      final positions = {
        ...drawing,
        for (final e in intent.layout.entries)
          if (e.value != null) e.key: e.value!,
      };
      return CliReply(
        RadioPlan.report(
          intent,
          positions,
          arabic: arabicReports,
          clientName: isHost ? _canonicalDevice : null,
        ),
      );
    }
    if (isHost) return _handleHost(lower, original);
    if (_isGuiOnly) return _handleGuiOnly(lower, original);
    final useDo =
        first == 'do' && _mode != _CliMode.user && _mode != _CliMode.privileged;
    if (useDo || trimmed.contains('|') && 'show'.startsWith(first)) {
      return _execQuery(useDo ? original.skip(1).join(' ') : trimmed, useDo);
    }
    if (_mode == _CliMode.config &&
        RegExp(r'^no ip domain[- ]name(?: \S+)?$').hasMatch(lower.join(' '))) {
      final n = _deviceNode;
      if (n == null) return const CliReply([_invalidInput]);
      final rules = {...n.serviceRules}..remove('iosDomain');
      _sessionConfig.removeWhere(
        (s) => s.toLowerCase().startsWith('ip domain-name '),
      );
      return _replaceRules(n, rules);
    }
    if (_mode == _CliMode.configIf &&
        lower.length >= 3 &&
        lower.take(3).join(' ') == 'no ip helper-address') {
      final n = _deviceNode;
      if (n == null ||
          _currentIface == null ||
          lower.length > 4 ||
          lower.length == 4 && NetworkTools.ipToInt(lower.last) == null) {
        return const CliReply([_invalidInput]);
      }
      final rules = {...n.serviceRules};
      final old = rules['iosHelpers'];
      final helpers = <String, dynamic>{
        if (old is Map) ...Map<String, dynamic>.from(old),
      };
      final ports = _currentIfaceIsRange ? _interfaceRange : [_currentIface!];
      for (final port in ports) {
        final key = ptPortName(port);
        final prior = helpers[key];
        final keep = [
          if (prior is List)
            for (final address in prior.whereType<String>())
              if (lower.length == 4 && address != lower.last) address,
        ];
        if (keep.isEmpty) {
          helpers.remove(key);
        } else {
          helpers[key] = keep;
        }
        _ifaceSessionLines[_canonIface(port)]?.removeWhere(
          (line) =>
              line.startsWith('ip helper-address ') &&
              (lower.length == 3 || line.endsWith(' ${lower.last}')),
        );
      }
      if (helpers.isEmpty) {
        rules.remove('iosHelpers');
      } else {
        rules['iosHelpers'] = helpers;
      }
      _sessionConfig.removeWhere(
        (line) =>
            line.startsWith('ip helper-address ') &&
            (lower.length == 3 || line.endsWith(' ${lower.last}')),
      );
      return _replaceRules(n, rules);
    }
    if (first == 'no' &&
        (_mode == _CliMode.config || _mode == _CliMode.configIf)) {
      final n = _deviceNode;
      if (n != null) {
        final extra = IosSupplement.read(n.serviceRules['iosExtra']);
        final ports = _mode == _CliMode.config
            ? ['']
            : _currentIfaceIsRange
            ? _interfaceRange
            : [?_currentIface];
        final body = lower.skip(1).join(' ');
        var removed = false;
        for (final port in ports) {
          final key = port.isEmpty ? '' : ptPortName(port);
          final lines = extra[key];
          if (lines == null || body.isEmpty) continue;
          bool matches(String line) =>
              line.toLowerCase() == body ||
              const {
                    'ip name-server',
                    'ip default-gateway',
                    'ip ssh version',
                    'speed',
                    'duplex',
                    'mtu',
                    'bandwidth',
                    'delay',
                    'clock rate',
                    'channel-protocol',
                    'vtp domain',
                    'vtp mode',
                    'vtp version',
                  }.contains(body) &&
                  line.toLowerCase().startsWith('$body ');
          if (!lines.any(matches)) continue;
          lines.removeWhere(matches);
          if (lines.isEmpty) extra.remove(key);
          if (key.isEmpty) {
            _sessionConfig.removeWhere(matches);
          } else {
            _ifaceSessionLines[_canonIface(port)]?.removeWhere(matches);
          }
          removed = true;
        }
        if (removed) {
          final rules = {...n.serviceRules};
          if (extra.isEmpty) {
            rules.remove('iosExtra');
          } else {
            rules['iosExtra'] = extra;
          }
          return _replaceRules(n, rules);
        }
      }
    }
    if (_mode == _CliMode.configLine &&
        _lineScope != null &&
        IosSupplement.valid(_lineScope!, trimmed)) {
      if (first == 'exec-timeout' &&
          (lower.length != 3 ||
              int.tryParse(lower[1]) == null ||
              int.tryParse(lower[2]) == null ||
              int.parse(lower[1]) < 0 ||
              int.parse(lower[2]) < 0 ||
              int.parse(lower[2]) > 59)) {
        return const CliReply([_invalidInput]);
      }
      if (first == 'transport' &&
          (lower.length < 3 ||
              !{'input', 'output', 'preferred'}.contains(lower[1]) ||
              !lower
                  .skip(2)
                  .every({'all', 'none', 'ssh', 'telnet', 'rlogin'}.contains)))
        return const CliReply([_invalidInput]);
      if (first == 'login' && lower.length > 1 && lower[1] != 'local')
        return const CliReply([_invalidInput]);
      return _persistScoped(_lineScope!, trimmed);
    }
    if (_mode == _CliMode.configRouter && _routerProtocol != null) {
      final scope =
          'router $_routerProtocol${_routerProcessId == null ? "" : " $_routerProcessId"}';
      if (IosSupplement.valid(scope, trimmed) && first != 'neighbor') {
        if (first == 'router-id' &&
            (original.length != 2 ||
                NetworkTools.ipToInt(original.last) == null))
          return const CliReply([_invalidInput]);
        return _persistScoped(scope, trimmed);
      }
    }
    if (_mode == _CliMode.config &&
        lower.length == 3 &&
        lower[0] == 'ip' &&
        lower[1] == 'default-gateway') {
      if (NetworkTools.ipToInt(lower.last) == null)
        return const CliReply([_invalidInput]);
      return _persistScoped('', trimmed);
    }
    return _handleCli(lower, original);
  }

  CliReply _replaceRules(NetNode node, Map<String, dynamic> rules) {
    final updated = NetNode.fromJson(node.toJson()..['serviceRules'] = rules);
    intent = intent.copyWith(
      nodes: [
        for (final current in intent.nodes)
          identical(current, node) ? updated : current,
      ],
    );
    return CliReply(const [], updatedIntent: intent);
  }

  CliReply _persistScoped(String scope, String command) {
    final node = _deviceNode;
    if (node == null || !IosSupplement.valid(scope, command))
      return const CliReply([_invalidInput]);
    final extra = IosSupplement.read(node.serviceRules['iosExtra']);
    IosSupplement.put(extra.putIfAbsent(scope, () => []), command);
    if (scope.isEmpty) IosSupplement.put(_sessionConfig, command);
    return _replaceRules(node, {...node.serviceRules, 'iosExtra': extra});
  }

  CliReply _execQuery(String text, bool useDo) {
    final parts = text.split('|').map((e) => e.trim()).toList();
    final request = parts.first.split(RegExp(r'\s+'));
    final verb = request.first.toLowerCase();
    if (verb.isEmpty ||
        !('show'.startsWith(verb) ||
            useDo && {'ping', 'traceroute'}.contains(verb)))
      return const CliReply([_invalidInput]);
    final mode = _mode;
    try {
      if (useDo) _mode = _CliMode.privileged;
      final reply = _handleCli(
        request.map((w) => w.toLowerCase()).toList(),
        request,
      );
      if (reply.lines.any((s) => s.trimLeft().startsWith('%'))) return reply;
      var lines = reply.lines;
      for (final part in parts.skip(1)) {
        final spec = RegExp(
          r'^(include|exclude|begin|section|count)\b\s*(.*)$',
          caseSensitive: false,
        ).firstMatch(part);
        if (spec == null) return const CliReply([_invalidInput]);
        final op = spec[1]!.toLowerCase(), pattern = spec[2]!.toLowerCase();
        if (pattern.isEmpty && op != 'count')
          return const CliReply([_incomplete]);
        // Literal substring with optional start and end anchors.
        bool matches(String line) {
          final value = line.toLowerCase();
          final start = pattern.startsWith('^'), end = pattern.endsWith(r'$');
          final body = pattern.substring(
            start ? 1 : 0,
            pattern.length - (end ? 1 : 0),
          );
          return start && end
              ? value == body
              : start
              ? value.startsWith(body)
              : end
              ? value.endsWith(body)
              : value.contains(body);
        }

        if (op == 'section') {
          final kept = <String>[];
          bool capture = false;
          for (final l in lines) {
            if (l.trimLeft() == l) capture = matches(l);
            if (capture) kept.add(l);
          }
          lines = kept;
        } else if (op == 'begin') {
          lines = lines.skipWhile((l) => !matches(l)).toList();
        } else if (op == 'count') {
          lines = ['${lines.where(matches).length}'];
        } else {
          lines = lines.where((l) => matches(l) == (op == 'include')).toList();
        }
      }
      return CliReply(lines);
    } finally {
      _mode = mode;
    }
  }

  void _recordHistory(String trimmed) {
    _history.add(trimmed);
    while (_history.length > 20) {
      _history.removeAt(0);
    }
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
  // one id in the best tier is `% Ambiguous command`, with one exception at
  // tier 3: commands that only differ past the word being typed are not
  // rivals yet. `sh` can only ever become `show`, so it is `% Incomplete
  // command.` like any other lone tier-3 id, while `e` is ambiguous because
  // the word itself could be enable, exit or erase.
  ({String? id, bool ambiguous, bool incomplete}) _resolveLower(
    List<String> lower,
    List<_CmdPattern> patterns,
  ) {
    var bestTier = 99;
    final bestIds = <String>{};
    final bestWords = <String>{};
    var bestExtraWords = -1;
    var bestExact = -1;
    for (final p in patterns) {
      if (lower.length > p.words.length && !p.extra) continue;
      final overlap = lower.length < p.words.length
          ? lower.length
          : p.words.length;
      var matches = true;
      var exact = lower.length == p.words.length;
      var exactCount = 0;
      for (var j = 0; j < overlap; j++) {
        if (!_keywordFits(lower[j], p.words[j])) {
          matches = false;
          break;
        }
        if (p.words[j] == lower[j]) {
          exactCount++;
        } else {
          exact = false;
        }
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
        bestWords.clear();
        if (tier == 3) bestWords.add(p.words[lower.length - 1]);
        bestExtraWords = p.words.length;
        bestExact = tier == 2 ? exactCount : -1;
      } else if (tier == bestTier) {
        if (tier == 2) {
          // Longer pattern wins; on equal length, the one whose words the
          // typed line spells exactly wins (`ip address` vs `ipv6 address`).
          if (p.words.length > bestExtraWords ||
              (p.words.length == bestExtraWords && exactCount > bestExact)) {
            bestIds
              ..clear()
              ..add(p.id);
            bestExtraWords = p.words.length;
            bestExact = exactCount;
          } else if (p.words.length == bestExtraWords &&
              exactCount == bestExact) {
            bestIds.add(p.id);
          }
        } else {
          bestIds.add(p.id);
          if (tier == 3) bestWords.add(p.words[lower.length - 1]);
        }
      }
    }
    if (bestTier == 99) return (id: null, ambiguous: false, incomplete: false);
    final rivals =
        bestIds.length > 1 && (bestTier != 3 || bestWords.length > 1);
    if (rivals) {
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
    'disable': 'disable',
    'connect': 'connect <host>',
    'disconnect': 'disconnect [session]',
    'resume': 'resume [session]',
    'terminal': 'terminal length|width <n>',
    'cdp-summary': 'show cdp',
    'vtp-status': 'show vtp status',
    'show-vlan-name': 'show vlan name <name>',
    'mac-dynamic': 'show mac address-table dynamic',
    'mac-static': 'show mac address-table static',
    'mac-interfaces': 'show mac address-table interfaces',
    'spanning-tree-active': 'show spanning-tree active',
    'spanning-tree-detail': 'show spanning-tree detail',
    'spanning-tree-inconsistentports': 'show spanning-tree inconsistentports',
    'spanning-tree-interface': 'show spanning-tree interface <name>',
    'spanning-tree-summary': 'show spanning-tree summary',
    'spanning-tree-vlan': 'show spanning-tree vlan <id>',
    'nat-translations': 'show ip nat translations',
    'port-security': 'show port-security [interface]',
    'etherchannel-summary': 'show etherchannel summary',
    'standby-show': 'show standby',
    'ip-ssh': 'show ip ssh',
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
    'ipv6-brief': 'show ipv6 interface brief',
    'ipv6-route-show': 'show ipv6 route',
    'no-ipv6-address': 'no ipv6 address [address/prefix]',
    'no-ipv6-route': 'no ipv6 route <prefix> <next-hop> [distance]',
    'interfaces': 'show interfaces [name]',
    'interfaces-status': 'show interfaces status',
    'interfaces-trunk': 'show interfaces trunk',
    'interfaces-switchport': 'show interfaces switchport',
    'route': 'show ip route [IPv4-address|ospf|static|connected]',
    'vlan-brief': 'show vlan brief',
    'clock': 'show clock [detail]',
    'history': 'show history',
    'flash': 'show flash:',
    'ip-protocols': 'show ip protocols',
    'ospf-process': 'show ip ospf',
    'ospf-neighbor': 'show ospf neighbor',
    'ospf-interface': 'show ip ospf interface',
    'ospf-database': 'show ip ospf database',
    'ospf-border-routers': 'show ip ospf border-routers',
    'running-config': 'show running-config (show run)',
    'startup-config': 'show startup-config',
    'arp': 'show arp',
    'cdp-neighbors': 'show cdp neighbors [detail]',
    'mac-table': 'show mac address-table',
    'spanning-tree': 'show spanning-tree',
    'access-lists': 'show access-lists',
    'users': 'show users',
    'vlan': 'vlan <1-4094> / no vlan <1-4094>',
    'vlan-name': 'name <word>',
    'ip-default-gateway': 'ip default-gateway <ip>',
    'ip-routing': 'ip routing',
    'ip-route': 'ip route <network> <mask> <next-hop>',
    'no-ip-route': 'no ip route <network> <mask> <next-hop>',
    'router-process': 'router ospf|rip|eigrp|bgp <id>',
    'network': 'network <network> <wildcard> area <area>',
    'passive-interface': 'passive-interface <interface>',
    'router-id': 'router-id <ip>',
    'enable-secret': 'enable secret <password>',
    'enable-password': 'enable password <password>',
    'service-password-encryption': 'service password-encryption',
    'banner': 'banner motd <text>',
    'username': 'username <name> secret <password>',
    'line': 'line con|vty <lines>',
    'line-password': 'password <password>',
    'line-login': 'login',
    'exec-timeout': 'exec-timeout <minutes> <seconds>',
    'description': 'description <text>',
    'no-description': 'no description',
    'switchport-access-vlan': 'switchport access vlan <id>',
    'switchport-mode-access': 'switchport mode access',
    'switchport-mode-trunk': 'switchport mode trunk',
    'switchport-trunk-native': 'switchport trunk native vlan <id>',
    'no-switchport-access-vlan': 'no switchport access vlan',
    'write': 'write memory',
    'clear-counters': 'clear counters',
    'show-vlan': 'show vlan',
    'show-vlan-id': 'show vlan id <id>',
    'show-ip-interface': 'show ip interface [name]',
    'show-dhcp-binding': 'show ip dhcp binding',
    'show-dhcp-pool': 'show ip dhcp pool',
    'counters-errors': 'show interfaces counters errors',
    'logging': 'show logging',
    'processes-cpu': 'show processes cpu',
    'memory': 'show memory statistics',
    'acl-numbered': 'access-list <1-199> permit|deny ...',
    'ip-access-list': 'ip access-list standard|extended <name>',
    'interface-range': 'interface range <range>',
    'dhcp-pool': 'ip dhcp pool <name>',
    'acl-rule': 'permit|deny <rule>',
    'no-acl-rule': 'no <rule>',
    'dhcp-network': 'network <network> <mask>',
    'dhcp-default-router': 'default-router <ip>',
    'dhcp-dns-server': 'dns-server <ip>',
    'dhcp-domain-name': 'domain-name <name>',
    'dhcp-lease': 'lease <days> [hours] [minutes]',
    'dhcp-option': 'option <code> ip <address> [addresses]',
    'dhcp-no-option': 'no option <code>',
    'nslookup': 'nslookup <name-or-ip>',
    'netstat': 'netstat [-n]',
    'telnet': 'telnet <ip-or-host>',
    'ssh': 'ssh <ip-or-host>',
    'ftp': 'ftp <ip-or-host>',
    'dir': 'dir',
  };

  /// Every command this device kind offers, with the modes each belongs to.
  /// Switch-only shows (status/trunk/switchport/MAC/STP) and the ASA
  /// spellings (route/nameif) are gated here so a router never falls into
  /// a switch show by accident.
  List<_CmdPattern>? _cliPatternsCache;

  /// Built once per session: the device kind does not change mid-session,
  /// so rebuilding ~150 patterns on every keystroke was pure waste.
  List<_CmdPattern> _cliPatterns() => _cliPatternsCache ??= _buildCliPatterns();

  List<_CmdPattern> _buildCliPatterns() {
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
      // Packet Tracer lists `disable` in user EXEC `?` too (R1.json), so it
      // is offered in both EXEC modes like `enable`; the handler only steps
      // down from privileged.
      _CmdPattern(
        'disable',
        ['disable'],
        modes: {_CliMode.user, _CliMode.privileged},
      ),
      // Packet Tracer's user EXEC client commands (PT 9.0.0 reference:
      // connect, disconnect, resume, ssh, telnet, terminal). They are
      // answered from the plan instead of opening a real socket.
      _CmdPattern(
        'connect',
        ['connect'],
        extra: true,
        args: 1,
        modes: {_CliMode.user, _CliMode.privileged},
      ),
      _CmdPattern(
        'disconnect',
        ['disconnect'],
        extra: true,
        modes: {_CliMode.user, _CliMode.privileged},
      ),
      _CmdPattern(
        'resume',
        ['resume'],
        extra: true,
        modes: {_CliMode.user, _CliMode.privileged},
      ),
      _CmdPattern(
        'ssh',
        ['ssh'],
        extra: true,
        args: 1,
        modes: {_CliMode.user, _CliMode.privileged},
      ),
      _CmdPattern(
        'telnet',
        ['telnet'],
        extra: true,
        args: 1,
        modes: {_CliMode.user, _CliMode.privileged},
      ),
      _CmdPattern(
        'terminal',
        ['terminal', 'length'],
        extra: true,
        args: 1,
        modes: {_CliMode.user, _CliMode.privileged},
      ),
      _CmdPattern(
        'terminal',
        ['terminal', 'width'],
        extra: true,
        args: 1,
        modes: {_CliMode.user, _CliMode.privileged},
      ),
      _CmdPattern('exit', ['exit']),
      _CmdPattern('exit', ['logout']),
      _CmdPattern('exit', ['quit']),
      _CmdPattern('end', ['end'], modes: {_CliMode.config, _CliMode.configIf}),
      _CmdPattern(
        'configure',
        ['configure', 'terminal'],
        modes: {_CliMode.privileged},
      ),
      _CmdPattern(
        'interface',
        ['interface'],
        extra: true,
        args: 1,
        argKind: _ArgKind.interface,
        modes: {_CliMode.config, _CliMode.configIf},
      ),
      _CmdPattern(
        'hostname',
        ['hostname'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'ip-address',
        ['ip', 'address'],
        extra: true,
        args: 2,
        argKind: _ArgKind.addressAndMask,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'no-ip-address',
        ['no', 'ip', 'address'],
        modes: {_CliMode.configIf},
      ),
      _CmdPattern('shutdown', ['shutdown'], modes: {_CliMode.configIf}),
      _CmdPattern('shutdown', ['no', 'shutdown'], modes: {_CliMode.configIf}),
      _CmdPattern(
        'ping',
        ['ping'],
        extra: true,
        args: 1,
        argKind: _ArgKind.address,
      ),
      _CmdPattern(
        'traceroute',
        ['traceroute'],
        extra: true,
        args: 1,
        argKind: _ArgKind.address,
      ),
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
          args: 1,
          modes: {_CliMode.config, _CliMode.configIf},
        ),
      if (isFw)
        _CmdPattern(
          'nameif',
          ['security-level'],
          extra: true,
          args: 1,
          modes: {_CliMode.config, _CliMode.configIf},
        ),
      _CmdPattern('version', ['show', 'version']),
      _CmdPattern('clock', ['show', 'clock']),
      _CmdPattern('clock', ['show', 'clock', 'detail']),
      _CmdPattern('history', ['show', 'history']),
      // Packet Tracer's canonical keyword carries the colon (`flash:` in
      // its `show ?` listing, R1.json); `show flash` still resolves because
      // the typed word is a prefix of it.
      _CmdPattern('flash', ['show', 'flash:']),
      _CmdPattern('ipv6-brief', ['show', 'ipv6', 'interface', 'brief']),
      _CmdPattern('ipv6-route-show', ['show', 'ipv6', 'route'], extra: true),
      _CmdPattern(
        'no-ipv6-address',
        ['no', 'ipv6', 'address'],
        extra: true,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'no-ipv6-route',
        ['no', 'ipv6', 'route'],
        extra: true,
        args: 2,
        modes: {_CliMode.config},
      ),
      _CmdPattern('brief', ['show', 'ip', 'interface', 'brief']),
      _CmdPattern('brief', ['show', 'ip', 'interfaces', 'brief']),
      _CmdPattern('brief', ['show', 'interface', 'brief']),
      _CmdPattern('brief', ['show', 'interfaces', 'brief']),
      if (isFw) _CmdPattern('brief', ['show', 'interface', 'ip', 'brief']),
      if (isFw) _CmdPattern('brief', ['show', 'interfaces', 'ip', 'brief']),
      _CmdPattern(
        'interfaces',
        ['show', 'interfaces'],
        extra: true,
        argKind: _ArgKind.interface,
      ),
      _CmdPattern(
        'interfaces',
        ['show', 'interface'],
        extra: true,
        argKind: _ArgKind.interface,
      ),
      if (isSwitch)
        _CmdPattern('interfaces-status', ['show', 'interfaces', 'status']),
      if (isSwitch)
        _CmdPattern('interfaces-status', ['show', 'interface', 'status']),
      if (isSwitch)
        _CmdPattern(
          'interfaces-trunk',
          ['show', 'interfaces', 'trunk'],
          extra: true,
          argKind: _ArgKind.interface,
        ),
      if (isSwitch)
        _CmdPattern(
          'interfaces-trunk',
          ['show', 'interface', 'trunk'],
          extra: true,
          argKind: _ArgKind.interface,
        ),
      if (isSwitch)
        _CmdPattern(
          'interfaces-switchport',
          ['show', 'interfaces', 'switchport'],
          extra: true,
          argKind: _ArgKind.interface,
        ),
      if (isSwitch)
        _CmdPattern(
          'interfaces-switchport',
          ['show', 'interface', 'switchport'],
          extra: true,
          argKind: _ArgKind.interface,
        ),
      _CmdPattern('route', ['show', 'ip', 'route'], extra: true),
      _CmdPattern('route', ['show', 'ip', 'routes'], extra: true),
      _CmdPattern('route', ['show', 'ip', 'route', 'ospf']),
      _CmdPattern('route', ['show', 'ip', 'route', 'static']),
      _CmdPattern('route', ['show', 'ip', 'route', 'connected']),
      if (isFw) _CmdPattern('route', ['show', 'route'], extra: true),
      if (isFw) _CmdPattern('route', ['show', 'routes'], extra: true),
      _CmdPattern('ip-protocols', ['show', 'ip', 'protocols']),
      _CmdPattern('vlan-brief', ['show', 'vlan', 'brief']),
      _CmdPattern('ospf-process', ['show', 'ip', 'ospf']),
      _CmdPattern('ospf-neighbor', ['show', 'ip', 'ospf', 'neighbor']),
      _CmdPattern('ospf-neighbor', ['show', 'ip', 'ospf', 'neighbors']),
      _CmdPattern('ospf-neighbor', ['show', 'ospf', 'neighbor']),
      _CmdPattern('ospf-neighbor', ['show', 'ospf', 'neighbors']),
      _CmdPattern('ospf-interface', ['show', 'ip', 'ospf', 'interface']),
      _CmdPattern('ospf-interface', ['show', 'ip', 'ospf', 'interfaces']),
      _CmdPattern('ospf-database', ['show', 'ip', 'ospf', 'database']),
      _CmdPattern('ospf-border-routers', [
        'show',
        'ip',
        'ospf',
        'border-routers',
      ]),
      _CmdPattern('running-config', ['show', 'running-config']),
      _CmdPattern('running-config', ['show', 'running', 'config']),
      _CmdPattern('startup-config', ['show', 'startup-config']),
      _CmdPattern('arp', ['show', 'arp']),
      _CmdPattern('arp', ['show', 'ip', 'arp']),
      _CmdPattern('cdp-neighbors', ['show', 'cdp', 'neighbors'], extra: true),
      _CmdPattern('cdp-neighbors', ['show', 'cdp', 'neighbor'], extra: true),
      _CmdPattern('cdp-neighbors', ['show', 'cdp', 'neighbors', 'detail']),
      _CmdPattern('cdp-summary', ['show', 'cdp']),
      _CmdPattern('vtp-status', ['show', 'vtp', 'status']),
      if (isSwitch) _CmdPattern('mac-table', ['show', 'mac', 'address-table']),
      if (isSwitch) _CmdPattern('mac-table', ['show', 'mac-address-table']),
      if (isSwitch)
        for (final sub in const ['dynamic', 'static', 'interfaces'])
          _CmdPattern(
            'mac-$sub',
            ['show', 'mac', 'address-table', sub],
            extra: sub == 'interfaces',
            args: sub == 'interfaces' ? 1 : 0,
          ),
      if (isSwitch)
        _CmdPattern(
          'mac-address',
          ['show', 'mac', 'address-table', 'address'],
          extra: true,
          args: 1,
        ),
      if (isSwitch)
        _CmdPattern(
          'mac-vlan',
          ['show', 'mac', 'address-table', 'vlan'],
          extra: true,
          args: 1,
        ),
      if (isSwitch) _CmdPattern('spanning-tree', ['show', 'spanning-tree']),
      if (isSwitch) _CmdPattern('spanning-tree', ['show', 'spanning', 'tree']),
      if (isSwitch)
        for (final sub in const [
          'active',
          'detail',
          'inconsistentports',
          'interface',
          'summary',
          'vlan',
        ])
          _CmdPattern('spanning-tree-$sub', [
            'show',
            'spanning-tree',
            sub,
          ], extra: true),
      _CmdPattern('access-lists', ['show', 'access-lists']),
      _CmdPattern('access-lists', ['show', 'access-list']),
      _CmdPattern('users', ['show', 'users']),
      // --- global configuration the plan does not model ------------------
      // VLANs, trunks, routing processes, credentials and lines are stored
      // in this session and shown by `show running-config`; the plan and
      // the reasoner stay the only source of topology truth.
      _CmdPattern(
        'vlan',
        ['vlan'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'vlan',
        ['no', 'vlan'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'vlan-name',
        ['name'],
        extra: true,
        args: 1,
        modes: {_CliMode.configVlan},
      ),
      _CmdPattern(
        'ip-default-gateway',
        ['ip', 'default-gateway'],
        extra: true,
        args: 1,
        argKind: _ArgKind.address,
        modes: {_CliMode.config},
      ),
      _CmdPattern('ip-routing', ['ip', 'routing'], modes: {_CliMode.config}),
      _CmdPattern(
        'ip-route',
        ['ip', 'route'],
        extra: true,
        args: 3,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'no-ip-route',
        ['no', 'ip', 'route'],
        extra: true,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'router-process',
        ['router'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'network',
        ['network'],
        extra: true,
        args: 1,
        modes: {_CliMode.configRouter},
      ),
      _CmdPattern(
        'passive-interface',
        ['passive-interface'],
        extra: true,
        args: 1,
        modes: {_CliMode.configRouter},
      ),
      _CmdPattern(
        'no-passive-interface',
        ['no', 'passive-interface'],
        extra: true,
        args: 1,
        modes: {_CliMode.configRouter},
      ),
      _CmdPattern(
        'router-id',
        ['router-id'],
        extra: true,
        args: 1,
        modes: {_CliMode.configRouter},
      ),
      _CmdPattern(
        'enable-secret',
        ['enable', 'secret'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'enable-password',
        ['enable', 'password'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'service-password-encryption',
        ['service', 'password-encryption'],
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'banner',
        ['banner', 'motd'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'username',
        ['username'],
        extra: true,
        args: 2,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'line',
        ['line'],
        extra: true,
        args: 2,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'line-password',
        ['password'],
        extra: true,
        args: 1,
        modes: {_CliMode.configLine},
      ),
      _CmdPattern(
        'line-login',
        ['login'],
        extra: true,
        modes: {_CliMode.configLine},
      ),
      _CmdPattern(
        'exec-timeout',
        ['exec-timeout'],
        extra: true,
        args: 2,
        modes: {_CliMode.configLine},
      ),
      _CmdPattern(
        'description',
        ['description'],
        extra: true,
        args: 1,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'no-description',
        ['no', 'description'],
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'switchport-access-vlan',
        ['switchport', 'access', 'vlan'],
        extra: true,
        args: 1,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'switchport-mode-access',
        ['switchport', 'mode', 'access'],
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'switchport-mode-trunk',
        ['switchport', 'mode', 'trunk'],
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'switchport-trunk-native',
        ['switchport', 'trunk', 'native', 'vlan'],
        extra: true,
        args: 1,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'no-switchport-access-vlan',
        ['no', 'switchport', 'access', 'vlan'],
        modes: {_CliMode.configIf},
      ),
      _CmdPattern('write', ['write', 'memory'], modes: {_CliMode.privileged}),
      _CmdPattern(
        'clear-counters',
        ['clear', 'counters'],
        modes: {_CliMode.privileged},
      ),
      _CmdPattern('show-vlan', ['show', 'vlan'], extra: true),
      _CmdPattern('show-vlan-id', ['show', 'vlan', 'id'], extra: true, args: 1),
      _CmdPattern(
        'show-vlan-name',
        ['show', 'vlan', 'name'],
        extra: true,
        args: 1,
      ),
      _CmdPattern('show-ip-interface', [
        'show',
        'ip',
        'interface',
      ], extra: true),
      _CmdPattern('show-dhcp-binding', [
        'show',
        'ip',
        'dhcp',
        'binding',
      ], extra: true),
      _CmdPattern('show-dhcp-pool', [
        'show',
        'ip',
        'dhcp',
        'pool',
      ], extra: true),
      _CmdPattern('nat-translations', ['show', 'ip', 'nat', 'translations']),
      _CmdPattern('port-security', ['show', 'port-security'], extra: true),
      if (isSwitch)
        _CmdPattern('etherchannel-summary', [
          'show',
          'etherchannel',
          'summary',
        ]),
      _CmdPattern('standby-show', ['show', 'standby']),
      _CmdPattern('ip-ssh', ['show', 'ip', 'ssh']),
      _CmdPattern('counters-errors', [
        'show',
        'interfaces',
        'counters',
        'errors',
      ], extra: true),
      _CmdPattern('counters-errors', [
        'show',
        'interface',
        'counters',
        'errors',
      ], extra: true),
      _CmdPattern('logging', ['show', 'logging'], extra: true),
      _CmdPattern('processes-cpu', ['show', 'processes', 'cpu'], extra: true),
      _CmdPattern('memory', ['show', 'memory', 'statistics'], extra: true),
      // --- access lists and DHCP pools ------------------------------------
      _CmdPattern(
        'acl-numbered',
        ['access-list'],
        extra: true,
        args: 2,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'ip-access-list',
        ['ip', 'access-list'],
        extra: true,
        args: 2,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'interface-range',
        ['interface', 'range'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'dhcp-pool',
        ['ip', 'dhcp', 'pool'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'acl-rule',
        ['permit'],
        extra: true,
        args: 1,
        modes: {_CliMode.configAcl},
      ),
      _CmdPattern(
        'acl-rule',
        ['deny'],
        extra: true,
        args: 1,
        modes: {_CliMode.configAcl},
      ),
      _CmdPattern(
        'acl-rule',
        ['remark'],
        extra: true,
        args: 1,
        modes: {_CliMode.configAcl},
      ),
      _CmdPattern(
        'no-acl-rule',
        ['no'],
        extra: true,
        args: 1,
        modes: {_CliMode.configAcl},
      ),
      _CmdPattern(
        'dhcp-network',
        ['network'],
        extra: true,
        args: 2,
        modes: {_CliMode.configDhcp},
      ),
      _CmdPattern(
        'dhcp-default-router',
        ['default-router'],
        extra: true,
        args: 1,
        modes: {_CliMode.configDhcp},
      ),
      _CmdPattern(
        'dhcp-dns-server',
        ['dns-server'],
        extra: true,
        args: 1,
        modes: {_CliMode.configDhcp},
      ),
      _CmdPattern(
        'dhcp-domain-name',
        ['domain-name'],
        extra: true,
        args: 1,
        modes: {_CliMode.configDhcp},
      ),
      _CmdPattern(
        'dhcp-lease',
        ['lease'],
        extra: true,
        args: 1,
        modes: {_CliMode.configDhcp},
      ),
      _CmdPattern(
        'dhcp-option',
        ['option'],
        extra: true,
        args: 3,
        modes: {_CliMode.configDhcp},
      ),
      _CmdPattern(
        'dhcp-no-option',
        ['no', 'option'],
        extra: true,
        args: 1,
        modes: {_CliMode.configDhcp},
      ),
      // --- extra Packet Tracer configurations ----------------------------
      // Families every PT router/switch/ASA teaches. Ids start with
      // `store-` so the dispatcher keeps the line in the session config;
      // interface lines also reach [_applyTypedInterfaceLine], which saves
      // the typed fields the canvas and IOS adapter already model.
      _CmdPattern(
        'store-ip-domain-name',
        ['ip', 'domain-name'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'store-ip-domain-lookup',
        ['ip', 'domain-lookup'],
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'store-no-ip-domain-lookup',
        ['no', 'ip', 'domain-lookup'],
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'store-ip-ssh-version',
        ['ip', 'ssh', 'version'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'store-ip-dhcp-excluded',
        ['ip', 'dhcp', 'excluded-address'],
        extra: true,
        args: 2,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'store-ip-name-server',
        ['ip', 'name-server'],
        extra: true,
        args: 1,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'store-ip-nat-source',
        ['ip', 'nat', 'inside', 'source'],
        extra: true,
        args: 4,
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'store-ip-nat-pool',
        ['ip', 'nat', 'pool'],
        extra: true,
        args: 4,
        modes: {_CliMode.config},
      ),
      _CmdPattern('store-ip-cef', ['ip', 'cef'], modes: {_CliMode.config}),
      _CmdPattern(
        'store-no-ip-cef',
        ['no', 'ip', 'cef'],
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'store-ip-classless',
        ['ip', 'classless'],
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'store-ip-http-server',
        ['ip', 'http', 'server'],
        modes: {_CliMode.config},
      ),
      _CmdPattern(
        'store-ip-dhcp-snooping',
        ['ip', 'dhcp', 'snooping'],
        extra: true,
        modes: {_CliMode.config},
      ),
      if (isSwitch) ...[
        _CmdPattern(
          'store-vtp-mode',
          ['vtp', 'mode'],
          extra: true,
          args: 1,
          modes: {_CliMode.config},
        ),
        _CmdPattern(
          'store-vtp-domain',
          ['vtp', 'domain'],
          extra: true,
          args: 1,
          modes: {_CliMode.config},
        ),
        _CmdPattern(
          'store-vtp-version',
          ['vtp', 'version'],
          extra: true,
          args: 1,
          modes: {_CliMode.config},
        ),
        _CmdPattern(
          'store-vtp-password',
          ['vtp', 'password'],
          extra: true,
          args: 1,
          modes: {_CliMode.config},
        ),
      ],
      _CmdPattern(
        'store-switchport-trunk-encap',
        ['switchport', 'trunk', 'encapsulation'],
        extra: true,
        args: 1,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-switchport-trunk-allowed',
        ['switchport', 'trunk', 'allowed', 'vlan'],
        extra: true,
        args: 1,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-no-switchport-trunk-allowed',
        ['no', 'switchport', 'trunk', 'allowed', 'vlan'],
        extra: true,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-switchport-nonegotiate',
        ['switchport', 'nonegotiate'],
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-switchport-port-security',
        ['switchport', 'port-security'],
        extra: true,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-no-switchport-port-security',
        ['no', 'switchport', 'port-security'],
        extra: true,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-no-switchport',
        ['no', 'switchport'],
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-channel-group',
        ['channel-group'],
        extra: true,
        args: 1,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-channel-protocol',
        ['channel-protocol'],
        extra: true,
        args: 1,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-ip-helper',
        ['ip', 'helper-address'],
        extra: true,
        args: 1,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-ip-nat-side',
        ['ip', 'nat'],
        extra: true,
        args: 1,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-ip-access-group',
        ['ip', 'access-group'],
        extra: true,
        args: 2,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-no-ip-access-group',
        ['no', 'ip', 'access-group'],
        extra: true,
        args: 1,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-standby-if',
        ['standby'],
        extra: true,
        args: 2,
        modes: {_CliMode.configIf},
      ),
      _CmdPattern(
        'store-ip-ospf-if',
        ['ip', 'ospf'],
        extra: true,
        args: 3,
        modes: {_CliMode.configIf},
      ),
      if (isFw) ...[
        _CmdPattern(
          'store-route-asa',
          ['route'],
          extra: true,
          args: 4,
          modes: {_CliMode.config},
        ),
        _CmdPattern(
          'store-object-network',
          ['object', 'network'],
          extra: true,
          args: 1,
          modes: {_CliMode.config},
        ),
        _CmdPattern(
          'store-nat-asa',
          ['nat'],
          extra: true,
          args: 3,
          modes: {_CliMode.config},
        ),
        _CmdPattern(
          'store-host-asa',
          ['host'],
          extra: true,
          args: 1,
          modes: {_CliMode.config},
        ),
        _CmdPattern(
          'store-subnet-asa',
          ['subnet'],
          extra: true,
          args: 2,
          modes: {_CliMode.config},
        ),
        _CmdPattern(
          'store-access-group',
          ['access-group'],
          extra: true,
          args: 3,
          modes: {_CliMode.config},
        ),
        _CmdPattern(
          'store-dhcpd',
          ['dhcpd'],
          extra: true,
          args: 2,
          modes: {_CliMode.config},
        ),
        _CmdPattern(
          'store-ssh-asa',
          ['ssh'],
          extra: true,
          args: 2,
          modes: {_CliMode.config},
        ),
      ],
      // Stored-keyword commands: accepted, kept in the running config and
      // never touching the plan, so every family the coverage gate measures
      // can at least be typed and seen on the device.
      for (final entry in _storedKeywords.entries)
        for (final word in entry.value)
          for (final words in _storedWordsFor(word))
            _CmdPattern('store-$word', words, extra: true, modes: {entry.key}),
    ];
  }

  CliReply _handleCli(List<String> lower, List<String> original) {
    final help = _contextHelp(lower);
    if (help != null) return CliReply(help);
    // Packet Tracer spells the switchport query with the interface before
    // the keyword: `show interfaces FastEthernet0/1 switchport`.
    if (lower.length >= 4 &&
        'show'.startsWith(lower[0]) &&
        'interfaces'.startsWith(lower[1]) &&
        'switchport'.startsWith(lower.last)) {
      final filter = original.sublist(2, original.length - 1).join(' ');
      return CliReply(_showInterfacesSwitchport(filter: filter));
    }
    final res = _resolveCli(lower);
    if (res.ambiguous) return const CliReply([_ambiguous]);
    if (res.incomplete) return const CliReply([_incomplete]);
    final id = res.id;
    if (id == null) return CliReply(_rejected(lower));
    if (sharedDraft && const {'hostname', 'reload', 'erase'}.contains(id)) {
      return const CliReply([
        '% Use the single-device console for this operation.',
      ]);
    }
    if (id == 'store-ipv6' && lower.length >= 2) {
      if ('address'.startsWith(lower[1])) return _ipv6Address(original);
      if ('route'.startsWith(lower[1])) return _ipv6Static(original);
    }
    if (id == 'store-ip-domain-name' || id == 'store-ip-helper') {
      final helper = id == 'store-ip-helper';
      final value = original.last;
      final iface = _currentIface;
      if (original.length != 3 ||
          (helper
              ? (iface == null ||
                    _currentIfaceIsRange ||
                    NetworkTools.ipToInt(value) == null)
              : !RegExp(
                  r'^[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}$',
                ).hasMatch(value))) {
        return const CliReply([
          '% Check the value and select a single interface for relay.',
        ]);
      }
      final node = intent.nodes.singleWhere((n) => n.name == _deviceName);
      final rules = {...node.serviceRules};
      if (helper) {
        final existing = rules['iosHelpers'];
        final helpers = <String, dynamic>{
          if (existing is Map) ...Map<String, dynamic>.from(existing),
        };
        final prior = helpers[ptPortName(iface!)];
        helpers[ptPortName(iface)] = <String>{
          if (prior is List) ...prior.whereType<String>(),
          value,
        }.toList();
        rules['iosHelpers'] = helpers;
      } else {
        rules['iosDomain'] = value;
      }
      final updated = NetNode.fromJson(node.toJson()..['serviceRules'] = rules);
      intent = intent.copyWith(
        nodes: [for (final n in intent.nodes) n == node ? updated : n],
      );
      if (!helper) {
        _sessionConfig.removeWhere(
          (line) => line.startsWith('ip domain-name '),
        );
      }
      _storeConfigLine(
        helper ? ['ip', 'helper-address', value] : ['ip', 'domain-name', value],
      );
      return CliReply(const [], updatedIntent: intent);
    }
    if (id.startsWith('store-')) {
      final reply = _storeConfigLine(original);
      if (reply.updatedIntent != null ||
          reply.lines.isNotEmpty ||
          !{_CliMode.config, _CliMode.configIf}.contains(_mode)) {
        return reply;
      }
      final line = original.join(' ').trim();
      final scopes = _mode == _CliMode.config
          ? ['']
          : _currentIfaceIsRange
          ? _interfaceRange
          : [?_currentIface];
      final node = intent.nodes.singleWhere((n) => n.name == _deviceName);
      final extra = IosSupplement.read(node.serviceRules['iosExtra']);
      var changed = false;
      for (final port in scopes) {
        final scope = port.isEmpty ? '' : ptPortName(port);
        if (!IosSupplement.valid(scope, line)) continue;
        IosSupplement.put(extra.putIfAbsent(scope, () => []), line);
        if (scope.isEmpty) {
          IosSupplement.put(_sessionConfig, line);
        } else {
          _sessionConfig.remove(line);
          IosSupplement.put(
            _ifaceSessionLines.putIfAbsent(_canonIface(port), () => []),
            line.toLowerCase(),
          );
        }
        changed = true;
      }
      if (!changed) return reply;
      final updated = NetNode.fromJson(
        node.toJson()
          ..['serviceRules'] = {...node.serviceRules, 'iosExtra': extra},
      );
      intent = intent.copyWith(
        nodes: [for (final n in intent.nodes) n == node ? updated : n],
      );
      return CliReply(reply.lines, updatedIntent: intent);
    }

    switch (id) {
      case 'help':
        return CliReply(_cliHelpLines());
      case 'enable':
        if (_mode == _CliMode.user) _mode = _CliMode.privileged;
        return const CliReply([]);
      case 'disable':
        // Privileged EXEC steps back down to user EXEC (Packet Tracer's
        // captured `disable` answers nothing, R1.json/SW1.json); in user
        // EXEC it is a silent no-op.
        if (_mode == _CliMode.privileged) _mode = _CliMode.user;
        return const CliReply([]);
      case 'exit':
        _stepOut();
        return const CliReply([]);
      case 'end':
        if (_mode != _CliMode.user && _mode != _CliMode.privileged) {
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
        final selected = original.skip(1).join('');
        if (!_selectableInterface(selected)) {
          final model = (_deviceNode?.model ?? '').trim();
          return CliReply([
            "% Interface '$selected' is not recorded for $_hostname"
                "${model.isEmpty ? '' : ' ($model)'} in the plan or its hardware template. "
                "Type 'interface ?' for available ports.",
          ]);
        }
        _currentIface = selected;
        _currentIfaceIsRange = false;
        _mode = _CliMode.configIf;
        return const CliReply([]);
      case 'hostname':
        return _hostnameCommand(original);
      case 'ipv6-brief':
        return CliReply(_ipv6Brief());
      case 'ipv6-route-show':
        if (original.length == 3) return CliReply(_ipv6Table());
        final problem = _ipv6LookupProblem(original.skip(3).toList());
        if (problem != null) return CliReply(['% $problem']);
        final ip = Ipv6Lab.address(original[3])!;
        final choices = Ipv6Lab.lookup(intent, _canonicalDevice, ip);
        return CliReply([
          'IPv6 lookup for $ip (saved model only; live forwarding is not verified)',
          if (choices.isEmpty) '% No matching active modeled IPv6 route.',
          if (choices.length > 1)
            'Multiple equal choices; no unique next hop verified.',
          for (final route in choices)
            '${route.code}  ${route.cidr} '
                '${route.nextHop == null ? "on ${route.iface}" : "[${route.distance}/0] via ${route.nextHop}"}',
        ]);
      case 'no-ipv6-address':
        return _ipv6Address(original, remove: true);
      case 'no-ipv6-route':
        return _ipv6Static(original, remove: true);
      case 'ip-address':
        return _ipAddress(original);
      case 'no-ip-address':
        return _noIpAddress();
      case 'shutdown':
        // `shutdown` / `no shutdown` now edits the typed interface config,
        // so the admin state persists in the plan and the generated IOS
        // configuration carries it.
        if (_mode == _CliMode.configIf) {
          return _updateInterfaceConfig(shutdown: lower.first != 'no');
        }
        return const CliReply([_invalidInput]);
      case 'connect':
      case 'telnet':
      case 'ssh':
        return _remoteCli(original, secure: id == 'ssh');
      case 'disconnect':
        return const CliReply(['% No active terminal connections.']);
      case 'resume':
        return const CliReply(['% No active terminal connections to resume.']);
      case 'terminal':
        if (original.length < 3 || int.tryParse(original[2]) == null) {
          return const CliReply([_invalidInput]);
        }
        return const CliReply([]);
      case 'cdp-summary':
        return const CliReply([
          'Global CDP information:',
          '    Sending CDP packets every 60 seconds',
          '    Sending a holdtime value of 180 seconds',
          '    Sending CDPv2 advertisements is enabled',
        ]);
      case 'vtp-status':
        return CliReply(_showVtpStatus());
      case 'ping':
        return _ping(original);
      case 'traceroute':
        return _traceroute(original, windows: false);
      case 'reload':
        if (_mode == _CliMode.user) return const CliReply([_invalidInput]);
        _mode = _CliMode.user;
        _currentIface = null;
        _currentIfaceIsRange = false;
        _currentAclHeader = null;
        _routerProtocol = null;
        _routerProcessId = null;
        final baseline = _bootIntent ?? _initialIntent;
        _deviceName = _bootDeviceName ?? _initialDeviceName;
        _hostname = _bootHostname ?? _sanitizeHostname(_initialDeviceName);
        _sessionConfig
          ..clear()
          ..addAll(_bootConfig);
        _ifaceSessionLines
          ..clear()
          ..addAll(
            _bootInterfaces.map((key, lines) => MapEntry(key, List.of(lines))),
          );
        _ifaceDisplayByCanon
          ..clear()
          ..addAll(_bootInterfaceLabels);
        return _withUpdatedIntent(const [
          'Reload simulated - session reset to user mode',
          'Restored the local startup configuration.',
        ], baseline);
      case 'copy':
        if (_mode == _CliMode.user) return const CliReply([_invalidInput]);
        _saveStartup();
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
      case 'clock':
        return CliReply(_showClock());
      case 'history':
        return CliReply(_showHistory());
      case 'flash':
        return CliReply(_showFlash());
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
        final prefixLength = lower.length >= 3 && 'ip'.startsWith(lower[1])
            ? 3
            : 2;
        final args = lower.skip(prefixLength).toList();
        if (args.isEmpty) return CliReply(_showIpRoute());
        final problem = _ipv4LookupProblem(args);
        if (problem != null) return CliReply(['% $problem']);
        final argument = args.single;
        final filter = _routeFilterOf(argument);
        if (filter != null) return CliReply(_showIpRoute(filter: filter));
        return CliReply(_showIpRoute(destination: argument));
      case 'ip-protocols':
        return CliReply(_showIpProtocols());
      case 'vlan-brief':
        return CliReply(_showVlanBrief());
      case 'ospf-process':
        return CliReply(_showOspfProcess());
      case 'ospf-neighbor':
        return CliReply(_showOspfNeighbor());
      case 'ospf-interface':
        return CliReply(_showOspfInterface());
      case 'ospf-database':
        return CliReply(_showOspfDatabase());
      case 'ospf-border-routers':
        return CliReply(_showOspfBorderRouters());
      case 'running-config':
        return CliReply(_showRunningConfig());
      case 'startup-config':
        return CliReply(_showStartupConfig());
      case 'arp':
        return CliReply(_showArp());
      case 'cdp-neighbors':
        return CliReply(_showCdpNeighbors(detail: lower.contains('detail')));
      case 'mac-table':
      case 'mac-dynamic':
      case 'mac-static':
      case 'mac-interfaces':
      case 'mac-address':
      case 'mac-vlan':
        return CliReply(_showMacAddressTable(id, original));
      case 'spanning-tree':
      case 'spanning-tree-active':
      case 'spanning-tree-detail':
      case 'spanning-tree-inconsistentports':
      case 'spanning-tree-interface':
      case 'spanning-tree-summary':
      case 'spanning-tree-vlan':
        return CliReply(_showSpanningTree(id, original));
      case 'access-lists':
        return CliReply(_showAccessLists());
      case 'users':
        return CliReply(_showUsers());
      case 'vlan':
        return _vlanCommand(lower, original);
      case 'vlan-name':
      case 'ip-default-gateway':
      case 'ip-routing':
      case 'service-password-encryption':
      case 'banner':
      case 'line-login':
      case 'exec-timeout':
      case 'description':
      case 'switchport-access-vlan':
      case 'switchport-mode-access':
      case 'switchport-mode-trunk':
      case 'switchport-trunk-native':
        return _storeConfigLine(original);
      case 'ip-route':
        return _ipRouteCommand(original);
      case 'no-ip-route':
        return _noIpRouteCommand(original);
      case 'no-description':
      case 'no-switchport-access-vlan':
        final cleared = id == 'no-description'
            ? _updateInterfaceConfig(clearDescription: true)
            : _updateInterfaceConfig(clearAccessVlan: true);
        final removed = _removeConfigLine(original);
        return CliReply(removed.lines, updatedIntent: cleared.updatedIntent);
      case 'router-process':
        return _routerProcessCommand(original);
      case 'network':
        return _routerNetworkCommand(original);
      case 'passive-interface':
      case 'no-passive-interface':
        return _setPassive(original);
      case 'router-id':
        return _storeConfigLine(original);
      case 'enable-secret':
        return _storeSecretLine(original, 'enable secret');
      case 'enable-password':
        return _storeSecretLine(original, 'enable password');
      case 'line':
        final header = 'line ${lower.skip(1).join(" ")}';
        if (!IosSupplement.isBlock(header))
          return const CliReply([_invalidInput]);
        _lineScope = header;
        _mode = _CliMode.configLine;
        return const CliReply([]);
      case 'line-password':
        return _storeSecretLine(original, 'password');
      case 'username':
        return _storeUsername(original);
      case 'write':
        _saveStartup();
        return const CliReply(['Building configuration...', '[OK]']);
      case 'clear-counters':
        return const CliReply([
          'Clear "show interface" counters on this device? [confirm]',
          'Counters cleared.',
        ]);
      case 'show-vlan':
        return CliReply(
          lower.length == 2 && lower[1] == 'vlan'
              ? _showVlanFull()
              : _showVlanCommand(lower),
        );
      case 'show-vlan-id':
      case 'show-vlan-name':
        return CliReply(_showVlanCommand(lower));
      case 'show-ip-interface':
        return CliReply(_showIpInterface(original));
      case 'show-dhcp-binding':
        return CliReply(_showDhcpBinding());
      case 'show-dhcp-pool':
        return CliReply(
          _showDhcpPool(original.length == 5 ? original.last : null),
        );
      case 'counters-errors':
        return CliReply(_showCountersErrors());
      case 'logging':
        return CliReply(_showLogging());
      case 'processes-cpu':
        return CliReply(_showProcessesCpu());
      case 'memory':
        return CliReply(_showMemory());
      case 'nat-translations':
        return CliReply(_showNatTranslations());
      case 'port-security':
        return CliReply(_showPortSecurity(original));
      case 'etherchannel-summary':
        return CliReply(_showEtherchannelSummary());
      case 'standby-show':
        return CliReply(_showStandby());
      case 'ip-ssh':
        return CliReply(_showIpSsh());
      case 'acl-numbered':
        return _numberedAclCommand(original);
      case 'ip-access-list':
        _mode = _CliMode.configAcl;
        return _namedAclCommand(original);
      case 'dhcp-pool':
        if (_deviceType != 'router') {
          return const CliReply([
            '% CLI-authored DHCP pools are supported on simulated routers.',
          ]);
        }
        if (original.length != 4 ||
            !RegExp(r'^[A-Za-z0-9_.-]{1,64}$').hasMatch(original.last)) {
          return const CliReply([_invalidInput]);
        }
        _currentPoolName = original.last;
        _mode = _CliMode.configDhcp;
        return _setDhcpOption();
      case 'interface-range':
        if (!configMode) {
          return const CliReply([
            '% not in config mode - use "configure terminal" first',
          ]);
        }
        final expression = original.skip(2).join(' ');
        final ports = _resolveInterfaceRange(expression);
        if (ports == null) {
          return const CliReply([
            '% Invalid or unavailable interface range. Try Fa0/1 - 4.',
          ]);
        }
        _currentIface = expression;
        _currentIfaceIsRange = true;
        _interfaceRange = ports;
        _mode = _CliMode.configIf;
        return const CliReply([]);
      case 'acl-rule':
        return _storeConfigLine(original);
      case 'no-acl-rule':
        return _removeAclRuleCommand(original);
      case 'dhcp-network':
      case 'dhcp-default-router':
      case 'dhcp-dns-server':
      case 'dhcp-domain-name':
      case 'dhcp-lease':
        return _setDhcpOption(
          key: id.substring('dhcp-'.length),
          value: original.skip(1).join(' '),
        );
      case 'dhcp-option':
      case 'dhcp-no-option':
        final removeOption = id == 'dhcp-no-option';
        final number = int.tryParse(original[removeOption ? 2 : 1], radix: 10);
        if (number == null ||
            number < 1 ||
            number > 254 ||
            (removeOption
                ? original.length != 3
                : original[2].toLowerCase() != 'ip')) {
          return const CliReply([
            '% Use option <1-254> ip <address> [addresses] or no option <code>.',
          ]);
        }
        return _setDhcpOption(
          key: 'option $number',
          value: removeOption ? null : 'ip ' + original.skip(3).join(' '),
        );
      default:
        return CliReply([_unrecognized(original.first)]);
    }
  }

  /// The `ospf`/`static`/`connected` filter token of a route show, if any
  /// (prefix spellings included: `sh ip ro osp` filters to OSPF).
  String? _routeFilterOf(String argument) {
    for (final target in const ['ospf', 'static', 'connected']) {
      if (target.startsWith(argument)) return target;
    }
    return null;
  }

  /// GUI-only devices (AP/WLC/printer/phone/TV/IoT/...): the terminal exists
  /// but PT configures these through the GUI Config tab, so only version,
  /// running-config, ping, exit and help answer; anything else gets the
  /// GUI note instead of falling into the router shows.
  CliReply _handleGuiOnly(List<String> lower, List<String> original) {
    final res = _resolveLower(lower, _guiPatterns());
    if (res.ambiguous) return const CliReply([_ambiguous]);
    if (res.incomplete) return const CliReply([_incomplete]);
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
      case _CliMode.configVlan:
      case _CliMode.configRouter:
      case _CliMode.configLine:
      case _CliMode.configDhcp:
      case _CliMode.configAcl:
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
    final res = _resolveLower(lower, _hostPatterns());
    if (res.ambiguous) return const CliReply([_ambiguous]);
    if (res.incomplete) return const CliReply([_incomplete]);
    switch (res.id) {
      case 'help':
        return CliReply(_hostHelpLines());
      case 'ipconfig':
        if (lower.contains('/release')) return CliReply(_ipconfigRelease());
        if (lower.contains('/renew')) return CliReply(_ipconfigRenew());
        return CliReply(_ipconfigLines(all: lower.contains('/all')));
      case 'ping':
        return _ping(original, windows: true);
      case 'tracert':
        return _traceroute(original, windows: true);
      case 'arp':
        return CliReply(_hostArpLines());
      case 'nslookup':
        return CliReply(_nslookup(original));
      case 'netstat':
        return CliReply(_hostNetstat());
      case 'telnet':
        return _remoteShell(original, ssh: false);
      case 'ssh':
        return _remoteShell(original, ssh: true);
      case 'ftp':
        return _ftpCommand(original);
      case 'dir':
        return CliReply(_hostDir());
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
    final typed =
        intent.interfaceConfigFor(
          _canonicalDevice,
          _shortPortName(entry.display),
        ) ??
        intent.interfaceConfigFor(_canonicalDevice, entry.display);
    if (typed?.shutdown == true) {
      return (status: 'administratively down', protocol: 'down');
    }
    if (_validIp(entry.addr) != null) {
      return (status: 'up', protocol: 'up');
    }
    if (_routingTypes.contains(_deviceType)) {
      return (status: 'administratively down', protocol: 'down');
    }
    if (entry.linked) return (status: 'up', protocol: 'up');
    return (status: 'down', protocol: 'down');
  }

  /// The lower-cased session-config lines inside one interface block.
  List<String> _sessionLinesForIface(String iface) =>
      _ifaceSessionLines[_canonIface(iface)] ?? const [];

  // --- show commands -------------------------------------------------------

  /// FastEthernet ports a switch model carries: the -24/-48 in its model
  /// name when stated (2960-24TT -> 24), else 24.
  int _switchFastPortCount() {
    final model = (_deviceNode?.model ?? '').trim().toLowerCase();
    final match = RegExp(r'-(\d{1,2})').firstMatch(model);
    final parsed = int.tryParse(match?.group(1) ?? '');
    if (parsed != null && parsed > 0 && parsed <= 48) return parsed;
    return 24;
  }

  List<String> _fullSwitchPorts() => [
    for (var i = 1; i <= _switchFastPortCount(); i++) 'FastEthernet0/$i',
    'GigabitEthernet0/1',
    'GigabitEthernet0/2',
  ];

  List<String> _shortSwitchPorts() {
    final count = _switchFastPortCount();
    return [for (var i = 1; i <= count; i++) 'Fa0/$i', 'Gig0/1', 'Gig0/2'];
  }

  String _shortPortName(String display) {
    final d = display.trim();
    final lower = d.toLowerCase();
    if (lower.startsWith('fastethernet')) {
      return 'Fa${d.substring('fastethernet'.length)}';
    }
    if (lower.startsWith('gigabitethernet')) {
      return 'Gig${d.substring('gigabitethernet'.length)}';
    }
    if (lower.startsWith('gigabit')) {
      return 'Gig${d.substring('gigabit'.length)}';
    }
    return d;
  }

  /// Full IOS interface name for config displays and route egress columns:
  /// `Fa0/1` -> `FastEthernet0/1`, `Gi0/0` -> `GigabitEthernet0/0`.
  String _fullIfaceName(String display) {
    final d = display.trim();
    final lower = d.toLowerCase();
    if (lower.startsWith('fastethernet') ||
        lower.startsWith('gigabitethernet') ||
        lower.startsWith('tengigabitethernet') ||
        lower.startsWith('serial') ||
        lower.startsWith('ethernet') ||
        lower.startsWith('vlan') ||
        lower.startsWith('loopback') ||
        lower.startsWith('tunnel') ||
        lower.startsWith('port-channel')) {
      if (d.isEmpty) return d;
      return '${d[0].toUpperCase()}${d.substring(1)}';
    }
    if (lower.startsWith('fa')) return 'FastEthernet${d.substring(2)}';
    if (lower.startsWith('gi')) return 'GigabitEthernet${d.substring(2)}';
    if (lower.startsWith('te')) return 'TenGigabitEthernet${d.substring(2)}';
    if (lower.startsWith('se')) return 'Serial${d.substring(2)}';
    if (lower.startsWith('eth')) return 'Ethernet${d.substring(3)}';
    if (lower.startsWith('lo')) return 'Loopback${d.substring(2)}';
    if (lower.startsWith('po')) return 'Port-channel${d.substring(2)}';
    return d;
  }

  int _ifaceFamilyRank(String fullName) {
    final lower = fullName.toLowerCase();
    if (lower.startsWith('fastethernet')) return 1;
    if (lower.startsWith('gigabitethernet')) return 2;
    if (lower.startsWith('tengigabitethernet')) return 3;
    if (lower.startsWith('ethernet')) return 4;
    if (lower.startsWith('serial')) return 5;
    if (lower.startsWith('loopback')) return 7;
    if (lower.startsWith('port-channel')) return 8;
    if (lower.startsWith('vlan')) return 9;
    return 6;
  }

  static int _naturalCompare(String a, String b) {
    final ra = RegExp(
      r'\d+|\D+',
    ).allMatches(a).map((m) => m.group(0)!).toList();
    final rb = RegExp(
      r'\d+|\D+',
    ).allMatches(b).map((m) => m.group(0)!).toList();
    for (var i = 0; i < ra.length && i < rb.length; i++) {
      final na = int.tryParse(ra[i]);
      final nb = int.tryParse(rb[i]);
      final c = (na != null && nb != null)
          ? na.compareTo(nb)
          : ra[i].toLowerCase().compareTo(rb[i].toLowerCase());
      if (c != 0) return c;
    }
    return ra.length.compareTo(rb.length);
  }

  static int _ifaceOrder(String a, String b) {
    int rank(String s) {
      final l = s.toLowerCase();
      if (l.startsWith('fastethernet') || l.startsWith('fa')) return 0;
      if (l.startsWith('gigabit') || l.startsWith('gi')) return 1;
      if (l.startsWith('serial') || l.startsWith('se')) return 2;
      if (l.startsWith('vlan')) return 4;
      return 3;
    }

    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    return _naturalCompare(a, b);
  }

  List<String> _showInterfaceBrief() {
    const header =
        'Interface              IP-Address      OK? Method Status                Protocol';
    final device = _canonicalDevice;
    final existing = <String, _IfaceEntry>{
      for (final e in _interfaceEntries(device)) _canonIface(e.display): e,
    };
    final names = <String>[];
    if (_isSwitchLike) {
      names.addAll(_fullSwitchPorts());
      for (final e in existing.values) {
        if (!names.any((n) => _canonIface(n) == _canonIface(e.display))) {
          names.add(e.display);
        }
      }
    } else {
      names.addAll(existing.values.map((e) => e.display));
      names.sort(_ifaceOrder);
    }
    final rows = <String>[];
    for (final name in names) {
      final entry = existing[_canonIface(name)];
      final ip = entry == null ? null : _validIp(entry.addr);
      final state = entry != null
          ? _ifaceLineState(entry)
          : (status: 'down', protocol: 'down');
      final method = (_isSwitchLike || ip != null) ? 'manual' : 'unset';
      rows.add(
        '${name.padRight(23)}${(ip ?? 'unassigned').padRight(16)}'
        '${'YES'.padRight(4)}${method.padRight(7)}'
        '${state.status.padRight(22)}${state.protocol}',
      );
    }
    final addVlan1 =
        _isSwitchLike || (_routingTypes.contains(_deviceType) && !_isFirewall);
    if (addVlan1 && !names.any((n) => _canonIface(n) == _canonIface('Vlan1'))) {
      rows.add(
        '${'Vlan1'.padRight(23)}${'unassigned'.padRight(16)}'
        '${'YES'.padRight(4)}${(_isSwitchLike ? 'manual' : 'unset').padRight(7)}'
        '${'up'.padRight(22)}${_isSwitchLike ? 'up' : 'down'}',
      );
    }
    return [header, ...rows];
  }

  static const _routeCodesHeader = [
    'Codes: C - connected, S - static, I - IGRP, R - RIP, M - mobile, '
        'B - BGP',
    '       D - EIGRP, EX - EIGRP external, O - OSPF, IA - OSPF inter area',
    '       N1 - OSPF NSSA external type 1, N2 - OSPF NSSA external type 2',
    '       E1 - OSPF external type 1, E2 - OSPF external type 2, E - EGP',
    '       i - IS-IS, L1 - IS-IS level-1, L2 - IS-IS level-2, ia - IS-IS '
        'inter area',
    '       * - candidate default, U - per-user static route, o - ODR',
    '       P - periodic downloaded static route',
    '',
    'Gateway of last resort is not set',
    '',
  ];

  /// Simulated OSPF route age. Packet Tracer prints the adjacency age in
  /// the route row; the plan carries no clock, so the converged reference
  /// value is used, like the other simulated counters in this session.
  static const _simulatedOspfRouteAge = '01:10:33';

  int _classfulPrefix(String ip) {
    final first = int.tryParse(ip.split('.').first) ?? 0;
    if (first < 128) return 8;
    if (first < 192) return 16;
    return 24;
  }

  String _majorNetwork(String ip, int naturalPrefix) {
    final value = NetworkTools.ipToInt(ip) ?? 0;
    final mask = switch (naturalPrefix) {
      8 => 0xFF000000,
      16 => 0xFFFF0000,
      _ => 0xFFFFFF00,
    };
    return NetworkTools.intToIp(value & mask);
  }

  String? _egressIfaceTo(String device, String nextHop) {
    final d = device.toLowerCase();
    final n = nextHop.toLowerCase();
    for (final link in intent.links) {
      if (link.a.toLowerCase() == d && link.b.toLowerCase() == n) {
        return _fullIfaceName(link.aIf);
      }
      if (link.b.toLowerCase() == d && link.a.toLowerCase() == n) {
        return _fullIfaceName(link.bIf);
      }
    }
    return null;
  }

  List<String> _showIpRoute({String? filter, String? destination}) {
    final device = _canonicalDevice;
    final ownRows = [
      for (final r in _addressingFor(device))
        if (_validIp(r) != null &&
            intent.interfaceConfigFor(device, r.iface)?.shutdown != true)
          r,
    ];
    final ownSubnets = <String>{};
    final routes =
        <
          ({
            int netInt,
            int prefix,
            int order,
            String code,
            String network,
            String? iface,
            String? via,
            String? metric,
            String? age,
          })
        >[];
    var order = 0;
    for (final row in ownRows) {
      final info = NetworkTools.subnet(row.ipCidr);
      if (info == null) continue;
      final key = '${info.network}/${info.prefix}';
      if (!ownSubnets.add(key)) continue;
      routes.add((
        netInt: NetworkTools.ipToInt(info.network) ?? 0,
        prefix: info.prefix,
        order: order++,
        code: 'C',
        network: info.network,
        iface: _fullIfaceName(row.iface),
        via: null,
        metric: null,
        age: null,
      ));
    }

    final cfg = _typedInstanceFor(device);
    final combinedOspf =
        (cfg?.protocol ?? intent.routing).trim().toLowerCase() == 'ospf' &&
        (destination != null || LabStaticRoutes.hasMixedOspf(intent));
    final equalCostPaths =
        <String, Set<({String hop, String port, int cost})>>{};
    final learned = combinedOspf
        ? LabStaticRoutes.ospf(intent, device, equalCostPaths: equalCostPaths)
        : const <String, ({String hop, String port, int cost})>{};
    if (cfg != null) {
      for (final r in LabStaticRoutes.installed(intent, cfg)) {
        final key = '${r.prefix}/${r.prefixLength}';
        if (ownSubnets.contains(key) ||
            (learned.containsKey(key) &&
                (r.administrativeDistance ?? 1) >= 110)) {
          continue;
        }
        routes.add((
          netInt: NetworkTools.ipToInt(r.prefix)!,
          prefix: r.prefixLength,
          order: order++,
          code: 'S',
          network: r.prefix,
          iface: LabStaticRoutes.isDiscard(r.nextHop) ? 'Null0' : null,
          via: LabStaticRoutes.isDiscard(r.nextHop) ? null : r.nextHop,
          metric: '[${r.administrativeDistance ?? 1}/0]',
          age: null,
        ));
      }
    }

    for (final e in learned.entries) {
      final info = NetworkTools.subnet(e.key)!;
      if (ownSubnets.contains(e.key) ||
          routes.any(
            (r) => r.network == info.network && r.prefix == info.prefix,
          )) {
        continue;
      }
      for (final path in equalCostPaths[e.key] ?? {e.value}) {
        routes.add((
          netInt: NetworkTools.ipToInt(info.network)!,
          prefix: info.prefix,
          order: order++,
          code: 'O',
          network: info.network,
          iface: _fullIfaceName(path.port),
          via: path.hop,
          metric: '[110/${path.cost}]',
          age: _simulatedOspfRouteAge,
        ));
      }
    }
    // Remote subnets are only a router/firewall's to hold, and only when
    // the plan declares routing: OSPF -> O, static -> S (EIGRP/BGP/RIP get
    // their PT letters). `none` declares no routes, so none are invented.
    if (_routingTypes.contains(_typeOf(device))) {
      final label = switch ((cfg?.protocol ?? intent.routing)
          .trim()
          .toLowerCase()) {
        'ospf' => 'O',
        'static' => 'S',
        'eigrp' => 'D',
        'bgp' => 'B',
        'rip' => 'R',
        _ => null,
      };
      if (destination == null &&
          label != null &&
          !combinedOspf &&
          !(label == 'S' && cfg != null)) {
        final (reachableLower, parent, canonicalOf) = _bfsFrom(device);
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
          final info = subnetInfoByKey[key]!;
          final ownerLower = ownerBySubnet[key]!.toLowerCase();
          final nextHop = _nextHopName(ownerLower, parent, canonicalOf, device);
          final via =
              _sharedSubnetIp(fromRows: ownRows, nextHop: nextHop) ?? nextHop;
          routes.add((
            netInt: NetworkTools.ipToInt(info.network) ?? 0,
            prefix: info.prefix,
            order: order++,
            code: label,
            network: info.network,
            iface: label == 'O' ? _egressIfaceTo(device, nextHop) : null,
            via: via,
            metric: switch (label) {
              'O' => '[110/2]',
              'S' => '[1/0]',
              _ => null,
            },
            age: label == 'O' ? _simulatedOspfRouteAge : null,
          ));
        }
      }
    }

    if (destination != null) {
      final selection = routes
          .where(
            (r) =>
                NetworkTools.contains('${r.network}/${r.prefix}', destination),
          )
          .toList();
      const scope =
          'NetBuilder offline route lookup; live forwarding is not verified.';
      if (selection.isEmpty) {
        return [scope, '% No matching route in the modeled table.'];
      }
      final longest = selection
          .map((r) => r.prefix)
          .reduce((a, b) => a > b ? a : b);
      final best = selection.where((r) => r.prefix == longest).toList();
      final first = best.first;
      final protocol = switch (first.code) {
        'C' => 'connected',
        'O' => 'ospf',
        'S' => 'static',
        _ => 'modeled',
      };
      return [
        scope,
        'Routing entry for ${first.network}/${first.prefix}',
        '  Known via "$protocol"',
        '  Routing Descriptor Blocks:',
        for (var index = 0; index < best.length; index++) ...[
          '  ${index == 0 ? "*" : " "} ${best[index].via ?? "directly connected, via ${best[index].iface}"}',
          '      Route metric is ${best[index].metric?.split("/").last.replaceAll("]", "") ?? "0"}, traffic share count is 1',
        ],
      ];
    }
    routes.sort((a, b) {
      final byNet = a.netInt.compareTo(b.netInt);
      if (byNet != 0) return byNet;
      final byPrefix = a.prefix.compareTo(b.prefix);
      return byPrefix != 0 ? byPrefix : a.order.compareTo(b.order);
    });
    final keep = filter == null
        ? null
        : switch (filter) {
            'ospf' => {'O'},
            'static' => {'S'},
            'connected' => {'C'},
            _ => const <String>{},
          };
    final lines = <String>[..._routeCodesHeader];
    String row(
      ({
        int netInt,
        int prefix,
        int order,
        String code,
        String network,
        String? iface,
        String? via,
        String? metric,
        String? age,
      })
      r, {
      required bool subnetted,
    }) {
      final target = subnetted ? r.network : '${r.network}/${r.prefix}';
      final gap = subnetted ? '       ' : '    ';
      if (r.code == 'C') {
        return '${r.code}$gap$target is directly connected, '
            '${r.iface ?? ''}';
      }
      final metric = r.metric == null
          ? ''
          : ' ${r.metric} via ${r.via ?? r.iface}';
      if (r.age != null) {
        return '${r.code}$gap$target$metric, ${r.age}, ${r.iface ?? ''}';
      }
      return '${r.code}$gap$target$metric'.trimRight();
    }

    var i = 0;
    while (i < routes.length) {
      final route = routes[i];
      final natural = _classfulPrefix(route.network);
      final subnetted = route.prefix > natural;
      if (subnetted) {
        final major = _majorNetwork(route.network, natural);
        final group =
            <
              ({
                int netInt,
                int prefix,
                int order,
                String code,
                String network,
                String? iface,
                String? via,
                String? metric,
                String? age,
              })
            >[];
        while (i < routes.length) {
          final next = routes[i];
          final nextNatural = _classfulPrefix(next.network);
          if (next.prefix <= nextNatural ||
              _majorNetwork(next.network, nextNatural) != major) {
            break;
          }
          group.add(next);
          i++;
        }
        final visible = [
          for (final r in group)
            if (keep == null || keep.contains(r.code)) r,
        ];
        if (visible.isEmpty) continue;
        final minPrefix = group
            .map((r) => r.prefix)
            .reduce((a, b) => a < b ? a : b);
        final headerNet = group.length == 1
            ? '${group.first.network}/${group.first.prefix}'
            : '$major/$minPrefix';
        lines.add('     $headerNet is subnetted, ${group.length} subnets');
        for (final r in visible) {
          lines.add(row(r, subnetted: true));
        }
      } else {
        i++;
        if (keep == null || keep.contains(route.code)) {
          lines.add(row(route, subnetted: false));
        }
      }
    }
    return lines;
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

  Map<int, String> _sessionVlans() {
    final sessionVlans = <int, String>{};
    int? current;
    for (final line in _sessionConfig) {
      final t = line.trim();
      final match = RegExp(r'^vlan\s+(\d+)$').firstMatch(t);
      if (match != null) {
        current = int.tryParse(match.group(1)!);
        if (current != null) sessionVlans.putIfAbsent(current, () => '');
        continue;
      }
      if (current != null && t.toLowerCase().startsWith('name ')) {
        sessionVlans[current] = t.substring('name '.length).trim();
      }
    }
    return sessionVlans;
  }

  Map<String, int> _sessionAccessVlans() {
    final out = <String, int>{};
    String? current;
    for (final line in _sessionConfig) {
      final t = line.trim();
      final head = RegExp(r'^interface\s+(\S+)$').firstMatch(t);
      if (head != null) {
        current = _canonIface(head.group(1)!);
        continue;
      }
      if (current != null) {
        final m = RegExp(
          r'^switchport access vlan\s+(\d+)$',
        ).firstMatch(t.toLowerCase());
        if (m != null) out[current] = int.parse(m.group(1)!);
      }
    }
    return out;
  }

  /// The VLAN table rows in Packet Tracer's layout: the default VLAN 1
  /// carries every switch port, the static 1002-1005 defaults follow, and
  /// declared/session/typed VLANs appear in id order.
  List<String> _vlanTableLines() {
    final device = _canonicalDevice;
    final sessionVlans = _sessionVlans();
    final sessionAccess = _sessionAccessVlans();
    final typedIds = <int>{};
    final portsByVlan = <int, List<String>>{};
    for (final short in _shortSwitchPorts()) {
      final canon = _canonIface(short);
      final typedVlan = intent.interfaceConfigFor(device, short)?.accessVlan;
      final vlan = typedVlan ?? sessionAccess[canon] ?? 1;
      if (typedVlan != null) typedIds.add(typedVlan);
      portsByVlan.putIfAbsent(vlan, () => []).add(short);
    }
    final planVlans = intent.vlans.toSet();
    final dynamicIds = <int>{
      1,
      ...planVlans,
      ...sessionVlans.keys,
      ...typedIds,
    }.where((id) => id > 0 && id < 1002).toList()..sort();
    final ids = [...dynamicIds, 1002, 1003, 1004, 1005];
    const staticNames = {
      1: 'default',
      1002: 'fddi-default',
      1003: 'token-ring-default',
      1004: 'fddinet-default',
      1005: 'trnet-default',
    };
    final lines = <String>[
      'VLAN Name                             Status    Ports',
      '---- -------------------------------- --------- -------------------------------',
    ];
    for (final id in ids) {
      final name = id == 1
          ? 'default'
          : staticNames[id] ?? sessionVlans[id] ?? '';
      final ports = id >= 1002
          ? const <String>[]
          : (portsByVlan[id] ?? const <String>[]);
      final prefix =
          '${id.toString().padRight(5)}${name.padRight(33)}${'active'.padRight(10)}';
      if (ports.isEmpty) {
        lines.add(prefix);
      } else {
        for (var i = 0; i < ports.length; i += 4) {
          final chunk = ports
              .sublist(i, math.min(i + 4, ports.length))
              .join(', ');
          lines.add(i == 0 ? '$prefix$chunk' : '${' ' * 48}$chunk');
        }
      }
    }
    return lines;
  }

  List<String> _showVlanBrief() {
    if (!_isSwitchLike) {
      return const ['% show vlan brief is solely for switches'];
    }
    return ['', ..._vlanTableLines()];
  }

  List<String> _showVlanFull() {
    if (!_isSwitchLike) {
      return const ['% show vlan is solely for switches'];
    }
    return [
      '',
      ..._vlanTableLines(),
      '',
      'VLAN Type  SAID       MTU   Parent RingNo BridgeNo Stp  BrdgMode Trans1 Trans2',
      '---- ----- ---------- ----- ------ ------ -------- ---- -------- ------ ------',
      '1    enet  100001     1500  -      -      -        -    -        0      0',
      '1002 fddi  101002     1500  -      -      -        -    -        0      0   ',
      '1003 tr    101003     1500  -      -      -        -    -        0      0   ',
      '1004 fdnet 101004     1500  -      -      -        ieee -        0      0   ',
      '1005 trnet 101005     1500  -      -      -        ibm  -        0      0   ',
      '',
      'VLAN Type  SAID       MTU   Parent RingNo BridgeNo Stp  BrdgMode Trans1 Trans2',
      '---- ----- ---------- ----- ------ ------ -------- ---- -------- ------ ------',
      '',
      'Remote SPAN VLANs',
      '------------------------------------------------------------------------------',
      '',
      'Primary Secondary Type              Ports',
      '------- --------- ----------------- ------------------------------------------',
    ];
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

  CliReply _setPassive(List<String> words) {
    if (_routerProtocol != 'ospf') return _storeConfigLine(words);
    final no = words.first.toLowerCase() == 'no';
    if (words.length != (no ? 3 : 2)) return const CliReply([_invalidInput]);
    final iface = words.last.toLowerCase() == 'default'
        ? 'default'
        : words.last;
    if (iface != 'default' &&
        !_interfaceEntries(_canonicalDevice).any(
          (e) =>
              NetworkIntent.ifaceKey(e.display) ==
              NetworkIntent.ifaceKey(iface),
        )) {
      return const CliReply(['% Unknown interface in this plan']);
    }
    final existing = _typedInstanceFor(_canonicalDevice)!;
    final policy = Map.of(existing.ospfPassive)
      ..removeWhere(
        (k, v) => NetworkIntent.ifaceKey(k) == NetworkIntent.ifaceKey(iface),
      );
    if (iface == 'default') {
      if (!no) policy[iface] = true;
    } else if (!no || policy['default'] == true) {
      policy[iface] = !no;
    }
    return _withUpdatedIntent(
      const [],
      _withInstance(_canonicalDevice, existing.copyWith(ospfPassive: policy)),
    );
  }

  List<String> _showOspfNeighbor() {
    const header =
        'Neighbor ID     Pri   State           Dead Time   Address         '
        'Interface';
    if (!_ospfRunning) {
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
      final disabled =
          intent.ospfAdjacencyBlock(device, localIface) ??
          intent.ospfAdjacencyBlock(remote, remoteIface);
      if (disabled != null) {
        mismatches.add('% OSPF: no adjacency - $disabled');
        continue;
      }
      final localArea = _ospfAreaFor(device, localIface, localAddr);
      final remoteArea = _ospfAreaFor(remote, remoteIface, remoteAddr);
      if (localArea == null || remoteArea == null) continue;
      if (localArea != remoteArea) {
        mismatches.add(
          '% OSPF: no adjacency - area mismatch on $localIface '
          '($localArea vs $remoteArea)',
        );
        continue;
      }
      // Deterministic 2-router rule (PT's highest router-id wins): the
      // higher addressed IP (string compare, per spec) is the DR.
      final state = remoteIp.compareTo(localIp) > 0 ? 'FULL/DR' : 'FULL/BDR';
      final remoteId = _ospfRouterIdOf(remote) ?? remoteIp;
      final ifaceName = _fullIfaceName(localIface);
      rows.add((
        ip: remoteIp,
        iface: ifaceName,
        line:
            '${remoteId.padRight(18)}${'1'.padRight(4)}'
            '${state.padRight(16)}${'00:00:35'.padRight(12)}'
            '${remoteIp.padRight(16)}$ifaceName',
      ));
    }
    rows.sort((a, b) {
      final byIp = a.ip.compareTo(b.ip);
      return byIp != 0 ? byIp : a.iface.compareTo(b.iface);
    });
    mismatches.sort();
    final lines = ['', '', header, for (final r in rows) r.line, ...mismatches];
    if (rows.isEmpty) lines.add('% OSPF: no neighbors');
    return lines;
  }

  // --- OSPF protocol shows ---------------------------------------------------
  //
  // Packet Tracer's layouts (R1.json `show ip protocols`, `show ip ospf`,
  // `show ip ospf interface`, `show ip ospf database` and
  // `show ip ospf border-routers`), answered from the plan's routing
  // declaration, addressed interfaces and direct OSPF adjacencies. The
  // plan has no OSPF process id, areas beyond the backbone, LSA ages or
  // SPF counters, so the process id is Packet Tracer's default 1, every
  // interface sits in area 0, runtime counters Packet Tracer would print
  // (hello-due countdowns, flood queues, SPF executions, LSA checksums'
  // sums) are omitted rather than invented, and the per-LSA sequence and
  // checksum fields are deterministic simulated values from the router
  // id, in the same documented way as the simulated MACs above. The
  // router id follows the IOS selection rule the captures show: the
  // numerically highest addressed IPv4 of the router.

  static const _ospfProcessId = 1;

  bool get _ospfRunning =>
      (_typedInstanceFor(_canonicalDevice)?.protocol ?? intent.routing)
          .trim()
          .toLowerCase() ==
      'ospf';

  int? _ospfAreaFor(String node, String iface, InterfaceAddr address) {
    final cfg = _typedInstanceFor(node);
    if ((cfg?.protocol ?? intent.routing).trim().toLowerCase() != 'ospf') {
      return null;
    }
    if (cfg == null) return 0;
    final key = _canonIface(iface);
    for (final entry in cfg.ospfInterfaceAreas.entries) {
      if (_canonIface(entry.key) == key) return entry.value;
    }
    final ip = NetworkTools.ipToInt(address.ipCidr.split('/').first);
    for (final raw in cfg.networks) {
      final words = raw.trim().toLowerCase().split(RegExp(r'\s+'));
      if (words.length != 4 || words[2] != 'area' || ip == null) continue;
      final base = NetworkTools.ipToInt(words[0]);
      final wildcard = NetworkTools.ipToInt(words[1]);
      final area = int.tryParse(words[3]) ?? NetworkTools.ipToInt(words[3]);
      if (base == null || wildcard == null || area == null) continue;
      final mask = 0xffffffff ^ wildcard;
      if ((ip & mask) == (base & mask)) return area;
    }
    final areas = cfg.ospfAreas.toSet();
    if (cfg.ospfInterfaceAreas.isNotEmpty ||
        cfg.networks.isNotEmpty ||
        areas.length > 1) {
      return null;
    }
    return areas.firstOrNull ?? 0;
  }

  static const _ospfNotRunning =
      '% OSPF is not running on this device in this plan';

  String? _ospfRouterIdOf(String node) {
    String? best;
    var bestInt = -1;
    for (final row in _addressingFor(node)) {
      final ip = _validIp(row);
      if (ip == null) continue;
      final value = NetworkTools.ipToInt(ip) ?? -1;
      if (value > bestInt) {
        bestInt = value;
        best = ip;
      }
    }
    return best;
  }

  /// Direct OSPF adjacencies of this device: a cabled routing-type peer
  /// addressed on the far end of the same link, in the same subnet (the
  /// same rule [_showOspfNeighbor] forms FULL adjacencies by).
  List<
    ({
      String node,
      String localIface,
      String localIp,
      String remoteIp,
      String routerId,
    })
  >
  _ospfAdjacencies() {
    final device = _canonicalDevice;
    final rows =
        <
          ({
            String node,
            String localIface,
            String localIp,
            String remoteIp,
            String routerId,
          })
        >[];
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
      if (localIp == null || remoteIp == null || localAddr == null) continue;
      if (!NetworkTools.sameSubnet(localAddr.ipCidr, remoteAddr!.ipCidr)) {
        continue;
      }
      final localArea = _ospfAreaFor(device, localIface, localAddr);
      if (intent.ospfAdjacencyBlock(device, localIface) != null ||
          intent.ospfAdjacencyBlock(remote, remoteIface) != null ||
          localArea == null ||
          localArea != _ospfAreaFor(remote, remoteIface, remoteAddr)) {
        continue;
      }
      final routerId = _ospfRouterIdOf(remote);
      if (routerId == null) continue;
      rows.add((
        node: remote,
        localIface: localIface,
        localIp: localIp,
        remoteIp: remoteIp,
        routerId: routerId,
      ));
    }
    rows.sort((a, b) {
      final byIface = a.localIface.compareTo(b.localIface);
      return byIface != 0 ? byIface : a.remoteIp.compareTo(b.remoteIp);
    });
    return rows;
  }

  static int _fnv1a(String seed) {
    var h = 0x811c9dc5;
    for (final c in seed.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h;
  }

  String _simulatedLsaSeq(String seed) =>
      '0x${(1 + (_fnv1a('$seed|seq') & 0x7)).toRadixString(16).padLeft(8, '0')}';

  String _simulatedLsaChecksum(String seed) =>
      '0x${(_fnv1a('$seed|sum') & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  /// The LSDB rows this plan can state: one router LSA per OSPF router
  /// (this device and its adjacent routers, link count = its addressed
  /// interfaces) and one network LSA per segment that has an adjacency
  /// (link id = the elected DR's interface address, as in the capture,
  /// which lists no network LSA for neighbour-less segments). Election
  /// follows the string-compare rule [_showOspfNeighbor] documents.
  ({
    List<({String id, int linkCount})> routers,
    List<({String linkId, String adv})> nets,
  })
  _ospfDatabaseRows() {
    final device = _canonicalDevice;
    final ownId = _ospfRouterIdOf(device) ?? '0.0.0.0';
    final adjacencies = _ospfAdjacencies();
    final routerNodeById = <String, String>{ownId: device};
    for (final a in adjacencies) {
      routerNodeById.putIfAbsent(a.routerId, () => a.node);
    }
    final routers = [
      for (final entry in routerNodeById.entries)
        (
          id: entry.key,
          linkCount: _addressingFor(
            entry.value,
          ).where((r) => _validIp(r) != null).length,
        ),
    ]..sort((a, b) => a.id.compareTo(b.id));

    final nets = <({String linkId, String adv})>[];
    final seenIfaces = <String>{};
    for (final entry in _interfaceEntries(device)) {
      if (_validIp(entry.addr) == null) continue;
      if (!seenIfaces.add(_canonIface(entry.display))) continue;
      final onIface = [
        for (final a in adjacencies)
          if (_canonIface(a.localIface) == _canonIface(entry.display)) a,
      ];
      if (onIface.isEmpty) continue;
      final candidates = [
        (id: ownId, ip: _validIp(entry.addr)!),
        for (final a in onIface) (id: a.routerId, ip: a.remoteIp),
      ]..sort((a, b) => b.id.compareTo(a.id));
      nets.add((linkId: candidates.first.ip, adv: candidates.first.id));
    }
    return (routers: routers, nets: nets);
  }

  List<String> _showIpProtocols() {
    final proto = intent.routing.trim().toLowerCase();
    if (proto != 'ospf') {
      // No process parameters are known for the other declared protocols
      // (the plan carries no AS/process for them), so only the protocol
      // name is stated; with static routing or none there is no routing
      // protocol process at all and Packet Tracer prints nothing.
      if (proto == 'rip' || proto == 'eigrp' || proto == 'bgp') {
        return ['Routing Protocol is "$proto"'];
      }
      return const [];
    }
    final device = _canonicalDevice;
    final routerId = _ospfRouterIdOf(device);
    final networks = <({int netInt, String line})>[];
    final seenNetworks = <String>{};
    for (final row in _addressingFor(device)) {
      if (_validIp(row) == null) continue;
      final info = NetworkTools.subnet(row.ipCidr);
      if (info == null) continue;
      if (!seenNetworks.add('${info.network}/${info.prefix}')) continue;
      final wildcard = NetworkTools.intToIp(
        (NetworkTools.ipToInt(info.broadcast) ?? 0) ^
            (NetworkTools.ipToInt(info.network) ?? 0),
      );
      networks.add((
        netInt: NetworkTools.ipToInt(info.network) ?? 0,
        line: '    ${info.network} $wildcard area 0',
      ));
    }
    networks.sort((a, b) => a.netInt.compareTo(b.netInt));
    final sources = <String>{
      ?routerId,
      for (final a in _ospfAdjacencies()) a.routerId,
    }.toList()..sort();
    return [
      '',
      'Routing Protocol is "ospf $_ospfProcessId"',
      '  Outgoing update filter list for all interfaces is not set ',
      '  Incoming update filter list for all interfaces is not set ',
      if (routerId != null) '  Router ID $routerId',
      '  Number of areas in this router is 1. 1 normal 0 stub 0 nssa',
      '  Maximum path: 4',
      '  Routing for Networks:',
      for (final n in networks) n.line,
      '  Routing Information Sources:  ',
      '    Gateway         Distance      Last Update ',
      // Simulated last-update clock: the reference converged session shows
      // the first source at 00:10:19 and each later source one second on.
      for (final (index, s) in sources.indexed)
        '    ${s.padRight(21)}110      '
            '00:10:${(19 + index).toString().padLeft(2, '0')}',
      '  Distance: (default is 110)',
    ];
  }

  List<String> _showOspfProcess() {
    if (!_ospfRunning) return const [_ospfNotRunning];
    final routerId = _ospfRouterIdOf(_canonicalDevice) ?? '0.0.0.0';
    final database = _ospfDatabaseRows();
    final lsaCount = database.routers.length + database.nets.length;
    final ifaceCount = _addressingFor(
      _canonicalDevice,
    ).where((r) => _validIp(r) != null).length;
    // Sum of the simulated LSAs' checksums, in the 24-bit PT spelling.
    var checksumSum = 0;
    for (final r in database.routers) {
      checksumSum +=
          int.tryParse(_simulatedLsaChecksum(r.id).substring(2), radix: 16) ??
          0;
    }
    for (final n in database.nets) {
      checksumSum +=
          int.tryParse(
            _simulatedLsaChecksum(n.linkId).substring(2),
            radix: 16,
          ) ??
          0;
    }
    final checksumText = (checksumSum & 0xFFFFFF)
        .toRadixString(16)
        .padLeft(6, '0');
    return [
      ' Routing Process "ospf $_ospfProcessId" with ID $routerId',
      ' Supports only single TOS(TOS0) routes',
      ' Supports opaque LSA',
      ' SPF schedule delay 5 secs, Hold time between two SPFs 10 secs',
      ' Minimum LSA interval 5 secs. Minimum LSA arrival 1 secs',
      ' Number of external LSA 0. Checksum Sum 0x000000',
      ' Number of opaque AS LSA 0. Checksum Sum 0x000000',
      ' Number of DCbitless external and opaque AS LSA 0',
      ' Number of DoNotAge external and opaque AS LSA 0',
      ' Number of areas in this router is 1. 1 normal 0 stub 0 nssa',
      ' External flood list length 0',
      '    Area BACKBONE(0)',
      '        Number of interfaces in this area is $ifaceCount',
      '        Area has no authentication',
      '        SPF algorithm executed ${lsaCount + 2} times',
      '        Area ranges are',
      '        Number of LSA $lsaCount. Checksum Sum 0x$checksumText',
      '        Number of opaque link LSA 0. Checksum Sum 0x000000',
      '        Number of DCbitless LSA 0',
      '        Number of indication LSA 0',
      '        Number of DoNotAge LSA 0',
      '        Flood list length 0',
    ];
  }

  List<String> _showOspfInterface() {
    if (!_ospfRunning) return const [_ospfNotRunning];
    final device = _canonicalDevice;
    final ownId = _ospfRouterIdOf(device) ?? '0.0.0.0';
    final adjacencies = _ospfAdjacencies();
    final entries = [
      for (final e in _interfaceEntries(device))
        if (_validIp(e.addr) != null) e,
    ];
    if (entries.isEmpty) {
      return const [
        '% OSPF: no addressed interfaces on this device in this plan',
      ];
    }
    final lines = <String>[''];
    for (final (entryIndex, entry) in entries.indexed) {
      final ip = _validIp(entry.addr)!;
      final prefix = NetworkTools.parseCidr(entry.addr!.ipCidr)?.$2 ?? 24;
      final area = _ospfAreaFor(device, entry.display, entry.addr!);
      if (area == null) continue;
      final blocked = intent.ospfAdjacencyBlock(device, entry.display);
      if (blocked != null) {
        lines.addAll([
          '${entry.display}: $blocked',
          '  Internet address is $ip/$prefix, Area $area',
          '  No Hellos sent',
          '  Neighbor Count is 0, Adjacent neighbor count is 0',
        ]);
        continue;
      }
      final onIface = [
        for (final a in adjacencies)
          if (_canonIface(a.localIface) == _canonIface(entry.display)) a,
      ];
      final candidates = [
        (id: ownId, ip: ip),
        for (final a in onIface) (id: a.routerId, ip: a.remoteIp),
      ]..sort((a, b) => b.id.compareTo(a.id));
      final dr = candidates.first;
      final bdr = candidates.length > 1 ? candidates[1] : null;
      final state = ownId == dr.id
          ? 'DR'
          : (bdr != null && ownId == bdr.id ? 'BDR' : 'DROTHER');
      final lineState = _ifaceLineState(entry);
      final networkType = _hwTypeOf(entry.display) == 'Serial'
          ? 'POINT-TO-POINT'
          : 'BROADCAST';
      lines.addAll([
        '${entry.display} is ${lineState.status}, line protocol is '
            '${lineState.protocol}',
        '  Internet address is $ip/$prefix, Area $area',
        '  Process ID $_ospfProcessId, Router ID $ownId, Network Type '
            '$networkType, Cost: 1',
        '  Transmit Delay is 1 sec, State $state, Priority 1',
        '  Designated Router (ID) ${dr.id}, Interface address ${dr.ip}',
        if (bdr == null)
          '  No backup designated router on this network'
        else
          '  Backup Designated Router (ID) ${bdr.id}, '
              'Interface address ${bdr.ip}',
        '  Timer intervals configured, Hello 10, Dead 40, Wait 40, '
            'Retransmit 5',
        // Simulated hello countdown and flood-queue counters, indexed from
        // the first interface in PT's converged-state layout.
        '    Hello due in 00:00:${(entryIndex + 5).toString().padLeft(2, '0')}',
        '  Index ${entryIndex + 1}/${entryIndex + 1}, flood queue length 0',
        '  Next 0x0(0)/0x0(0)',
        '  Last flood scan length is 1, maximum is 1',
        '  Last flood scan time is 0 msec, maximum is 0 msec',
        '  Neighbor Count is ${onIface.length}, Adjacent neighbor count is '
            '${onIface.length}',
        for (final a in onIface)
          '    Adjacent with neighbor ${a.routerId}'
              '${a.routerId == dr.id
                  ? '  (Designated Router)'
                  : a.routerId == bdr?.id
                  ? '  (Backup Designated Router)'
                  : ''}',
        '  Suppress hello for 0 neighbor(s)',
      ]);
    }
    return lines;
  }

  List<String> _showOspfDatabase() {
    if (!_ospfRunning) return const [_ospfNotRunning];
    final routerId = _ospfRouterIdOf(_canonicalDevice) ?? '0.0.0.0';
    final typed = _typedInstanceFor(_canonicalDevice);
    final configuredAreas = {
      ...?typed?.ospfAreas,
      ...?typed?.ospfInterfaceAreas.values,
    };
    if (configuredAreas.any((area) => area != 0)) {
      final ordered = configuredAreas.toList()..sort();
      return [
        'Simulated OSPF areas: ${ordered.join(', ')}',
        'LSA database details are modeled only for backbone-only labs.',
        'Use show ip ospf interface and show ip ospf neighbor for this plan.',
      ];
    }
    final database = _ospfDatabaseRows();
    String row(String linkId, String adv, int? linkCount) =>
        '${linkId.padRight(16)}${adv.padRight(16)}'
        '${'-'.padRight(12)}'
        '${_simulatedLsaSeq(linkId).padRight(11)}'
        '${_simulatedLsaChecksum(linkId).padRight(9)}'
        '${linkCount ?? ''}';
    return [
      '            OSPF Router with ID ($routerId) '
          '(Process ID $_ospfProcessId)',
      '',
      '                Router Link States (Area 0)',
      '',
      'Link ID         ADV Router      Age         Seq#       Checksum Link count',
      for (final r in database.routers) row(r.id, r.id, r.linkCount),
      '',
      '                Net Link States (Area 0)',
      'Link ID         ADV Router      Age         Seq#       Checksum',
      for (final n in database.nets) row(n.linkId, n.adv, null),
    ];
  }

  List<String> _showOspfBorderRouters() {
    if (!_ospfRunning) return const [_ospfNotRunning];
    // The plan models a single backbone area with no ABR/ASBR role, so
    // the table is empty - Packet Tracer's own empty-section output for
    // this command (R1.json), process header and Codes legend only.
    return [
      'OSPF Process $_ospfProcessId internal Routing Table',
      '',
      'Codes: i - Intra-area route, I - Inter-area route',
    ];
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
    if (_deviceType == 'router') return _ptRouterRunningConfig();
    return _withSessionConfig(_baseRunningConfig());
  }

  /// Router running-config in Packet Tracer's layout: the IOS 12.4 router
  /// skeleton (version, no service timestamps, ip cef, ipv6 cef, spanning
  /// tree, physical interfaces with duplex/speed auto, Vlan1, routing
  /// process, ip classless, flow-export, line blocks) and the session's
  /// typed configuration lines preserved before `end`.
  List<String> _ptRouterRunningConfig() {
    final interfaces = <({String name, String display, InterfaceAddr? addr})>[
      for (final e in _interfaceEntries(_canonicalDevice))
        (name: _fullIfaceName(e.display), display: e.display, addr: e.addr),
    ];
    if (!interfaces.any((e) => _canonIface(e.name) == _canonIface('Vlan1'))) {
      interfaces.add((name: 'Vlan1', display: 'Vlan1', addr: null));
    }
    interfaces.sort((a, b) {
      final byFamily = _ifaceFamilyRank(
        a.name,
      ).compareTo(_ifaceFamilyRank(b.name));
      return byFamily != 0 ? byFamily : _naturalCompare(a.name, b.name);
    });

    final body = <String>[
      '!',
      'version 12.4',
      'no service timestamps log datetime msec',
      'no service timestamps debug datetime msec',
      'no service password-encryption',
      '!',
      'hostname $_hostname',
      for (var i = 0; i < 8; i++) '!',
      'ip cef',
      'no ipv6 cef',
      for (var i = 0; i < 14; i++) '!',
      'spanning-tree mode pvst',
      for (var i = 0; i < 6; i++) '!',
    ];

    for (final entry in interfaces) {
      final typed =
          intent.interfaceConfigFor(
            _canonicalDevice,
            _shortPortName(entry.display),
          ) ??
          intent.interfaceConfigFor(_canonicalDevice, entry.display);
      final ip = entry.addr == null ? null : _validIp(entry.addr);
      final isVlan = _canonIface(entry.name) == _canonIface('Vlan1');
      final lines = <String>[];
      void addLine(String line) {
        if (!lines.contains(line)) lines.add(line);
      }

      if (ip != null) {
        final prefix = NetworkTools.parseCidr(entry.addr!.ipCidr)?.$2 ?? 24;
        addLine(' ip address $ip ${NetworkTools.prefixToMask(prefix)}');
      } else {
        addLine(' no ip address');
      }
      if (entry.addr?.ip6Cidr != null) {
        addLine(' ipv6 address ${entry.addr!.ip6Cidr}');
      }
      final description = typed?.description?.trim();
      if (description != null && description.isNotEmpty) {
        addLine(' description $description');
      }
      for (final line in _sessionLinesForIface(entry.display)) {
        if (line.startsWith('ip address ') ||
            line.startsWith('description ') ||
            line == 'exit' ||
            line == 'no shutdown') {
          continue;
        }
        addLine(' $line');
      }
      if (!isVlan) {
        if (!lines.any((l) => l.trim().startsWith('duplex '))) {
          addLine(' duplex auto');
        }
        if (!lines.any((l) => l.trim().startsWith('speed '))) {
          addLine(' speed auto');
        }
      }
      body.add('interface ${entry.name}');
      body.addAll(lines);
      body.add('!');
    }

    final policy =
        _typedInstanceFor(_canonicalDevice)?.ospfPassive ??
        const <String, bool>{};
    final passiveLines = [
      if (policy['default'] == true) ' passive-interface default',
      for (final e in policy.entries.where((e) => e.key != 'default'))
        ' ${e.value ? '' : 'no '}passive-interface ${e.key}',
    ];
    final hasSessionOspf = _sessionConfig.any(
      (l) => l.trim().toLowerCase().startsWith('router ospf'),
    );
    if (_ospfRunning && !hasSessionOspf) {
      final networks = <({int netInt, String line})>[];
      final seen = <String>{};
      for (final row in _addressingFor(_canonicalDevice)) {
        final ip = _validIp(row);
        if (ip == null) continue;
        final info = NetworkTools.subnet(row.ipCidr);
        if (info == null) continue;
        final key = '${info.network}/${info.prefix}';
        if (!seen.add(key)) continue;
        final wildcard = NetworkTools.intToIp(
          (NetworkTools.ipToInt(info.broadcast) ?? 0) ^
              (NetworkTools.ipToInt(info.network) ?? 0),
        );
        networks.add((
          netInt: NetworkTools.ipToInt(info.network) ?? 0,
          line: ' network ${info.network} $wildcard area 0',
        ));
      }
      networks.sort((a, b) => a.netInt.compareTo(b.netInt));
      body.add(
        'router ospf ${_typedInstanceFor(_canonicalDevice)?.processId ?? 1}',
      );
      body.add(' log-adjacency-changes');
      body.addAll(passiveLines);
      for (final n in networks) {
        body.add(n.line);
      }
      body.add('!');
    }

    for (final r
        in _typedInstanceFor(_canonicalDevice)?.ipv6StaticRoutes ??
            const <StaticRouteConfig>[]) {
      body.add(
        'ipv6 route ${r.prefix}/${r.prefixLength} ${r.nextHop}${r.administrativeDistance == null ? '' : ' ${r.administrativeDistance}'}',
      );
    }
    for (final r
        in _typedInstanceFor(_canonicalDevice)?.staticRoutes ??
            const <StaticRouteConfig>[]) {
      final destination = r.displayPrefixInCidr
          ? '${r.prefix}/${r.prefixLength}'
          : '${r.prefix} ${NetworkTools.prefixToMask(r.prefixLength)}';
      body.add(
        'ip route $destination ${r.nextHop}${r.administrativeDistance == null ? '' : ' ${r.administrativeDistance}'}',
      );
    }
    body.addAll([
      'ip classless',
      '!',
      'ip flow-export version 9',
      for (var i = 0; i < 8; i++) '!',
      'line con 0',
      '!',
      'line aux 0',
      '!',
      'line vty 0 4',
      ' login',
      '!',
      '!',
      '!',
    ]);
    if (_sessionConfig.isNotEmpty) {
      body.add('!');
      for (final line in _sessionConfig) {
        body.add(line);
        if (line.trim().toLowerCase().startsWith('router ospf ')) {
          body.addAll(passiveLines);
        }
      }
      body.add('!');
    }
    final blocks = IosSupplement.read(_deviceNode?.serviceRules['iosExtra']);
    for (final e in blocks.entries.where((e) => IosSupplement.isBlock(e.key))) {
      final index = body.indexOf(e.key);
      if (index < 0) {
        body.addAll([e.key, ...e.value.map((line) => ' $line'), '!']);
      } else {
        if (e.key.startsWith('line ') &&
            body[index + 1] == ' login' &&
            e.value.any(
              (l) => l.startsWith('login') || l.startsWith('no login'),
            ))
          body.removeAt(index + 1);
        body.insertAll(index + 1, e.value.map((line) => ' $line'));
      }
    }
    for (final pool in _authoredPools) {
      body.addAll(pool.config);
    }
    body.add('end');
    final bytes = body.fold<int>(1, (sum, line) => sum + line.length + 1);
    return [
      'Building configuration...',
      '',
      'Current configuration : $bytes bytes',
      ...body,
    ];
  }

  /// A fresh switch has no saved startup configuration in Packet Tracer
  /// (`startup-config is not present`); after `write memory` / `copy run
  /// start` the saved copy answers with the running configuration. Routers
  /// keep answering from the generated plan configuration.
  List<String> _showStartupConfig() {
    return _bootText ?? _initialStartup;
  }

  /// Packet Tracer's saved startup-config is the compact copy of the
  /// running configuration: hostname, configured interfaces, and routing
  /// processes with no descriptions or defaults. The byte count is the
  /// length of those lines plus newlines and a final NUL, as PT reports it.
  List<String> _compactStartupConfig() {
    final base = _withSessionConfig(_baseRunningConfig());
    final body = <String>[];
    String? section;
    var ifaceHasAddress = false;
    final ifaceLines = <String>[];

    void flushIface() {
      if (section == 'iface' && ifaceHasAddress) {
        body.addAll(ifaceLines);
        body.add('exit');
      }
      section = null;
      ifaceLines.clear();
      ifaceHasAddress = false;
    }

    for (final raw in base) {
      final line = raw.trim();
      if (line.isEmpty || line == '!') continue;
      if (line.startsWith('hostname ')) {
        body.add(line);
        body.add('!');
        continue;
      }
      if (line.startsWith('interface ')) {
        flushIface();
        final name = line
            .substring('interface '.length)
            .trim()
            .split(RegExp(r'\s+'))
            .first;
        if (name.toLowerCase().startsWith('vlan')) continue;
        section = 'iface';
        ifaceLines.add('interface $name');
        continue;
      }
      if (section == 'iface') {
        if (line == 'exit' || line == 'end') {
          flushIface();
          continue;
        }
        if (line.startsWith('ip address ') ||
            line.startsWith('ipv6 address ')) {
          ifaceLines.add(line);
          ifaceHasAddress = true;
          continue;
        }
        if (line == 'shutdown' || line == 'no shutdown') {
          ifaceLines.add(line);
          continue;
        }
        continue;
      }
      if (line.startsWith('ip route ') || line.startsWith('ipv6 route ')) {
        flushIface();
        body.add(line);
        continue;
      }
      if (line.startsWith('router ')) {
        flushIface();
        section = 'router';
        body.add(line);
        continue;
      }
      if (section == 'router') {
        if (line == 'exit' || line == 'end') {
          body.add('exit');
          section = null;
        } else if (line.startsWith('network ') ||
            line.startsWith('router-id ') ||
            line.startsWith('passive-interface ') ||
            line.startsWith('no passive-interface ')) {
          body.add(line);
        }
      }
    }
    flushIface();
    if (section == 'router') body.add('exit');
    for (final pool in _authoredPools) {
      body.addAll(pool.config);
    }
    final bytes = body.fold<int>(1, (sum, line) => sum + line.length + 1);
    return ['Using $bytes bytes', ...body];
  }

  /// Appends the lines this session configured (VLANs, routes, passwords,
  /// trunks) after a `!` separator, so the generated plan config stays first
  /// and the two can never be confused.
  List<String> _withSessionConfig(List<String> lines) {
    final node = intent.nodes.where((n) => n.name == _deviceName).firstOrNull;
    final extra =
        IosSupplement.read(node?.serviceRules['iosExtra'])[''] ??
        const <String>[];
    final remaining = _sessionConfig.where(
      (line) => !extra.contains(line) || !lines.contains(line),
    );
    return remaining.isEmpty ? lines : [...lines, '!', ...remaining];
  }

  List<String> _baseRunningConfig() {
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

  /// Dotted-uppercase form of a simulated MAC (`0f2c.4892.472e` ->
  /// `0F2C.4892.472E`), the spelling Packet Tracer's ARP table uses.
  static String _dottedMac(String colonMac) {
    final flat = colonMac.replaceAll(':', '');
    final groups = [
      for (var i = 0; i + 3 < flat.length; i += 4)
        flat.substring(i, i + 4).toUpperCase(),
    ];
    return groups.join('.');
  }

  List<String> _showArp() {
    // Packet Tracer's layout, including this device's own addresses (its
    // capture lists them with a `-` age, R1.json `show ip arp`). The plan
    // carries no MACs or ARP ages, so MACs are the documented simulated
    // ones (see the simulation note above [_simulatedMac]) and every age
    // is the honest `-` unknown marker in PT's age column.
    const header =
        'Protocol  Address          Age (min)  Hardware Addr   Type   Interface';
    final device = _canonicalDevice;
    final mine = [
      for (final r in _addressingFor(device))
        if (_validIp(r) != null) r,
    ];
    final seen = <String>{};
    final rows = <({int ipInt, String iface, String line})>[];
    String rowLine(String ip, String mac, String iface) =>
        '${'Internet'.padRight(10)}${ip.padRight(24)}'
        '${'-'.padRight(4)}${mac.padRight(16)}'
        '${'ARPA'.padRight(7)}$iface';
    for (final src in mine) {
      final ownIp = _validIp(src)!;
      if (seen.add('$ownIp|${src.iface}')) {
        rows.add((
          ipInt: NetworkTools.ipToInt(ownIp) ?? 0,
          iface: src.iface,
          line: rowLine(ownIp, _dottedMac(_macForIface(src.iface)), src.iface),
        ));
      }
      for (final other in intent.addressing) {
        final ip = _validIp(other);
        if (ip == null) continue;
        if (other.node.toLowerCase() == device.toLowerCase()) continue;
        if (!NetworkTools.sameSubnet(src.ipCidr, other.ipCidr)) continue;
        if (!seen.add('$ip|${src.iface}')) continue;
        rows.add((
          ipInt: NetworkTools.ipToInt(ip) ?? 0,
          iface: src.iface,
          line: rowLine(
            ip,
            _dottedMac(_simulatedMac(other.node.toLowerCase())),
            src.iface,
          ),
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

  /// Deterministic serial-style identifier for the simulated hardware
  /// labels in `show version` (the plan carries no real serial numbers).
  String _simulatedSerial(String tag, {String prefix = 'FOC'}) {
    final hex = _simulatedMac(
      '${_canonicalDevice.toLowerCase()}|$tag',
    ).replaceAll(':', '').toUpperCase();
    return '$prefix${hex.substring(0, 8)}';
  }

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
    if (_deviceType == 'router' && model.startsWith('2811')) {
      return const [
        'Cisco IOS Software, 2800 Software (C2800NM-ADVIPSERVICESK9-M), '
            'Version 12.4(15)T1, RELEASE SOFTWARE (fc2)',
        'Technical Support: http://www.cisco.com/techsupport',
        'Copyright (c) 1986-2007 by Cisco Systems, Inc.',
        'Compiled Wed 18-Jul-07 06:21 by pt_rel_team',
        '',
        'ROM: System Bootstrap, Version 12.1(3r)T2, RELEASE SOFTWARE (fc1)',
        'Copyright (c) 2000 by cisco Systems, Inc.',
        '',
        'System returned to ROM by power-on',
        'System image file is "c2800nm-advipservicesk9-mz.124-15.T1.bin"',
        '',
        '',
        'This product contains cryptographic features and is subject to '
            'United',
        'States and local country laws governing import, export, transfer '
            'and',
        'use. Delivery of Cisco cryptographic products does not imply',
        'third-party authority to import, export, distribute or use '
            'encryption.',
        'Importers, exporters, distributors and users are responsible for',
        'compliance with U.S. and local country laws. By using this product '
            'you',
        'agree to comply with applicable laws and regulations. If you are '
            'unable',
        'to comply with U.S. and local laws, return this product immediately.',
        '',
        'A summary of U.S. laws governing Cisco cryptographic products may '
            'be found at:',
        'http://www.cisco.com/wwl/export/crypto/tool/stqrg.html',
        '',
        'If you require further assistance please contact us by sending '
            'email to',
        'export@cisco.com.',
        '',
        'cisco 2811 (MPC860) processor (revision 0x200) with '
            '60416K/5120K bytes of memory',
        'Processor board ID JAD05190MTZ (4292891495)',
        'M860 processor: part number 0, mask 49',
        '2 FastEthernet/IEEE 802.3 interface(s)',
        '239K bytes of NVRAM.',
        '62720K bytes of processor board System flash (Read/Write)',
        '',
        'Configuration register is 0x2102',
      ];
    }
    if (_isSwitchLike && model.toLowerCase().startsWith('2960')) {
      final ports = _switchFastPortCount();
      final totalPorts = ports + 2;
      final serial = _simulatedSerial('serial');
      final board = _simulatedSerial('board');
      final psu = _simulatedSerial('psu', prefix: 'AZS');
      final baseMac = _simulatedMac(
        _canonicalDevice,
      ).split(':').map((p) => p.toUpperCase()).join(':');
      final modelName = model.contains('-')
          ? 'WS-C${model.toUpperCase()}-L'
          : 'WS-C2960-24TT-L';
      return [
        'Cisco IOS Software, C2960 Software (C2960-LANBASEK9-M), '
            'Version 15.0(2)SE4, RELEASE SOFTWARE (fc1)',
        'Technical Support: http://www.cisco.com/techsupport',
        'Copyright (c) 1986-2013 by Cisco Systems, Inc.',
        'Compiled Wed 26-Jun-13 02:49 by mnguyen',
        '',
        'ROM: Bootstrap program is C2960 boot loader',
        'BOOTLDR: C2960 Boot Loader (C2960-HBOOT-M) Version 12.2(25r)FX, '
            'RELEASE SOFTWARE (fc4)',
        '',
        'Switch uptime is 0 minutes',
        'System returned to ROM by power-on',
        'System image file is "flash:c2960-lanbasek9-mz.150-2.SE4.bin"',
        '',
        '',
        'This product contains cryptographic features and is subject to '
            'United',
        'States and local country laws governing import, export, transfer '
            'and',
        'use. Delivery of Cisco cryptographic products does not imply',
        'third-party authority to import, export, distribute or use '
            'encryption.',
        'Importers, exporters, distributors and users are responsible for',
        'compliance with U.S. and local country laws. By using this product '
            'you',
        'agree to comply with applicable laws and regulations. If you are '
            'unable',
        'to comply with U.S. and local laws, return this product immediately.',
        '',
        'A summary of U.S. laws governing Cisco cryptographic products may '
            'be found at:',
        'http://www.cisco.com/wwl/export/crypto/tool/stqrg.html',
        '',
        'If you require further assistance please contact us by sending '
            'email to',
        'export@cisco.com.',
        '',
        'cisco $modelName (PowerPC405) processor (revision B0) with 65536K '
            'bytes of memory.',
        'Processor board ID $serial',
        'Last reset from power-on',
        '1 Virtual Ethernet interface',
        '$ports FastEthernet interfaces',
        '2 Gigabit Ethernet interfaces',
        'The password-recovery mechanism is enabled.',
        '',
        '64K bytes of flash-simulated non-volatile configuration memory.',
        'Base ethernet MAC Address       : $baseMac',
        'Motherboard assembly number     : 73-10390-03',
        'Power supply part number        : 341-0097-02',
        'Motherboard serial number       : $board',
        'Power supply serial number      : $psu',
        'Model revision number           : B0',
        'Motherboard revision number     : B0',
        'Model number                    : $modelName',
        'System serial number            : $serial',
        'Top Assembly Part Number        : 800-27221-02',
        'Top Assembly Revision Number    : A0',
        'Version ID                      : V02',
        'CLEI Code Number                : COM3L00BRA',
        'Hardware Board Revision Number  : 0x01',
        '',
        '',
        'Switch Ports Model              SW Version            SW Image',
        '------ ----- -----              ----------            ----------',
        '*    1 ${totalPorts.toString().padLeft(2)}    '
            '${modelName.padRight(19)}${'15.0(2)SE4'.padRight(22)}'
            'C2960-LANBASEK9-M',
        '',
        '',
        'Configuration register is 0xF',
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
    // Packet Tracer lists interfaces in natural interface order
    // (Fa0/0, Fa0/1, ..., Vlan1), and a router always has the Vlan1
    // management interface even when the plan does not address it.
    if ((filter == null || filter.isEmpty) &&
        _deviceType == 'router' &&
        !entries.any((e) => _canonIface(e.display) == 'vlan1')) {
      entries = [
        ...entries,
        (display: 'Vlan1', addr: null, linked: false, peer: null, peerIf: null),
      ];
    }
    entries = [...entries]
      ..sort((a, b) {
        final fa = _fullIfaceName(a.display);
        final fb = _fullIfaceName(b.display);
        final byFamily = _ifaceFamilyRank(fa).compareTo(_ifaceFamilyRank(fb));
        return byFamily != 0 ? byFamily : _naturalCompare(fa, fb);
      });
    if (entries.isEmpty) {
      return const ['% No interfaces for this device in this plan'];
    }
    final lines = <String>[];
    for (final e in entries) {
      lines.addAll(_detailedInterfaceBlock(e));
    }
    return lines;
  }

  /// One Packet Tracer `show interfaces` block. The plan has no real
  /// counters or hardware part numbers, so the counters are zero and the
  /// header follows Packet Tracer's wording (`up, line protocol is up
  /// (connected)`), while the MAC is the documented simulated one.
  /// Packet Tracer's `show interfaces` block for the router's Vlan1
  /// management interface (CPU Interface, no cable, protocol down).
  List<String> _vlan1InterfaceBlock(String mac) {
    return [
      'Vlan1 is up, line protocol is down',
      '  Hardware is CPU Interface, address is $mac (bia $mac)',
      '  MTU 1500 bytes, BW 100000 Kbit, DLY 1000000 usec,',
      '     reliability 255/255, txload 1/255, rxload 1/255',
      '  Encapsulation ARPA, loopback not set',
      '  ARP type: ARPA, ARP Timeout 04:00:00',
      '  Last input 00:00:00, output never, output hang never',
      '  Last clearing of "show interface" counters never',
      '  Input queue: 0/75/0/0 (size/max/drops/flushes); Total output drops: 0',
      '  Queueing strategy: fifo',
      '  Output queue: 0/40 (size/max)',
      '  5 minute input rate 0 bits/sec, 0 packets/sec',
      '  5 minute output rate 0 bits/sec, 0 packets/sec',
      '     0 packets input, 0 bytes, 0 no buffer',
      '     Received 0 broadcasts (0 IP multicast)',
      '     0 runts, 0 giants, 0 throttles',
      '     0 input errors, 0 CRC, 0 frame, 0 overrun, 0 ignored',
      '     0 packets output, 0 bytes, 0 underruns',
      '     0 output errors, 0 interface resets',
      '     0 output buffer failures, 0 output buffers swapped out',
    ];
  }

  List<String> _detailedInterfaceBlock(_IfaceEntry e) {
    if (_deviceType == 'router' && _canonIface(e.display) == 'vlan1') {
      final mac = _dottedMac(_macForIface(e.display)).toLowerCase();
      return _vlan1InterfaceBlock(mac);
    }
    final state = _ifaceLineState(e);
    final suffix = state.status == 'up' && state.protocol == 'up'
        ? ' (connected)'
        : '';
    final mac = _dottedMac(_macForIface(e.display)).toLowerCase();
    final isGig =
        _hwTypeOf(e.display) == 'GigabitEthernet' ||
        _hwTypeOf(e.display) == 'TenGigabitEthernet';
    final hw = isGig ? 'Gigabit Ethernet' : 'Lance';
    final bw = isGig ? '1000000' : '100000';
    final speed = isGig ? '1000Mb/s' : '100Mb/s';
    final lines = <String>[
      '${e.display} is ${state.status}, line protocol is ${state.protocol}$suffix',
      '  Hardware is $hw, address is $mac (bia $mac)',
    ];
    final ip = _validIp(e.addr);
    if (ip != null) {
      final prefix = NetworkTools.parseCidr(e.addr!.ipCidr)?.$2 ?? 24;
      lines.add('  Internet address is $ip/$prefix');
    }
    if (_isSwitchLike) {
      lines.add(' BW $bw Kbit, DLY 100 usec,');
    } else {
      lines.add('  MTU 1500 bytes, BW $bw Kbit, DLY 100 usec,');
    }
    lines.add('     reliability 255/255, txload 1/255, rxload 1/255');
    lines.add('  Encapsulation ARPA, loopback not set');
    if (_isSwitchLike) {
      lines.addAll([
        '  Keepalive set (10 sec)',
        '  Full-duplex, $speed',
        '  input flow-control is off, output flow-control is off',
        '  ARP type: ARPA, ARP Timeout 00:04:00',
      ]);
    } else {
      lines.addAll([
        '  Full-duplex, $speed, media type is RJ45',
        '  ARP type: ARPA, ARP Timeout 04:00:00, ',
      ]);
    }
    lines.addAll([
      '  Last input 00:00:08, output 00:00:05, output hang never',
      '  Last clearing of "show interface" counters never',
      _isSwitchLike
          ? '  Input queue: 0/75/0/0 (size/max/drops/flushes); Total output drops: 0'
          : '  Input queue: 0/75/0 (size/max/drops); Total output drops: 0',
      '  Queueing strategy: fifo',
      '  Output queue :0/40 (size/max)',
      '  5 minute input rate 0 bits/sec, 0 packets/sec',
      '  5 minute output rate 0 bits/sec, 0 packets/sec',
      '     0 packets input, 0 bytes, 0 no buffer',
      '     Received 0 broadcasts, 0 runts, 0 giants, 0 throttles',
      '     0 input errors, 0 CRC, 0 frame, 0 overrun, 0 ignored, 0 abort',
      if (_isSwitchLike) '     0 watchdog, 0 multicast, 0 pause input',
      '     0 input packets with dribble condition detected',
      '     0 packets output, 0 bytes, 0 underruns',
      '     0 output errors, 0 collisions, 0 interface resets',
      '     0 babbles, 0 late collision, 0 deferred',
      '     0 lost carrier, 0 no carrier',
      '     0 output buffer failures, 0 output buffers swapped out',
    ]);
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

  List<String> _showInterfacesStatus() {
    const header =
        'Port      Name               Status       Vlan       Duplex  Speed Type';
    final entries = _interfaceEntries(_canonicalDevice);
    final linked = <String, _IfaceEntry>{
      for (final e in entries)
        if (e.linked) _canonIface(e.display): e,
    };
    final lines = <String>[header];
    for (final full in _fullSwitchPorts()) {
      final short = _shortPortName(full);
      final connected = linked.containsKey(_canonIface(full));
      final typed =
          intent.interfaceConfigFor(_canonicalDevice, short) ??
          intent.interfaceConfigFor(_canonicalDevice, full);
      final vlan = typed?.accessVlan ?? 1;
      final isGig = full.toLowerCase().startsWith('gigabit');
      final type = isGig ? '10/100/1000BaseTX' : '10/100BaseTX';
      final duplex = connected ? 'a-full' : 'auto';
      final speed = connected ? (isGig ? 'a-1000' : 'a-100') : 'auto';
      lines.add(
        '${short.padRight(29)}'
        '${(connected ? 'connected' : 'notconnect').padRight(13)}'
        '${vlan.toString().padRight(11)}'
        '${duplex.padRight(8)}'
        '${speed.padRight(6)}$type',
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

  /// Session-config trunk ports (`interface X` / `switchport mode trunk`).
  Set<String> _sessionTrunkPorts() {
    final out = <String>{};
    String? current;
    for (final line in _sessionConfig) {
      final t = line.trim().toLowerCase();
      final head = RegExp(r'^interface\s+(\S+)$').firstMatch(t);
      if (head != null) {
        current = _canonIface(head.group(1)!);
        continue;
      }
      if (current != null && t == 'switchport mode trunk') {
        out.add(current);
      }
    }
    return out;
  }

  /// Trunk ports: what the configuration actually declares (generated config,
  /// typed plan configs, or session commands). Switch ports are access by
  /// default, as in Packet Tracer, so there is no uplink heuristic.
  Set<String> _canonTrunkPorts() {
    return {
      ..._parseTrunkPorts().canon,
      ..._sessionTrunkPorts(),
      for (final c in intent.interfaces)
        if (c.device == _canonicalDevice && c.mode == 'trunk')
          _canonIface(c.iface),
    };
  }

  int _nativeVlanFor(String iface) {
    const command = 'switchport trunk native vlan ';
    for (final line in _sessionLinesForIface(iface).reversed) {
      if (line == 'no switchport trunk native vlan') return 1;
      if (line.startsWith(command)) {
        final vlan = int.tryParse(line.substring(command.length).trim());
        if (vlan != null) return vlan;
      }
    }
    return (intent.interfaceConfigFor(
                  _canonicalDevice,
                  _shortPortName(iface),
                ) ??
                intent.interfaceConfigFor(_canonicalDevice, iface))
            ?.nativeVlan ??
        1;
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
    if (entries.isEmpty) return const [];
    final lines = [
      header,
      for (final e in entries)
        '${e.display.padRight(12)}on           802.1q         '
            'trunking      ${_nativeVlanFor(e.display)}',
      'Port      Vlans allowed on trunk',
      for (final e in entries)
        '${e.display.padRight(10)}'
            '${parsedAllowed[_canonIface(e.display)] ?? (intent.vlans.isNotEmpty ? intent.vlans.join(',') : '1-4094')}',
    ];
    return lines;
  }

  /// Packet Tracer's full 25-line `show interfaces switchport` block for
  /// one port. Values come from the typed interface config first, then the
  /// session configuration, then Packet Tracer's access-port defaults.
  List<String> _showInterfacesSwitchport({String? filter}) {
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
      return const ['% No switch ports for this device in this plan'];
    }
    final trunk = _canonTrunkPorts();
    final vlanNames = _sessionVlans();
    String vlanLabel(int id) {
      if (id == 1) return '1 (default)';
      final name = vlanNames[id];
      final shown = name == null || name.isEmpty
          ? 'VLAN${id.toString().padLeft(4, '0')}'
          : name;
      return '$id ($shown)';
    }

    final lines = <String>[];
    for (final e in entries) {
      final short = _shortPortName(e.display);
      final typed =
          intent.interfaceConfigFor(_canonicalDevice, short) ??
          intent.interfaceConfigFor(_canonicalDevice, e.display);
      final session = _sessionLinesForIface(e.display);
      final isTrunk = trunk.contains(_canonIface(e.display));
      String? sessionValue(String prefix) {
        for (final l in session) {
          if (l.startsWith(prefix)) return l.substring(prefix.length).trim();
        }
        return null;
      }

      final mode = typed?.mode?.toLowerCase();
      final adminMode = isTrunk || mode == 'trunk'
          ? 'trunk'
          : mode == 'access' || session.contains('switchport mode access')
          ? 'static access'
          : 'dynamic auto';
      final isTrunkPort = adminMode == 'trunk';
      final accessVlan =
          typed?.accessVlan ??
          int.tryParse(sessionValue('switchport access vlan ') ?? '') ??
          1;
      final nativeVlan = _nativeVlanFor(e.display);
      final allowedVlans = typed != null && typed.trunkAllowedVlans.isNotEmpty
          ? typed.trunkAllowedVlans.join(',')
          : (sessionValue('switchport trunk allowed vlan ') ?? 'All');
      final negotiation = session.contains('switchport nonegotiate')
          ? 'Off'
          : 'On';

      lines.addAll([
        'Name: $short',
        'Switchport: Enabled',
        'Administrative Mode: $adminMode',
        'Operational Mode: ${isTrunkPort ? 'trunk' : 'static access'}',
        'Administrative Trunking Encapsulation: dot1q',
        'Operational Trunking Encapsulation: ${isTrunkPort ? 'dot1q' : 'native'}',
        'Negotiation of Trunking: $negotiation',
        'Access Mode VLAN: ${vlanLabel(accessVlan)}',
        'Trunking Native Mode VLAN: ${vlanLabel(nativeVlan)}',
        'Voice VLAN: none',
        'Administrative private-vlan host-association: none',
        'Administrative private-vlan mapping: none',
        'Administrative private-vlan trunk native VLAN: none',
        'Administrative private-vlan trunk encapsulation: dot1q',
        'Administrative private-vlan trunk normal VLANs: none',
        'Administrative private-vlan trunk private VLANs: none',
        'Operational private-vlan: none',
        'Trunking VLANs Enabled: $allowedVlans',
        'Pruning VLANs Enabled: 2-1001',
        'Capture Mode Disabled',
        'Capture VLANs Allowed: ALL',
        'Protected: false',
        'Unknown unicast blocked: disabled',
        'Unknown multicast blocked: disabled',
        'Appliance trust: none',
      ]);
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

  /// Only network devices advertise CDP; Packet Tracer PCs, servers and
  /// printers never show up in a neighbor table.
  bool _cdpCapable(String type) => const {
    'router',
    'wireless-router',
    'switch',
    'multilayer switch',
    'firewall',
  }.contains(type);

  /// Packet Tracer's short interface spelling in the CDP neighbor table:
  /// `FastEthernet0/1` -> `Fas 0/1`, `GigabitEthernet0/0` -> `Gig 0/0`.
  String _cdpPort(String display) {
    final full = _fullIfaceName(display);
    final lower = full.toLowerCase();
    String? abbrev;
    String rest = '';
    for (final (prefix, short) in const [
      ('fastethernet', 'Fas'),
      ('gigabitethernet', 'Gig'),
      ('tengigabitethernet', 'Ten'),
      ('serial', 'Ser'),
      ('ethernet', 'Eth'),
    ]) {
      if (lower.startsWith(prefix)) {
        abbrev = short;
        rest = full.substring(prefix.length);
        break;
      }
    }
    if (abbrev == null) return full;
    return '$abbrev $rest';
  }

  /// Packet Tracer's `show cdp neighbors` platform column: the router model
  /// family (`C2800` for 2811) and the switch model without its port suffix
  /// (`2960` for 2960-24TT).
  String _cdpPlatform(String model) {
    final m = model.trim();
    final lower = m.toLowerCase();
    if (lower.startsWith('2811') || lower.startsWith('2800')) return 'C2800';
    if (lower.startsWith('2911') ||
        lower.startsWith('2901') ||
        lower.startsWith('2900')) {
      return 'C2900';
    }
    if (lower.startsWith('1941') || lower.startsWith('1900')) return 'C1900';
    if (lower.startsWith('2960')) return '2960';
    if (lower.startsWith('2950')) return '2950';
    if (lower.startsWith('3560')) return '3560';
    return m.isEmpty ? 'Switch' : m;
  }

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
      final type = _typeOf(peer);
      if (!_cdpCapable(type)) continue;
      final peerNode = _nodeByName(peer);
      rows.add((
        peer: peer,
        peerIf: peerIf,
        localIf: localIf,
        platform: (peerNode?.model ?? '').trim().isNotEmpty
            ? peerNode!.model!
            : (peerNode?.type ?? ''),
        type: type,
      ));
    }
    rows.sort(
      (a, b) =>
          _ifaceOrder(_fullIfaceName(a.localIf), _fullIfaceName(b.localIf)),
    );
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
    return [
      'Capability Codes: R - Router, T - Trans Bridge, B - Source Route Bridge',
      '                  S - Switch, H - Host, I - IGMP, r - Repeater, P - Phone',
      'Device ID    Local Intrfce   Holdtme    Capability   Platform    Port ID',
      for (final r in rows)
        '${r.peer.padRight(13)}${_cdpPort(r.localIf).padRight(17)}'
            '${'140'.padRight(15)}${_cdpCapability(r.type).padRight(8)}'
            '${_cdpPlatform(r.platform).padRight(12)}${_cdpPort(r.peerIf)}',
    ];
  }

  List<String> _showMacAddressTable(String view, List<String> words) {
    String canonMac(String address) =>
        address.toLowerCase().replaceAll(RegExp(r'[.:\-]'), '');
    final address = view == 'mac-address' ? canonMac(words.last) : null;
    if (address != null &&
        (words.length != 5 || !RegExp(r'^[a-f0-9]{12}$').hasMatch(address))) {
      return const [_invalidInput];
    }
    final filter = view == 'mac-interfaces' ? words.skip(4).join('') : null;
    if (filter != null &&
        !_fullSwitchPorts().any((p) => _canonIface(p) == _canonIface(filter)) &&
        !_interfaceEntries(
          _canonicalDevice,
        ).any((e) => _canonIface(e.display) == _canonIface(filter))) {
      return const ['% Unknown switch interface.'];
    }
    final vlan = view == 'mac-vlan' ? int.tryParse(words.last) : null;
    if (view == 'mac-vlan' &&
        (words.length != 5 || vlan == null || vlan < 1 || vlan > 4094)) {
      return const [_invalidInput];
    }
    final lines = [
      '          Mac Address Table',
      '-------------------------------------------',
      'Vlan    Mac Address       Type        Ports',
      '------- ---------------  ------------ -----------',
    ];
    for (final e in _interfaceEntries(_canonicalDevice)) {
      if (!e.linked || e.peer == null || view == 'mac-static') continue;
      if (filter != null && _canonIface(e.display) != _canonIface(filter)) {
        continue;
      }
      final typed = intent.interfaces
          .where(
            (i) =>
                i.device == _canonicalDevice &&
                _canonIface(i.iface) == _canonIface(e.display),
          )
          .firstOrNull;
      if (typed?.shutdown == true) continue;
      final portVlan = typed?.accessVlan ?? _peerDisplayVlan(e.peer);
      if (vlan != null && vlan != portVlan) continue;
      // Simulated MAC (the plan carries none): deterministic hash of the
      // peer name, the same seed `arp -a` uses on hosts.
      final mac = _simulatedMac(e.peer!.toLowerCase());
      if (address != null && canonMac(mac) != address) continue;
      lines.add(
        '${portVlan.toString().padRight(8)}'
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

  List<String> _showSpanningTree(String view, List<String> words) {
    if (view == 'spanning-tree-vlan') {
      final vlan = words.length == 4 ? int.tryParse(words.last) : null;
      if (vlan == null || vlan < 1 || vlan > 4094) return const [_invalidInput];
      if (vlan != 1) {
        final known =
            intent.vlans.contains(vlan) ||
            intent.interfaces.any(
              (i) =>
                  i.accessVlan == vlan ||
                  i.nativeVlan == vlan ||
                  i.trunkAllowedVlans.contains(vlan),
            );
        if (!known) {
          return ['% VLAN $vlan is not configured in this simulated lab.'];
        }
        final members = <String>[];
        for (final e in _interfaceEntries(_canonicalDevice)) {
          if (!e.linked) continue;
          final cfg = intent.interfaces
              .where(
                (i) =>
                    i.device == _canonicalDevice &&
                    _canonIface(i.iface) == _canonIface(e.display),
              )
              .firstOrNull;
          if (cfg == null || cfg.shutdown == true) continue;
          if (cfg.mode == 'trunk' &&
              (cfg.trunkAllowedVlans.isEmpty ||
                  cfg.trunkAllowedVlans.contains(vlan))) {
            members.add(' ${e.display} (trunk)');
          } else if (cfg.mode != 'trunk' && cfg.accessVlan == vlan) {
            members.add(' ${e.display} (access)');
          }
        }
        return [
          'VLAN $vlan - cabled member ports on $_canonicalDevice:',
          if (members.isEmpty) ' No configured member ports.' else ...members,
          '% No separate per-VLAN root or STP port roles are modeled.',
        ];
      }
    }
    if (view == 'spanning-tree-inconsistentports') {
      return const ['% Inconsistent-port detection is not modeled.'];
    }
    if (view == 'spanning-tree-interface' && words.length < 4) {
      return const [_incomplete];
    }
    final portFilter = view == 'spanning-tree-interface'
        ? _canonIface(words.skip(3).join(''))
        : null;
    final device = _canonicalDevice;
    final roles = computeStpRoles(intent);
    final root = _stpRootName();
    final isRoot = root != null && root.toLowerCase() == device.toLowerCase();
    final ownMac = _dottedMac(_simulatedMac(device.toLowerCase()));
    final rootMac = _dottedMac(_simulatedMac((root ?? device).toLowerCase()));

    StpPortRole? roleOf(String fullName) {
      for (final entry in roles.entries) {
        if (entry.key.$1.toLowerCase() != device.toLowerCase()) continue;
        if (_canonIface(entry.key.$2) == _canonIface(fullName)) {
          return entry.value;
        }
      }
      return null;
    }

    // Cabled ports appear in the table; uncabled ones are not shown.
    final ports = <String, ({String full, String short})>{};
    for (final e in _interfaceEntries(device)) {
      if (!e.linked) continue;
      final full = _fullIfaceName(e.display);
      ports[_canonIface(full)] = (full: full, short: _shortPortName(full));
    }
    for (final entry in roles.entries) {
      if (entry.key.$1.toLowerCase() != device.toLowerCase()) continue;
      final full = _fullIfaceName(entry.key.$2);
      ports.putIfAbsent(
        _canonIface(full),
        () => (full: full, short: _shortPortName(full)),
      );
    }
    final ordered = ports.values.toList()
      ..sort((a, b) => _ifaceOrder(a.full, b.full));

    if (view == 'spanning-tree-summary') {
      final blocked = ordered
          .where((p) => roleOf(p.full) == StpPortRole.alternate)
          .length;
      return [
        'Simulated spanning-tree summary (single common tree)',
        'Instance    Forwarding    Blocking    Total',
        'VLAN0001    ${ordered.length - blocked}             $blocked           ${ordered.length}',
      ];
    }
    if (portFilter != null &&
        !ordered.any((p) => _canonIface(p.full) == portFilter)) {
      return const ['% No participating port matches that interface.'];
    }
    int portNumber(String full, int fallback) {
      final lower = full.toLowerCase();
      final m = RegExp(r'^[a-z-]+0/(\d+)$').firstMatch(lower);
      final n = m == null ? null : int.tryParse(m.group(1)!);
      if (n == null) return fallback;
      if (lower.startsWith('gigabit')) return _switchFastPortCount() + n;
      return n;
    }

    final rootPort = ordered
        .where((p) => roleOf(p.full) == StpPortRole.root)
        .firstOrNull;
    final lines = <String>[
      'VLAN0001',
      '  Spanning tree enabled protocol '
          '${intent.security.spanningTree ? 'rstp' : 'ieee'}',
      '  Root ID    Priority    32769',
      '             Address     $rootMac',
      if (isRoot)
        '             This bridge is the root'
      else ...[
        '             Cost        19',
        if (rootPort != null)
          '             Port        ${portNumber(rootPort.full, 1)} '
              '(${rootPort.full})',
      ],
      '             Hello Time  2 sec  Max Age 20 sec  Forward Delay 15 sec',
      '',
      '  Bridge ID  Priority    32769  (priority 32768 sys-id-ext 1)',
      '             Address     $ownMac',
      '             Hello Time  2 sec  Max Age 20 sec  Forward Delay 15 sec',
      '             Aging Time  20',
      '',
      'Interface        Role Sts Cost      Prio.Nbr Type',
      '---------------- ---- --- --------- -------- --------------------------------',
    ];
    for (final (index, p) in ordered.indexed) {
      if (portFilter != null && _canonIface(p.full) != portFilter) continue;
      final role = roleOf(p.full) ?? StpPortRole.designated;
      final (roleLabel, status) = switch (role) {
        StpPortRole.root => ('Root', 'FWD'),
        StpPortRole.designated => ('Desg', 'FWD'),
        StpPortRole.alternate => ('Altr', 'BLK'),
      };
      final isGig =
          _hwTypeOf(p.short) == 'GigabitEthernet' ||
          _hwTypeOf(p.short) == 'TenGigabitEthernet';
      final cost = isGig ? '4' : '19';
      final nbr = portNumber(p.full, index + 1);
      lines.add(
        '${p.short.padRight(17)}${roleLabel.padRight(5)}'
        '${status.padRight(4)}${cost.padRight(10)}'
        '${'128.$nbr'.padRight(9)}P2p',
      );
    }
    if (view == 'spanning-tree-detail') {
      lines.add(
        'Simulated common tree; BPDU counters and topology-change times are not modeled.',
      );
    }
    return lines;
  }

  List<String> _showAccessLists() {
    // ASA configs spell each ACE `access-list ...`; IOS named-ACL configs
    // spell `ip access-list ...` headers followed by their rules. Each named
    // ACL keeps its own rule list: two ACLs that share a rule must both show
    // it, so rules are never deduplicated across blocks - only within the
    // one block they belong to.
    final entries = <({String? line, String? block})>[];
    final headers = <String, String>{};
    final rules = <String, List<String>>{};
    String? openBlock;

    bool isRule(String text) =>
        text.startsWith('permit ') ||
        text.startsWith('deny ') ||
        text.startsWith('remark ');

    void collect(List<String> source) {
      for (final raw in source) {
        final text = raw.trim();
        if (text.startsWith('access-list ')) {
          // A numbered entry is a whole line of its own; the number is part
          // of the text, so entries of two ACLs can never collide.
          if (!entries.any((e) => e.line == text)) {
            entries.add((line: text, block: null));
          }
          openBlock = null;
        } else if (text.startsWith('ip access-list ')) {
          final key = text.toLowerCase();
          if (!headers.containsKey(key)) {
            headers[key] = text;
            rules[key] = <String>[];
            entries.add((line: null, block: key));
          }
          openBlock = key;
        } else if (openBlock != null && isRule(text)) {
          final body = rules[openBlock]!;
          if (!body.contains(text)) body.add(text);
        } else if (text.isNotEmpty) {
          openBlock = null;
        }
      }
    }

    final text = _generatedConfigText();
    if (text != null && text.trim().isNotEmpty) {
      collect(text.split('\n'));
    }
    collect(_sessionConfig);

    final out = <String>[];
    for (final entry in entries) {
      if (entry.line != null) {
        out.add(entry.line!);
      } else {
        final key = entry.block!;
        out.add(headers[key]!);
        out.addAll(rules[key]!);
      }
    }
    return out.isEmpty ? const ['(no access-lists)'] : out;
  }

  List<String> _showUsers() {
    // Packet Tracer's captured layout (R1.json and SW1.json `show users`):
    // the console line the session itself sits on, an idle location/time,
    // and the empty interface section. When the plan names an AAA user it
    // goes in the User column of that console row; no other terminal user
    // is invented.
    final user = (intent.security.aaaUsername ?? '').trim();
    final consoleRow =
        "${'*  0 con 0'.padRight(15)}${user.padRight(11)}"
        "${'idle'.padRight(21)}00:00:00 ";
    return [
      '    Line       User       Host(s)              Idle       Location',
      consoleRow,
      '',
      '  Interface    User               Mode         Idle     Peer Address',
    ];
  }

  // --- clock / history / flash ----------------------------------------------
  //
  // The plan has no clock, command-history or flash-contents fields, so
  // these follow the simulation convention documented at [_showVersion]:
  // Packet Tracer's line format (R1.json `show clock` / SW1.json
  // `show flash`), values either typed in this session, the wall-clock
  // time labelled `(simulated)`, or deterministic simulated constants
  // derived from the plan device's model - never presented as facts the
  // plan does not carry.

  List<String> _showClock() {
    final now = DateTime.now().toUtc();
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final minute = now.minute.toString().padLeft(2, '0');
    final second = now.second.toString().padLeft(2, '0');
    final millis = now.millisecond.toString().padLeft(3, '0');
    return [
      '*${now.hour}:$minute:$second.$millis UTC '
          '${weekdays[now.weekday - 1]} ${months[now.month - 1]} '
          '${now.day} ${now.year} (simulated)',
    ];
  }

  List<String> _showHistory() => [for (final c in _history) '  $c'];

  /// Packet Tracer's simulated flash image for a device model family:
  /// the 2800/2960 image names and byte counts are the ones its captures
  /// show (R1.json `show flash`, SW1.json `show flash`); other models get
  /// the same simulated sizes under a model-derived file name. The plan
  /// carries no file list, so every length here is a simulated constant,
  /// like the IOS version in [_showVersion].
  String _flashImageName({required bool router}) {
    final model = (_deviceNode?.model ?? '').trim().toLowerCase();
    bool startsWith(String prefix) => model.startsWith(prefix);
    if (router) {
      if (startsWith('28')) {
        return 'c2800nm-advipservicesk9-mz.124-15.T1.bin';
      }
      if (startsWith('29')) return 'c2900-universalk9-mz.152-4.M4.bin';
    } else if (startsWith('2960')) {
      return '2960-lanbasek9-mz.150-2.SE4.bin';
    }
    final clean = model.replaceAll(RegExp(r'[^a-z0-9.\-]'), '');
    return clean.isEmpty
        ? 'ios.bin'
        : router
        ? '$clean-ios.bin'
        : '$clean-lanbase.bin';
  }

  List<String> _showFlash() {
    // 64 MiB is Packet Tracer's simulated flash size in both captures.
    const total = 64016384;
    if (_isSwitchLike) {
      final length = 4670455;
      final row =
          '    1  -rw-'.padRight(16) +
          '$length'.padRight(18) +
          '<no date>'.padRight(11) +
          _flashImageName(router: false);
      return [
        'Directory of flash:/',
        '',
        row,
        '',
        '$total bytes total (${total - length} bytes free)',
      ];
    }
    final image = _flashImageName(router: true);
    final files = <({int length, String name})>[
      (length: 50938004, name: image),
      if (image.startsWith('c2800')) ...[
        (length: 28282, name: 'sigdef-category.xml'),
        (length: 227537, name: 'sigdef-default.xml'),
      ],
    ];
    final used = files.fold<int>(0, (sum, f) => sum + f.length);
    final lines = <String>[
      '',
      'System flash directory:',
      'File  Length   Name/status',
    ];
    for (var i = 0; i < files.length; i++) {
      final number = files.length - i;
      lines.add(
        '  $number'.padRight(6) +
            '${files[i].length}'.padRight(9) +
            files[i].name,
      );
    }
    lines.add('[$used bytes used, ${total - used} available, $total total]');
    lines.add('63488K bytes of processor board System flash (Read/Write)');
    return lines;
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

  CliReply _ipv6Address(List<String> words, {bool remove = false}) {
    if (_mode != _CliMode.configIf ||
        _currentIface == null ||
        _currentIfaceIsRange) {
      return const CliReply(['% Select one interface first.']);
    }
    final value = remove ? null : Ipv6Lab.cidr(words.last);
    if ((!remove && (words.length != 3 || value == null)) ||
        (remove && words.length > 4)) {
      return const CliReply([_invalidInput]);
    }
    final key = NetworkIntent.ifaceKey(_currentIface!);
    final next = [...intent.addressing];
    final i = next.indexWhere(
      (a) =>
          a.node == _canonicalDevice && NetworkIntent.ifaceKey(a.iface) == key,
    );
    final old = i < 0 ? null : next[i];
    if (remove &&
        (old == null ||
            old.ip6Cidr == null ||
            (words.length == 4 &&
                Ipv6Lab.cidr(words.last) != Ipv6Lab.cidr(old.ip6Cidr!)))) {
      return const CliReply(['% No matching configured IPv6 address.']);
    }
    if (!remove &&
        (next.any(
          (a) =>
              a != old &&
              a.ip6Cidr != null &&
              Ipv6Tools.compress(a.ip6Cidr!.split('/').first) ==
                  value!.split('/').first,
        ))) {
      return const CliReply(['% Duplicate IPv6 address in this design.']);
    }
    if (remove && old!.ipCidr.isEmpty) {
      next.removeAt(i);
    } else {
      final row = InterfaceAddr(
        node: _canonicalDevice,
        iface: old?.iface ?? _currentIface!,
        ipCidr: old?.ipCidr ?? '',
        ip6Cidr: value,
      );
      if (i < 0) {
        next.add(row);
      } else {
        next[i] = row;
      }
    }
    return _withUpdatedIntent(const [], intent.copyWith(addressing: next));
  }

  CliReply _ipv6Static(List<String> words, {bool remove = false}) {
    if (_mode != _CliMode.config) {
      return const CliReply([
        '% Configure IPv6 routes in global configuration mode.',
      ]);
    }
    final i = remove ? 3 : 2;
    if (words.length < i + 2 || words.length > i + 3) {
      return const CliReply([_invalidInput]);
    }
    final prefix = Ipv6Lab.cidr(words[i], network: true),
        hop = Ipv6Lab.address(words[i + 1]);
    final ad = words.length == i + 3 ? int.tryParse(words.last) : 1;
    if (prefix == null || hop == null || ad == null || ad < 1 || ad > 255) {
      return const CliReply([_invalidInput]);
    }
    if (Ipv6Tools.classify(hop)?.toLowerCase().contains('link-local') == true) {
      return const CliReply([
        '% Scoped link-local next hops are not modeled; use a global or unique-local next hop.',
      ]);
    }
    final instance =
        _typedInstanceFor(_canonicalDevice) ??
        RoutingInstanceConfig(
          device: _canonicalDevice,
          protocol: intent.routing,
        );
    final parts = prefix.split('/');
    bool same(StaticRouteConfig r) =>
        r.prefix == parts.first &&
        r.prefixLength == int.parse(parts.last) &&
        r.nextHop == hop &&
        (r.administrativeDistance ?? 1) == ad;
    final routes = [
      for (final r in instance.ipv6StaticRoutes)
        if (!same(r)) r,
      if (!remove)
        StaticRouteConfig(
          prefix: parts.first,
          prefixLength: int.parse(parts.last),
          nextHop: hop,
          administrativeDistance: ad == 1 ? null : ad,
        ),
    ];
    return _withUpdatedIntent(
      const [],
      _withInstance(
        _canonicalDevice,
        instance.copyWith(ipv6StaticRoutes: routes),
      ),
    );
  }

  List<String> _ipv6Brief() => [
    'Interface                  IPv6 address (saved design)',
    for (final e in _interfaceEntries(_canonicalDevice))
      '${e.display}  ${intent.interfaceConfigFor(_canonicalDevice, e.display)?.shutdown == true ? 'administratively down' : 'configured'}  ${e.addr?.ip6Cidr ?? 'unassigned'}',
  ];
  List<String> _ipv6Table() {
    final lines = <String>[
      'IPv6 routing table (modeled; connected/local and directly resolved static routes only)',
    ];
    final seen = <String>{};
    for (final a in Ipv6Lab.rows(
      intent,
      _canonicalDevice,
    ).where((a) => Ipv6Lab.up(intent, a))) {
      final prefix = Ipv6Tools.prefixInfo(a.ip6Cidr!)!;
      final net = '${prefix['network']}${prefix['prefix']}';
      if (seen.add('${a.iface}/$net')) {
        lines.add('C  $net directly connected, ${a.iface}');
      }
      lines.add('L  ${Ipv6Lab.host(a)}/128 local, ${a.iface}');
    }
    for (final r in Ipv6Lab.active(intent, _canonicalDevice)) {
      lines.add(
        'S  ${r.prefix}/${r.prefixLength} [${r.administrativeDistance ?? 1}/0] via ${r.nextHop}',
      );
    }
    return lines;
  }

  CliReply _ipAddress(List<String> original) {
    if (_mode != _CliMode.configIf || _currentIface == null) {
      return const CliReply([
        '% ip address can only be configured in interface config mode',
      ]);
    }
    if (_currentIfaceIsRange) {
      return const CliReply([
        '% ip address is not applied to an interface range in this simulator',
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
    if (_currentIfaceIsRange) {
      return const CliReply([
        '% ip address is not applied to an interface range in this simulator',
      ]);
    }
    final nodeName = _canonicalDevice;
    final iface = _currentIface!;
    final next = [...intent.addressing];
    final i = next.indexWhere(
      (a) =>
          a.node.toLowerCase() == nodeName.toLowerCase() &&
          _canonIface(a.iface) == _canonIface(iface),
    );
    if (i < 0 || next[i].ipCidr.isEmpty) return const CliReply([]);
    final old = next[i];
    if (old.ip6Cidr == null) {
      next.removeAt(i);
    } else {
      next[i] = InterfaceAddr(
        node: old.node,
        iface: old.iface,
        ipCidr: '',
        ip6Cidr: old.ip6Cidr,
      );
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

  /// Packet Tracer's IOS `ping` block: five 100-byte echoes, `!!!!!` for
  /// success or `.....` for failure. The round-trip timing is simulated as
  /// zero because the plan carries no measured latency.
  List<String> _pingIosLines(String displayIp, {required bool success}) => [
    '',
    'Type escape sequence to abort.',
    'Sending 5, 100-byte ICMP Echos to $displayIp, timeout is 2 seconds:',
    success ? '!!!!!' : '.....',
    success
        ? 'Success rate is 100 percent (5/5), round-trip min/avg/max = '
              '0/0/0 ms'
        : 'Success rate is 0 percent (0/5)',
  ];

  List<String> _pingSelfLines(String displayIp, {required bool windows}) {
    if (!windows) return _pingIosLines(displayIp, success: true);
    return [
      'Pinging $displayIp with 32 bytes of data:',
      for (var i = 0; i < 4; i++)
        'Reply from $displayIp: bytes=32 time<1ms TTL=255',
      '',
      'Ping statistics for $displayIp:',
      '    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss),',
      'Approximate round trip times in milli-seconds:',
      '    Minimum = 0ms, Maximum = 0ms, Average = 0ms',
    ];
  }

  List<String> _pingUnownedLines(
    String displayIp, {
    required bool knownSubnet,
    required bool windows,
  }) {
    if (!windows) return _pingIosLines(displayIp, success: false);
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

  CliReply _ping(List<String> original, {bool windows = false}) {
    if (original.length < 2) return const CliReply([_invalidInput]);
    final arg = original[1];
    if (arg.contains(':') || arg.toLowerCase() == 'ipv6') {
      final explicit = arg.toLowerCase() == 'ipv6';
      if (original.length != (explicit ? 3 : 2)) {
        return const CliReply([_invalidInput]);
      }
      return CliReply([Ipv6Lab.ping(intent, _canonicalDevice, original.last)]);
    }
    final device = _canonicalDevice;
    final isIpLiteral = NetworkTools.ipToInt(arg) != null;

    // Loopback: a ping to this device by name or by any of its own IPs
    // always answers locally with TTL=255; never routed via the reasoner.
    if (_isSelfTarget(arg)) {
      final displayIp = isIpLiteral
          ? NetworkTools.intToIp(NetworkTools.ipToInt(arg)!)
          : (_ownDisplayIp() ?? arg);
      return CliReply(_pingSelfLines(displayIp, windows: windows));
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
            windows: windows,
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
    if (!windows) {
      return CliReply(
        _pingIosLines(displayIp, success: verdict.reachable == true),
      );
    }
    final ttl = _replyTtl(verdict, device);
    final lines = <String>[
      if (windows) '',
      'Pinging $displayIp with 32 bytes of data:',
      if (windows) '',
    ];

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
        ? '  $n   ${'0 ms'.padRight(10)}${'0 ms'.padRight(10)}'
              '${'0 ms'.padRight(10)}$ip'
        : '  $n   $ip  0 msec  0 msec  0 msec';
  }

  List<String> _traceHeader(String displayIp, bool windows) => windows
      ? ['', 'Tracing route to $displayIp over a maximum of 30 hops: ', '']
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
        if (windows) '',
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
      if (windows) lines.add('');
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
    final lease = _leases[_canonicalDevice.toLowerCase()];
    final name = lease?.server ?? _dhcpServerNode()?.name;
    if (lease != null) {
      final prefix = _prefixFromMask(lease.mask);
      if (prefix != null) {
        for (final row in _addressingFor(lease.server)) {
          if (_validIp(row) != null &&
              NetworkTools.sameSubnet('${lease.ip}/$prefix', row.ipCidr)) {
            return _validIp(row);
          }
        }
      }
    }
    if (name == null) return null;
    for (final row in _addressingFor(name)) {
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
    final lease = _leases[_canonicalDevice.toLowerCase()];
    if (lease != null) {
      return (
        ip: lease.ip,
        mask: lease.mask,
        gw: lease.gateway,
        dns: lease.dns,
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
    _leases.remove(_canonicalDevice.toLowerCase());
    return const [];
  }

  /// DHCP leases are local simulation state, shared by consoles viewing
  /// the same plan object. They never send packets or mutate the plan.
  static ({String ip, String server, String pool})? offlineLeaseEvidence(
    NetworkIntent plan,
    String source,
  ) {
    final lease = _leasesByPlan[plan]?[source.toLowerCase()];
    return lease == null ||
            (lease.expires != null &&
                !lease.expires!.isAfter(DateTime.now().toUtc()))
        ? null
        : (ip: lease.ip, server: lease.server, pool: lease.pool);
  }

  NetNode? get _poolNode =>
      intent.nodes.where((n) => n.name == _canonicalDevice).firstOrNull;
  List<CliDhcpPool> get _authoredPools {
    final node = _poolNode;
    return node == null ? [] : CliDhcpPool.read(node);
  }

  CliReply _setDhcpOption({String? key, String? value}) {
    final node = _poolNode;
    if (node == null) {
      return const CliReply(['% No router in this lab matches this console.']);
    }
    final pools = _authoredPools;
    final name = _currentPoolName!;
    final idx = pools.indexWhere(
      (p) => p.name.toLowerCase() == name.toLowerCase(),
    );
    if (idx >= 0 && key == null) return const CliReply([]);
    final previous = idx >= 0 ? pools[idx] : CliDhcpPool(name, const {});
    final settings = Map.of(previous.settings);
    if (key != null) {
      if (value == null) {
        if (settings.remove(key) == null)
          return const CliReply(['% Option is not configured.']);
      } else {
        settings[key] = value;
      }
    }
    final updated = CliDhcpPool(previous.name, settings);
    final error = updated.validate();
    if (error != null) return CliReply([error]);
    if (idx >= 0) {
      pools[idx] = updated;
    } else {
      pools.add(updated);
    }
    final nextNode = NetNode.fromJson({
      ...node.toJson(),
      'serviceRules': {
        ...node.serviceRules,
        CliDhcpPool.key: [for (final p in pools) p.toJson()],
      },
    });
    final next = intent.copyWith(
      nodes: [
        for (final n in intent.nodes)
          if (n.name == node.name) nextNode else n,
      ],
    );
    final existing = _leasesByPlan[intent];
    if (existing != null) {
      final inherited = Map.of(existing);
      inherited.removeWhere(
        (_, lease) => lease.server == node.name && lease.pool == updated.name,
      );
      _leasesByPlan[next] = inherited;
    }
    intent = next;
    return CliReply(const [], updatedIntent: next);
  }

  static final _leasesByPlan =
      Expando<
        Map<
          String,
          ({
            String ip,
            String server,
            String pool,
            String mask,
            String gateway,
            String? dns,
            DateTime? expires,
            String? domain,
          })
        >
      >();
  Map<
    String,
    ({
      String ip,
      String server,
      String pool,
      String mask,
      String gateway,
      String? dns,
      DateTime? expires,
      String? domain,
    })
  >
  get _leases {
    final leases = _leasesByPlan[intent] ??= {};
    final now = DateTime.now().toUtc();
    leases.removeWhere((_, l) => l.expires != null && !l.expires!.isAfter(now));
    return leases;
  }

  List<
    ({
      String server,
      String name,
      String start,
      String mask,
      String gateway,
      String? dns,
      int size,
      int? excludedFirst,
      int? excludedLast,
    })
  >
  _plannedDhcpPools() {
    final result =
        <
          ({
            String server,
            String name,
            String start,
            String mask,
            String gateway,
            String? dns,
            int size,
            int? excludedFirst,
            int? excludedLast,
          })
        >[];
    for (final node in intent.nodes) {
      final authored = CliDhcpPool.read(node);
      for (final p in authored) {
        final net = p.network;
        if (net == null || p.validate() != null) continue;
        result.add((
          server: node.name,
          name: p.name,
          start: net.firstHost,
          mask: net.mask,
          gateway: p.settings['default-router'] ?? '0.0.0.0',
          dns: p.settings['dns-server'],
          size: net.usableHosts,
          excludedFirst: null,
          excludedLast: null,
        ));
      }
      if (node.type == 'router' &&
          node.serviceRules['dhcp'] is Map &&
          (node.serviceRules['dhcp'] as Map)['mode'] == 'server') {
        for (final pool in DhcpPoolPlan.routerPools(intent, node.name)) {
          if (authored.any(
            (p) =>
                p.name.toLowerCase() == pool.name.toLowerCase() ||
                p.network?.network == pool.network &&
                    p.network?.mask == pool.mask,
          )) {
            continue;
          }
          final start = NetworkTools.ipToInt(pool.network);
          if (start == null || pool.prefixLength > 30) continue;
          result.add((
            server: node.name,
            name: pool.name,
            start: NetworkTools.intToIp(start + 1),
            mask: pool.mask,
            gateway: pool.gateway,
            dns: pool.dnsServer,
            size: (1 << (32 - pool.prefixLength)) - 2,
            excludedFirst: NetworkTools.ipToInt(pool.excludedFirst),
            excludedLast: NetworkTools.ipToInt(pool.excludedLast),
          ));
        }
        continue;
      }
      if (node.type != 'server' || !node.services.contains('dhcp')) continue;
      final pools = DhcpPoolPlan.configFor(intent, node.name)?['pools'];
      if (pools is! List) continue;
      for (final raw in pools) {
        if (raw is! Map) continue;
        final count = int.tryParse('${raw['maxUsers'] ?? 100}') ?? 100;
        final start = raw['startIp']?.toString() ?? '';
        final mask = raw['mask']?.toString() ?? '';
        if (count < 1 ||
            NetworkTools.ipToInt(start) == null ||
            _prefixFromMask(mask) == null) {
          continue;
        }
        result.add((
          server: node.name,
          name: '${raw['poolName'] ?? raw['name'] ?? 'LAN'}',
          start: start,
          mask: mask,
          gateway: '${raw['gateway'] ?? '0.0.0.0'}',
          dns: raw['dnsServer']?.toString(),
          size: count,
          excludedFirst: null,
          excludedLast: null,
        ));
      }
    }
    return result;
  }

  /// A switch-only walk provides direct LAN evidence when a plan has no
  /// planned client address. Do not choose among competing pools blindly.
  Set<String> _dhcpBroadcastAttachments() {
    final result = <String>{_canonicalDevice};
    final pending = <String>[_canonicalDevice];
    while (pending.isNotEmpty) {
      final current = pending.removeLast();
      for (final link in intent.links) {
        final peer = link.a == current
            ? link.b
            : link.b == current
            ? link.a
            : null;
        if (peer == null || !result.add(peer)) continue;
        if (intent.nodes.any((n) => n.name == peer && n.type == 'switch')) {
          pending.add(peer);
        }
      }
    }
    return result;
  }

  /// Follow an untagged client discovery through modeled access/trunk ports.
  /// Only actual router ingress addresses prove a local scope; do not infer
  /// relay or dot1Q encapsulation from a subinterface number.
  Set<String> _authoredDhcpIngress(String server) {
    final routerCidrs = <String>{};
    final nodes = {for (final n in intent.nodes) n.name: n};
    final work = <({String device, int vlan})>[
      (device: _canonicalDevice, vlan: 1),
    ];
    final seen = <({String device, int vlan})>{};
    bool isBridge(String n) => {
      'switch',
      'multilayer switch',
      'bridge',
      'hub',
    }.contains(nodes[n]?.type);
    bool trunk(InterfaceConfig? c) => c?.mode == 'trunk';
    bool allows(InterfaceConfig? c, int v) =>
        c == null ||
        c.trunkAllowedVlans.isEmpty ||
        c.trunkAllowedVlans.contains(v);
    InterfaceConfig? port(String d, String name) => intent.interfaces
        .where(
          (i) => i.device == d && _canonIface(i.iface) == _canonIface(name),
        )
        .firstOrNull;
    while (work.isNotEmpty) {
      final here = work.removeLast();
      if (!seen.add(here)) continue;
      for (final cable in intent.wiredLinks) {
        if (cable.a != here.device && cable.b != here.device) continue;
        final normal = cable.a == here.device;
        final peer = normal ? cable.b : cable.a;
        final peerPort = normal ? cable.bIf : cable.aIf;
        final outgoing = port(here.device, normal ? cable.aIf : cable.bIf);
        final incoming = port(peer, peerPort);
        if (outgoing?.shutdown == true || incoming?.shutdown == true) continue;
        int? tag;
        if (isBridge(here.device)) {
          if (trunk(outgoing)) {
            if (!allows(outgoing, here.vlan)) continue;
            if (here.vlan != (outgoing?.nativeVlan ?? 1)) tag = here.vlan;
          } else if (here.vlan != (outgoing?.accessVlan ?? 1)) {
            continue;
          }
        }
        if (peer == server && tag == null) {
          for (final row in intent.addressing) {
            if (row.node == server &&
                _canonIface(row.iface) == _canonIface(peerPort) &&
                _validIp(row) != null) {
              routerCidrs.add(row.ipCidr);
            }
          }
        } else if (isBridge(peer)) {
          if (tag != null && !trunk(incoming)) continue;
          final vlan =
              tag ??
              (trunk(incoming)
                  ? (incoming?.nativeVlan ?? 1)
                  : (incoming?.accessVlan ?? 1));
          if (trunk(incoming) && !allows(incoming, vlan)) continue;
          work.add((device: peer, vlan: vlan));
        }
      }
    }
    return routerCidrs;
  }

  List<String> _ipconfigRenew() {
    final cfg = _endpointCfg();
    final pools = _plannedDhcpPools();
    final isDhcpHost =
        cfg['dhcp'] == 'true' ||
        ((cfg['ip'] ?? '0.0.0.0') == '0.0.0.0' && pools.isNotEmpty);
    if (!isDhcpHost) {
      _hostReleased = false;
      return const [];
    }
    final planned = _addressingFor(
      _canonicalDevice,
    ).where((a) => _validIp(a) != null).firstOrNull;
    final lan = planned == null
        ? _dhcpBroadcastAttachments()
        : const <String>{};
    final matching = pools.where((pool) {
      final prefix = _prefixFromMask(pool.mask)!;
      final owner = intent.nodes.firstWhere((n) => n.name == pool.server);
      if (CliDhcpPool.read(owner).any((p) => p.name == pool.name)) {
        return _authoredDhcpIngress(pool.server).any(
          (cidr) =>
              NetworkTools.subnet(cidr)?.network ==
                  NetworkTools.subnet('${pool.start}/$prefix')?.network &&
              NetworkTools.parseCidr(cidr)?.$2 == prefix,
        );
      }
      if (planned == null) return lan.contains(pool.server);
      return NetworkTools.sameSubnet(planned.ipCidr, '${pool.start}/$prefix');
    }).toList();
    if (matching.length != 1) {
      return [
        matching.isEmpty
            ? 'DHCP server unavailable - no DHCP pool matches this client LAN. Request timed out.'
            : 'Multiple DHCP pools match this client LAN; cannot select one safely.',
      ];
    }
    final pool = matching.single;
    final key = _canonicalDevice.toLowerCase();
    final previous = _leases[key];
    final owner = intent.nodes.firstWhere((n) => n.name == pool.server);
    final authored = CliDhcpPool.read(
      owner,
    ).where((p) => p.name == pool.name).firstOrNull;
    final duration = authored == null
        ? null
        : CliDhcpPool.parseLease(authored.settings['lease']);
    final expires = duration == null
        ? null
        : DateTime.now().toUtc().add(duration);
    if (previous != null &&
        previous.server == pool.server &&
        previous.pool == pool.name) {
      _leases[key] = (
        ip: previous.ip,
        server: pool.server,
        pool: pool.name,
        mask: pool.mask,
        gateway: pool.gateway,
        dns: pool.dns == '0.0.0.0' ? null : pool.dns,
        expires: expires,
        domain: authored?.settings['domain-name'],
      );
      _hostReleased = false;
      return const [];
    }
    final prefix = _prefixFromMask(pool.mask)!;
    final subnet = NetworkTools.subnet('${pool.start}/$prefix');
    final start = NetworkTools.ipToInt(pool.start)!;
    final first = subnet == null
        ? null
        : NetworkTools.ipToInt(subnet.firstHost);
    final last = subnet == null ? null : NetworkTools.ipToInt(subnet.lastHost);
    if (first == null || last == null || prefix > 30) {
      return const ['DHCP pool has no usable client addresses.'];
    }
    final taken = <String>{
      pool.gateway,
      if (authored != null)
        for (final entry in authored.settings.entries)
          if (entry.key.startsWith('option '))
            ...entry.value.split(' ').skip(1),
      if (pool.dns != null) pool.dns!,
      for (final row in intent.addressing)
        if (!intent.nodes.any(
          (n) =>
              n.name == row.node &&
              n.serviceRules['addressing'] is Map &&
              (n.serviceRules['addressing'] as Map)['mode'] == 'dhcp',
        ))
          row.ipCidr.split('/').first,
      for (final lease in _leases.entries)
        if (lease.key != key) lease.value.ip,
    };
    var candidate = math.max(start, first);
    final limit = math.min(start + pool.size - 1, last);
    while (candidate <= limit) {
      if (pool.excludedFirst != null &&
          pool.excludedLast != null &&
          candidate >= pool.excludedFirst! &&
          candidate <= pool.excludedLast!) {
        candidate = pool.excludedLast! + 1;
        continue;
      }
      final ip = NetworkTools.intToIp(candidate++);
      if (taken.contains(ip)) continue;
      _leases[key] = (
        ip: ip,
        server: pool.server,
        pool: pool.name,
        mask: pool.mask,
        gateway: pool.gateway,
        dns: pool.dns == '0.0.0.0' ? null : pool.dns,
        domain: authored?.settings['domain-name'],
        expires: expires,
      );
      _hostReleased = false;
      return const [];
    }
    return const ['DHCP pool exhausted - no free client address.'];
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
    // Packet Tracer 9's `ipconfig /all`: one block per adapter with the
    // dotted IPv4/IPv6 label layout, a FastEthernet connection and a
    // Bluetooth adapter. MACs, DUID and link-local address are simulated
    // deterministically (the plan carries no burned-in addresses).
    final entries = _interfaceEntries(_canonicalDevice);
    final raw = entries.isEmpty
        ? 'FastEthernet0'
        : _fullIfaceName(entries.first.display);
    final iface = RegExp(r'^f\d').hasMatch(raw.toLowerCase())
        ? 'FastEthernet${raw.substring(1)}'
        : raw;
    final macColon = _simulatedMac(_canonicalDevice.toLowerCase());
    final mac = _dottedMac(macColon);
    final duid = _simulatedDuid(macColon);
    final bluetoothMac = _dottedMac(
      _simulatedMac('${_canonicalDevice.toLowerCase()}|bluetooth'),
    );
    final gateway = view.gw.trim().isEmpty || view.gw == '0.0.0.0'
        ? '0.0.0.0'
        : view.gw;
    final primaryKey = entries.isEmpty
        ? ''
        : _canonIface(entries.first.display);
    var globalV6 = '::';
    var linkLocalV6 = _linkLocalFromMac(macColon);
    for (final addr in intent.addressing) {
      final prefix = addr.ip6Cidr?.trim() ?? '';
      if (addr.node.toLowerCase() != _canonicalDevice.toLowerCase() ||
          _canonIface(addr.iface) != primaryKey ||
          prefix.isEmpty) {
        continue;
      }
      final ip = prefix.split('/').first;
      if (ip.toLowerCase().startsWith('fe80:')) {
        linkLocalV6 = ip;
      } else {
        globalV6 = ip;
      }
    }
    final currentLease = _leases[_canonicalDevice.toLowerCase()];
    final options = <String>[];
    if (view.dhcp && !_hostReleased && currentLease != null) {
      for (final server in intent.nodes.where(
        (n) => n.name == currentLease.server,
      )) {
        for (final pool in CliDhcpPool.read(
          server,
        ).where((p) => p.name == currentLease.pool)) {
          for (final entry in pool.settings.entries) {
            if (entry.key.startsWith('option '))
              options.add('   DHCP ' + entry.key + ' : ' + entry.value);
          }
        }
      }
    }
    final dhcpIp = view.dhcp && !_hostReleased ? _dhcpServerIp() : null;
    final dns = (view.dns == null || view.dns == '0.0.0.0')
        ? '0.0.0.0'
        : view.dns!;
    return [
      '',
      '$iface Connection:(default port)',
      '',
      '   Connection-specific DNS Suffix..: ${_leases[_canonicalDevice.toLowerCase()]?.domain ?? ''}',
      '   Physical Address................: $mac',
      '   Link-local IPv6 Address.........: $linkLocalV6',
      '   IPv6 Address....................: $globalV6',
      '   IPv4 Address....................: ${view.ip}',
      '   Subnet Mask.....................: ${view.mask}',
      '   Default Gateway.................: ::',
      '                                     $gateway',
      '   DHCP Servers....................: ${dhcpIp ?? '0.0.0.0'}',
      ...options,
      '   DHCPv6 IAID.....................: ',
      '   DHCPv6 Client DUID..............: $duid',
      '   DNS Servers.....................: ::',
      '                                     $dns',
      '',
      'Bluetooth Connection:',
      '',
      '   Connection-specific DNS Suffix..: ',
      '   Physical Address................: $bluetoothMac',
      '   Link-local IPv6 Address.........: ::',
      '   IPv6 Address....................: ::',
      '   IPv4 Address....................: 0.0.0.0',
      '   Subnet Mask.....................: 0.0.0.0',
      '   Default Gateway.................: ::',
      '                                     0.0.0.0',
      '   DHCP Servers....................: 0.0.0.0',
      '   DHCPv6 IAID.....................: ',
      '   DHCPv6 Client DUID..............: $duid',
      '   DNS Servers.....................: ::',
      '                                     0.0.0.0',
    ];
  }

  /// EUI-64 link-local IPv6 address derived from the simulated MAC.
  String _linkLocalFromMac(String colonMac) {
    final b = [for (final p in colonMac.split(':')) int.parse(p, radix: 16)];
    if (b.length != 6) return '::';
    b[0] ^= 0x02;
    String group(int hi, int lo) =>
        ((hi << 8) | lo).toRadixString(16).toUpperCase();
    return 'FE80::${group(b[0], b[1])}:${group(b[2], b[3])}:FFFE:'
        '${group(b[4], b[5])}';
  }

  /// Packet Tracer's DHCPv6 DUID shape: a fixed 8-byte prefix followed by
  /// the adapter's 6 MAC bytes, hyphen-separated and upper-case.
  String _simulatedDuid(String colonMac) {
    final prefix = _simulatedMac(
      '${_canonicalDevice.toLowerCase()}|duid',
    ).split(':').take(4).join('-');
    final mac = colonMac.split(':').join('-');
    return '00-01-00-01-$prefix-$mac'.toUpperCase();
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

  // --- command tables ------------------------------------------------------

  List<_CmdPattern> _guiPatterns() => [
    _CmdPattern('help', ['help']),
    _CmdPattern('help', ['?']),
    _CmdPattern('exit', ['exit']),
    _CmdPattern('exit', ['logout']),
    _CmdPattern('exit', ['quit']),
    _CmdPattern(
      'ping',
      ['ping'],
      extra: true,
      args: 1,
      argKind: _ArgKind.address,
    ),
    _CmdPattern('version', ['show', 'version']),
    _CmdPattern('running-config', ['show', 'running-config']),
    _CmdPattern('running-config', ['show', 'running', 'config']),
  ];

  List<_CmdPattern> _hostPatterns() => [
    _CmdPattern('help', ['help']),
    _CmdPattern('help', ['?']),
    _CmdPattern(
      'ipconfig',
      ['ipconfig'],
      extra: true,
      argChoices: {'/all', '/release', '/renew'},
    ),
    _CmdPattern(
      'ping',
      ['ping'],
      extra: true,
      args: 1,
      argKind: _ArgKind.address,
    ),
    _CmdPattern(
      'tracert',
      ['tracert'],
      extra: true,
      args: 1,
      argKind: _ArgKind.address,
    ),
    _CmdPattern(
      'tracert',
      ['traceroute'],
      extra: true,
      args: 1,
      argKind: _ArgKind.address,
    ),
    _CmdPattern('arp', ['arp'], extra: true, args: 1, argChoices: {'-a'}),
    _CmdPattern('nslookup', ['nslookup'], extra: true, args: 1),
    _CmdPattern('netstat', ['netstat'], extra: true),
    _CmdPattern('telnet', ['telnet'], extra: true, args: 1),
    _CmdPattern('ssh', ['ssh'], extra: true, args: 1),
    _CmdPattern('ftp', ['ftp'], extra: true, args: 1),
    _CmdPattern('dir', ['dir']),
    _CmdPattern('exit', ['exit']),
    _CmdPattern('exit', ['logout']),
    _CmdPattern('exit', ['quit']),
  ];

  /// Every command this device kind has, all modes together.
  List<_CmdPattern> _grammar() => isHost
      ? _hostPatterns()
      : _isGuiOnly
      ? _guiPatterns()
      : _cliPatterns();

  /// Literal keywords/closed-set arguments at the caret, in this device's
  /// current mode. Never calls handle: asking for help cannot change a plan
  /// or the session history. Never inserts placeholders as literal values.
  List<String> draftCompletions(String beforeCaret) {
    final tokens = beforeCaret.toLowerCase().trimLeft().split(RegExp(r'\s+'));
    final head = tokens.take(tokens.length - 1).toList();
    final current = tokens.last;
    final matches = <String>{};
    if (_interfaceArgContext(head)) {
      matches.addAll(_matchingInterfaceNames(current));
    }
    for (final pattern in _offered()) {
      if (!_fits(head, pattern)) continue;
      final words = head.length < pattern.words.length
          ? [pattern.words[head.length]]
          : (pattern.argChoices ?? const <String>{});
      for (final word in words) {
        if (word != '?' &&
            !word.contains('<') &&
            word.toLowerCase().startsWith(current)) {
          matches.add(word);
        }
      }
    }
    return matches.toList()..sort();
  }

  /// The commands accepted in the current mode.
  List<_CmdPattern> _offered() => [
    for (final p in _grammar())
      if (p.modes == null || p.modes!.contains(_mode)) p,
  ];

  /// What each command does, in Packet Tracer's words where a capture has
  /// them.
  static const _commandHelp = <String, String>{
    'help': 'Description of the interactive help system',
    'enable': 'Turn on privileged commands',
    'disable': 'Turn off privileged commands',
    'connect': 'Open a terminal connection',
    'disconnect': 'Disconnect an existing network connection',
    'resume': 'Resume an active network connection',
    'terminal': 'Set terminal line parameters',
    'cdp-summary': 'CDP information',
    'vtp-status': 'VTP status',
    'exit': 'Exit from the EXEC',
    'end': 'End configuration mode and return to privileged EXEC',
    'configure': 'Enter configuration mode',
    'interface': 'Select an interface to configure',
    'hostname': "Set system's network name",
    'ip-address': 'Set the IP address of an interface',
    'no-ip-address': 'Remove the IP address of an interface',
    'shutdown': 'Shutdown the selected interface',
    'ping': 'Send echo messages',
    'traceroute': 'Trace route to destination',
    'tracert': 'Trace route to destination',
    'reload': 'Halt and perform a cold restart',
    'copy': 'Copy from one file to another',
    'erase': 'Erase a filesystem',
    'nameif': 'Assign a name to this interface',
    'version': 'System hardware and software status',
    'brief': 'IP interface status and configuration, in brief',
    'ipv6-brief':
        'Configured IPv6 addresses and saved interface administrative state',
    'ipv6-route-show':
        'Modeled IPv6 connected and directly resolved static routes',
    'interfaces': 'Interface status and configuration',
    'interfaces-status': 'Show interface status',
    'interfaces-trunk': 'Show interface trunk information',
    'interfaces-switchport': 'Show interface switchport information',
    'route': 'IP routing table',
    'ip-protocols': 'IP routing protocol process parameters and statistics',
    'vlan-brief': 'VTP all VLAN status in brief',
    'clock': 'Display the system clock',
    'history': 'Display the session command history',
    'flash': 'display information about flash: file system',
    'ospf-process': 'OSPF information',
    'ospf-neighbor': 'Neighbor list',
    'ospf-interface': 'Interface information',
    'ospf-database': 'Database summary',
    'ospf-border-routers': 'Border and Boundary Router Information',
    'running-config': 'Current operating configuration',
    'startup-config': 'Startup configuration',
    'arp': 'IP ARP table',
    'cdp-neighbors': 'CDP neighbor entries',
    'mac-table': 'MAC address table',
    'spanning-tree': 'Spanning tree topology',
    'access-lists': 'List access lists',
    'users': 'Display information about terminal lines',
    'vlan': 'Create or delete a VLAN',
    'vlan-name': 'Name this VLAN',
    'ip-default-gateway': 'Set the default gateway of a switch',
    'ip-routing': 'Enable IP routing',
    'ip-route': 'Establish static routes',
    'no-ip-route': 'Remove static routes',
    'router-process': 'Enable a routing protocol process',
    'network': 'Enable routing on a network',
    'passive-interface': 'Suppress routing updates on an interface',
    'router-id': 'Set the router ID',
    'enable-secret': 'Set the privileged EXEC secret',
    'enable-password': 'Set the privileged EXEC password',
    'service-password-encryption': 'Encrypt passwords',
    'banner': 'Set the message of the day banner',
    'username': 'Establish a user account',
    'line': 'Configure a terminal line',
    'line-password': 'Set a line password',
    'line-login': 'Enable password checking on the line',
    'exec-timeout': 'Set the EXEC idle timeout',
    'description': 'Interface description',
    'no-description': 'Remove the interface description',
    'switchport-access-vlan': 'Set the access VLAN of the port',
    'switchport-mode-access': 'Make the port an access port',
    'switchport-mode-trunk': 'Make the port a trunk port',
    'switchport-trunk-native': 'Set the native VLAN of the trunk',
    'no-switchport-access-vlan': 'Clear the access VLAN of the port',
    'write': 'Write the running configuration to memory',
    'clear-counters': 'Reset the interface counters',
    'show-vlan': 'VLAN status',
    'show-vlan-id': 'VTP VLAN status by VLAN id',
    'show-vlan-name': 'VTP VLAN status by VLAN name',
    'show-ip-interface': 'IP interface status and configuration',
    'show-dhcp-binding': 'DHCP address bindings',
    'show-dhcp-pool': 'DHCP pool configuration',
    'counters-errors': 'Interface error counters',
    'logging': 'Show the logging configuration',
    'processes-cpu': 'CPU utilization',
    'memory': 'Memory statistics',
    'acl-numbered': 'Add a numbered access-list entry',
    'ip-access-list': 'Configure a named access list',
    'interface-range': 'Select a range of interfaces',
    'dhcp-pool': 'Configure a DHCP address pool',
    'acl-rule': 'Add a permit or deny rule',
    'no-acl-rule': 'Remove a rule',
    'dhcp-network': 'Define the pool subnet',
    'dhcp-default-router': 'Set the pool default gateway',
    'dhcp-dns-server': 'Set the pool DNS server',
    'dhcp-domain-name': 'Set the pool domain name',
    'dhcp-lease': 'Set the lease duration',
    'dhcp-option': 'Set an IPv4 address option',
    'dhcp-no-option': 'Remove a DHCP option',
    'nat-translations': 'NAT translations',
    'port-security': 'Port security information',
    'etherchannel-summary': 'EtherChannel summary',
    'standby-show': 'HSRP status',
    'ip-ssh': 'SSH status',
    'nslookup': 'Resolve a name or address',
    'netstat': 'Active connections',
    'telnet': 'Open a telnet connection',
    'ssh': 'Open a secure shell client connection',
    'ftp': 'Open an FTP session',
    'dir': 'List the files of the current folder',
    'ipconfig': 'IP configuration',
  };

  /// What a keyword means while it is only the start of a command.
  static const _keywordHelp = <String, String>{
    'show': 'Show running system information',
    'banner': 'Set a banner',
    'access-list': 'Configure an access list',
    'ip access-list': 'Configure a named access list',
    'ip dhcp': 'DHCP configuration',
    'show interfaces': 'Interface status and configuration',
    'show ip': 'IP information',
    'show ip interface': 'IP interface status and configuration',
    'show cdp': 'CDP information',
    'show cdp neighbors detail': 'Show detailed information',
    'show clock detail': 'Display detailed information',
    'show mac': 'MAC address table information',
    'show mac address-table dynamic': 'dynamic entry type',
    'show mac address-table static': 'static entry type',
    'show mac address-table interfaces': 'interface entry type',
    'show spanning-tree active': 'Report on active interfaces only',
    'show spanning-tree detail': 'Detailed information',
    'show spanning-tree inconsistentports': 'Show inconsistent ports',
    'show spanning-tree interface':
        'Spanning Tree interface status and configuration',
    'show spanning-tree summary': 'Summary of port states',
    'show spanning-tree vlan': 'VLAN Switch Spanning Trees',
    'show ospf': 'OSPF information',
    'show ip dhcp': 'DHCP information',
    'show ip ospf': 'OSPF information',
    'show vlan': 'VLAN information',
    'ip': 'IP interface subcommands',
    'ip address': 'Set the IP address of an interface',
    'no': 'Negate a command or set its defaults',
    'no shutdown': 'Enable the interface',
    'logout': 'Exit from the EXEC',
    'quit': 'Close the terminal',
    'terminal': 'Set terminal line parameters',
    'show vtp': 'VTP information',
  };

  /// How a command's arguments are written out in full, by the command's
  /// words.
  static const _argumentNames = <String, List<String>>{
    'ping': ['<ip-or-hostname>'],
    'traceroute': ['<ip-or-hostname>'],
    'tracert': ['<ip-or-hostname>'],
    'interface': ['<name>'],
    'hostname': ['<name>'],
    'ip address': ['<ip>', '<mask>'],
    'nameif': ['<name>'],
    'security-level': ['<level>'],
    'ipconfig': ['[/all|/release|/renew]'],
    'arp': ['-a'],
    'vlan': ['<1-4094>'],
    'no vlan': ['<1-4094>'],
    'name': ['<word>'],
    'ip default-gateway': ['<ip>'],
    'ip route': ['<network>', '<mask>', '<next-hop>'],
    'router': ['<protocol>'],
    'network': ['<network>', '<wildcard>', 'area', '<area>'],
    'passive-interface': ['<interface>'],
    'router-id': ['<ip>'],
    'banner motd': ['<text>'],
    'username': ['<name>', 'secret', '<password>'],
    'line': ['<line>'],
    'show vlan id': ['<id>'],
    'access-list': ['<1-199>', 'permit|deny'],
    'ip access-list': ['standard|extended', '<name>'],
    'interface range': ['<range>'],
    'ip dhcp pool': ['<name>'],
    'permit': ['<rule>'],
    'deny': ['<rule>'],
    'remark': ['<text>'],

    'default-router': ['<ip>'],
    'dns-server': ['<ip>'],
    'domain-name': ['<name>'],
    'lease': ['<days>'],
    'option': ['<code>', 'ip', '<ip>'],
    'nslookup': ['<name-or-ip>'],
    'telnet': ['<ip-or-host>'],
    'ssh': ['<ip-or-host>'],
    'ftp': ['<ip-or-host>'],
  };

  /// Argument names that depend on the command rather than its words: the
  /// OSPF `network ... area ...` and the DHCP `network <ip> <mask>` share a
  /// spelling, so the id decides which placeholders are shown.
  static const _idArgumentNames = <String, List<String>>{
    'dhcp-network': ['<network>', '<mask>'],
  };

  static List<String> _argumentsFor(_CmdPattern p) =>
      _idArgumentNames[p.id] ?? _argumentNames[p.words.join(' ')] ?? const [];

  static String _usage(_CmdPattern p) =>
      [...p.words, ..._argumentsFor(p)].join(' ');

  /// The description of the keyword [path] ends with, when [p] is one of
  /// the commands it leads to.
  static String _describe(List<String> path, _CmdPattern p) {
    final own = _keywordHelp[path.join(' ')];
    if (own != null) return own;
    return path.length == p.words.length ? _helpOf(p.id) : '';
  }

  /// Help text for any command id, including the stored-keyword commands
  /// that have no hand-written entry.
  static String _helpOf(String id) =>
      _commandHelp[id] ??
      (id.startsWith('store-')
          ? 'Configuration command, stored in this session'
          : '');

  static String _labelOf(_CmdPattern p) =>
      _cmdLabels[p.id] ??
      (p.id.startsWith('store-') ? '${p.words.join(' ')} ...' : p.id);

  /// The current mode as a person would name it.
  String get modeName => switch (_mode) {
    _CliMode.user => 'user EXEC',
    _CliMode.privileged => 'privileged EXEC',
    _CliMode.config => 'global configuration',
    _CliMode.configIf => 'interface configuration',
    _CliMode.configVlan => 'VLAN configuration',
    _CliMode.configRouter => 'router configuration',
    _CliMode.configLine => 'line configuration',
    _CliMode.configDhcp => 'DHCP pool configuration',
    _CliMode.configAcl => 'access-list configuration',
  };

  // --- help while typing ---------------------------------------------------

  static final _word = RegExp(r'\S+');
  static final _ipv4Attempt = RegExp(r'^\d+(\.\d+){3}$');

  /// How the line being typed stands with the commands of the current
  /// mode, and what would finish or fix it. Read from the same table
  /// [handle] answers from, so a [CliTyping.valid] line is one the device
  /// accepts.
  CliAssist assess(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return const CliAssist.empty();
    final lower = [
      for (final m in _word.allMatches(trimmed)) m.group(0)!.toLowerCase(),
    ];
    if (lower.last.contains('?')) {
      return const CliAssist(
        state: CliTyping.valid,
        command: '?',
        description: 'Lists the commands that can come next',
      );
    }
    if (lower.first == 'cls' || lower.first == 'clr') {
      return CliAssist(
        state: CliTyping.valid,
        command: lower.first,
        description: 'Clear the console',
      );
    }

    // The best standing of each command. Aliases of one command (exit and
    // logout) are read as one, so they never look like rivals.
    final standing = <String, ({bool complete, _CmdPattern pattern})>{};
    for (final p in _offered()) {
      final complete = _standing(lower, p);
      if (complete == null) continue;
      final known = standing[p.id];
      if (known == null || (complete && !known.complete)) {
        standing[p.id] = (complete: complete, pattern: p);
      }
    }
    final done = [
      for (final entry in standing.entries)
        if (entry.value.complete) entry.value,
    ];
    if (done.length == 1) {
      // A stored keyword can finish early (`ipv6 address` needs no more
      // words) while a real command with the same typed words still waits
      // for arguments (`ip address`). Keep the real command's prompt.
      final stored = done.single.pattern.id.startsWith('store-');
      final waiting = standing.values.any(
        (e) =>
            !e.complete &&
            e.pattern.words.length <= lower.length &&
            e.pattern.args > 0,
      );
      if (stored && waiting) return _unfinished(line, lower, standing);
      return _argumentsChecked(
        line,
        lower,
        done.single.pattern,
        standing.keys.toSet(),
      );
    }
    if (done.length > 1) {
      // An exact keyword beats a longer word that only starts with it:
      // typing `vpdn` is the `vpdn` command, not the `vpdn-group` one.
      int exactWords(_CmdPattern p) {
        var score = 0;
        final shared = math.min(lower.length, p.words.length);
        for (var j = 0; j < shared; j++) {
          if (p.words[j] == lower[j]) score++;
        }
        return score;
      }

      final topExact = done.map((d) => exactWords(d.pattern)).reduce(math.max);
      final exact = [
        for (final d in done)
          if (exactWords(d.pattern) == topExact) d,
      ];
      // A longer command wins over a shorter one that only takes optional
      // arguments: `show ip interface brief` is one command, not the
      // `show ip interface [name]` form with a filter called "brief".
      final longest = exact.map((d) => d.pattern.words.length).reduce(math.max);
      final best = [
        for (final d in exact)
          if (d.pattern.words.length == longest) d,
      ];
      if (best.length == 1) {
        return _argumentsChecked(
          line,
          lower,
          best.single.pattern,
          standing.keys.toSet(),
        );
      }
      final commands = [for (final d in best) _usage(d.pattern)];
      return CliAssist(
        state: CliTyping.invalid,
        problem: 'It could be more than one command: ${_listOf(commands)}',
        suggestions: [
          for (final d in done)
            CliSuggestion(_usage(d.pattern), _helpOf(d.pattern.id)),
        ],
      );
    }
    if (standing.isEmpty) return _wrongLine(trimmed, lower);
    return _unfinished(line, lower, standing);
  }

  /// How a typed line stands with one command: null when it is not how the
  /// command begins, false when it is a start of it, true when it is the
  /// whole command with the arguments it needs.
  bool? _standing(List<String> lower, _CmdPattern p) {
    final n = lower.length, m = p.words.length;
    if (n > m && !p.extra) return null;
    for (var j = 0; j < math.min(n, m); j++) {
      if (!_keywordFits(lower[j], p.words[j])) return null;
    }
    if (n < m) return false;
    return n - m >= p.args;
  }

  CliAssist _unfinished(
    String line,
    List<String> lower,
    Map<String, ({bool complete, _CmdPattern pattern})> standing,
  ) {
    final n = lower.length;
    // A word followed by a space is finished; so is one that already spells
    // a keyword in full, even if a longer keyword (`interfaces`) also fits.
    var finished = line != line.trimRight();
    final spellings = <String>{}; // what the word being typed can become
    final following = <String>{}; // what can come after it
    for (final entry in standing.values) {
      final p = entry.pattern;
      if (!entry.complete &&
          n <= p.words.length &&
          p.words[n - 1] == lower[n - 1]) {
        finished = true;
      }
    }
    for (final entry in standing.values) {
      if (entry.complete) continue;
      final p = entry.pattern;
      if (n < p.words.length) {
        if (finished) {
          if (p.words[n - 1] != lower[n - 1]) continue;
          // Keep the compact hints after typing a bare "no" familiar.
          // A space asks for the complete list; "no ipv" also finds IPv6.
          final askForEveryFamily = line != line.trimRight();
          if (!askForEveryFamily &&
              n == 1 &&
              lower.single == 'no' &&
              p.words[n] == 'ipv6') {
            continue;
          }
          following.add(p.words[n]);
        } else {
          spellings.add(p.words[n - 1]);
        }
      } else {
        final names = _argumentsFor(p);
        (finished ? following : spellings).addAll(
          names.skip(n - p.words.length),
        );
      }
    }
    final only = standing.length == 1 ? standing.values.single.pattern : null;
    return CliAssist(
      state: CliTyping.partial,
      command: only == null ? null : _usage(only),
      description: only == null ? null : _helpOf(only.id),
      nextWords: _ordered(finished ? following : spellings),
    );
  }

  /// A whole command of this mode, once its arguments have been looked at.
  CliAssist _argumentsChecked(
    String line,
    List<String> lower,
    _CmdPattern p,
    Set<String> ids,
  ) {
    final args = lower.skip(p.words.length).toList();
    final problem = _argumentProblem(p, args);
    if (problem != null) {
      return CliAssist(
        state: CliTyping.invalid,
        problem: problem,
        suggestions: _argumentFixes(p, args),
      );
    }
    final next = <String>{
      if (args.isEmpty && p.extra && p.id == 'route') '<IPv4-address>',
      if (args.isEmpty && p.id == 'ipv6-route-show') '<IPv6-address>',
      for (final other in _offered())
        if (ids.contains(other.id) &&
            _standing(lower, other) == false &&
            lower.length < other.words.length)
          other.words[lower.length],
    };
    return CliAssist(
      state: CliTyping.valid,
      command: _usage(p),
      description: _helpOf(p.id),
      nextWords: _ordered(next),
    );
  }

  String? _ipv4LookupProblem(List<String> args) {
    if (args.isEmpty) return null;
    if (args.length != 1) {
      return 'Supply one IPv4 destination or one route protocol.';
    }
    final word = args.single;
    if (_routeFilterOf(word) != null ||
        (RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$').hasMatch(word) &&
            NetworkTools.ipToInt(word) != null)) {
      return null;
    }
    return 'Expected an IPv4 destination or ospf, static, connected.';
  }

  static String? _ipv6LookupProblem(List<String> args) {
    if (args.isEmpty) return null;
    if (args.length != 1) return 'Supply one unicast IPv6 destination.';
    final ip = Ipv6Lab.address(args.single);
    return ip == null || Ipv6Lab.isLinkLocal(ip)
        ? 'Supply an unscoped global or unique-local IPv6 destination.'
        : null;
  }

  /// Why the arguments of a whole command are wrong, if they are.
  String? _argumentProblem(_CmdPattern p, List<String> args) {
    if (p.id == 'route') return _ipv4LookupProblem(args);
    if (p.id == 'ipv6-route-show') return _ipv6LookupProblem(args);
    if (p.id == 'interface' && args.isNotEmpty) {
      final name = args.join('');
      return _selectableInterface(name)
          ? null
          : "$_hostname has no interface '$name'";
    }
    if (p.id == 'router-process') return _routingProcessProblem(args);
    if (p.id == 'network' &&
        _routerProtocol == 'rip' &&
        (args.length != 1 || NetworkTools.ipToInt(args.first) == null)) {
      return 'RIP takes one IPv4 network address, for example 10.0.0.0.';
    }
    final choices = p.argChoices;
    if (choices != null) {
      for (final arg in args) {
        if (!choices.contains(arg)) {
          final spelled = choices.toList()..sort();
          return "'$arg' does not go with ${p.words.join(' ')}: it takes "
              '${_listOf(spelled)}';
        }
      }
      return null;
    }
    // Only an address with all four parts is judged: `192.168.1` is an
    // address on its way, not a wrong one.
    String? badAddress(String arg, String what) =>
        _ipv4Attempt.hasMatch(arg) && NetworkTools.ipToInt(arg) == null
        ? "'$arg' is not a valid $what"
        : null;
    switch (p.argKind) {
      case _ArgKind.any:
        return null;
      case _ArgKind.address:
        for (final arg in args) {
          final bad = badAddress(arg, 'IPv4 address');
          if (bad != null) return bad;
        }
        return null;
      case _ArgKind.addressAndMask:
        for (final arg in args.take(2)) {
          final bad = badAddress(arg, 'IPv4 address or mask');
          if (bad != null) return bad;
        }
        return null;
      case _ArgKind.interface:
        if (args.isEmpty || _hasInterface(args.first)) return null;
        return "$_hostname has no interface '${args.first}'";
    }
  }

  // An inventory of supported CLI data interfaces, not all connectors or
  // every module this chassis could theoretically accept. If the exact
  // module set is unknown, only ports shared by every variant are inferred.
  Map<String, String> _selectionPorts() {
    final node = _deviceNode;
    final ports = <String, String>{};
    if (node == null) return ports;
    final variants = PtHardwareCheck.variantsForNode(node);
    if (variants.isNotEmpty) {
      Set<String> dataPorts(PtHardwareVariant v) => {
        for (final p in v.ports)
          if (!p.inferred && _physicalPort.hasMatch(p.name)) ptPortName(p.name),
      };
      final common = variants
          .map(dataPorts)
          .reduce((a, b) => a.intersection(b));
      for (final port in variants.first.ports) {
        final key = ptPortName(port.name);
        if (common.contains(key)) ports[key] = port.name;
      }
    }
    // Explicit plan references can also describe an installed expansion.
    for (final entry in _interfaceEntries(_canonicalDevice)) {
      ports[ptPortName(entry.display)] = entry.display;
    }
    for (final cfg in intent.interfaces) {
      if (cfg.device.toLowerCase() == _canonicalDevice.toLowerCase()) {
        ports.putIfAbsent(ptPortName(cfg.iface), () => cfg.iface);
      }
    }
    return ports;
  }

  static final _physicalPort = RegExp(
    r'^(?:fastethernet|gigabitethernet|tengigabitethernet|ethernet|serial|fiber)\d',
    caseSensitive: false,
  );
  static final _logicalPort = RegExp(
    r'^(?:loopback|lo|vlan|port-channel|po|tunnel)\d+$',
    caseSensitive: false,
  );

  bool _selectableInterface(String name) {
    final ports = _selectionPorts();
    if (ports.containsKey(ptPortName(name)) || _logicalPort.hasMatch(name)) {
      return true;
    }
    final sub = RegExp(r'^([^.]+)\.(\d+)$').firstMatch(name);
    return sub != null && ports.containsKey(ptPortName(sub[1]!));
  }

  bool _interfaceArgContext(List<String> words) =>
      !isHost &&
      !_isGuiOnly &&
      configMode &&
      words.length == 1 &&
      words.first.isNotEmpty &&
      'interface'.startsWith(words.first) &&
      _resolveCli([words.first, 'port']).id == 'interface';

  Iterable<String> _matchingInterfaceNames(String prefix) {
    final key = ptPortName(prefix);
    return _selectionPorts().entries
        .where(
          (e) =>
              e.key.startsWith(key) ||
              e.value.toLowerCase().startsWith(prefix.toLowerCase()),
        )
        .map((e) => e.value);
  }

  bool _hasInterface(String name) {
    final wanted = _canonIface(name);
    return _interfaceEntries(
      _canonicalDevice,
    ).any((entry) => _canonIface(entry.display) == wanted);
  }

  /// The same command with a wrong interface name replaced by the device's
  /// interfaces, the closest spelling first.
  List<CliSuggestion> _argumentFixes(_CmdPattern p, List<String> args) {
    if (p.argKind != _ArgKind.interface || args.isEmpty) return const [];
    final typed = args.first.toLowerCase();
    int slips(String name) => _distance(typed, name.toLowerCase());
    final names =
        (p.id == 'interface'
              ? _selectionPorts().values.toList()
              : [
                  for (final entry in _interfaceEntries(_canonicalDevice))
                    entry.display,
                ])
          ..sort((a, b) {
            final bySlips = slips(a).compareTo(slips(b));
            return bySlips != 0 ? bySlips : a.compareTo(b);
          });
    final lead = p.words.join(' ');
    return [
      for (final name in names.take(4))
        CliSuggestion('$lead $name', 'An interface of $_hostname'),
    ];
  }

  /// A line no command of this mode begins with.
  CliAssist _wrongLine(String trimmed, List<String> lower) {
    if (isHost && 'show'.startsWith(lower.first)) {
      return const CliAssist(
        state: CliTyping.invalid,
        problem: "'show' is not a host command here - try ipconfig",
      );
    }
    final elsewhere = _elsewhere(trimmed, lower);
    if (elsewhere != null) {
      return CliAssist(state: CliTyping.invalid, problem: elsewhere);
    }
    final bad = _firstBadWord(lower);
    final problem = bad == 0
        ? "'${lower[0]}' is not a command "
              '${isHost ? 'here' : 'of $modeName mode'}'
        : "'${lower[bad]}' does not follow '${lower.take(bad).join(' ')}'";
    return CliAssist(
      state: CliTyping.invalid,
      problem: problem,
      suggestions: _closest(lower),
    );
  }

  /// Why a line that is a whole command of this device is not one here: it
  /// belongs to another mode. Null when that is not what is wrong. [line] is
  /// the line as typed, [lower] its words in lower case.
  String? _elsewhere(String line, List<String> lower) {
    if (isHost) return null;
    final modes = <_CliMode>{};
    var entersConfiguration = false;
    for (final p in _grammar()) {
      if (_standing(lower, p) != true) continue;
      modes.addAll(p.modes ?? const {_CliMode.user, _CliMode.privileged});
      if (p.id == 'configure') entersConfiguration = true;
    }
    if (modes.isEmpty || modes.contains(_mode)) return null;
    final configuration =
        entersConfiguration ||
        modes.contains(_CliMode.config) ||
        modes.contains(_CliMode.configIf) ||
        modes.contains(_CliMode.configVlan) ||
        modes.contains(_CliMode.configRouter) ||
        modes.contains(_CliMode.configLine) ||
        modes.contains(_CliMode.configDhcp) ||
        modes.contains(_CliMode.configAcl);
    return "'$line' is ${configuration ? 'a configuration command' : 'a privileged EXEC command'}. "
        '${_howToReach(modes, configuration: configuration)}';
  }

  String _howToReach(Set<_CliMode> modes, {required bool configuration}) {
    return switch (_mode) {
      _CliMode.user when configuration =>
        'Type enable, then configure terminal.',
      _CliMode.privileged when configuration =>
        'Type configure terminal first.',
      _CliMode.user => 'Type enable first.',
      _CliMode.config when modes.contains(_CliMode.configVlan) =>
        'Type vlan <id> first.',
      _CliMode.config when modes.contains(_CliMode.configRouter) =>
        'Type router <protocol> first.',
      _CliMode.config when modes.contains(_CliMode.configLine) =>
        'Type line <line> first.',
      _CliMode.config when modes.contains(_CliMode.configDhcp) =>
        'Type ip dhcp pool <name> first.',
      _CliMode.config when modes.contains(_CliMode.configAcl) =>
        'Type ip access-list extended <name> first.',
      _CliMode.config
          when modes.contains(_CliMode.configIf) &&
              !modes.contains(_CliMode.config) =>
        'Type interface <name> first.',
      _CliMode.config || _CliMode.configIf
          when modes.contains(_CliMode.config) &&
              !modes.contains(_CliMode.configIf) =>
        'Type exit first.',
      _ => 'Type end first.',
    };
  }

  /// Where a line stops being a command of this mode: the first word that
  /// no offered command continues with.
  int _firstBadWord(List<String> lower) {
    for (var j = 0; j < lower.length; j++) {
      final followed = _offered().any(
        (p) => j < p.words.length && _keywordFits(lower[j], p.words[j]),
      );
      if (!followed) return j;
    }
    return lower.length;
  }

  /// The commands of this mode that are one or two slips of the keyboard
  /// away from a wrong line (`shwo ip route`), best first. Everything the
  /// line got right before the slip must still fit, and the slip is judged
  /// only at the word where the line stops, so `show ip rouet` is offered
  /// `show ip route`, not every command that begins with `show`. An
  /// abbreviation is never counted as a slip.
  List<CliSuggestion> _closest(List<String> lower) {
    final bad = _firstBadWord(lower);
    if (bad >= lower.length) return const [];
    final local = _corrections(lower, bad, _offered());
    if (local.isNotEmpty || _mode != _CliMode.config) return local;

    // A misspelled interface command at the global prompt (for example
    // "ip adress") can be corrected without suggesting the IPv6 family.
    // Say where it can be run rather than treating it as a global command.
    return _corrections(
      lower,
      bad,
      _grammar().where((p) => p.modes?.contains(_CliMode.configIf) ?? false),
      guidance: 'Type interface <name> first.',
    );
  }

  List<CliSuggestion> _corrections(
    List<String> lower,
    int bad,
    Iterable<_CmdPattern> patterns, {
    String? guidance,
  }) {
    final seen = <String>{};
    final found = <({int cost, int depth, _CmdPattern p})>[];
    for (final p in patterns) {
      if (p.words.length <= bad) continue;
      var fits = true;
      for (var j = 0; j < bad; j++) {
        if (!_keywordFits(lower[j], p.words[j])) {
          fits = false;
          break;
        }
      }
      if (!fits) continue;
      final cost = _distance(lower[bad], p.words[bad]);
      if (cost == 0 || cost > 2) continue; // another command, not a slip
      var depth = bad;
      final shared = math.min(lower.length, p.words.length);
      for (var j = bad + 1; j < shared; j++) {
        if (!_keywordFits(lower[j], p.words[j])) break;
        depth = j + 1;
      }
      if (!seen.add(p.id)) continue;
      found.add((cost: cost, depth: depth, p: p));
    }
    found.sort((a, b) {
      final byCost = a.cost.compareTo(b.cost);
      if (byCost != 0) return byCost;
      final byDepth = b.depth.compareTo(a.depth);
      return byDepth != 0 ? byDepth : _usage(a.p).compareTo(_usage(b.p));
    });
    return [
      for (final f in found.take(4))
        CliSuggestion(
          _usage(f.p),
          guidance == null ? _helpOf(f.p.id) : '$guidance ${_helpOf(f.p.id)}',
        ),
    ];
  }

  /// Edit distance with swapped neighbouring letters counted as one slip
  /// (`shwo` for `show`).
  static int _distance(String a, String b) {
    final n = a.length, m = b.length;
    if (n == 0 || m == 0) return math.max(n, m);
    var twoBack = List<int>.generate(m + 1, (j) => j); // distance row i-2
    var oneBack = List<int>.generate(m + 1, (j) => j); // distance row i-1
    var current = List<int>.filled(m + 1, 0);
    for (var i = 1; i <= n; i++) {
      current[0] = i;
      for (var j = 1; j <= m; j++) {
        final change = a[i - 1] == b[j - 1] ? 0 : 1;
        var best = math.min(oneBack[j] + 1, current[j - 1] + 1);
        best = math.min(best, oneBack[j - 1] + change);
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
          best = math.min(best, twoBack[j - 2] + 1);
        }
        current[j] = best;
      }
      twoBack = oneBack;
      oneBack = current;
      current = List<int>.filled(m + 1, 0);
    }
    return oneBack[m];
  }

  /// Words in alphabetical order, with an argument's place (`<mask>`) last.
  static List<String> _ordered(Iterable<String> words) {
    bool placeholder(String word) =>
        word.startsWith('<') || word.startsWith('[');
    final list = words.toList()
      ..sort((a, b) {
        final byKind = (placeholder(a) ? 1 : 0) - (placeholder(b) ? 1 : 0);
        return byKind != 0 ? byKind : a.compareTo(b);
      });
    return list;
  }

  static String _listOf(List<String> items) => switch (items.length) {
    0 => '',
    1 => items.single,
    _ => '${items.take(items.length - 1).join(', ')} or ${items.last}',
  };

  // --- `?` -----------------------------------------------------------------

  /// `?` in a line: the keywords that can follow what is typed before it,
  /// in the layout Packet Tracer uses. A `?` on its own lists the commands
  /// of the current mode, and `<cr>` closes the list when the line is
  /// already a whole command. Null when the line holds no `?`.
  List<String>? _contextHelp(List<String> lower) {
    final last = lower.last;
    final cut = last.indexOf('?');
    if (cut < 0) return null;
    // `show ip int?` asks about the word being typed; `show ip ?` asks
    // what may follow it.
    final attached = cut > 0;
    final head = [
      ...lower.take(lower.length - 1),
      if (attached) last.substring(0, cut),
    ];
    if ((!attached && _interfaceArgContext(head)) ||
        (attached && head.length == 2 && _interfaceArgContext([head.first]))) {
      final prefix = attached ? head.last : '';
      final names = _matchingInterfaceNames(prefix).toList()..sort();
      return [
        for (final name in names) '  $name',
        if (_mode == _CliMode.config && 'range'.startsWith(prefix)) '  range',
        if (names.isEmpty)
          '  No matching ports recorded in the plan or selected hardware template.',
      ];
    }
    if (!attached && head.length >= 3) {
      final patterns = _offered();
      for (final p in patterns) {
        if (p.id != 'ipv6-route-show' || !_fits(head.take(3).toList(), p)) {
          continue;
        }
        final args = head.skip(3).toList();
        if (args.isEmpty) {
          return const [
            '  <IPv6-address>  Look up one modeled destination (no prefix or scope)',
            '  <cr>           List modeled IPv6 routes',
          ];
        }
        final problem = _ipv6LookupProblem(args);
        return [if (problem == null) '  <cr>' else '% $problem'];
      }
    }
    final captured = ptCapturedHelp(
      isSwitch: _isSwitchLike,
      mode: _mode.name,
      head: head.join(' '),
      attached: attached,
    );
    if (captured != null) return captured;
    final rows = <String, String>{};
    final keptIds = <String>{};
    var complete = false;
    // One row per word; a word is left out only when it is a bare alias of
    // a command already listed (`interfaces` next to `interface`), while a
    // word Packet Tracer lists on its own (logout next to exit) stays.
    void offer(String word, String text, String id) {
      if (rows.containsKey(word)) {
        if (text.isNotEmpty && rows[word]!.isEmpty) rows[word] = text;
        return;
      }
      // Deeper in a command, one spelling per command (`route`, not also
      // `routes`); at the top, Packet Tracer lists every keyword it takes
      // (exit, logout and quit together).
      if (head.isNotEmpty && keptIds.contains(id)) return;
      rows[word] = text;
      keptIds.add(id);
    }

    for (final p in _offered()) {
      final words = p.words;
      // `?` is how help is asked for, not something it lists.
      if (words.length == 1 && words.first == '?') continue;
      // Packet Tracer's user EXEC `?` omits `help` (asked for with `?`) and
      // the `quit` alias; both still work when typed.
      if (head.isEmpty &&
          _mode == _CliMode.user &&
          words.length == 1 &&
          (words.first == 'help' || words.first == 'quit')) {
        continue;
      }
      if (attached) {
        if (head.isNotEmpty && head.length <= words.length && _fits(head, p)) {
          offer(
            words[head.length - 1],
            _describe(words.sublist(0, head.length), p),
            p.id,
          );
        }
        continue;
      }
      if (head.length < words.length) {
        if (head.isNotEmpty && !_fits(head, p)) continue;
        offer(
          words[head.length],
          _describe(words.sublist(0, head.length + 1), p),
          p.id,
        );
      } else if (head.length == words.length) {
        if (!_fits(head, p)) continue;
        complete = true;
      } else if (p.extra && _fits(head.sublist(0, words.length), p)) {
        complete = true; // the line is this command, with arguments
      }
    }
    final width = rows.keys.fold(
      0,
      (longest, word) => math.max(longest, word.length),
    );
    final keywords = rows.keys.toList()..sort();
    return [
      if (head.isEmpty)
        switch (_mode) {
          _CliMode.config => 'Configure commands:',
          _CliMode.configIf => 'Interface configuration commands:',
          _CliMode.configVlan => 'VLAN configuration commands:',
          _CliMode.configRouter => 'Router configuration commands:',
          _CliMode.configLine => 'Line configuration commands:',
          _CliMode.configDhcp => 'DHCP pool configuration commands:',
          _CliMode.configAcl => 'Access-list configuration commands:',
          _ => 'Exec commands:',
        },
      for (final word in keywords)
        '  ${word.padRight(width + 2)}${rows[word]}'.trimRight(),
      if (complete) '  <cr>',
    ];
  }

  /// IPv4 "ip" already names its own command family. Do not broaden an
  /// explicitly selected IPv4 family to IPv6 when resolving, completing or
  /// correcting later words. Shorter prefixes can still find both families.
  static bool _keywordFits(String typed, String keyword) =>
      !(typed == 'ip' && keyword == 'ipv6') && keyword.startsWith(typed);

  /// Whether [tokens] is how the first tokens.length words of [p] begin.
  static bool _fits(List<String> tokens, _CmdPattern p) {
    if (tokens.length > p.words.length) return false;
    for (var j = 0; j < tokens.length; j++) {
      if (!_keywordFits(tokens[j], p.words[j])) return false;
    }
    return true;
  }

  /// What Packet Tracer 9 prints for a line it cannot read. Its first word
  /// is tried as a computer name; a later word that no command continues
  /// gets the `^` marker, five columns right of where that word starts in
  /// the command as typed (as recorded on R1 and SW1 for `show ip bogus`).
  List<String> _rejected(List<String> lower) {
    final bad = _firstBadWord(lower);
    if (bad == 0) {
      return [
        'Translating "${lower[0]}"...domain server (255.255.255.255)',
        // The switch capture has a blank line before the error; the router
        // capture does not.
        if (_isSwitchLike) '',
        '% Unknown command or computer name, or unable to find computer address',
      ];
    }
    final start = lower.take(bad).fold(0, (sum, word) => sum + word.length + 1);
    return [' ' * (start + 5) + '^', _invalidInput];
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
          out.add('  ${_labelOf(p)}');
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
      'VLAN configuration:',
      ...section({_CliMode.configVlan}),
      'Router configuration:',
      ...section({_CliMode.configRouter}),
      'Line configuration:',
      ...section({_CliMode.configLine}),
      'DHCP pool configuration:',
      ...section({_CliMode.configDhcp}),
      'Access-list configuration:',
      ...section({_CliMode.configAcl}),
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
    '  nslookup <name-or-ip>',
    '  netstat',
    '  telnet <ip-or-host>',
    '  ssh <ip-or-host>',
    '  ftp <ip-or-host>',
    '  dir',
    '  cls',
    '  exit',
    '  help',
  ];

  // --- session configuration -----------------------------------------------

  /// `vlan <id>` / `no vlan <id>`: selects the VLAN configuration mode and
  /// records the VLAN. Deleting also drops the `name` lines that follow it,
  /// which is what a running-config edit would do.
  CliReply _vlanCommand(List<String> lower, List<String> original) {
    final isDelete = lower.first == 'no';
    final idIndex = isDelete ? 2 : 1;
    if (original.length <= idIndex) return const CliReply([_invalidInput]);
    final id = int.tryParse(original[idIndex]);
    if (id == null || id < 1 || id > 4094) {
      return const CliReply(['% VLAN id must be a number from 1 to 4094']);
    }
    if (isDelete) {
      final start = _sessionConfig.indexWhere(
        (l) => l.toLowerCase() == 'vlan $id',
      );
      if (start >= 0) {
        var end = start + 1;
        while (end < _sessionConfig.length &&
            _sessionConfig[end].toLowerCase().startsWith('name ')) {
          end++;
        }
        _sessionConfig.removeRange(start, end);
      }
      if (intent.vlans.contains(id)) {
        final next = intent.copyWith(
          vlans: intent.vlans.where((v) => v != id).toList(),
        );
        intent = next;
        return CliReply(const [], updatedIntent: next);
      }
      return const CliReply([]);
    }
    _mode = _CliMode.configVlan;
    final line = 'vlan $id';
    if (!_sessionConfig.contains(line)) _sessionConfig.add(line);
    if (!intent.vlans.contains(id)) {
      final next = intent.copyWith(vlans: [...intent.vlans, id]..sort());
      intent = next;
      return CliReply(const [], updatedIntent: next);
    }
    return const CliReply([]);
  }

  /// Stores a typed configuration line verbatim (deduplicated). IOS answers
  /// nothing to these commands, and neither does the simulator.
  CliReply _storeConfigLine(List<String> original) {
    final line = original.join(' ').trim();
    if (line.isEmpty) return const CliReply([]);
    final lower = line.toLowerCase();
    if (_mode == _CliMode.configIf &&
        _currentIface != null &&
        !_currentIfaceIsRange) {
      final key = _canonIface(_currentIface!);
      _ifaceDisplayByCanon.putIfAbsent(key, () => _currentIface!);
      _ifaceSessionLines.putIfAbsent(key, () => <String>[]).add(lower);
    }
    if (lower.startsWith('ip access-list ')) {
      if (!_sessionConfig.contains(line)) _sessionConfig.add(line);
      _currentAclHeader = lower;
      return const CliReply([]);
    }
    final aclRule =
        _mode == _CliMode.configAcl &&
        (lower.startsWith('permit ') ||
            lower.startsWith('deny ') ||
            lower.startsWith('remark '));
    if (aclRule) {
      // Deduplicate inside the current named ACL only. Two ACLs may hold
      // the same rule, so this check must not look at other blocks. A new
      // rule is inserted at the end of that ACL's own block, not appended
      // to the end of the config where it would read as another ACL's rule.
      if (!_aclRuleExists(lower)) {
        final end = _aclBlockEnd();
        if (end == null) {
          _sessionConfig.add(line);
        } else {
          _sessionConfig.insert(end, line);
        }
      }
      return _applyTypedAclRule(original);
    }
    if (!_sessionConfig.contains(line)) _sessionConfig.add(line);
    return _applyTypedInterfaceLine(lower, line);
  }

  /// When a config-if line maps to a typed [InterfaceConfig] field, update
  /// the plan and hand the new intent back through [CliReply.updatedIntent]
  /// so the canvas, saved project and generated IOS configuration all see
  /// the student's edit. Lines the typed model does not carry stay in the
  /// session running config only.
  CliReply _applyTypedInterfaceLine(String lower, String original) {
    if (_mode != _CliMode.configIf || _currentIface == null) {
      return const CliReply([]);
    }
    final words = lower.split(RegExp(r'\s+'));
    if (lower.startsWith('description ')) {
      // Keep the case the student typed in the description itself.
      final trimmed = original.trim();
      return _updateInterfaceConfig(
        description: trimmed.substring('description '.length).trim(),
      );
    }
    if (lower == 'switchport mode access') {
      return _updateInterfaceConfig(mode: 'access');
    }
    if (lower == 'switchport mode trunk') {
      return _updateInterfaceConfig(mode: 'trunk');
    }
    if (words.length >= 4 &&
        words[0] == 'switchport' &&
        words[1] == 'access' &&
        words[2] == 'vlan') {
      final id = int.tryParse(words[3]);
      if (id != null) return _updateInterfaceConfig(accessVlan: id);
    }
    if (words.length >= 5 &&
        words[0] == 'switchport' &&
        words[1] == 'trunk' &&
        words[2] == 'native' &&
        words[3] == 'vlan') {
      final id = int.tryParse(words[4]);
      if (id != null) return _updateInterfaceConfig(nativeVlan: id);
    }
    if (lower.startsWith('no switchport trunk allowed vlan')) {
      return _updateInterfaceConfig(trunkAllowedVlans: const []);
    }
    if (words.length >= 5 &&
        words[0] == 'switchport' &&
        words[1] == 'trunk' &&
        words[2] == 'allowed' &&
        words[3] == 'vlan') {
      final rest = [
        for (final w in words.sublist(4))
          if (w != 'add' && w != 'remove' && w != 'except') w,
      ].join(',');
      if (words.contains('all') || rest == 'all') {
        return _updateInterfaceConfig(trunkAllowedVlans: const []);
      }
      if (words.contains('none')) {
        return _updateInterfaceConfig(trunkAllowedVlans: const []);
      }
      final ids = <int>[];
      for (final part in rest.split(',')) {
        if (part.isEmpty) continue;
        final range = part.split('-');
        final start = int.tryParse(range[0]);
        final end = range.length > 1 ? int.tryParse(range[1]) : start;
        if (start == null || end == null || end < start || end > 4094) continue;
        for (var i = start; i <= end && ids.length < 4094; i++) {
          ids.add(i);
        }
      }
      if (ids.isNotEmpty) {
        return _updateInterfaceConfig(trunkAllowedVlans: ids);
      }
    }
    if (words.length >= 2 && words[0] == 'channel-protocol') {
      if (words[1] == 'lacp' || words[1] == 'pagp') {
        return _updateInterfaceConfig(channelProtocol: words[1]);
      }
    }
    if (words.length >= 3 &&
        words[0] == 'channel-group' &&
        int.tryParse(words[1]) != null) {
      final modeIndex = words.indexOf('mode');
      final mode = modeIndex >= 0 && modeIndex + 1 < words.length
          ? words[modeIndex + 1]
          : '';
      final protocol = mode == 'active' || mode == 'passive'
          ? 'lacp'
          : (mode == 'desirable' || mode == 'auto' ? 'pagp' : null);
      return _updateInterfaceConfig(
        channelGroup: words[1],
        channelProtocol: protocol,
      );
    }
    if (words.length >= 3 &&
        words[0] == 'ip' &&
        words[1] == 'nat' &&
        (words[2] == 'inside' || words[2] == 'outside')) {
      return _updateInterfaceConfig(natSide: words[2]);
    }
    if (words.length >= 4 && words[0] == 'ip' && words[1] == 'access-group') {
      final tokens = original.trim().split(RegExp(r'\s+'));
      final name = tokens.length > 2 ? tokens[2] : words[2];
      if (words[3] == 'in') return _updateInterfaceConfig(aclIn: name);
      if (words[3] == 'out') return _updateInterfaceConfig(aclOut: name);
    }
    if (words.length >= 2 && words[0] == 'standby') {
      final group = int.tryParse(words[1]);
      if (group != null) {
        if (words.length >= 4 && words[2] == 'ip') {
          return _updateInterfaceConfig(
            standbyGroup: group,
            standbyVirtualIp: words[3],
          );
        }
        if (words.length >= 4 && words[2] == 'priority') {
          final priority = int.tryParse(words[3]);
          if (priority != null) {
            return _updateInterfaceConfig(
              standbyGroup: group,
              standbyPriority: priority,
            );
          }
        }
        return _updateInterfaceConfig(standbyGroup: group);
      }
    }
    return const CliReply([]);
  }

  // Resolve all selected ports before entering range mode. Missing ports must
  // not produce a partly applied command or a misleading success response.
  List<String>? _resolveInterfaceRange(String expression) {
    final available = <String, String>{
      for (final port in _selectionPorts().values) _canonIface(port): port,
    };
    final names = <String, String>{};
    final pattern = RegExp(r'^([a-z][a-z-]*\d+/[\d/]*?)(\d+)(?:-(\d+))?$');
    for (final term in expression.split(',')) {
      final raw = term.replaceAll(RegExp(r'\s+'), '').toLowerCase();
      final match = pattern.firstMatch(raw);
      if (match == null) return null;
      final first = int.tryParse(match[2]!);
      final last = int.tryParse(match[3] ?? match[2]!);
      if (first == null || last == null || last < first || last - first >= 64) {
        return null;
      }
      for (var i = first; i <= last; i++) {
        final key = _canonIface('${match[1]}$i');
        final name = available[key];
        if (name == null) return null;
        names[key] = name;
        if (names.length > 128) return null;
      }
    }
    return names.isEmpty ? null : names.values.toList(growable: false);
  }

  CliReply _updateInterfaceConfig({
    String? description,
    bool clearDescription = false,
    int? accessVlan,
    bool clearAccessVlan = false,
    String? mode,
    int? nativeVlan,
    List<int>? trunkAllowedVlans,
    bool? shutdown,
    String? channelGroup,
    String? channelProtocol,
    int? standbyGroup,
    int? standbyPriority,
    String? standbyVirtualIp,
    String? natSide,
    String? aclIn,
    String? aclOut,
  }) {
    final iface = _currentIface;
    if (iface == null) return const CliReply([_invalidInput]);
    final ports = _currentIfaceIsRange ? _interfaceRange : [iface];
    if (ports.isEmpty) return const CliReply([_invalidInput]);
    final device = _canonicalDevice;
    InterfaceConfig update(String port) {
      final existing = intent.interfaceConfigFor(device, port);
      return InterfaceConfig(
        device: device,
        iface: existing?.iface ?? port,
        mode: mode ?? existing?.mode,
        accessVlan: clearAccessVlan
            ? null
            : (accessVlan ?? existing?.accessVlan),
        nativeVlan: nativeVlan ?? existing?.nativeVlan,
        trunkAllowedVlans:
            trunkAllowedVlans ?? existing?.trunkAllowedVlans ?? const [],
        shutdown: shutdown ?? existing?.shutdown,
        description: clearDescription
            ? null
            : (description ?? existing?.description),
        channelGroup: channelGroup ?? existing?.channelGroup,
        channelProtocol: channelProtocol ?? existing?.channelProtocol,
        standbyGroup: standbyGroup ?? existing?.standbyGroup,
        standbyPriority: standbyPriority ?? existing?.standbyPriority,
        standbyVirtualIp: standbyVirtualIp ?? existing?.standbyVirtualIp,
        natSide: natSide ?? existing?.natSide,
        aclIn: aclIn ?? existing?.aclIn,
        aclOut: aclOut ?? existing?.aclOut,
      );
    }

    final keys = ports.map(NetworkIntent.ifaceKey).toSet();
    final list = [
      for (final c in intent.interfaces)
        if (!(c.device == device &&
            keys.contains(NetworkIntent.ifaceKey(c.iface))))
          c,
      for (final port in ports) update(port),
    ];
    intent = intent.copyWith(interfaces: list);
    return CliReply(const [], updatedIntent: intent);
  }

  /// Reply time-to-live as Packet Tracer shows it: infrastructure devices
  /// answer with 255, hosts start at 128 and lose one per router forwarded.
  int _replyTtl(ReachabilityVerdict verdict, String from) {
    final targetType = _typeOf(verdict.to);
    if (_routingTypes.contains(targetType) ||
        _switchTypes.contains(targetType) ||
        targetType == 'switch' ||
        targetType == 'asa') {
      return 255;
    }
    var routers = 0;
    for (final node in verdict.hopNodes) {
      if (node.toLowerCase() == from.toLowerCase()) continue;
      if (_routingTypes.contains(_typeOf(node))) routers++;
    }
    return math.max(1, 128 - routers);
  }

  /// User/privileged `connect`, `telnet` and `ssh`: resolved against the plan
  /// (honest about reachability) instead of opening a real socket.
  CliReply _remoteCli(List<String> original, {required bool secure}) {
    if (original.length < 2) return const CliReply([_invalidInput]);
    final arg = original[1];
    final isIpLiteral = NetworkTools.ipToInt(arg) != null;
    String targetName;
    String displayIp;
    if (isIpLiteral) {
      final ipInt = NetworkTools.ipToInt(arg)!;
      displayIp = NetworkTools.intToIp(ipInt);
      final owner = _ownerByIpInt(ipInt);
      if (owner == null) {
        return CliReply([
          'Trying $displayIp ...',
          '% Connection timed out; remote host not responding',
        ]);
      }
      targetName = owner;
    } else {
      final node = _nodeByName(arg);
      if (node == null) {
        return CliReply([
          'Translating "$arg"...domain server (255.255.255.255)',
          '% Unknown command or computer name, or unable to find computer address',
        ]);
      }
      targetName = node.name;
      String? ip;
      for (final row in _addressingFor(node.name)) {
        ip = _validIp(row);
        if (ip != null) break;
      }
      displayIp = ip ?? node.name;
    }
    if (targetName.toLowerCase() == _canonicalDevice.toLowerCase()) {
      return CliReply([
        'Trying $displayIp ... Open',
        '% This console is already on $targetName.',
      ]);
    }
    final verdict = TopologyReasoner.explain(
      plan: intent,
      from: _canonicalDevice,
      to: targetName,
      target: 'can $_canonicalDevice connect to $targetName',
    );
    if (verdict.reachable == true) {
      return CliReply([
        'Trying $displayIp ... Open',
        '',
        '% Simulated ${secure ? 'SSH' : 'Telnet'} connection to $targetName. '
            'This console stays on $_hostname; open the $targetName terminal '
            'from the workspace to configure it.',
      ]);
    }
    return CliReply([
      'Trying $displayIp ...',
      '% Connection timed out; remote host not responding',
    ]);
  }

  /// The value of the most recent session-config line starting with
  /// [prefix] (lower case, with its trailing space), or null.
  String? _sessionConfigValue(String prefix) {
    for (final line in _sessionConfig.reversed) {
      final trimmed = line.trim();
      final lower = trimmed.toLowerCase();
      if (lower.startsWith(prefix)) {
        return trimmed.substring(prefix.length).trim();
      }
    }
    return null;
  }

  List<String> _showVtpStatus() {
    final raw = _simulatedMac(
      '${_canonicalDevice.toLowerCase()}|vtp',
    ).replaceAll(':', '').toUpperCase();
    final deviceId =
        '${raw.substring(0, 4)}.${raw.substring(4, 8)}.${raw.substring(8, 12)}';
    final vlanCount = <int>{
      1,
      ...intent.vlans,
      ..._sessionVlans().keys,
      1002,
      1003,
      1004,
      1005,
    }.length;
    final digest = _simulatedMac(
      '${_canonicalDevice.toLowerCase()}|vtp-md5',
    ).replaceAll(':', '').toUpperCase().padRight(32, '0');
    String pair(int i) => '0x${digest.substring(i, i + 2)}';
    final runningVersion = _sessionConfigValue('vtp version ') ?? '1';
    final domain = _sessionConfigValue('vtp domain ') ?? '';
    final modeValue = _sessionConfigValue('vtp mode ')?.toLowerCase();
    final operatingMode = modeValue == 'client'
        ? 'Client'
        : modeValue == 'transparent'
        ? 'Transparent'
        : 'Server';
    return [
      'VTP Version capable             : 1 to 2',
      'VTP version running             : $runningVersion',
      'VTP Domain Name                 : $domain',
      'VTP Pruning Mode                : Disabled',
      'VTP Traps Generation            : Disabled',
      'Device ID                       : $deviceId',
      'Configuration last modified by 0.0.0.0 at 0-0-00 00:00:00',
      'Local updater ID is 0.0.0.0 (no valid interface found)',
      '',
      'Feature VLAN : ',
      '--------------',
      'VTP Operating Mode                : $operatingMode',
      'Maximum VLANs supported locally   : 255',
      'Number of existing VLANs          : $vlanCount',
      'Configuration Revision            : 0',
      'MD5 digest                        : ${pair(0)} ${pair(2)} ${pair(4)} ${pair(6)} ${pair(8)} ${pair(10)} ${pair(12)} ${pair(14)} ',
      '                                    ${pair(16)} ${pair(18)} ${pair(20)} ${pair(22)} ${pair(24)} ${pair(26)} ${pair(28)} ${pair(30)} ',
    ];
  }

  List<String> _showNatTranslations() {
    final rules = [
      for (final line in _sessionConfig)
        if (line.trim().toLowerCase().startsWith('ip nat inside source'))
          line.trim(),
    ];
    final typed = [
      for (final r in intent.natRules)
        if (r.device == _canonicalDevice) r,
    ];
    if (rules.isEmpty && typed.isEmpty) {
      return const ['% NAT is not configured'];
    }
    final out = <String>[
      'Pro  Inside global     Inside local      Outside local     Outside global',
    ];
    for (final rule in rules) {
      final words = rule.split(RegExp(r'\s+'));
      var local = '---';
      var global = '---';
      if (words.length >= 7 && words[4].toLowerCase() == 'static') {
        local = words[5];
        global = words[6];
      } else if (words.length >= 7 && words[4].toLowerCase() == 'list') {
        local = 'list ${words[5]}';
        if (words.length >= 9 && words[6].toLowerCase() == 'interface') {
          global = words[7];
        } else if (words.length >= 8) {
          global = words[7];
        }
      }
      out.add(
        '---  ${global.padRight(17)} ${local.padRight(17)} '
        '---               ---',
      );
    }
    if (rules.isEmpty) {
      for (final r in typed) {
        final local = r.poolName ?? r.inside;
        final global = r.overloadInterface ?? r.outside;
        out.add(
          '---  ${global.padRight(17)} ${local.padRight(17)} '
          '---               ---',
        );
      }
    }
    return out;
  }

  String _portDisplayFor(String canonOrRaw) {
    final canon = _canonIface(canonOrRaw);
    for (final e in _interfaceEntries(_canonicalDevice)) {
      if (_canonIface(e.display) == canon) return _shortPortName(e.display);
    }
    return _shortPortName(_ifaceDisplayByCanon[canon] ?? canonOrRaw);
  }

  List<String> _showPortSecurity(List<String> original) {
    final byIface = <String, List<String>>{};
    for (final entry in _ifaceSessionLines.entries) {
      final lines = [
        for (final line in entry.value)
          if (line.contains('port-security')) line,
      ];
      if (lines.isNotEmpty) byIface[entry.key] = lines;
    }
    String? filter;
    if (original.length > 3 && original[2].toLowerCase() == 'interface') {
      filter = original[3];
    } else if (original.length > 2) {
      filter = original[2];
    }
    if (byIface.isEmpty) {
      return const ['% No ports configured with port security'];
    }
    final out = <String>[
      'Secure Port  MaxSecureAddr  CurrentAddr  SecurityViolation  Security Action',
      '            (Count)        (Count)      (Count)            (Count)',
      '--------------------------------------------------------------------------------',
    ];
    var matched = 0;
    for (final entry in byIface.entries) {
      if (filter != null && _canonIface(entry.key) != _canonIface(filter)) {
        continue;
      }
      matched++;
      var max = 1;
      var action = 'Shutdown';
      for (final line in entry.value) {
        final maximum = RegExp(r'maximum\s+(\d+)').firstMatch(line);
        if (maximum != null) max = int.parse(maximum.group(1)!);
        if (line.contains('violation')) {
          final value = line.split(RegExp(r'\s+')).last;
          action = value == 'restrict'
              ? 'Restrict'
              : value == 'protect'
              ? 'Protect'
              : 'Shutdown';
        }
      }
      out.add(
        '${_portDisplayFor(entry.key).padRight(13)}'
        '${max.toString().padRight(15)}'
        '${'0'.padRight(13)}'
        '${'0'.padRight(19)}'
        '$action',
      );
    }
    if (matched == 0) {
      return const ['% No ports configured with port security'];
    }
    return out;
  }

  List<String> _showEtherchannelSummary() {
    final ports = <String, List<String>>{};
    final protocols = <String, String>{};
    for (final entry in _ifaceSessionLines.entries) {
      for (final line in entry.value) {
        final match = RegExp(
          r'^channel-group\s+(\d+)(?:\s+mode\s+(\S+))?',
        ).firstMatch(line);
        if (match == null) continue;
        final group = match.group(1)!;
        final mode = match.group(2) ?? '';
        ports
            .putIfAbsent(group, () => <String>[])
            .add(_portDisplayFor(entry.key));
        protocols[group] = mode == 'active' || mode == 'passive'
            ? 'LACP'
            : 'PAgP';
      }
    }
    for (final c in intent.interfaces) {
      if (c.device != _canonicalDevice || c.channelGroup == null) continue;
      final group = c.channelGroup!;
      final port = _shortPortName(c.iface);
      final list = ports.putIfAbsent(group, () => <String>[]);
      if (!list.contains(port)) list.add(port);
      protocols.putIfAbsent(
        group,
        () => c.channelProtocol == 'pagp' ? 'PAgP' : 'LACP',
      );
    }
    if (ports.isEmpty) {
      return const ['% No EtherChannel groups are configured'];
    }
    final groups = ports.keys.toList()
      ..sort((a, b) => int.parse(a).compareTo(int.parse(b)));
    final out = <String>[
      'Number of channel-groups in use: ${groups.length}',
      'Number of aggregators:           ${groups.length}',
      '',
      'Group  Port-channel  Protocol    Ports',
      '------+-------------+-----------+--------------------------------------------',
    ];
    for (final group in groups) {
      final proto = protocols[group] ?? 'LACP';
      final names = ports[group]!.map((p) => '$p(P)').join(' ');
      final head = '${group.padRight(6)} Po$group(SU)'.padRight(20);
      out.add('$head${proto.padRight(11)}$names');
    }
    return out;
  }

  List<String> _showStandby() {
    final rows = [
      for (final c in intent.interfaces)
        if (c.device == _canonicalDevice && c.standbyGroup != null) c,
    ];
    if (rows.isEmpty) return const ['% HSRP is not configured'];
    final out = <String>[];
    for (final c in rows) {
      out.add('${_shortPortName(c.iface)} - Group ${c.standbyGroup}');
      if (c.standbyVirtualIp != null) {
        out.add('  Virtual IP address is ${c.standbyVirtualIp}');
      }
      final priority = c.standbyPriority ?? 100;
      out.add('  Priority $priority (configured $priority)');
    }
    return out;
  }

  List<String> _showIpSsh() {
    final config = [
      for (final line in _sessionConfig) line.trim().toLowerCase(),
    ];
    final hasKey = config.any(
      (l) =>
          l.startsWith('crypto key generate rsa') ||
          l == 'crypto key generate rsa',
    );
    final hasVersion = config.any((l) => l.startsWith('ip ssh version'));
    if (!hasKey && !hasVersion) {
      return const ['SSH Disabled - version 1.99'];
    }
    final version = config.any((l) => l.startsWith('ip ssh version 2'))
        ? '2.0'
        : '1.5';
    return [
      'SSH Enabled - version $version',
      'Authentication methods:publickey,keyboard-interactive,password',
    ];
  }

  /// True when [rule] is already stored inside the current named ACL's rule
  /// block (the contiguous rule lines right after its header).
  bool _aclRuleExists(String rule) {
    final header = _currentAclHeader;
    if (header == null) return false;
    final start = _sessionConfig.indexWhere((l) => l.toLowerCase() == header);
    if (start < 0) return false;
    for (var i = start + 1; i < _sessionConfig.length; i++) {
      if (!_isAclRuleLine(_sessionConfig[i])) break;
      if (_sessionConfig[i].trim().toLowerCase() == rule) return true;
    }
    return false;
  }

  /// Index just past the current named ACL's rule block, or null when the
  /// header is not in the session config yet.
  int? _aclBlockEnd() {
    final header = _currentAclHeader;
    if (header == null) return null;
    final start = _sessionConfig.indexWhere((l) => l.toLowerCase() == header);
    if (start < 0) return null;
    var end = start + 1;
    while (end < _sessionConfig.length && _isAclRuleLine(_sessionConfig[end])) {
      end++;
    }
    return end;
  }

  static bool _isAclRuleLine(String line) {
    final t = line.trim().toLowerCase();
    return t.startsWith('permit ') ||
        t.startsWith('deny ') ||
        t.startsWith('remark ');
  }

  // --- typed plan persistence ---------------------------------------------

  /// Writes [next] into the session and returns it as the intent update.
  CliReply _withUpdatedIntent(List<String> lines, NetworkIntent next) {
    intent = next;
    return CliReply(lines, updatedIntent: next);
  }

  RoutingInstanceConfig? _typedInstanceFor(String device) => intent
      .routingInstances
      .where((r) => r.device.toLowerCase() == device.toLowerCase())
      .firstOrNull;

  NetworkIntent _withInstance(String device, RoutingInstanceConfig next) =>
      intent.copyWith(
        routingInstances: [
          for (final r in intent.routingInstances)
            if (r.device.toLowerCase() != device.toLowerCase()) r,
          next,
        ],
      );

  /// `router ospf|eigrp|rip|bgp <id>`: starts the process in the session and
  /// records the typed routing instance on this device.
  static const _supportedRoutingProtocols = {'ospf', 'eigrp', 'rip', 'bgp'};

  static String? _routingProcessProblem(List<String> args) {
    if (args.isEmpty || !_supportedRoutingProtocols.contains(args.first)) {
      return 'Unsupported routing protocol in this simulator.';
    }
    final protocol = args.first;
    if (protocol == 'rip') {
      return args.length == 1
          ? null
          : 'router rip does not take a process number.';
    }
    final id = args.length == 2 ? int.tryParse(args[1]) : null;
    final maximum = protocol == 'bgp' ? 4294967295 : 65535;
    return id != null && id >= 1 && id <= maximum
        ? null
        : 'Enter $protocol followed by a valid number (1–$maximum).';
  }

  CliReply _routerProcessCommand(List<String> original) {
    final args = original.skip(1).map((part) => part.toLowerCase()).toList();
    final problem = _routingProcessProblem(args);
    if (problem != null) return CliReply(['% $problem']);
    final protocol = args.first;
    final id = args.length == 2 ? int.parse(args[1]) : null;
    final stored = _storeConfigLine(original);
    _mode = _CliMode.configRouter;
    _routerProtocol = protocol;
    _routerProcessId = id;
    final device = _canonicalDevice;
    final existing = _typedInstanceFor(device);
    final next = RoutingInstanceConfig(
      device: device,
      protocol: protocol,
      processId: protocol == 'ospf' ? id : existing?.processId,
      autonomousSystem: (protocol == 'eigrp' || protocol == 'bgp')
          ? id
          : existing?.autonomousSystem,
      ospfAreas: existing?.ospfAreas ?? const [],
      ospfInterfaceAreas: existing?.ospfInterfaceAreas ?? const {},
      ospfPassive: existing?.ospfPassive ?? const {},
      networks: existing?.networks ?? const [],
      staticRoutes: existing?.staticRoutes ?? const [],
      ipv6StaticRoutes: existing?.ipv6StaticRoutes ?? const [],
      neighbors: existing?.neighbors ?? const [],
    );
    return _withUpdatedIntent(stored.lines, _withInstance(device, next));
  }

  /// `network ...` inside config-router mode: stores the statement verbatim
  /// in the typed instance and records the OSPF area when one is stated.
  CliReply _routerNetworkCommand(List<String> original) {
    final protocol = _routerProtocol;
    if (protocol == null || original.length < 2) {
      return const CliReply([_invalidInput]);
    }
    if (original.length == 2 &&
        (!const {'rip', 'eigrp', 'bgp'}.contains(protocol) ||
            NetworkTools.ipToInt(original[1]) == null)) {
      return const CliReply([_invalidInput]);
    }
    if (protocol == 'rip' &&
        (original.length != 2 || NetworkTools.ipToInt(original[1]) == null)) {
      return const CliReply([_invalidInput]);
    }
    final stored = _storeConfigLine(original);
    final device = _canonicalDevice;
    final existing = _typedInstanceFor(device);
    final statement = original.skip(1).join(' ').trim();
    final networks = [...?existing?.networks];
    if (!networks.contains(statement)) networks.add(statement);
    final areas = [...?existing?.ospfAreas];
    if (protocol == 'ospf') {
      final areaAt = original.indexWhere((w) => w.toLowerCase() == 'area');
      if (areaAt >= 0 && areaAt + 1 < original.length) {
        final area = int.tryParse(original[areaAt + 1]);
        if (area != null && !areas.contains(area)) areas.add(area);
      }
    }
    final next = RoutingInstanceConfig(
      device: device,
      protocol: protocol,
      processId:
          existing?.processId ?? (protocol == 'ospf' ? _routerProcessId : null),
      autonomousSystem:
          existing?.autonomousSystem ??
          ((protocol == 'eigrp' || protocol == 'bgp')
              ? _routerProcessId
              : null),
      ospfAreas: areas,
      ospfInterfaceAreas: existing?.ospfInterfaceAreas ?? const {},
      ospfPassive: existing?.ospfPassive ?? const {},
      networks: networks,
      staticRoutes: existing?.staticRoutes ?? const [],
      ipv6StaticRoutes: existing?.ipv6StaticRoutes ?? const [],
      neighbors: existing?.neighbors ?? const [],
    );
    return _withUpdatedIntent(stored.lines, _withInstance(device, next));
  }

  /// Parses `ip route <net> <mask> <next-hop> [distance]` (or a CIDR prefix)
  /// into the device's typed static route list.
  CliReply _ipRouteCommand(List<String> original) {
    final parsed = _parseRouteWords(original);
    if (parsed == null) return const CliReply([_invalidInput]);
    final device = _canonicalDevice;
    final existing = _typedInstanceFor(device);
    final route = StaticRouteConfig(
      prefix: parsed.prefix,
      prefixLength: parsed.prefixLength,
      nextHop: parsed.nextHop,
      administrativeDistance: parsed.distance,
      displayPrefixInCidr: parsed.usedCidr,
    );
    final routes = [
      for (final r in existing?.staticRoutes ?? const <StaticRouteConfig>[])
        if (!(r.prefix == parsed.prefix &&
            r.prefixLength == parsed.prefixLength &&
            r.nextHop == parsed.nextHop &&
            (r.administrativeDistance ?? 1) == (parsed.distance ?? 1)))
          r,
      route,
    ];
    final next =
        (existing ??
                RoutingInstanceConfig(
                  device: device,
                  protocol:
                      _supportedRoutingProtocols.contains(
                        intent.routing.toLowerCase(),
                      )
                      ? intent.routing.toLowerCase()
                      : 'static',
                ))
            .copyWith(staticRoutes: routes);
    return _withUpdatedIntent(const [], _withInstance(device, next));
  }

  /// `no ip route ...`: removes the session line and the typed route.
  CliReply _noIpRouteCommand(List<String> original) {
    final removed = _removeConfigLine(original);
    final parsed = _parseRouteWords(original);
    if (parsed == null) return removed;
    final device = _canonicalDevice;
    final existing = _typedInstanceFor(device);
    if (existing == null) {
      return removed;
    }
    final routes = [
      for (final r in existing.staticRoutes)
        if (!(r.prefix == parsed.prefix &&
            r.prefixLength == parsed.prefixLength &&
            r.nextHop == parsed.nextHop &&
            (r.administrativeDistance ?? 1) == (parsed.distance ?? 1)))
          r,
    ];
    if (routes.length == existing.staticRoutes.length) return removed;
    return _withUpdatedIntent(
      removed.lines,
      _withInstance(device, existing.copyWith(staticRoutes: routes)),
    );
  }

  /// Shared parser for `ip route` / `no ip route` words.
  ({
    String prefix,
    int prefixLength,
    String nextHop,
    int? distance,
    bool usedCidr,
  })?
  _parseRouteWords(List<String> original) {
    final at = original.indexWhere((w) => w.toLowerCase() == 'route');
    if (at < 0 || at + 2 >= original.length) return null;
    final rest = original.sublist(at + 1);
    String? prefix;
    int? prefixLength;
    int nextAt;
    final usedCidr = rest.first.contains('/');
    if (usedCidr) {
      final parts = rest[0].split('/');
      prefix = parts[0];
      prefixLength = parts.length > 1 ? int.tryParse(parts[1]) : null;
      nextAt = 1;
    } else if (rest.length >= 3) {
      prefix = rest[0];
      prefixLength = _prefixFromMask(rest[1]);
      nextAt = 2;
    } else {
      return null;
    }
    if (prefixLength == null) return null;
    final nextHop = nextAt < rest.length ? rest[nextAt] : '';
    final distance = nextAt + 1 < rest.length
        ? int.tryParse(rest[nextAt + 1])
        : null;
    final net = NetworkTools.subnet('$prefix/$prefixLength');
    if (net == null ||
        net.network != prefix ||
        NetworkTools.ipToInt(nextHop) == null ||
        rest.length > nextAt + 2 ||
        (rest.length > nextAt + 1 &&
            (distance == null || distance < 1 || distance > 255))) {
      return null;
    }
    return (
      prefix: prefix,
      prefixLength: prefixLength,
      nextHop: nextHop,
      distance: distance,
      usedCidr: usedCidr,
    );
  }

  NetworkIntent _withAcl(AccessListConfig next) => intent.copyWith(
    accessLists: [
      for (final a in intent.accessLists)
        if (!(a.device.toLowerCase() == next.device.toLowerCase() &&
            a.name.toLowerCase() == next.name.toLowerCase()))
          a,
      next,
    ],
  );

  /// `access-list <number> permit|deny ...`: stores the numbered ACL rule in
  /// the session and in the device's typed access lists.
  CliReply _numberedAclCommand(List<String> original) {
    final stored = _storeConfigLine(original);
    if (original.length < 4) return stored;
    final name = original[1];
    final number = int.tryParse(name);
    if (number == null) return stored;
    final extended = number >= 100 && number <= 199;
    final rule = _parseAclRuleTokens(original.sublist(2), extended: extended);
    if (rule == null) return stored;
    return _upsertAclRule(name, extended, rule, stored.lines);
  }

  /// `ip access-list standard|extended <name>`: registers the typed access
  /// list on this device so rules typed in its config-acl mode land in it.
  CliReply _namedAclCommand(List<String> original) {
    final stored = _storeConfigLine(original);
    if (original.length < 4) return stored;
    final kind = original[2].toLowerCase();
    final name = original.sublist(3).join(' ');
    _currentAclHeader = 'ip access-list $kind $name'.toLowerCase();
    final device = _canonicalDevice;
    final existing = intent.accessLists
        .where(
          (a) =>
              a.device.toLowerCase() == device.toLowerCase() &&
              a.name.toLowerCase() == name.toLowerCase(),
        )
        .firstOrNull;
    if (existing != null) return stored;
    final next = _withAcl(
      AccessListConfig(
        device: device,
        name: name,
        extended: kind == 'extended',
      ),
    );
    return _withUpdatedIntent(stored.lines, next);
  }

  /// A `permit`/`deny` typed inside a named ACL block.
  CliReply _applyTypedAclRule(List<String> original) {
    final header = _currentAclHeader;
    if (header == null) return const CliReply([]);
    final hw = header.trim().split(RegExp(r'\s+'));
    if (hw.length < 4) return const CliReply([]);
    final extended = hw[2] == 'extended';
    final name = hw.sublist(3).join(' ');
    final rule = _parseAclRuleTokens(original, extended: extended);
    if (rule == null) return const CliReply([]);
    return _upsertAclRule(name, extended, rule);
  }

  CliReply _upsertAclRule(
    String name,
    bool extended,
    AclRule rule, [
    List<String> lines = const [],
  ]) {
    final device = _canonicalDevice;
    final existing = intent.accessLists
        .where(
          (a) =>
              a.device.toLowerCase() == device.toLowerCase() &&
              a.name.toLowerCase() == name.toLowerCase(),
        )
        .firstOrNull;
    final base =
        existing ??
        AccessListConfig(device: device, name: name, extended: extended);
    if (base.rules.contains(rule)) return CliReply(lines);
    final next = _withAcl(base.copyWith(rules: [...base.rules, rule]));
    return _withUpdatedIntent(lines, next);
  }

  /// `no <rule>` inside a named ACL block: removes it from session and plan.
  CliReply _removeAclRuleCommand(List<String> original) {
    final removed = _removeConfigLine(original);
    final header = _currentAclHeader;
    if (header == null || original.length < 3) return removed;
    final hw = header.trim().split(RegExp(r'\s+'));
    if (hw.length < 4) return removed;
    final extended = hw[2] == 'extended';
    final name = hw.sublist(3).join(' ');
    final rule = _parseAclRuleTokens(original.sublist(1), extended: extended);
    if (rule == null) return removed;
    final device = _canonicalDevice;
    final existing = intent.accessLists
        .where(
          (a) =>
              a.device.toLowerCase() == device.toLowerCase() &&
              a.name.toLowerCase() == name.toLowerCase(),
        )
        .firstOrNull;
    if (existing == null) return removed;
    final rules = [
      for (final r in existing.rules)
        if (r != rule) r,
    ];
    if (rules.length == existing.rules.length) return removed;
    return _withUpdatedIntent(
      removed.lines,
      _withAcl(existing.copyWith(rules: rules)),
    );
  }

  static bool _isIpv4Token(String token) {
    final parts = token.split('.');
    if (parts.length != 4) return false;
    for (final p in parts) {
      final n = int.tryParse(p);
      if (n == null || n < 0 || n > 255) return false;
    }
    return true;
  }

  /// Parses the words of one ACL rule (`permit|deny [protocol] <source>
  /// [<destination>] [eq <port>]`) into an [AclRule]. Operands are kept in
  /// the canonical `any` / `host x.x.x.x` / `network wildcard` forms;
  /// anything unrecognised returns null and leaves the plan untouched.
  AclRule? _parseAclRuleTokens(List<String> tokens, {required bool extended}) {
    if (tokens.isEmpty) return null;
    final action = tokens.first.toLowerCase();
    if (action != 'permit' && action != 'deny') return null;
    var i = 1;
    String? protocol;
    if (extended) {
      const protocols = {
        'ip',
        'icmp',
        'tcp',
        'udp',
        'eigrp',
        'ospf',
        'gre',
        'igmp',
      };
      if (i < tokens.length && protocols.contains(tokens[i].toLowerCase())) {
        protocol = tokens[i].toLowerCase();
        i++;
      }
    }
    String? operand() {
      if (i >= tokens.length) return null;
      final t = tokens[i].toLowerCase();
      if (t == 'any') {
        i++;
        return 'any';
      }
      if (t == 'host' && i + 1 < tokens.length) {
        final host = 'host ${tokens[i + 1].toLowerCase()}';
        i += 2;
        return host;
      }
      if (_isIpv4Token(tokens[i])) {
        if (i + 1 < tokens.length && _isIpv4Token(tokens[i + 1])) {
          final pair =
              '${tokens[i].toLowerCase()} ${tokens[i + 1].toLowerCase()}';
          i += 2;
          return pair;
        }
        final single = 'host ${tokens[i].toLowerCase()}';
        i++;
        return single;
      }
      return null;
    }

    final source = operand();
    if (source == null) return null;
    if (!extended) {
      return AclRule(action: action, source: source, destination: 'any');
    }
    final destination = operand();
    if (destination == null) return null;
    String? eqPort;
    if (i + 1 < tokens.length && tokens[i].toLowerCase() == 'eq') {
      eqPort = tokens[i + 1].toLowerCase();
    }
    return AclRule(
      action: action,
      protocol: protocol,
      source: source,
      destination: destination,
      eqPort: eqPort,
    );
  }

  /// The `no` form: removes the stored line with the same wording.
  CliReply _removeConfigLine(List<String> original) {
    final target = original.skip(1).join(' ').trim().toLowerCase();
    _sessionConfig.removeWhere((l) => l.toLowerCase() == target);
    return const CliReply([]);
  }

  /// A password line. The typed value is never echoed: the running config
  /// shows the simulated MD5 form, which is what Packet Tracer's
  /// `service password-encryption` produces.
  CliReply _storeSecretLine(List<String> original, String prefix) {
    final words = prefix.split(' ').length;
    final rest = original.skip(words).join(' ').trim();
    if (rest.isEmpty) return const CliReply([_invalidInput]);
    final line = '$prefix 5 \$1\$sim\$${_secretHash(rest)}';
    if (!_sessionConfig.contains(line)) _sessionConfig.add(line);
    return const CliReply([]);
  }

  CliReply _storeUsername(List<String> original) {
    if (original.length < 3) return const CliReply([_invalidInput]);
    final name = original[1];
    final secret = original.skip(2).join(' ').trim();
    final line = 'username $name secret 5 \$1\$sim\$${_secretHash(secret)}';
    if (!_sessionConfig.contains(line)) _sessionConfig.add(line);
    return const CliReply([]);
  }

  String _secretHash(String value) =>
      (_fnv1a('$value|${_canonicalDevice.toLowerCase()}') & 0xFFFFFFFF)
          .toRadixString(16)
          .padLeft(8, '0');

  // --- extra show commands -------------------------------------------------

  List<String> _showVlanCommand(List<String> lower) {
    final base = _showVlanBrief();
    // A one-line answer is _showVlanBrief's own error (not a switch).
    if (base.length < 2) return base;
    final header = base[1];
    final rows = [
      for (final line in base.skip(2))
        if (line.trim().isNotEmpty && !line.startsWith('----')) line,
    ];
    final idIndex = lower.indexOf('id');
    if (idIndex >= 0 && idIndex + 1 < lower.length) {
      final id = lower[idIndex + 1];
      final matches = [
        for (final line in rows)
          if (RegExp('^${RegExp.escape(id)} ').hasMatch(line)) line,
      ];
      if (matches.isEmpty) {
        return ['% VLAN id $id is not in the VLAN database'];
      }
      return ['', header, ...matches];
    }
    final nameIndex = lower.indexOf('name');
    if (nameIndex >= 0 && nameIndex + 1 < lower.length) {
      final wanted = lower.sublist(nameIndex + 1).join(' ').toLowerCase();
      final matches = [
        for (final line in rows)
          if (line.toLowerCase().contains(wanted)) line,
      ];
      if (matches.isEmpty) {
        return ['% VLAN name $wanted is not in the VLAN database'];
      }
      return ['', header, ...matches];
    }
    return base;
  }

  /// `show ip interface [name]`: per-interface IP detail in Packet Tracer's
  /// layout, read from the same interface union the brief uses.
  List<String> _showIpInterface(List<String> original) {
    var entries = _interfaceEntries(_canonicalDevice);
    final filter = original.length > 3 ? original[3] : null;
    if (filter != null && filter.isNotEmpty) {
      final wanted = _canonIface(filter);
      entries = [
        for (final e in entries)
          if (_canonIface(e.display) == wanted) e,
      ];
      if (entries.isEmpty) return ['% Invalid interface: $filter'];
    }
    if (entries.isEmpty) {
      return const ['% No interfaces for this device in this plan'];
    }
    final lines = <String>[''];
    for (final e in entries) {
      final state = _ifaceLineState(e);
      final ip = _validIp(e.addr);
      final prefix = e.addr == null
          ? null
          : NetworkTools.parseCidr(e.addr!.ipCidr)?.$2;
      lines.addAll([
        '${e.display} is ${state.status}, line protocol is ${state.protocol}',
        if (ip != null) '  Internet address is $ip/${prefix ?? 24}',
        '  Broadcast address is 255.255.255.255',
        '  Address determined by ${ip == null ? 'not set' : 'manual'}',
        '  MTU is 1500 bytes',
        '  Directed broadcast forwarding is disabled',
        '  Outgoing access list is not set',
        '  Inbound  access list is not set',
        '  Proxy ARP is enabled',
        '  Security level is default',
        '  Split horizon is enabled',
        '  ICMP redirects are always sent',
        '  ICMP unreachables are always sent',
        '  ICMP mask replies are never sent',
        '  IP fast switching is enabled',
      ]);
    }
    return lines;
  }

  /// The honest reply to a DHCP show on a device with no planned pool. A
  /// device without the DHCP service must not be told it merely has no pool:
  /// that reads as though the service were on. Both DHCP shows say the same
  /// thing about the same device.
  List<String> _noPlannedDhcp() {
    final servesDhcp =
        _deviceNode?.services.any((s) => s.trim().toLowerCase() == 'dhcp') ??
        false;
    return [
      servesDhcp
          ? '% No DHCP pool on this device'
          : '% DHCP service is not enabled on this device',
    ];
  }

  List<String> _showDhcpBinding() {
    final local = _canonicalDevice.toLowerCase();
    if (!_plannedDhcpPools().any((p) => p.server.toLowerCase() == local)) {
      return _noPlannedDhcp();
    }
    final active =
        _leases.entries
            .where((entry) => entry.value.server.toLowerCase() == local)
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    return [
      'IP address       Client-ID/              Lease expiration        Type',
      '                 Hardware address',
      if (active.isEmpty) '% No active leases in this simulated plan',
      for (final lease in active)
        '${lease.value.ip.padRight(17)}${lease.key.padRight(24)}'
            '${lease.value.expires?.toIso8601String() ?? 'Simulated'}    Automatic  ${lease.value.pool}',
    ];
  }

  List<String> _showDhcpPool(String? selected) {
    final rows = <String>[];
    final authored = _authoredPools;
    bool matches(String name) =>
        selected == null || name.toLowerCase() == selected.toLowerCase();
    for (final p in authored.where((p) => matches(p.name))) {
      rows.add('Pool ${p.name} :');
      if (p.settings.isEmpty) rows.add(' No settings yet.');
      const labels = {
        'network': 'Network',
        'default-router': 'Default router',
        'dns-server': 'DNS server',
        'lease': 'Lease',
        'domain-name': 'Domain name',
      };
      for (final e in p.settings.entries) {
        rows.add(' ${labels[e.key] ?? e.key} ${e.value}');
      }
      final leased = _leases.values
          .where((l) => l.server == _canonicalDevice && l.pool == p.name)
          .length;
      rows.add(' Leased addresses               : $leased');
    }
    final local = _canonicalDevice.toLowerCase();
    final pools = _plannedDhcpPools()
        .where(
          (p) =>
              p.server.toLowerCase() == local &&
              matches(p.name) &&
              !authored.any((a) => a.name == p.name),
        )
        .toList();
    if (pools.isEmpty && rows.isEmpty) {
      if (selected != null) return ['% Unknown DHCP pool $selected'];
      return const ['% DHCP service is not enabled on this device'];
    }
    final lines = rows;
    for (final pool in pools) {
      final count = _leases.values
          .where(
            (lease) => lease.server == pool.server && lease.pool == pool.name,
          )
          .length;
      lines.addAll([
        'Pool ${pool.name} :',
        ' Starting address               : ${pool.start}',
        ' Subnet mask                    : ${pool.mask}',
        ' Leased addresses               : $count',
      ]);
    }
    return lines;
  }

  List<String> _showCountersErrors() {
    const header =
        'Port        Align-Err    FCS-Err   Xmit-Err    Rcv-Err UnderSize OutDiscards';
    final entries = _interfaceEntries(_canonicalDevice);
    return [
      header,
      for (final e in entries)
        '${e.display.padRight(12)}${'0'.padRight(13)}${'0'.padRight(10)}'
            '${'0'.padRight(12)}${'0'.padRight(12)}${'0'.padRight(10)}0',
    ];
  }

  List<String> _showLogging() => const [
    'Syslog logging: enabled (0 messages dropped, 0 flushes, 0 overruns)',
    '    Console logging: level debugging, 0 messages logged, xml disabled',
    '    Monitor logging: level debugging, 0 messages logged',
    '    Buffer logging:  level debugging, 0 messages logged',
  ];

  /// CPU counters are runtime values the plan cannot know, so the numbers
  /// are fixed simulated constants and the header says so.
  List<String> _showProcessesCpu() => const [
    'CPU utilization for five seconds: 1%/0%; one minute: 1%; five minutes: 1% '
        '(simulated)',
    ' PID Runtime(ms)   Invoked      uSecs   5Sec   1Min   5Min TTY Process',
    '   1           4        56         71  0.00%  0.00%  0.00%   0 Chunk Manager',
    '   2          12       120        100  0.00%  0.00%  0.00%   0 Load Meter',
  ];

  List<String> _showMemory() => const [
    '                Head    Total(b)     Used(b)     Free(b)   Lowest(b)  '
        'Largest(b)',
    'Processor   61A2C0C0   115115072    19123560    95991512    94748508    '
        '92103612',
    '      I/O    9F800000    16777216     3440544    13336672    13336672    '
        '13336672',
  ];

  // --- host command prompt -------------------------------------------------

  String? _ownIpOf(String node) {
    var best = -1;
    String? found;
    for (final row in _addressingFor(node)) {
      final ip = _validIp(row);
      if (ip == null) continue;
      final value = NetworkTools.ipToInt(ip) ?? -1;
      if (value > best) {
        best = value;
        found = ip;
      }
    }
    return found;
  }

  List<String> _nslookup(List<String> original) {
    if (original.length < 2) {
      return const [
        'Default Server:  Unknown',
        'Address:  255.255.255.255',
        '> usage: nslookup <name-or-ip>',
      ];
    }
    final arg = original[1];
    final ipInt = NetworkTools.ipToInt(arg);
    if (ipInt != null) {
      final owner = _ownerByIpInt(ipInt);
      return [
        'Server:  Unknown',
        'Address:  255.255.255.255',
        '',
        'Name:    ${owner ?? 'unknown'}',
        'Address:  ${NetworkTools.intToIp(ipInt)}',
      ];
    }
    final node = _nodeByName(arg);
    final ip = node == null ? null : _ownIpOf(node.name);
    if (ip == null) {
      return [
        'Server:  Unknown',
        'Address:  255.255.255.255',
        '',
        "*** Unknown can't find $arg: Non-existent domain",
      ];
    }
    return [
      'Server:  Unknown',
      'Address:  255.255.255.255',
      '',
      'Name:    ${node!.name}',
      'Address:  $ip',
    ];
  }

  List<String> _hostNetstat() => const [
    'Active Connections',
    '',
    '  Proto  Local Address          Foreign Address        State',
    '  TCP    0.0.0.0:135            0.0.0.0:0              LISTENING',
    '  TCP    0.0.0.0:445            0.0.0.0:0              LISTENING',
  ];

  /// `telnet`/`ssh` on a host: the reasoner decides whether the remote
  /// device answers, exactly as it does for ping, so a cable, VLAN or
  /// addressing fault closes the session instead of pretending it opened.
  CliReply _remoteShell(List<String> original, {required bool ssh}) {
    if (original.length < 2) return const CliReply([_invalidInput]);
    final arg = original[1];
    final ipInt = NetworkTools.ipToInt(arg);
    final owner = ipInt == null ? _nodeByName(arg)?.name : _ownerByIpInt(ipInt);
    final displayIp = ipInt != null
        ? NetworkTools.intToIp(ipInt)
        : (owner == null ? arg : (_ownIpOf(owner) ?? arg));
    if (owner == null) {
      return CliReply([
        'Trying $displayIp ...',
        '% Connection timed out; remote host not responding',
      ]);
    }
    final verdict = TopologyReasoner.explain(
      plan: intent,
      from: _canonicalDevice,
      to: owner,
      target: 'can $_canonicalDevice reach $owner',
    );
    if (verdict.reachable != true) {
      return CliReply([
        'Trying $displayIp ...',
        '% Connection timed out; remote host not responding',
      ]);
    }
    if (ssh) {
      return CliReply([
        'Open',
        'SSH-2.0-Cisco-1.25',
        'Password: ',
        '% Authentication failed (simulated - the plan carries no login)',
      ]);
    }
    return CliReply([
      'Trying $displayIp ... Open',
      '',
      '[Connection to $displayIp closed by foreign host]',
    ]);
  }

  CliReply _ftpCommand(List<String> original) {
    if (original.length < 2) return const CliReply([_invalidInput]);
    final arg = original[1];
    final ipInt = NetworkTools.ipToInt(arg);
    final owner = ipInt == null ? _nodeByName(arg)?.name : _ownerByIpInt(ipInt);
    final displayIp = ipInt != null
        ? NetworkTools.intToIp(ipInt)
        : (owner == null ? arg : (_ownIpOf(owner) ?? arg));
    if (owner == null) {
      return CliReply(['ftp: connect: Connection timed out']);
    }
    final verdict = TopologyReasoner.explain(
      plan: intent,
      from: _canonicalDevice,
      to: owner,
      target: 'can $_canonicalDevice reach $owner',
    );
    if (verdict.reachable != true) {
      return CliReply(['ftp: connect: Connection timed out']);
    }
    return CliReply([
      'Connected to $displayIp.',
      '220 Packet Tracer FTP service (simulated) ready',
      'User ($displayIp:(none)): ',
      '530 Login incorrect - the plan carries no FTP account',
    ]);
  }

  List<String> _hostDir() => const [
    ' Volume in drive C has no label.',
    ' Volume Serial Number is 0000-0000',
    '',
    ' Directory of C:\\',
    '',
    '  <DIR>          Documents',
    '  <DIR>          Desktop',
    '  120           note.txt',
    '               2 File(s)            240 bytes',
    '               2 Dir(s)     1024000 bytes free',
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
