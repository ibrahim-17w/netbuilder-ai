// Topology reachability reasoner: "why can't PC1 ping PC2?" answered by
// WALKING THE PLAN'S OWN GRAPH - addressing, gateways, links, subnets,
// routing - as a deterministic check ladder, never a text match.
//
// The offline assistant must be smart WITHOUT any model (locked product
// direction), so every finding here is computed from plan data. A check the
// plan cannot support says exactly what is missing ("cannot tell from the
// plan: ...") instead of guessing: a guessed verdict in either direction is
// worse than an honest gap, because the user acts on it.
//
// The gateway of an end device deserves one note up front: the plan does not
// store per-endpoint gateways. What the plan DOES store is the router
// interface address on the link the device hangs off - which is exactly what
// PacketTracerAdapter.endpointIpConfig types into Desktop > IP
// Configuration. So "the gateway the plan gives this device" is derived here
// from the same rows the adapter reads, by the same walk (device -> switch ->
// router interface). When this reasoner says "the gateway would be X", X is
// what the built file would actually carry.
//
// Pure Dart: no I/O, no Flutter, no async, no emoji - every step is testable.

import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'fuzzy_match.dart';
import 'human_language.dart';
import 'network_tools.dart';
import 'lab_static_routes.dart';
import 'modeled_route_decision.dart';
import 'protocol_state.dart';
import 'rip_path_model.dart';

/// One rung of the deterministic check ladder: what was checked and what the
/// plan's own data showed.
class ReasonStep {
  /// Short label of the check ('Link', 'Addressing', 'Subnet', 'Gateway',
  /// 'Duplicates', 'Routing', 'Cables', ...).
  final String check;

  /// One line, computed from the plan - addresses, names, reasons included.
  final String detail;

  /// True when this step is the finding that stops the ladder.
  final bool blocked;

  /// True when the plan cannot support this check at all (a fail-closed gap,
  /// not a fault).
  final bool cannotTell;

  /// A verification command for the device console, when one applies
  /// (`ping ...`, `show ip route`).
  final String? command;

  /// Exact device for this finding, where the model establishes one.
  final String? atDevice;
  final String? atPort;

  /// Fix-oriented next actions the user can send straight back.
  final List<String> fixes;

  /// Optional link endpoints and status for visual packet-trace rendering.
  final StaticRouteConfig? missingRoute;
  final String? linkFrom;
  final String? linkTo;
  final String status;

  const ReasonStep({
    required this.check,
    required this.detail,
    this.blocked = false,
    this.cannotTell = false,
    this.command,
    this.atDevice,
    this.atPort,
    this.fixes = const [],
    this.missingRoute,
    this.linkFrom,
    this.linkTo,
    String? status,
  }) : status = status ?? (blocked ? 'fail' : (cannotTell ? 'info' : 'pass'));

  bool get ok => !blocked && !cannotTell;
}

/// A parsed reachability question: the two plan devices it is about, with
/// canonical (plan-spelled) names.
class ReachabilityQuestion {
  final String from;
  final String to;

  const ReachabilityQuestion({required this.from, required this.to});

  /// Null unless [text] asks a reachability question about two devices of
  /// [plan]. Use [parseQuestion] when the caller needs to know WHY the text
  /// did not parse (unknown or ambiguous device names) so it can ask a
  /// precise clarifying question instead of a generic retry.
  static ReachabilityQuestion? parse(String text, NetworkIntent plan) =>
      parseQuestion(text, plan).question;

  /// The same reader as [parse], plus the failure reason. [failure] is null
  /// when the text simply was not a reachability question; it is non-null
  /// when the text WAS one but named a device the plan does not have (or an
  /// ambiguous shorthand), which is the case worth clarifying.
  static ({ReachabilityQuestion? question, String? failure}) parseQuestion(
    String text,
    NetworkIntent plan,
  ) {
    final raw = text.trim();
    if (raw.isEmpty) return (question: null, failure: null);
    if (plan.nodes.length < 2) {
      // A one-device plan has nothing to reason between. Only own up to that
      // when the text actually asked the question - otherwise stay silent so
      // an unrelated message keeps its normal path.
      final asked = _patterns.any((p) => p.hasMatch(raw));
      return (
        question: null,
        failure: asked
            ? 'This plan has fewer than two devices, so there is nothing to '
                  'reason between yet.'
            : null,
      );
    }
    for (final p in _patterns) {
      for (final m in p.allMatches(raw)) {
        final first = _resolveDevice(m.group(1)!, plan);
        if (first.failure != null) {
          return (question: null, failure: first.failure);
        }
        // A null name with no failure means the slot was a noise word - this
        // match is not a question about two devices of the plan, so keep
        // looking rather than erroring.
        if (first.name == null) continue;
        final second = _resolveDevice(m.group(2)!, plan);
        if (second.failure != null) {
          return (question: null, failure: second.failure);
        }
        if (second.name == null) continue;
        return (
          question: ReachabilityQuestion(from: first.name!, to: second.name!),
          failure: null,
        );
      }
    }
    return (question: null, failure: null);
  }

  /// The question shapes this reader accepts. Device slots are single
  /// plan-name-like tokens; noise around them ('the', pronouns) is filtered
  /// by the resolver, so a slot that resolves to nothing meaningful turns
  /// the pattern match into "not this shape" rather than an error.
  static const String _dev = r'([A-Za-z][A-Za-z0-9_.-]*)';
  static const String _verb =
      r'(?:ping|reach|communicate\s+with|talk\s+to|connect\s+to)';

  static final List<RegExp> _patterns = [
    // "why can't PC1 ping PC2", "why cannot R1 reach R2".
    // NOT raw strings: the device/verb slots interpolate, so the escapes
    // are doubled and the prefix is absent.
    RegExp(
      "why\\s+can(?:not|'?t)\\s+$_dev\\s+$_verb\\s+(?:the\\s+)?$_dev\\b",
      caseSensitive: false,
    ),
    // "PC1 and PC2 cannot ping each other", "... cannot talk to each other".
    // Ordered BEFORE the plain "X cannot ping Y" shape on purpose: that one
    // would otherwise swallow this sentence with Y = 'each' and report the
    // noise word as an unknown device.
    RegExp(
      "\\b$_dev\\s+and\\s+$_dev\\s+(?:cannot|can'?t|cant)\\s+"
      '$_verb\\s+each\\s+other\\b',
      caseSensitive: false,
    ),
    // "PC1 and PC2 cannot communicate".
    RegExp(
      "\\b$_dev\\s+and\\s+$_dev\\s+(?:cannot|can'?t|cant)\\s+communicate\\b",
      caseSensitive: false,
    ),
    // "PC1 cannot reach PC2", "PC2 doesn't ping PC1", "PC1 is not able to
    // reach PC2".
    RegExp(
      "\\b$_dev\\s+(?:cannot|can'?t|cant|does\\s+not|doesn'?t|"
      'is\\s+not\\s+able\\s+to)\\s+$_verb\\s+(?:the\\s+)?$_dev\\b',
      caseSensitive: false,
    ),
    // "troubleshoot connectivity between PC1 and PC2".
    RegExp(
      '\\b(?:troubleshoot|test|check|verify|debug)\\s+(?:the\\s+)?'
      '(?:connectivity|reachability|link|path)\\s+between\\s+'
      '$_dev\\s+and\\s+$_dev\\b',
      caseSensitive: false,
    ),
    // "check reachability from R1 to R2".
    RegExp(
      '\\b(?:troubleshoot|test|check|verify|debug)\\s+(?:the\\s+)?'
      '(?:connectivity|reachability|link|path)\\s+from\\s+'
      '$_dev\\s+to\\s+$_dev\\b',
      caseSensitive: false,
    ),
    // "can PC1 ping PC2", "can R1 reach R2".
    RegExp(
      "\\bcan\\s+(?:the\\s+)?$_dev\\s+$_verb\\s+(?:the\\s+)?$_dev\\b",
      caseSensitive: false,
    ),
    // "PC1 to PC2 not working".
    RegExp(
      "\\b$_dev\\s+to\\s+$_dev\\s+(?:is\\s+)?not\\s+working\\b",
      caseSensitive: false,
    ),
  ];

  /// Words that are grammatical furniture, not device names. Checked AFTER
  /// the exact match, so a device the user really named 'PC' or 'Server'
  /// still wins - the noise set only stops pronouns and generic nouns from
  /// being reported as "unknown device".
  static const Set<String> _noise = {
    'i', 'me', 'my', 'we', 'us', 'you', 'your', 'he', 'she', 'it', 'they',
    'them', 'this', 'that', 'these', 'those', 'the', 'a', 'an', 'one',
    'pc', 'pcs', 'router', 'routers', 'switch', 'switches', 'server',
    'servers', 'device', 'devices', 'host', 'hosts', 'gateway', 'gateways',
    'subnet', 'subnets', 'vlan', 'vlans', 'network', 'networks', 'ping',
    'pings', 'traffic', 'packet', 'packets', 'data', 'connection',
    'connectivity', 'reachability',
    // The quantifying and pairing words a question drags with it - they are
    // grammar here, never device names ('each', from "cannot ping each
    // other", must not read as an unknown host).
    'each', 'other', 'others', 'another', 'all', 'both', 'either',
    'neither', 'able', 'itself', 'themselves',
  };

  /// A device name with separators removed: case-insensitive, and 'p_c-1'
  /// normalizes to the same key as 'PC1'. That is the whole normalization on
  /// purpose: two plan names that collide after it surface as ambiguous
  /// instead of silently picking one.
  static String _normName(String raw) =>
      raw.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

  /// Resolve one question slot against the plan's device names, in tiers:
  /// exact (normalized) -> unique prefix -> near typo. Every tier is
  /// deterministic and refuses to guess when two devices match equally:
  /// a tie is reported, never broken, so the assistant can ask precisely.
  static ({String? name, String? failure}) _resolveDevice(
    String raw,
    NetworkIntent plan,
  ) {
    final norm = _normName(raw);
    if (norm.isEmpty) return (name: null, failure: null);
    final names = plan.nodes.map((n) => n.name).join(', ');

    // Tier 1: exact after normalization ('pc1' -> 'PC1', 'hq_pc1' ->
    // 'HQ_PC1').
    final exact = plan.nodes
        .where((n) => _normName(n.name) == norm)
        .map((n) => n.name)
        .toList();
    if (exact.length == 1) return (name: exact.first, failure: null);
    if (exact.length > 1) {
      return (
        name: null,
        failure:
            "'${raw.trim()}' matches more than one device in this plan "
            '- ${exact.join(', ')}. Name one of them.',
      );
    }
    if (_noise.contains(norm)) return (name: null, failure: null);

    // Tier 2: unique prefix ('sw' -> 'SW1' when SW1 is the only switch).
    // An ambiguous prefix is the user's shorthand, not a fact - report the
    // candidates instead of choosing.
    final prefixed = plan.nodes
        .where((n) => _normName(n.name).startsWith(norm))
        .map((n) => n.name)
        .toList();
    if (prefixed.length == 1) return (name: prefixed.first, failure: null);
    if (prefixed.length > 1) {
      return (
        name: null,
        failure:
            "'${raw.trim()}' matches more than one device in this plan "
            '- ${prefixed.join(', ')}. Name one of them.',
      );
    }

    // Tier 3: one typo away, reusing FuzzyMatch's distance and its
    // length-scaled budget. The first letter must match and the nearest
    // candidate must be strictly nearer than the runner-up - the same
    // no-coin-flip rule the planner's typo correction lives by.
    final near = <(String, int)>[];
    for (final n in plan.nodes) {
      final key = _normName(n.name);
      if (key.isEmpty || key[0] != norm[0]) continue;
      final budget = FuzzyMatch.budgetFor(
        norm.length > key.length ? norm.length : key.length,
      );
      final d = FuzzyMatch.distance(norm, key);
      if (d >= 1 && d <= budget) near.add((n.name, d));
    }
    if (near.isNotEmpty) {
      near.sort((a, b) => a.$2.compareTo(b.$2));
      final best = near.where((e) => e.$2 == near.first.$2).toList();
      if (best.length == 1) return (name: best.first.$1, failure: null);
      return (
        name: null,
        failure:
            "'${raw.trim()}' is one letter from several devices in this "
            'plan - ${best.map((e) => e.$1).join(', ')}. Which one did you '
            'mean?',
      );
    }
    return (
      name: null,
      failure:
          "I don't see a device named '${raw.trim()}' in this plan - "
          'the plan has $names.',
    );
  }
}

/// The verdict of walking a plan for one reachability question.
class ReachabilityVerdict {
  /// true = every check the plan supports passed; false = a blocking finding
  /// stopped the ladder; null = the plan cannot support the question
  /// (fail-closed: what is missing is named in the ladder).
  final bool? reachable;

  /// The checks run so far, in order. The LAST step is the blocking or
  /// cannot-tell finding when [reachable] is not true.
  final List<ReasonStep> ladder;

  final String from;
  final String to;

  /// The question as the user asked it - echoed at the top of [toText], never
  /// re-parsed.
  final String target;

  /// A device-console command that confirms the verdict, when one applies.
  final String? verifyCommand;

  /// Ordered device hops along the walked path, plus per-hop status.
  final List<String> hopNodes;
  final List<({String from, String to, bool ok})> hopEdges;

  const ReachabilityVerdict({
    required this.reachable,
    required this.ladder,
    required this.from,
    required this.to,
    required this.target,
    this.verifyCommand,
    this.hopNodes = const [],
    this.hopEdges = const [],
  });

  ReachabilityVerdict withTracePath(List<String> nodes) {
    if (nodes.length < 2) return this;
    final ok = reachable == true;
    return ReachabilityVerdict(
      reachable: reachable,
      ladder: ladder,
      from: from,
      to: to,
      target: target,
      verifyCommand: verifyCommand,
      hopNodes: List<String>.unmodifiable(nodes),
      hopEdges: List<({String from, String to, bool ok})>.unmodifiable([
        for (var i = 0; i + 1 < nodes.length; i++)
          (from: nodes[i], to: nodes[i + 1], ok: ok || i + 2 < nodes.length),
      ]),
    );
  }

  /// Fix-oriented next actions. For a blocking verdict these are the fixes
  /// of the step that stopped the ladder; for a reachable verdict, the one
  /// test that confirms it on the device.
  List<String> get quickReplies {
    if (reachable == true) {
      return verifyCommand == null
          ? const []
          : ['Ping $to from $from to confirm'];
    }
    for (final s in ladder.reversed) {
      if (s.fixes.isNotEmpty) return List<String>.of(s.fixes);
    }
    return const [];
  }

  /// The ladder, in the corpus answer style: numbered one-line checks, then
  /// the blocking reason with its fix next to it, then a verification
  /// command where the plan supports one.
  String toText() {
    final sb = StringBuffer();
    final ask = target.trim();
    if (ask.isNotEmpty) sb.writeln('Q: $ask');
    if (reachable == true) {
      sb.write(
        '$from -> $to looks reachable in this plan, checked step by '
        'step:',
      );
    } else if (reachable == false) {
      sb.write('Why $from cannot reach $to - walked against the plan:');
    } else {
      sb.write('Cannot tell from the plan whether $from reaches $to:');
    }
    for (var i = 0; i < ladder.length; i++) {
      final s = ladder[i];
      final flag = s.blocked
          ? 'BLOCKED - '
          : (s.cannotTell ? 'CANNOT TELL - ' : '');
      sb.write('\n${i + 1}. ${s.check}: $flag${s.detail}');
      if (s.blocked) {
        if (s.fixes.isNotEmpty) sb.write('\n   Fix: ${s.fixes.join('; ')}.');
        if (s.command != null) {
          sb.write('\n   Verify on the device: `${s.command}`.');
        }
      }
    }
    if (reachable == true && verifyCommand != null) {
      sb.write(
        '\nConfirm on the device: `$verifyCommand` - the first reply '
        'may wait on ARP, run it twice.',
      );
    } else if (reachable != true) {
      final replies = quickReplies;
      if (replies.isNotEmpty) {
        sb.write(
          '\nSay one of these and I will walk the plan again: '
          '${replies.join(' | ')}.',
        );
      }
    }
    return sb.toString();
  }
}

/// The reasoner proper: one entry point that walks the plan.
class TopologyReasoner {
  const TopologyReasoner._();

  /// Device kinds that can route between subnets in a plan of this app. A
  /// firewall (ASA) carries addresses in two subnets and forwards between
  /// them just as a router does, so it counts as a routing hop - the plan
  /// proves it by holding its addresses.
  static const Set<String> _routingCapable = {'router', 'firewall'};

  /// Kinds whose ports only bridge frames (the same set NetLink treats as
  /// switch-shaped, which is private there): they forward at layer 2 and
  /// route at none.
  static const Set<String> _layer2 = {
    'switch',
    'hub',
    'bridge',
    'cloud',
    'modem',
    'wlc',
  };

  /// Kinds with serial interfaces a serial cable can terminate on. A PC or a
  /// 2960 switch has none, so a serial link to one cannot come up.
  static const Set<String> _serialCapable = {'router', 'firewall'};

  /// Routing the plan can declare. 'static' IS routing intent: it is what
  /// the plan's routing field says, and the adapters materialize it as one
  /// `ip route` per remote LAN (CiscoAdapter._renderStaticRoutes). What does
  /// NOT count is 'none'/empty - the plan then declares no routing at all,
  /// the same reading DesignReview gives it.
  static const Set<String> _routingKinds = {
    'static',
    'ospf',
    'eigrp',
    'bgp',
    'rip',
  };

  /// Walk the plan's own graph for one reachability question and return the
  /// check ladder, stopping at the first blocking finding (the steps run so
  /// far stay in the ladder as proof of what already held).
  ///
  /// [from]/[to] are device names; exact (case-insensitive) matches are used
  /// as-is and anything else goes through the same resolver the question
  /// parser uses. [target] is the user's question text, echoed in the answer.
  static ReachabilityVerdict explain({
    required NetworkIntent plan,
    required String from,
    required String to,
    required String target,
  }) {
    final resolvedFrom = ReachabilityQuestion._resolveDevice(from, plan);
    final resolvedTo = ReachabilityQuestion._resolveDevice(to, plan);

    // 1. Same device named twice. The question collapses to one device, and
    //    no network path is exercised - the plan cannot support an answer
    //    about "reachability" between a thing and itself.
    if (resolvedFrom.name != null && resolvedFrom.name == resolvedTo.name) {
      return ReachabilityVerdict(
        reachable: false,
        ladder: [
          ReasonStep(
            check: 'Same device',
            blocked: true,
            detail:
                '${resolvedFrom.name} and ${resolvedTo.name} are the '
                'same device - a ping to itself never crosses the network, '
                'so there is no path to reason about.',
            fixes: ['Name two different devices from the plan'],
          ),
        ],
        from: resolvedFrom.name!,
        to: resolvedTo.name!,
        target: target,
      );
    }

    // 2. Both devices exist. The question parser guarantees this; kept as a
    //    ladder step so a direct explain() call fails closed and visibly.
    if (resolvedFrom.name == null || resolvedTo.name == null) {
      final missing = resolvedFrom.name == null ? from : to;
      final failure = resolvedFrom.name == null
          ? resolvedFrom.failure
          : resolvedTo.failure;
      return ReachabilityVerdict(
        reachable: null,
        ladder: [
          ReasonStep(
            check: 'Devices',
            cannotTell: true,
            detail:
                'Cannot tell from the plan: '
                "${failure ?? "no device named '$missing' in this plan"}.",
            fixes: ['Check the device names against the plan'],
          ),
        ],
        from: from,
        to: to,
        target: target,
      );
    }

    final nodeA = _nodeOf(plan, resolvedFrom.name!)!;
    final nodeB = _nodeOf(plan, resolvedTo.name!)!;
    final steps = <ReasonStep>[];

    // 3. Connectivity path: breadth-first over the plan's links. Switches,
    //    hubs and routers are all walkable hops - the BFS asks "is there a
    //    cable path at all", not "would every hop forward this packet"; the
    //    later steps answer that.
    var path = _walk(plan, nodeA.name, nodeB.name);
    if (path != null) {
      // A redundant layer-2 loop can put an STP-blocked link on the first
      // cabled path. Try the walk again without those links so the ladder
      // follows a path spanning tree actually forwards; the STP check in the
      // ladder reports the block only when no forwarding path exists.
      final roles = computeStpRoles(plan);
      bool stpBlocked(NetLink l) =>
          roles[(l.a, l.aIf)] == StpPortRole.alternate ||
          roles[(l.b, l.bIf)] == StpPortRole.alternate;
      bool unavailable(NetLink l) =>
          stpBlocked(l) ||
          plan.interfaceConfigFor(l.a, l.aIf)?.shutdown == true ||
          plan.interfaceConfigFor(l.b, l.bIf)?.shutdown == true;
      if (path.links.any(unavailable)) {
        final alt = _walk(plan, nodeA.name, nodeB.name, skip: unavailable);
        if (alt != null) path = alt;
      }
    }
    if (path == null) {
      steps.add(
        ReasonStep(
          check: 'Link',
          blocked: true,
          atDevice: nodeA.name,
          detail:
              '${nodeA.name} and ${nodeB.name} are not cabled together in '
              'this plan - nothing connects them, so there is no path to walk.',
          fixes: [
            'Cable ${nodeA.name} and ${nodeB.name} together directly or '
                'through a switch',
          ],
        ),
      );
      return _verdict(false, steps, nodeA, nodeB, target, null);
    }
    steps.add(
      ReasonStep(
        check: 'Link',
        detail: '${_renderPath(path)} - a cabled path exists.',
      ),
    );
    return _explainOnPath(
      plan: plan,
      nodeA: nodeA,
      nodeB: nodeB,
      path: path,
      steps: steps,
      target: target,
    ).withTracePath(path.nodes);
  }

  static ReachabilityVerdict _explainOnPath({
    required NetworkIntent plan,
    required NetNode nodeA,
    required NetNode nodeB,
    required _Path path,
    required List<ReasonStep> steps,
    required String target,
  }) {
    // 3a. Spanning tree: a link whose ends are both STP alternate forwards no
    //     frames. It is only reached here when no alternative cabled path
    //     avoided the blocked links.
    final stpRoles = computeStpRoles(plan);
    for (final l in path.links) {
      if (stpRoles[(l.a, l.aIf)] == StpPortRole.alternate ||
          stpRoles[(l.b, l.bIf)] == StpPortRole.alternate) {
        steps.add(
          ReasonStep(
            check: 'STP',
            blocked: true,
            detail:
                'The link ${l.a} ${l.aIf} -<-> ${l.b} ${l.bIf} is in an STP '
                'loop, so spanning tree blocks the ports at both ends and '
                'no frames cross this link. No forwarding layer-2 path '
                'between ${nodeA.name} and ${nodeB.name} was found.',
            fixes: [
              'Remove the redundant layer-2 loop, or use a link STP forwards '
                  '(root or designated port)',
            ],
          ),
        );
        return _verdict(false, steps, nodeA, nodeB, target, null);
      }
    }

    // 3b. Administrative state: a typed interface config that says shutdown
    //     drops everything, however good the addressing is.
    for (final l in path.links) {
      for (final end in [(l.a, l.aIf), (l.b, l.bIf)]) {
        final typed = plan.interfaceConfigFor(end.$1, end.$2);
        if (typed?.shutdown == true) {
          steps.add(
            ReasonStep(
              check: 'Interface',
              blocked: true,
              atDevice: end.$1,
              atPort: end.$2,
              detail:
                  '${end.$1} ${end.$2} is administratively down '
                  '(shutdown) in the plan - frames cannot cross it.',
              fixes: [
                'Run `no shutdown` on ${end.$1} ${end.$2} (or clear the '
                    'shutdown in the plan)',
              ],
            ),
          );
          return _verdict(false, steps, nodeA, nodeB, target, null);
        }
      }
    }

    // 4. End-device addressing: IP + mask on both ends, read from the plan's
    //    own addressing rows (the same rows Desktop > IP Configuration is
    //    filled from).
    final addrA = _endpointAddress(plan, nodeA);
    if (addrA.cidr == null) {
      return _addressingStop(steps, nodeA, addrA, nodeA, nodeB, target);
    }
    steps.add(
      ReasonStep(
        check: 'Addressing',
        detail:
            '${nodeA.name} is ${addrA.cidr}'
            '${addrA.iface == null ? '' : ' on ${addrA.iface}'}.',
      ),
    );
    final addrB = _endpointAddress(plan, nodeB);
    if (addrB.cidr == null) {
      return _addressingStop(steps, nodeB, addrB, nodeA, nodeB, target);
    }
    steps.add(
      ReasonStep(
        check: 'Addressing',
        detail:
            '${nodeB.name} is ${addrB.cidr}'
            '${addrB.iface == null ? '' : ' on ${addrB.iface}'}.',
      ),
    );

    // 5. Same subnet, via each end's OWN mask (masks can disagree; a
    //    mismatched mask is itself the fault this comparison exposes).
    final sameSubnet = NetworkTools.sameSubnet(addrA.cidr!, addrB.cidr!);
    final infoA = NetworkTools.subnet(addrA.cidr!);
    final infoB = NetworkTools.subnet(addrB.cidr!);
    final netA = infoA == null
        ? addrA.cidr!
        : '${infoA.network}/${infoA.prefix}';
    final netB = infoB == null
        ? addrB.cidr!
        : '${infoB.network}/${infoB.prefix}';
    final routersOnPath = path.nodes
        .map((n) => _nodeOf(plan, n))
        .whereType<NetNode>()
        .where((n) => _routingCapable.contains(n.type))
        .map((n) => n.name)
        .toList();
    if (sameSubnet) {
      steps.add(
        ReasonStep(
          check: 'Subnet',
          detail:
              '${nodeA.name} ($netA) and ${nodeB.name} ($netB) are in the '
              'same subnet - no routing is needed.',
        ),
      );
    } else if (routersOnPath.isEmpty) {
      // Different subnets with only switches between them: a layer-2 device
      // cannot route, and no amount of addressing fixes a missing router.
      steps.add(
        ReasonStep(
          check: 'Subnet',
          blocked: true,
          detail:
              '${nodeA.name} is in $netA and ${nodeB.name} is in $netB - '
              'different subnets, but the path between them never crosses a '
              'router: a layer-2 switch cannot route between $netA and $netB.',
          fixes: [
            'Add a router between the two subnets',
            'Put ${nodeA.name} and ${nodeB.name} in the same subnet',
          ],
        ),
      );
      return _verdict(false, steps, nodeA, nodeB, target, null);
    } else {
      steps.add(
        ReasonStep(
          check: 'Subnet',
          detail:
              '${nodeA.name} is in $netA and ${nodeB.name} is in $netB - '
              'different subnets, and ${routersOnPath.join(' and ')} '
              '${routersOnPath.length == 1 ? 'is' : 'are'} on the path to '
              'route between them.',
        ),
      );
    }

    // The one test that confirms the whole ladder on the device, whichever
    // way the remaining checks go.
    final confirmCommand = 'ping ${_ipOf(addrB.cidr!)} from ${nodeA.name}';

    // 6. Gateways - only when traffic must leave the subnet (same-subnet
    //    traffic ARPs directly and never asks a gateway). Router and
    //    firewall ends are skipped: they route from their own interfaces and
    //    carry no default gateway.
    if (!sameSubnet) {
      final checkA = _gatewayCheck(
        plan: plan,
        path: path,
        end: nodeA,
        cidr: addrA.cidr!,
        net: netA,
        fromEnd: true,
      );
      steps.add(checkA);
      if (!checkA.ok) {
        return _verdict(
          checkA.blocked ? false : null,
          steps,
          nodeA,
          nodeB,
          target,
          null,
        );
      }
      final checkB = _gatewayCheck(
        plan: plan,
        path: path,
        end: nodeB,
        cidr: addrB.cidr!,
        net: netB,
        fromEnd: false,
      );
      steps.add(checkB);
      if (!checkB.ok) {
        return _verdict(
          checkB.blocked ? false : null,
          steps,
          nodeA,
          nodeB,
          target,
          null,
        );
      }
    }

    // 7. Duplicate addresses anywhere on the path - the fault that makes a
    //    host answer ARP that belongs to another, intermittently and only
    //    for the duplicated pair.
    final pathKeys = path.nodes.map((n) => n.toLowerCase()).toSet();
    final pathInterfaces = [
      for (final row in plan.addressing)
        if (pathKeys.contains(row.node.toLowerCase()))
          {'node': row.node, 'iface': row.iface, 'ipCidr': row.ipCidr},
    ];
    final dups = NetworkTools.duplicateAddresses(pathInterfaces);
    if (dups.isNotEmpty) {
      final first = dups.first;
      final users = (first['usedBy'] as List).join(' and ');
      steps.add(
        ReasonStep(
          check: 'Duplicates',
          blocked: true,
          detail:
              'Address ${first['address']} is used more than once on the '
              'path - $users - so the second one answers ARP that belongs to '
              'the first.',
          fixes: ['Give one of the duplicated devices a different address'],
        ),
      );
      return _verdict(false, steps, nodeA, nodeB, target, null);
    }
    steps.add(
      const ReasonStep(
        check: 'Duplicates',
        detail: 'No address on the path is used twice.',
      ),
    );

    // 8. Routing - only when the pings must cross subnets, which is exactly
    //    when a router on the path needs to know where the far side lives.
    //    Typed routing instances (when present) describe each router's own
    //    protocol and static routes; legacy plans without them keep the
    //    plan-wide routing string check.
    if (!sameSubnet) {
      final typedRouting = _typedRoutingStep(
        plan,
        routersOnPath,
        path.links,
        addrA.cidr!,
        addrB.cidr!,
      );
      if (typedRouting != null) {
        steps.add(typedRouting);
        if (typedRouting.cannotTell) {
          return _verdict(null, steps, nodeA, nodeB, target, null);
        }
        if (typedRouting.blocked) {
          return _verdict(false, steps, nodeA, nodeB, target, null);
        }
      } else {
        final routing = plan.routing.trim().toLowerCase();
        if (_routingKinds.contains(routing)) {
          final note = routing == 'static'
              ? 'the plan uses static routing - one `ip route` per remote LAN '
                    'is part of the build'
              : 'the plan runs ${routing.toUpperCase()} between the routers';
          steps.add(
            ReasonStep(
              check: 'Routing',
              detail:
                  '$note (`show ip route` on ${routersOnPath.first} should '
                  'list the far subnet).',
              command: 'show ip route',
            ),
          );
        } else if (plan.security.interVlanRouting) {
          // Router-on-a-stick: the plan routes between the VLANs through one
          // dot1Q sub-interface set - that IS the routing intent, spelled in
          // the security block, even when the routing field says none.
          steps.add(
            ReasonStep(
              check: 'Routing',
              detail:
                  'the plan routes between the VLANs on '
                  '${routersOnPath.first} (router-on-a-stick), so no separate '
                  'routing protocol is needed.',
            ),
          );
        } else {
          final label = routing.isEmpty
              ? 'no routing at all'
              : 'no routing the plan declares (routing: ${plan.routing})';
          steps.add(
            ReasonStep(
              check: 'Routing',
              blocked: true,
              detail:
                  'The path crosses ${routersOnPath.join(' and ')} but the '
                  'plan carries $label - the last router would answer '
                  '"destination host unreachable".',
              command: 'show ip route',
              fixes: _routingFixes(routersOnPath),
            ),
          );
          return _verdict(false, steps, nodeA, nodeB, target, null);
        }
      }
    }

    // 8a. VLAN / trunk path: an access port tagged for one VLAN only reaches
    //     the rest of the network if every trunk on the path carries it.
    final vlanStep = _vlanStep(plan, path);
    if (vlanStep != null) {
      steps.add(vlanStep);
      if (vlanStep.blocked) {
        return _verdict(false, steps, nodeA, nodeB, target, null);
      }
    }

    // 8b. ACLs applied on the path's interfaces, evaluated first-match.
    final aclStep = _aclStep(plan, path, addrA.cidr!, addrB.cidr!);
    if (aclStep != null) {
      steps.add(aclStep);
      if (aclStep.blocked) {
        return _verdict(false, steps, nodeA, nodeB, target, null);
      }
      if (aclStep.cannotTell) {
        return _verdict(null, steps, nodeA, nodeB, target, null);
      }
    }

    // 8c. NAT: evidence that the path translates addresses, never a block.
    final natStep = _natStep(plan, routersOnPath);
    if (natStep != null) steps.add(natStep);

    // 9. Cable sanity, only for the kinds the plan states. A serial cable
    //    needs serial-capable ends: the transit link a brief called serial,
    //    or a router interface named s0/x, must not land on a PC or a switch
    //    - those have no serial port to terminate the cable.
    final serialLinks = path.links
        .where(
          (l) => l.isSerial || (l.cable ?? '').toLowerCase().contains('serial'),
        )
        .toList();
    if (serialLinks.isEmpty) {
      steps.add(
        const ReasonStep(
          check: 'Cables',
          detail:
              'No serial or special cable kinds on the path - copper '
              'Ethernet throughout.',
        ),
      );
    } else {
      for (final l in serialLinks) {
        final offender = _serialOffender(plan, l);
        if (offender != null) {
          steps.add(
            ReasonStep(
              check: 'Cables',
              blocked: true,
              detail:
                  'The link ${l.a} ${l.aIf} -<-> ${l.b} ${l.bIf} is wired '
                  'as serial, but $offender has no serial port - serial needs '
                  'serial-capable ends (routers, firewalls).',
              fixes: ['Use an Ethernet cable between ${l.a} and ${l.b}'],
            ),
          );
          return _verdict(false, steps, nodeA, nodeB, target, null);
        }
      }
      steps.add(
        ReasonStep(
          check: 'Cables',
          detail:
              '${HumanLanguage.count(serialLinks.length, 'serial link')} on the path '
              '${serialLinks.length == 1 ? 'terminates' : 'terminate'} on serial-capable '
              'ends: ${serialLinks.map((l) => '${l.a}-${l.b}').join(', ')}.',
        ),
      );
    }

    // Every check the plan supports has passed - the ladder IS the proof.
    return _verdict(true, steps, nodeA, nodeB, target, confirmCommand);
  }

  // --- internals -----------------------------------------------------------

  /// The verdict shape every stop returns, so the caller sees one form.
  static ReachabilityVerdict _verdict(
    bool? reachable,
    List<ReasonStep> steps,
    NetNode from,
    NetNode to,
    String target,
    String? verifyCommand,
  ) => ReachabilityVerdict(
    reachable: reachable,
    ladder: steps,
    from: from.name,
    to: to.name,
    target: target,
    verifyCommand: verifyCommand,
  );

  /// The step-4 stop: a missing address on an end device is a deterministic
  /// fault (the file would ship unconfigured); a switch with no IP config is
  /// a fail-closed gap the plan genuinely cannot answer.
  static ReachabilityVerdict _addressingStop(
    List<ReasonStep> steps,
    NetNode failing,
    ({String? cidr, String? iface, String? problem, bool cannotTell}) addr,
    NetNode from,
    NetNode to,
    String target,
  ) {
    steps.add(
      ReasonStep(
        check: 'Addressing',
        atDevice: failing.name,
        atPort: addr.iface,
        blocked: !addr.cannotTell,
        cannotTell: addr.cannotTell,
        detail: addr.problem!,
        // A missing IP has a concrete fix; a layer-2 device with no IP config
        // is not fixable in the plan, so no fix is offered.
        fixes: addr.cannotTell
            ? const []
            : ['Add an IP address for ${failing.name} in the plan'],
      ),
    );
    return _verdict(
      addr.cannotTell ? null : false,
      steps,
      from,
      to,
      target,
      null,
    );
  }

  /// The plan's address for one end of the question, or the reason the plan
  /// cannot supply one. Rows are matched case-insensitively; a row whose
  /// address is 0.0.0.0 or unparsable counts as no address (0.0.0.0 is the
  /// placeholder the adapters leave for an unconfigured device), and an
  /// address without a mask is a fail-closed gap - the subnet cannot be
  /// computed from it.
  static ({String? cidr, String? iface, String? problem, bool cannotTell})
  _endpointAddress(NetworkIntent plan, NetNode node) {
    final rows = plan.addressing
        .where((r) => r.node.toLowerCase() == node.name.toLowerCase())
        .toList();
    for (final row in rows) {
      final ip = row.ipCidr.split('/').first.trim();
      if (ip.isEmpty || ip == '0.0.0.0') continue;
      if (NetworkTools.parseCidr(row.ipCidr) == null) {
        return (
          cidr: null,
          iface: null,
          problem:
              '${node.name} has ${row.ipCidr} in the plan, which is not '
              'a valid address/mask pair - cannot tell its subnet.',
          cannotTell: true,
        );
      }
      return (
        cidr: row.ipCidr,
        iface: row.iface,
        problem: null,
        cannotTell: false,
      );
    }
    if (_layer2.contains(node.type)) {
      return (
        cidr: null,
        iface: null,
        problem:
            '${node.name} is a ${node.type} and the plan carries no IP '
            'config for it - a ping from it cannot be judged from the plan.',
        cannotTell: true,
      );
    }
    if (deviceKindOf(node.type)?.ipConfig ?? false) {
      return (
        cidr: null,
        iface: null,
        problem:
            '${node.name} has no IP address in the plan - the file '
            'would ship unconfigured.',
        cannotTell: false,
      );
    }
    return (
      cidr: null,
      iface: null,
      problem:
          '${node.name} has no interface address in the plan - it could '
          'not send or forward anything as it stands.',
      cannotTell: false,
    );
  }

  /// The gateway check for one end. Returns the ok step, or the blocking /
  /// cannot-tell step that stops the ladder. The gateway is not stored per
  /// endpoint - it is derived from the plan the same way the adapter derives
  /// it when it fills Desktop > IP Configuration.
  static ReasonStep _gatewayCheck({
    required NetworkIntent plan,
    required _Path path,
    required NetNode end,
    required String cidr,
    required String net,
    required bool fromEnd,
  }) {
    if (_routingCapable.contains(end.type)) {
      return ReasonStep(
        check: 'Gateway',
        detail:
            '${end.name} is a ${end.type} - it routes from its own '
            'interfaces, so it needs no gateway.',
      );
    }
    final gw = _deriveGateway(plan, path, end.name, cidr, fromEnd: fromEnd);
    if (gw.problem != null) {
      return ReasonStep(
        check: 'Gateway',
        blocked: true,
        atDevice: end.name,
        detail: gw.problem!,
        fixes: gw.fixes,
      );
    }
    final verdict = NetworkTools.checkGateway(hostCidr: cidr, gateway: gw.ip!);
    if (verdict['ok'] != true) {
      final gwCidr = gw.gwCidr;
      final gwInfo = gwCidr == null ? null : NetworkTools.subnet(gwCidr);
      return ReasonStep(
        check: 'Gateway',
        blocked: true,
        atDevice: end.name,
        detail:
            "${end.name}'s gateway would be ${gw.ip} (${gw.owner} "
            '${gw.iface}), but ${verdict['reason']} - a gateway must live '
            "in the host's own subnet.",
        command: 'ping ${gw.ip}',
        fixes: [
          "Put ${gw.owner}'s address on ${gw.iface} inside $net",
          if (gwInfo != null)
            'Move ${end.name} into ${gwInfo.network}/${gwInfo.prefix}',
        ],
      );
    }
    return ReasonStep(
      check: 'Gateway',
      detail:
          "${end.name}'s gateway is ${gw.ip} (${gw.owner} "
          '${gw.iface}) - inside its own subnet $net.',
    );
  }

  /// The HSRP virtual gateway for a host subnet, when a router interface on
  /// the plan carries `standby ... ip <virtual>` inside [hostCidr].
  ///
  /// A host's default gateway in an HSRP pair is the virtual IP, not either
  /// router's physical address, so the gateway check must accept it.
  static ({String ip, String iface})? _hsrpGateway(
    NetworkIntent plan,
    String router,
    String hostCidr,
  ) {
    for (final c in plan.interfaces) {
      if (c.device.toLowerCase() != router.toLowerCase()) continue;
      final ip = c.standbyVirtualIp?.trim() ?? '';
      if (ip.isEmpty) continue;
      if (c.standbyGroup == null && c.standbyVirtualIp == null) continue;
      if (!NetworkTools.contains(hostCidr, ip)) continue;
      return (ip: ip, iface: c.iface);
    }
    return null;
  }

  /// The gateway the plan itself offers one end: walk device -> first hop ->
  /// router, and read the router interface address on that link. Falls back
  /// to a dot1Q sub-interface in the device's subnet (router-on-a-stick),
  /// where the physical trunk interface has no address of its own.
  static ({
    String? ip,
    String? owner,
    String? iface,
    String? gwCidr,
    String? problem,
    List<String> fixes,
  })
  _deriveGateway(
    NetworkIntent plan,
    _Path path,
    String device,
    String deviceCidr, {
    required bool fromEnd,
  }) {
    final deviceIdx = fromEnd ? 0 : path.nodes.length - 1;
    final firstLink = fromEnd ? path.links.first : path.links.last;
    final deviceKey = path.nodes[deviceIdx].toLowerCase();
    final neighborName = firstLink.a.toLowerCase() == deviceKey
        ? firstLink.b
        : firstLink.a;
    final neighbor = _nodeOf(plan, neighborName);
    final deviceIp = deviceCidr.split('/').first;

    if (neighbor == null) {
      return _noGateway(
        '$device must leave its subnet but its first hop $neighborName is '
        'not a device of this plan - there is no gateway to point at.',
        ['Check the plan\'s links around $device'],
      );
    }
    if (!_routingCapable.contains(neighbor.type) &&
        !_layer2.contains(neighbor.type)) {
      return _noGateway(
        '$device must leave its subnet but its first hop is '
        '${neighbor.name}, which is neither a switch nor a router in this '
        'plan - there is no gateway to point at.',
        ['Put a switch or a router between the two subnets'],
      );
    }

    // The router whose interface address becomes the gateway, and the
    // interface of its that faces the device (directly, or through the
    // switch in between).
    final router = _routingCapable.contains(neighbor.type)
        ? (
            name: neighbor.name,
            iface: firstLink.a.toLowerCase() == neighborName.toLowerCase()
                ? firstLink.aIf
                : firstLink.bIf,
          )
        : _routerBehindSwitch(plan, path, neighborName, fromEnd);
    if (router == null) {
      return _noGateway(
        '$device must leave its subnet but the first hop is '
        '${neighbor.name} and no router sits behind it in the plan - there '
        'is no gateway to point at.',
        ['Add a router behind ${neighbor.name}'],
      );
    }

    // An HSRP virtual IP on the router in the host's subnet is the gateway
    // an HSRP design gives the host.
    final hsrp = _hsrpGateway(plan, router.name, deviceCidr);
    if (hsrp != null) {
      final info = NetworkTools.subnet(deviceCidr);
      return (
        ip: hsrp.ip,
        owner: router.name,
        iface: hsrp.iface,
        gwCidr: info == null ? null : '${hsrp.ip}/${info.prefix}',
        problem: null,
        fixes: const [],
      );
    }

    // The exact interface row is what the adapter would type as the gateway.
    // When the physical interface carries no row - a router-on-a-stick
    // trunk - the dot1Q sub-interface whose subnet holds the device's
    // address is the gateway instead.
    final exact = plan.addressing
        .where(
          (r) =>
              r.node.toLowerCase() == router.name.toLowerCase() &&
              r.iface.toLowerCase() == router.iface.toLowerCase(),
        )
        .toList();
    if (exact.isNotEmpty) {
      final ip = exact.first.ipCidr.split('/').first.trim();
      if (ip != '0.0.0.0' &&
          NetworkTools.parseCidr(exact.first.ipCidr) != null) {
        return (
          ip: ip,
          owner: router.name,
          iface: router.iface,
          gwCidr: exact.first.ipCidr,
          problem: null,
          fixes: const [],
        );
      }
    }
    final subs = plan.addressing
        .where(
          (r) =>
              r.node.toLowerCase() == router.name.toLowerCase() &&
              r.iface.toLowerCase().startsWith(
                '${router.iface.toLowerCase()}.',
              ) &&
              NetworkTools.contains(r.ipCidr, deviceIp),
        )
        .toList();
    if (subs.isNotEmpty) {
      return (
        ip: subs.first.ipCidr.split('/').first,
        owner: router.name,
        iface: subs.first.iface,
        gwCidr: subs.first.ipCidr,
        problem: null,
        fixes: const [],
      );
    }
    return _noGateway(
      '$device must leave its subnet but ${router.name} has no address on '
      '${router.iface} in the plan - there is no gateway for it to point at.',
      ['Give ${router.name} an address on ${router.iface}'],
    );
  }

  static ({
    String? ip,
    String? owner,
    String? iface,
    String? gwCidr,
    String? problem,
    List<String> fixes,
  })
  _noGateway(String problem, List<String> fixes) => (
    ip: null,
    owner: null,
    iface: null,
    gwCidr: null,
    problem: problem,
    fixes: fixes,
  );

  /// Follow the selected path through consecutive layer-2 devices to
  /// the first routed interface, in either direction.
  static ({String name, String iface})? _routerBehindSwitch(
    NetworkIntent plan,
    _Path path,
    String switchName,
    bool fromEnd,
  ) {
    final switchKey = switchName.toLowerCase();
    for (var distance = 2; distance < path.nodes.length; distance++) {
      final nextIdx = fromEnd ? distance : path.nodes.length - 1 - distance;
      final linkIdx = fromEnd ? nextIdx - 1 : nextIdx;
      final next = _nodeOf(plan, path.nodes[nextIdx]);
      if (next == null ||
          (!_layer2.contains(next.type) &&
              !_routingCapable.contains(next.type))) {
        break;
      }
      if (_routingCapable.contains(next.type)) {
        final link = path.links[linkIdx];
        return (
          name: next.name,
          iface: link.a.toLowerCase() == next.name.toLowerCase()
              ? link.aIf
              : link.bIf,
        );
      }
    }
    for (final l in plan.links) {
      final other = l.a.toLowerCase() == switchKey
          ? l.b
          : (l.b.toLowerCase() == switchKey ? l.a : null);
      if (other == null) continue;
      final node = _nodeOf(plan, other);
      if (node == null || !_routingCapable.contains(node.type)) continue;
      return (
        name: node.name,
        iface: l.a.toLowerCase() == node.name.toLowerCase() ? l.aIf : l.bIf,
      );
    }
    return null;
  }

  /// The routing fixes name the routers actually on the path, so "add OSPF
  /// between R1 and R2" is a sentence the planner can act on, not a generic
  /// nudge.
  static List<String> _routingFixes(List<String> routersOnPath) {
    if (routersOnPath.length >= 2) {
      return [
        'Add OSPF between ${routersOnPath[0]} and ${routersOnPath[1]}',
        'Add a static route',
      ];
    }
    return ['Add OSPF for ${routersOnPath.first}', 'Add a static route'];
  }

  /// The end of a serial link that cannot terminate one, or null when both
  /// ends are serial-capable.
  static String? _serialOffender(NetworkIntent plan, NetLink l) {
    for (final end in [l.a, l.b]) {
      final node = _nodeOf(plan, end);
      if (node != null && !_serialCapable.contains(node.type)) {
        return '${node.name} (${node.type})';
      }
    }
    return null;
  }

  /// Breadth-first path over the plan's links, deterministic by link order.
  /// Every node type is a walkable hop: this asks "cabled at all", and the
  /// ladder's later steps decide whether the hops can actually forward.
  static _Path? _walk(
    NetworkIntent plan,
    String from,
    String to, {
    bool Function(NetLink link)? skip,
  }) {
    final adj = <String, List<NetLink>>{};
    for (final l in plan.links) {
      if (skip != null && skip(l)) continue;
      adj.putIfAbsent(l.a.toLowerCase(), () => []).add(l);
      adj.putIfAbsent(l.b.toLowerCase(), () => []).add(l);
    }
    final start = from.toLowerCase();
    final goal = to.toLowerCase();
    final prev = <String, (String, NetLink)>{};
    final seen = <String>{start};
    final queue = <String>[start];
    while (queue.isNotEmpty) {
      final cur = queue.removeAt(0);
      if (cur == goal) break;
      for (final l in adj[cur] ?? const <NetLink>[]) {
        final other = l.a.toLowerCase() == cur
            ? l.b.toLowerCase()
            : l.a.toLowerCase();
        if (seen.add(other)) {
          prev[other] = (cur, l);
          queue.add(other);
        }
      }
    }
    if (!seen.contains(goal)) return null;
    final nodes = <String>[];
    final links = <NetLink>[];
    var cur = goal;
    while (cur != start) {
      final (parent, link) = prev[cur]!;
      nodes.insert(0, _canonical(plan, cur));
      links.insert(0, link);
      cur = parent;
    }
    nodes.insert(0, _canonical(plan, start));
    return _Path(nodes: nodes, links: links);
  }

  static String _canonical(NetworkIntent plan, String key) {
    for (final n in plan.nodes) {
      if (n.name.toLowerCase() == key) return n.name;
    }
    return key;
  }

  static NetNode? _nodeOf(NetworkIntent plan, String name) {
    for (final n in plan.nodes) {
      if (n.name.toLowerCase() == name.toLowerCase()) return n;
    }
    return null;
  }

  /// "PC1 f0 -<-> SW1 -<-> PC2": the origin names the interface it leaves
  /// on, the hops are plain device names - the shape the corpus answers use.
  static String _renderPath(_Path path) {
    final origin = path.nodes.first;
    final firstLink = path.links.first;
    final iface = firstLink.a.toLowerCase() == origin.toLowerCase()
        ? firstLink.aIf
        : firstLink.bIf;
    final head = iface.isEmpty ? origin : '$origin $iface';
    return '$head -<-> ${path.nodes.skip(1).join(' -<-> ')}';
  }

  static String _ipOf(String cidr) => cidr.split('/').first.trim();

  /// Typed routing check for the routers on the path, or null when the plan
  /// carries no typed routing instance for any of them (legacy behaviour).
  ///
  /// A dynamic instance (OSPF/EIGRP/RIP/BGP) is accepted as routing intent
  /// with its protocol and process named. Static instances with stated routes
  /// must cover the destination subnet (or a default route); a missing route
  /// blocks with the exact `ip route` command that adds it.
  static ReasonStep? _typedRoutingStep(
    NetworkIntent plan,
    List<String> routersOnPath,
    List<NetLink> pathLinks,
    String srcCidr,
    String destCidr,
  ) {
    final pathRouters = {for (final r in routersOnPath) r.toLowerCase()};
    final instances = [
      for (final inst in plan.routingInstances)
        if (pathRouters.contains(inst.device.toLowerCase()) &&
            _routingKinds.contains(inst.protocol.trim().toLowerCase()))
          inst,
    ];
    final ripOnPath =
        routersOnPath.length > 1 &&
        routersOnPath.every(
          (node) =>
              (plan.routingInstanceFor(node)?.protocol ?? plan.routing)
                  .trim()
                  .toLowerCase() ==
              'rip',
        );
    if (ripOnPath) {
      final gap = ripPathGap(
        plan: plan,
        routers: routersOnPath,
        path: pathLinks,
        sourceCidr: srcCidr,
        targetCidr: destCidr,
      );
      return ReasonStep(
        check: gap == null ? 'Routing' : 'Routing not modeled',
        cannotTell: gap != null,
        detail:
            gap ??
            'Modeled RIPv2 forward and return advertisements over ${routersOnPath.length - 1} router hops. No live routing table or convergence timing was observed.',
        command: 'show ip route rip',
      );
    }
    final mixed =
        LabStaticRoutes.hasMixedOspf(plan) &&
        routersOnPath.any(
          (node) =>
              (plan.routingInstanceFor(node)?.protocol ?? plan.routing)
                  .trim()
                  .toLowerCase() ==
              'ospf',
        );
    if (instances.isEmpty && !mixed) return null;

    // Try the actual learned/static next hops even if the gateway inherits
    // its OSPF settings and the static route is on another router.
    if (mixed) {
      final selected = <String>[];
      for (final (target, reverse) in [(destCidr, false), (srcCidr, true)]) {
        final ip = target.split('/').first;
        final direction = reverse ? 'Return' : 'Forward';
        final ordered = reverse
            ? routersOnPath.reversed.toList()
            : routersOnPath;
        final seen = <String>{};
        var router = ordered.first;
        var diverged = false;
        while (true) {
          if (!seen.add(router)) {
            return ReasonStep(
              check: 'Routing',
              blocked: true,
              atDevice: router,
              detail:
                  '$direction modeled routing loop to $ip: '
                  '${[...seen, router].join(" -> ")}.',
              command: 'show ip route $ip',
            );
          }
          final decision = ModeledRouteDecision.explain(
            plan,
            router,
            ip,
            includeModeledOspf: true,
          );
          if (decision.discard) {
            return ReasonStep(
              check: 'Routing',
              blocked: true,
              atDevice: router,
              detail:
                  '$direction traffic is discarded at $router by the selected Null0 route. ${decision.explanation}',
              command: 'show ip route $ip',
            );
          }
          final port = decision.egress;
          final nextHop = decision.nextHop;
          if (port != null &&
              nextHop == null &&
              router == ordered.last &&
              !diverged &&
              seen.length == ordered.length) {
            break;
          }
          final peers = <String>{};
          if (port != null && nextHop != null) {
            for (final link in pathLinks) {
              final left = link.a == router;
              if (!left && link.b != router) continue;
              final local = left ? link.aIf : link.bIf;
              final peer = left ? link.b : link.a;
              final far = left ? link.bIf : link.aIf;
              if (!ordered.contains(peer) ||
                  NetworkIntent.ifaceKey(local) !=
                      NetworkIntent.ifaceKey(port) ||
                  plan.interfaceConfigFor(router, local)?.shutdown == true ||
                  plan.interfaceConfigFor(peer, far)?.shutdown == true) {
                continue;
              }
              if (plan.addressing.any(
                (a) =>
                    a.node == peer &&
                    NetworkIntent.ifaceKey(a.iface) ==
                        NetworkIntent.ifaceKey(far) &&
                    a.ipCidr.split('/').first.trim() == nextHop,
              )) {
                peers.add(peer);
              }
            }
          }
          if (peers.length != 1) {
            return ReasonStep(
              check: 'Routing not modeled',
              cannotTell: true,
              atDevice: router,
              detail:
                  'No unique $direction next hop to $ip on the inspected path at $router. ${decision.explanation}',
              command: 'show ip route $ip',
            );
          }
          final next = peers.single;
          final index = ordered.indexOf(router);
          if (index + 1 >= ordered.length || ordered[index + 1] != next) {
            diverged = true;
          }
          selected.add('$router via $port');
          router = next;
        }
      }
      return ReasonStep(
        check: 'Routing',
        detail:
            'Saved forward/return route choices on the modeled path: ${selected.join('; ')}.',
        command: 'show ip route',
      );
    }
    final dynamicInst = instances.where(
      (i) => i.protocol.trim().toLowerCase() != 'static',
    );
    if (dynamicInst.isNotEmpty) {
      final byNode = {
        for (final value in instances) value.device.toLowerCase(): value,
      };
      final protocols = {
        for (final node in routersOnPath)
          (byNode[node.toLowerCase()]?.protocol ?? plan.routing)
              .trim()
              .toLowerCase(),
      };
      if (routersOnPath.length > 1 && protocols.length > 1) {
        return const ReasonStep(
          check: 'Routing not modeled',
          cannotTell: true,
          detail:
              'Routers do not share a routing protocol on this path. Redistribution is not modeled offline.',
          command: 'show ip route',
        );
      }
      if (routersOnPath.length > 1 && !protocols.contains('ospf')) {
        return const ReasonStep(
          check: 'Routing not modeled',
          cannotTell: true,
          detail:
              'This dynamic protocol is generated as configuration only; learned routes are not verified offline.',
          command: 'show ip route',
        );
      }
      final transitAreas = <int>[];

      for (var i = 1; i < routersOnPath.length; i++) {
        final from = routersOnPath[i - 1].toLowerCase();
        final to = routersOnPath[i].toLowerCase();
        final link = pathLinks
            .where(
              (l) =>
                  (l.a.toLowerCase() == from && l.b.toLowerCase() == to) ||
                  (l.a.toLowerCase() == to && l.b.toLowerCase() == from),
            )
            .firstOrNull;
        if (link != null) {
          final disabled =
              plan.ospfAdjacencyBlock(link.a, link.aIf) ??
              plan.ospfAdjacencyBlock(link.b, link.bIf);
          if (disabled != null) {
            return ReasonStep(
              check: 'Routing',
              detail: 'No OSPF adjacency: $disabled.',
              command: 'show ip ospf neighbor',
              blocked: true,
            );
          }
        }
        final a = link == null ? null : modeledOspfArea(plan, link.a, link.aIf);
        final b = link == null ? null : modeledOspfArea(plan, link.b, link.bIf);
        if (a == null || b == null) {
          return const ReasonStep(
            check: 'Routing not modeled',
            cannotTell: true,
            detail:
                'No explicit compatible OSPF interface participation could be verified along this path.',
            command: 'show ip ospf interface',
          );
        }
        if (a != b) {
          return ReasonStep(
            check: 'Routing',
            detail:
                '${link!.a} and ${link.b} cannot form an OSPF adjacency with different areas ($a vs $b).',
            command: 'show ip ospf neighbor',
            blocked: true,
          );
        }
        transitAreas.add(a);
      }
      if (transitAreas.toSet().length > 1 && !transitAreas.contains(0)) {
        return const ReasonStep(
          check: 'Routing not modeled',
          cannotTell: true,
          detail:
              'The observed transit crosses OSPF areas without a visible backbone segment. Inter-area advertisements and virtual links are not modeled here.',
          command: 'show ip route ospf',
        );
      }
      final names = <String>{
        for (final i in dynamicInst)
          '${i.device} runs ${i.protocol.toUpperCase()}'
              '${i.processId != null ? ' ${i.processId}' : ''}'
              '${i.autonomousSystem != null ? ' AS ${i.autonomousSystem}' : ''}',
      };
      return ReasonStep(
        check: 'Routing',
        detail:
            'Typed routing is configured on the path: ${names.join('; ')} '
            '- candidate routing path only (`show ip route` should '
            'list it).',
        command: 'show ip route',
      );
    }

    // In a typed static design, include explicitly empty return tables.
    // Infer routes only when there is no explicit static path.
    if (!instances.any((i) => i.staticRoutes.isNotEmpty) &&
        instances.where((i) => i.protocol == 'static').length < 2) {
      return null;
    }
    final stating = instances
        .where((i) => i.protocol == 'static' || i.staticRoutes.isNotEmpty)
        .toList();

    bool hasRoute(RoutingInstanceConfig inst, String targetCidr) {
      final ip = targetCidr.split('/').first.trim();
      return LabStaticRoutes.installed(plan, inst).any((r) {
        if (r.prefixLength <= 0) return true; // default route
        return NetworkTools.contains(
          '${r.prefix.trim()}/${r.prefixLength}',
          ip,
        );
      });
    }

    bool connectedTo(String device, String cidr) => plan.addressing.any(
      (row) =>
          row.node.toLowerCase() == device.toLowerCase() &&
          NetworkTools.sameSubnet(row.ipCidr, cidr),
    );

    // Every static router on the path must reach both ends it is not
    // directly connected to: the destination for the request, the source
    // for the echo reply back. A missing route in either direction drops
    // the ping.
    for (final inst in stating) {
      for (final target in [destCidr, srcCidr]) {
        if (connectedTo(inst.device, target)) continue;
        if (hasRoute(inst, target)) continue;
        final info = NetworkTools.subnet(target);
        final network = info == null
            ? target
            : '${info.network}/${info.prefix}';
        final routeNetwork = info == null ? target : info.network;
        final mask = info == null
            ? '255.255.255.0'
            : NetworkTools.prefixToMask(info.prefix);
        final direction = target == destCidr
            ? routersOnPath
            : routersOnPath.reversed.toList();
        final index = direction.indexWhere(
          (node) => node.toLowerCase() == inst.device.toLowerCase(),
        );
        final next = index >= 0 && index + 1 < direction.length
            ? direction[index + 1]
            : null;
        final nextHop = next == null || !connectedTo(next, target)
            ? null
            : _directTargetNextHop(plan, pathLinks, inst.device, next, target);
        return ReasonStep(
          check: 'Routing',
          blocked: true,
          atDevice: inst.device,
          missingRoute: nextHop == null || info == null
              ? null
              : StaticRouteConfig(
                  prefix: info.network,
                  prefixLength: info.prefix,
                  nextHop: nextHop,
                ),
          detail:
              '${inst.device} has a typed static route table but no route to '
              '$network - the packet would be dropped with destination '
              'unreachable.',
          command: 'show ip route',
          fixes: [
            if (nextHop != null)
              'Add a static route: ip route $routeNetwork $mask $nextHop on '
                  '${inst.device}',
          ],
        );
      }
    }

    final tables = <String, List<StaticRouteConfig>>{};
    for (final inst in instances) {
      tables
          .putIfAbsent(inst.device.toLowerCase(), () => [])
          .addAll(LabStaticRoutes.installed(plan, inst));
    }
    ReasonStep uncertain(String device, String detail) => ReasonStep(
      check: 'Routing not modeled',
      detail: detail,
      atDevice: device,
      command: 'show ip route',
      cannotTell: true,
    );

    // Follow selected next hops in both directions. A covering route alone
    // proves neither that the next router is on this path nor that it forwards
    // toward the endpoint. Only verify traversal over the already checked links.
    for (final (target, reverse) in [(destCidr, false), (srcCidr, true)]) {
      final ip = target.split('/').first.trim();
      final ordered = reverse ? routersOnPath.reversed.toList() : routersOnPath;
      final direction = reverse ? 'Return' : 'Forward';
      final seen = <String, String>{};
      var router = ordered.first;
      var diverged = false;
      while (true) {
        final key = router.toLowerCase();
        if (seen.containsKey(key)) {
          return ReasonStep(
            check: 'Routing',
            blocked: true,
            atDevice: router,
            detail:
                '$direction static routing loop to $ip: '
                '${[...seen.values, router].join(" -> ")}.',
            command: 'show ip route',
          );
        }
        seen[key] = router;
        final connected = plan.addressing
            .where(
              (a) =>
                  a.node.toLowerCase() == key &&
                  plan.interfaceConfigFor(a.node, a.iface)?.shutdown != true &&
                  NetworkTools.contains(a.ipCidr, ip),
            )
            .map((a) => NetworkTools.subnet(a.ipCidr)?.prefix ?? -1)
            .fold(-1, (a, b) => a > b ? a : b);
        final matches =
            (tables[key] ?? const <StaticRouteConfig>[])
                .where(
                  (r) => NetworkTools.contains(
                    '${r.prefix}/${r.prefixLength}',
                    ip,
                  ),
                )
                .toList()
              ..sort((a, b) {
                final prefix = b.prefixLength.compareTo(a.prefixLength);
                return prefix != 0
                    ? prefix
                    : (a.administrativeDistance ?? 1).compareTo(
                        b.administrativeDistance ?? 1,
                      );
              });
        if (connected >= 0 &&
            (matches.isEmpty || connected >= matches.first.prefixLength)) {
          if (router == ordered.last &&
              !diverged &&
              seen.length == ordered.length) {
            break;
          }
          // The destination router itself may own the exact address on the
          // last transit link. In that case the penultimate router sends it
          // directly on that link; no extra static next hop is needed.
          if (!diverged &&
              seen.length + 1 == ordered.length &&
              router == ordered[ordered.length - 2] &&
              _connectedFinalRouter(
                plan,
                pathLinks,
                router,
                ordered.last,
                ip,
              )) {
            break;
          }
          return uncertain(
            router,
            '$direction route to $ip reaches a '
            'connected subnet outside the verified forwarding path.',
          );
        }
        if (matches.isEmpty) {
          return uncertain(
            router,
            'No unique saved $direction route '
            'to $ip could be verified at $router.',
          );
        }
        final best = matches.first;
        final hops = {
          for (final route in matches)
            if (route.prefixLength == best.prefixLength &&
                (route.administrativeDistance ?? 1) ==
                    (best.administrativeDistance ?? 1))
              route.nextHop,
        };
        if (hops.length != 1) {
          return uncertain(
            router,
            '$direction route to $ip has multiple '
            'equal-cost next hops at $router; the saved lab does not '
            'establish which one this flow takes.',
          );
        }
        if (LabStaticRoutes.isDiscard(hops.single)) {
          return ReasonStep(
            check: 'Routing',
            blocked: true,
            atDevice: router,
            detail:
                '$direction traffic to $ip is discarded at $router: '
                'the selected ${best.prefix}/${best.prefixLength} route points '
                'to Null0 in the saved model.',
            command: 'show ip route $ip',
          );
        }
        final port = LabStaticRoutes.egress(plan, router, hops.single);
        final peers = <({String peer, NetLink link})>[];
        for (final link in plan.links) {
          final left = link.a.toLowerCase() == key;
          if (!left && link.b.toLowerCase() != key) continue;
          final local = left ? link.aIf : link.bIf;
          final peer = left ? link.b : link.a;
          final far = left ? link.bIf : link.aIf;
          if (port == null ||
              NetworkIntent.ifaceKey(local) != NetworkIntent.ifaceKey(port) ||
              plan.interfaceConfigFor(peer, far)?.shutdown == true ||
              !plan.addressing.any(
                (a) =>
                    a.node.toLowerCase() == peer.toLowerCase() &&
                    NetworkIntent.ifaceKey(a.iface) ==
                        NetworkIntent.ifaceKey(far) &&
                    a.ipCidr.split('/').first == hops.single,
              )) {
            continue;
          }
          peers.add((peer: peer, link: link));
        }
        if (peers.length != 1 || !ordered.contains(peers.single.peer)) {
          return uncertain(
            router,
            '$direction next hop ${hops.single} to '
            '$ip is not a unique peer on the inspected path.',
          );
        }
        final next = peers.single;
        final position = ordered.indexOf(router);
        if (position + 1 >= ordered.length ||
            ordered[position + 1] != next.peer ||
            !pathLinks.contains(next.link)) {
          diverged = true;
        }
        router = next.peer;
      }
    }

    final names = stating.map((i) => i.device).join(', ');
    return ReasonStep(
      check: 'Routing',
      detail:
          'Typed static routes cover both directions on the verified path ($names).',
      command: 'show ip route',
    );
  }

  /// Prove directly connected delivery only to the final router's exact
  /// address on the already checked link selected by the routing table.
  static bool _connectedFinalRouter(
    NetworkIntent plan,
    List<NetLink> pathLinks,
    String router,
    String finalRouter,
    String ip,
  ) {
    final decision = ModeledRouteDecision.explain(plan, router, ip);
    final egress = decision.egress;
    if (egress == null || decision.discard || decision.nextHop != null) {
      return false;
    }
    final port = NetworkIntent.ifaceKey(egress);
    final target = NetworkTools.ipToInt(ip);
    if (target == null) return false;
    for (final link in pathLinks) {
      final left = link.a == router && link.b == finalRouter;
      final right = link.b == router && link.a == finalRouter;
      if (!left && !right) continue;
      final near = left ? link.aIf : link.bIf;
      final far = left ? link.bIf : link.aIf;
      if (NetworkIntent.ifaceKey(near) != port ||
          plan.interfaceConfigFor(router, near)?.shutdown == true ||
          plan.interfaceConfigFor(finalRouter, far)?.shutdown == true) {
        continue;
      }
      for (final endpoint in plan.addressing) {
        if (endpoint.node != finalRouter ||
            NetworkIntent.ifaceKey(endpoint.iface) !=
                NetworkIntent.ifaceKey(far) ||
            NetworkTools.ipToInt(endpoint.ipCidr.split('/').first.trim()) !=
                target) {
          continue;
        }
        if (plan.addressing.any(
          (local) =>
              local.node == router &&
              NetworkIntent.ifaceKey(local.iface) == port &&
              NetworkTools.sameSubnet(local.ipCidr, endpoint.ipCidr),
        )) {
          return true;
        }
      }
    }
    return false;
  }

  /// No address fallback: the only suggested hop is the actual facing
  /// address of the next checked router, and only if it connects the target.
  static String? _directTargetNextHop(
    NetworkIntent plan,
    List<NetLink> pathLinks,
    String device,
    String peer,
    String target,
  ) {
    final from = device.toLowerCase(), to = peer.toLowerCase();
    final candidates = <String>{};
    for (final link in pathLinks) {
      final left = link.a.toLowerCase() == from && link.b.toLowerCase() == to;
      final right = link.b.toLowerCase() == from && link.a.toLowerCase() == to;
      if (!left && !right) continue;
      final near = left ? link.aIf : link.bIf;
      final far = left ? link.bIf : link.aIf;
      final peerRoute = ModeledRouteDecision.explain(
        plan,
        peer,
        target.split('/').first,
      );
      final peerEgress = peerRoute.egress;
      if (peerEgress == null ||
          peerRoute.discard ||
          NetworkIntent.ifaceKey(peerEgress) == NetworkIntent.ifaceKey(far)) {
        continue;
      }
      if (!plan.addressing.any(
        (a) =>
            a.node.toLowerCase() == to &&
            NetworkIntent.ifaceKey(a.iface) ==
                NetworkIntent.ifaceKey(peerEgress) &&
            NetworkTools.sameSubnet(a.ipCidr, target),
      )) {
        continue;
      }
      for (final row in plan.addressing) {
        if (row.node.toLowerCase() != to ||
            NetworkIntent.ifaceKey(row.iface) != NetworkIntent.ifaceKey(far)) {
          continue;
        }
        final ip = row.ipCidr.split('/').first.trim();
        final verifiedPort = LabStaticRoutes.egress(plan, device, ip);
        if (verifiedPort != null &&
            NetworkIntent.ifaceKey(verifiedPort) ==
                NetworkIntent.ifaceKey(near)) {
          candidates.add(ip);
        }
      }
    }
    return candidates.singleOrNull;
  }

  /// VLAN path check: an access port in VLAN X on a switch whose path trunk
  /// does not carry VLAN X drops the frame. A native VLAN mismatch between
  /// the two ends of a trunk is reported as a note, not a block: only
  /// untagged traffic is segregated.
  static ReasonStep? _vlanStep(NetworkIntent plan, _Path path) {
    final notes = <String>[];
    // Per switch on the path: access VLANs seen on its path links and the
    // trunks on its path links. An access port in VLAN X only reaches the
    // rest of the network through a trunk that carries VLAN X.
    final access = <String, List<({String device, String iface, int vlan})>>{};
    final trunks =
        <String, List<({String device, String iface, List<int> allowed})>>{};
    for (var i = 0; i < path.links.length; i++) {
      final aNode = path.nodes[i];
      final bNode = path.nodes[i + 1];
      final link = path.links[i];
      final aCfg = plan.interfaceConfigFor(aNode, link.aIf);
      final bCfg = plan.interfaceConfigFor(bNode, link.bIf);
      if (aCfg?.nativeVlan != null &&
          bCfg?.nativeVlan != null &&
          aCfg!.nativeVlan != bCfg!.nativeVlan) {
        notes.add(
          'Native VLAN mismatch on $aNode ${link.aIf} (VLAN '
          '${aCfg.nativeVlan}) and $bNode ${link.bIf} (VLAN '
          '${bCfg.nativeVlan}) - untagged traffic is segregated, tagged '
          'VLANs still forward.',
        );
      }
      final ends = [(aNode, link.aIf, aCfg), (bNode, link.bIf, bCfg)];
      for (final (device, iface, cfg) in ends) {
        if (cfg == null) continue;
        final key = device.toLowerCase();
        final vlan = cfg.accessVlan;
        if (vlan != null && cfg.mode != 'trunk') {
          access.putIfAbsent(key, () => []).add((
            device: device,
            iface: iface,
            vlan: vlan,
          ));
        }
        if (cfg.mode == 'trunk' || cfg.trunkAllowedVlans.isNotEmpty) {
          trunks.putIfAbsent(key, () => []).add((
            device: device,
            iface: iface,
            allowed: cfg.trunkAllowedVlans,
          ));
        }
      }
    }
    for (final entry in access.entries) {
      final switchTrunks = trunks[entry.key] ?? const [];
      for (final port in entry.value) {
        for (final trunk in switchTrunks) {
          // An empty allowed list means all VLANs are allowed (the default).
          if (trunk.allowed.isEmpty) continue;
          if (trunk.allowed.contains(port.vlan)) continue;
          return ReasonStep(
            check: 'VLAN',
            blocked: true,
            detail:
                '${port.device} ${port.iface} is an access port in VLAN '
                '${port.vlan}, but the trunk ${trunk.device} ${trunk.iface} '
                'on the path does not allow VLAN ${port.vlan} - frames are '
                'dropped at the trunk.',
            fixes: [
              'On ${trunk.device}: interface ${trunk.iface} then '
                  '`switchport trunk allowed vlan add ${port.vlan}`',
            ],
          );
        }
      }
    }
    if (notes.isEmpty) return null;
    return ReasonStep(check: 'VLAN', detail: notes.join(' '));
  }

  /// First-match evaluation of the ACLs applied on the path's interfaces for
  /// ICMP between the two endpoint addresses. Returns null when no ACL is
  /// applied on the path (legacy plans). An ACL that is applied but not found
  /// in the plan is a cannot-tell gap, never a silent pass.
  static ReasonStep? _aclStep(
    NetworkIntent plan,
    _Path path,
    String fromCidr,
    String toCidr,
  ) {
    final src = fromCidr.split('/').first.trim();
    final dst = toCidr.split('/').first.trim();
    final permits = <String>[];
    for (var i = 0; i < path.nodes.length; i++) {
      final node = path.nodes[i];
      final nodeInfo = _nodeOf(plan, node);
      if (nodeInfo == null || !_routingCapable.contains(nodeInfo.type)) {
        continue;
      }
      String? prevIf;
      if (i > 0) {
        final l = path.links[i - 1];
        prevIf = l.a.toLowerCase() == node.toLowerCase() ? l.aIf : l.bIf;
      }
      String? nextIf;
      if (i < path.links.length) {
        final l = path.links[i];
        nextIf = l.a.toLowerCase() == node.toLowerCase() ? l.aIf : l.bIf;
      }
      final checks = <(String iface, String acl, String direction)>[
        if (prevIf != null &&
            (plan.interfaceConfigFor(node, prevIf)?.aclIn ?? '').isNotEmpty)
          (prevIf, plan.interfaceConfigFor(node, prevIf)!.aclIn!, 'in'),
        if (nextIf != null &&
            (plan.interfaceConfigFor(node, nextIf)?.aclOut ?? '').isNotEmpty)
          (nextIf, plan.interfaceConfigFor(node, nextIf)!.aclOut!, 'out'),
      ];
      for (final (iface, aclName, direction) in checks) {
        final acl = plan.accessLists
            .where(
              (a) =>
                  a.device.toLowerCase() == node.toLowerCase() &&
                  a.name.toLowerCase() == aclName.toLowerCase(),
            )
            .firstOrNull;
        if (acl == null) {
          return ReasonStep(
            check: 'ACL',
            cannotTell: true,
            detail:
                'Cannot tell from the plan: $node $iface applies access list '
                '"$aclName" ($direction), but the plan does not carry its '
                'rules.',
            fixes: ['Add the "$aclName" rules to the plan'],
          );
        }
        final verdict = _aclVerdict(acl.rules, src, dst);
        if (verdict == null) {
          return ReasonStep(
            check: 'ACL',
            cannotTell: true,
            detail:
                'Cannot tell from the plan: "$aclName" on $node $iface has '
                'a rule whose match fields this reasoner cannot evaluate for '
                'ICMP.',
          );
        }
        if (verdict == 'deny') {
          return ReasonStep(
            check: 'ACL',
            blocked: true,
            detail:
                'Access list "$aclName" on $node $iface ($direction) denies '
                'ICMP from $src to $dst - the router drops the packet.',
            fixes: [
              'Add a permit before the deny on $node: permit icmp $src $dst',
            ],
          );
        }
        permits.add('$node $iface "$aclName" ($direction) permits it');
      }
    }
    if (permits.isEmpty) return null;
    return ReasonStep(check: 'ACL', detail: '${permits.join('; ')}.');
  }

  /// First matching ACL rule for ICMP src->dst, or null when a rule uses an
  /// operand shape that cannot be evaluated. A list with no matching permit
  /// rule ends in the implicit deny. Rules for other protocols and ports do
  /// not match an ICMP echo.
  static String? _aclVerdict(List<AclRule> rules, String src, String dst) {
    for (final rule in rules) {
      final a = rule.action.trim().toLowerCase();
      if (a != 'permit' && a != 'deny') continue;
      final proto = rule.protocol?.trim().toLowerCase() ?? '';
      if (proto.isNotEmpty && proto != 'ip' && proto != 'icmp') continue;
      if (rule.eqPort != null && rule.eqPort!.trim().isNotEmpty) continue;
      final srcMatch = _aclOperandMatches(rule.source, src);
      final dstMatch = _aclOperandMatches(
        rule.destination.trim().isEmpty ? 'any' : rule.destination,
        dst,
      );
      if (srcMatch == null || dstMatch == null) return null;
      if (srcMatch && dstMatch) return a;
    }
    return 'deny';
  }

  /// True/false for a parsed `any` / `host X` / `X wildcard` operand, null
  /// when the operand cannot be parsed.
  static bool? _aclOperandMatches(String operand, String ip) {
    final t = operand.trim().toLowerCase();
    if (t.isEmpty || t == 'any') return true;
    final node = _nodeOfIp(ip);
    if (node == null) return false;
    if (t.startsWith('host ')) {
      final host = _nodeOfIp(t.substring(5).trim());
      return host != null && host == node;
    }
    final parts = t.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      final single = _nodeOfIp(parts[0]);
      if (single != null) return single == node;
      return null;
    }
    if (parts.length == 2) {
      final base = _nodeOfIp(parts[0]);
      final wild = _nodeOfIp(parts[1]);
      if (base == null || wild == null) return null;
      final mask = (~wild) & 0xFFFFFFFF;
      return (node & mask) == (base & mask);
    }
    return null;
  }

  static int? _nodeOfIp(String ip) {
    final parts = ip.trim().split('.');
    if (parts.length != 4) return null;
    var v = 0;
    for (final p in parts) {
      final o = int.tryParse(p.trim());
      if (o == null || o < 0 || o > 255) return null;
      v = (v << 8) | o;
    }
    return v;
  }

  /// NAT evidence along the path, read from typed interface NAT sides and
  /// NAT rules. Informational only: it names what the plan says is translated.
  static ReasonStep? _natStep(NetworkIntent plan, List<String> routersOnPath) {
    final lowered = {for (final r in routersOnPath) r.toLowerCase()};
    final sides = <String>[];
    for (final c in plan.interfaces) {
      if (!lowered.contains(c.device.toLowerCase())) continue;
      if (c.natSide == null) continue;
      sides.add('${c.device} ${c.iface} ${c.natSide}');
    }
    final rules = [
      for (final r in plan.natRules)
        if (lowered.contains(r.device.toLowerCase())) r,
    ];
    if (sides.isEmpty && rules.isEmpty) return null;
    final parts = <String>[
      if (sides.isNotEmpty) 'interfaces: ${sides.join(', ')}',
      for (final r in rules)
        '${r.device} ${r.kind} NAT ${r.inside} -> ${r.outside}',
    ];
    return ReasonStep(
      check: 'NAT',
      detail:
          'The path crosses NAT (${parts.join('; ')}), so addresses are '
          'translated as traffic crosses the boundary.',
      command: 'show ip nat translations',
    );
  }
}

/// One walked path: device names end to end, with the link that joins each
/// pair (links[i] joins nodes[i] and nodes[i+1]).
class _Path {
  final List<String> nodes;
  final List<NetLink> links;
  const _Path({required this.nodes, required this.links});
}
