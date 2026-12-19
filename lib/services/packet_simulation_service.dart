// Packet-level simulation over a [NetworkIntent]: a Packet Tracer
// Simulation-Mode analogue that narrates one ping as an ordered walk of
// PDUs - DNS (when a name needs it), ARP on the source LAN, the ICMP echo
// request across the plan's own hop path with TTL decrements at routed
// hops, delivery at the destination, and the echo reply back.
//
// Honesty rules, mirroring [TopologyReasoner]:
//
// * Reachability and the hop path are NEVER decided here. They come from
//   [TopologyReasoner.explain] on the canonical device names, so this
//   service cannot invent a success the reasoner refused: an unreachable
//   verdict becomes a walk that stops at the failure point plus a final
//   `blocked` event carrying the reasoner's own reason text, and no
//   `delivered` event is ever emitted on a failed trace.
// * Every address, gateway and hop named in an event detail is read from
//   the plan (links, addressing rows, node types). Where the plan cannot
//   supply a fact - a DNS server device, a MAC address, a lease length -
//   the detail says so instead of inventing one.
// * DHCP DORA (Discover, Offer, Request, Ack) is emitted only when the
//   plan models both sides: the source node has
//   `serviceRules['addressing']['mode'] == 'dhcp'`, and some node is a
//   DHCP server (a server with the `dhcp` service, or a device whose
//   `dhcp` rule is a server / has pools). A static host emits nothing; a
//   DHCP client with no server in the plan emits nothing because the
//   exchange would time out instead of leasing.
// * ACL and NAT teaching notes are added on delivered traces when the
//   typed plan carries them: a routing hop's interface with `aclIn` /
//   `aclOut` gets an `aclCheck` event naming the matched rule (or the
//   implicit deny / missing definition), and a router with `natRules`
//   whose ingress and egress interfaces are marked `natSide` inside and
//   outside gets a `natTranslation` event saying which rule matched or
//   that the packet crosses untranslated. Plans without typed ACL/NAT
//   config get exactly the same events as before.
// * TTL starts at [PacketSimulationService.initialTtl] (64) and decrements
//   only at routing-capable hops (routers and firewalls, the same set the
//   reasoner treats as able to route). A switch is a layer-2 hop: the
//   packet crosses it with no routedHop event and no TTL change, while
//   the full cabled path stays visible in [PduTrace.hopNodes]. The echo
//   reply is a fresh packet originated by the destination, so its TTL
//   starts at 64 again and decrements on the way back.
//
// DNS rule (the one modelling choice worth stating plainly): a
// dnsQuery/dnsReply pair is emitted ONLY when the target was given as a
// name that is NOT an IP literal AND the source and target share no
// addressed subnet - i.e. a same-subnet ARP would not suffice to reach
// the target, so the name must be resolved to an address first. On a
// shared subnet ARP alone resolves the neighbour and no DNS is claimed.
// The pair models the plan's own name->address table (the node name plus
// its addressing row); it does not claim a DNS server device exists in
// the plan or was reachable.
//
// Self-ping: pinging a device by its own name or any of its own
// addresses is delivered trivially on the loopback, with no ARP, DNS,
// cable or routed hop - the same reading DeviceCliSession._ping gives a
// loopback target. The reasoner's same-device refusal is about a network
// path between two devices and is intentionally not applied to it.
//
// Pure Dart (transitively, through the intent model): no I/O, no async,
// no Flutter widgets - every step is testable.

import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'network_tools.dart';
import 'topology_reasoner.dart';

/// The packet kinds a simulated walk can contain, in contract order.
enum PduKind {
  arpRequest,
  arpReply,
  dhcpDiscover,
  dhcpOffer,
  dhcpRequest,
  dhcpAck,
  dnsQuery,
  dnsReply,
  icmpEchoRequest,
  icmpEchoReply,
  routedHop,
  aclCheck,
  natTranslation,
  blocked,
  delivered,
}

/// One step of a simulated packet walk.
///
/// [atDevice] is the device where the event happens (the device sending
/// or answering on the source LAN, the router decrementing TTL, the
/// destination accepting the echo request, or the device a packet dies
/// at). [fromDevice] is the previous hop that handed the packet to
/// [atDevice] (or the originator, at the source); [toDevice] is the next
/// hop / intended recipient. Either is null when no such device is
/// honestly known - a DNS reply, for example, is answered by no device
/// the plan names, so its sender stays null rather than being invented.
class PduEvent {
  final PduKind kind;
  final String atDevice;
  final String? fromDevice;
  final String? toDevice;
  final String detail;

  const PduEvent({
    required this.kind,
    required this.atDevice,
    this.fromDevice,
    this.toDevice,
    required this.detail,
  });

  @override
  String toString() =>
      'PduEvent(${kind.name} at $atDevice'
      '${fromDevice == null ? '' : ' from $fromDevice'}'
      '${toDevice == null ? '' : ' to $toDevice'}: $detail)';
}

/// The outcome of one simulated ping: the walk, the cabled hop path it
/// was walked over, and - on failure - the concrete reason the packet
/// stopped. [blockedReason] is null exactly when [delivered] is true.
class PduTrace {
  final bool delivered;
  final List<PduEvent> events;
  final List<String> hopNodes;
  final String? blockedReason;

  const PduTrace({
    required this.delivered,
    required this.events,
    required this.hopNodes,
    this.blockedReason,
  });
}

/// Simulates one ping over a plan as a packet-level event walk, reusing
/// [TopologyReasoner.explain] for the reachability verdict and hop path
/// and adding the PDU narrative (ARP, TTL, ICMP) around it.
class PacketSimulationService {
  const PacketSimulationService._();

  /// TTL a fresh echo packet starts with, at the source and again at the
  /// destination for the reply.
  static const int initialTtl = 64;

  /// Simulation loop guard: the longest hop walk this service will
  /// narrate. A path longer than this is blocked with a hop-limit reason
  /// instead of being walked unbounded (a cycle guard, not a claim that
  /// a real network with a longer path would fail).
  static const int maxHops = 32;

  /// Device kinds that route between subnets and so decrement TTL - the
  /// same set the reasoner uses to decide whether a path can cross
  /// subnets at all.
  static const Set<String> _routingCapable = {'router', 'firewall'};

  /// Walk a ping from [from] to [to] over [intent] and return the trace.
  ///
  /// Both names resolve case-insensitively against the plan's node names;
  /// either may also be an owned IPv4 literal, which resolves to the
  /// device whose addressing row carries it (the same resolution the
  /// device CLI ping applies to its argument). Resolution never reaches
  /// beyond those two facts: a name the plan does not have, an IP no
  /// device owns, and an empty plan all come back as a single `blocked`
  /// event with `delivered == false` - this method does not throw on a
  /// bad name.
  static PduTrace simulatePing(NetworkIntent intent, String from, String to) {
    final fromRaw = from.trim();
    final toRaw = to.trim();
    final fromRes = _resolveEndpoint(intent, fromRaw);
    final toRes = _resolveEndpoint(intent, toRaw);

    // Unknown source: nothing can honestly be emitted before it.
    if (fromRes.node == null) {
      final reason =
          "Unknown source device '$fromRaw': no device of this plan "
          'matches that name (case-insensitively) and it is not an IP '
          'address a device of this plan owns - the plan has '
          '${_planNames(intent)}. Blocked before any DNS, ARP or ICMP.';
      return _singleBlocked(
        atDevice: fromRaw.isEmpty ? 'unknown' : fromRaw,
        toDevice: toRaw.isEmpty ? null : toRaw,
        reason: reason,
      );
    }
    final fromName = fromRes.node!.name;

    // Unknown destination, likewise: one blocked event, no DNS invented
    // for a name the plan cannot resolve and no packet sent.
    if (toRes.node == null) {
      final reason = toRes.isIpLiteral
          ? "No device in this plan owns destination IP '$toRaw' - no "
                'addressing row carries it, so there is no device to '
                'deliver to. Blocked at $fromName before any ARP or ICMP.'
          : "Unknown destination device or hostname '$toRaw': it matches "
                'no device name in this plan (case-insensitively) and is '
                'not an owned IP literal - the plan has '
                '${_planNames(intent)}. Blocked at $fromName before any '
                'DNS, ARP or ICMP.';
      return _singleBlocked(
        atDevice: fromName,
        fromDevice: fromName,
        toDevice: toRaw.isEmpty ? null : toRaw,
        reason: reason,
      );
    }
    final toName = toRes.node!.name;

    // Ping to self: loopback, delivered trivially (see file doc). No
    // reasoner call - there is no network path to reason about.
    if (fromName.toLowerCase() == toName.toLowerCase()) {
      return PduTrace(
        delivered: true,
        hopNodes: List<String>.unmodifiable([fromName]),
        blockedReason: null,
        events: List<PduEvent>.unmodifiable([
          PduEvent(
            kind: PduKind.icmpEchoRequest,
            atDevice: fromName,
            fromDevice: fromName,
            toDevice: fromName,
            detail:
                'Ping to self (loopback): the echo request stays on '
                '$fromName and never leaves the device: '
                'TTL=$initialTtl.',
          ),
          PduEvent(
            kind: PduKind.delivered,
            atDevice: fromName,
            fromDevice: fromName,
            toDevice: fromName,
            detail:
                'Delivered to itself locally on $fromName - no ARP, DNS, '
                'cable or routed hop is involved: TTL=$initialTtl.',
          ),
          PduEvent(
            kind: PduKind.icmpEchoReply,
            atDevice: fromName,
            fromDevice: fromName,
            toDevice: fromName,
            detail:
                'ICMP echo reply from $fromName to itself: '
                'TTL=$initialTtl.',
          ),
        ]),
      );
    }

    final fromCidr = _endpointCidr(intent, fromName);
    final toCidr = _endpointCidr(intent, toName);
    final fromIp = _ipOf(fromCidr);
    final toIp = _ipOf(toCidr);
    final sameSubnet =
        fromCidr != null &&
        toCidr != null &&
        NetworkTools.sameSubnet(fromCidr, toCidr);

    // DNS rule (see file doc): only a non-IP-literal target name, and
    // only when the two ends share no addressed subnet. A missing or
    // invalid address on either end cannot prove a shared subnet, so it
    // counts as not shared - the name still resolves to a plan node by
    // name, and the addressing fault is what the reasoner then blocks on.
    final needsDns = !toRes.isIpLiteral && !sameSubnet;

    final verdict = TopologyReasoner.explain(
      plan: intent,
      from: fromName,
      to: toName,
      target: 'ping $toRaw from $fromRaw',
    );

    final events = <PduEvent>[];
    _addDhcpDora(intent, fromName, fromCidr, events);
    if (needsDns) {
      events.add(
        PduEvent(
          kind: PduKind.dnsQuery,
          atDevice: fromName,
          fromDevice: fromName,
          detail:
              "DNS query from $fromName: resolve '$toRaw' to an address "
              'before sending ICMP - the target was given as a name (not '
              'an IP literal) and $fromName and $toName share no '
              'addressed subnet, so a same-subnet ARP would not suffice.',
        ),
      );
      events.add(
        PduEvent(
          kind: PduKind.dnsReply,
          atDevice: fromName,
          toDevice: fromName,
          detail:
              "DNS reply to $fromName: '$toRaw' is $toName"
              '${toIp == null ? ', for which the plan carries no usable IPv4 address' : ' at $toIp'}'
              ' - resolved from the plan\'s own node/addressing table; '
              'no DNS server device is claimed.',
        ),
      );
    }

    void addArpPair(
      String targetName,
      String targetIp, {
      required bool forGateway,
    }) {
      events.add(
        PduEvent(
          kind: PduKind.arpRequest,
          atDevice: fromName,
          fromDevice: fromName,
          toDevice: targetName,
          detail: forGateway
              ? 'ARP request from $fromName (broadcast on its LAN): who '
                    'has $targetIp ($targetName), the next hop on the '
                    'source subnet toward off-subnet destination '
                    '$toName${toIp == null ? '' : ' ($toIp)'}?'
              : 'ARP request from $fromName (broadcast on its LAN): who '
                    'has $targetIp ($targetName)?',
        ),
      );
      events.add(
        PduEvent(
          kind: PduKind.arpReply,
          atDevice: fromName,
          fromDevice: targetName,
          toDevice: fromName,
          detail:
              'ARP reply to $fromName from $targetName: $targetName '
              'is at $targetIp.',
        ),
      );
    }

    PduTrace blockedAt(
      String atDevice,
      String? fromDevice,
      String? toDevice,
      String reason,
      List<String> hopNodes,
    ) {
      return PduTrace(
        delivered: false,
        events: List<PduEvent>.unmodifiable([
          ...events,
          PduEvent(
            kind: PduKind.blocked,
            atDevice: atDevice,
            fromDevice: fromDevice,
            toDevice: toDevice,
            detail: reason,
          ),
        ]),
        hopNodes: List<String>.unmodifiable(hopNodes),
        blockedReason: reason,
      );
    }

    if (verdict.reachable != true) {
      final step = _findingStep(verdict);
      final reason = step == null
          ? 'TopologyReasoner returned no finding for $fromName -> '
                '$toName, so no packet can be walked honestly.'
          : '${step.check}: ${step.detail}';
      final hopNodes = verdict.hopNodes;

      // Routing failure is the one blocked verdict with a real partial
      // walk: the source LAN, its gateway and the first routed hops are
      // all in order, and the packet dies at the router the reasoner
      // names (its own text says the last router would answer). Walk
      // exactly that far - ARP for the gateway, echo request out of the
      // source, routed hops up to but not including that router - then
      // block there with the reasoner's reason carried verbatim.
      if (step?.check == 'Routing' && hopNodes.length >= 2) {
        final gateway = _firstRoutingNode(intent, hopNodes);
        final gatewayIp = gateway == null
            ? null
            : (_addressInSourceSubnet(intent, gateway, fromCidr) ??
                  _ipOf(_endpointCidr(intent, gateway)));
        final lastRouter = _lastRoutingNode(intent, hopNodes);
        if (gateway != null &&
            gatewayIp != null &&
            fromIp != null &&
            lastRouter != null) {
          addArpPair(gateway, gatewayIp, forGateway: true);
          var ttl = initialTtl;
          events.add(
            PduEvent(
              kind: PduKind.icmpEchoRequest,
              atDevice: fromName,
              fromDevice: fromName,
              toDevice: hopNodes[1],
              detail:
                  'ICMP echo request from $fromName toward $toName via '
                  '${hopNodes.join(' -> ')}: TTL=$ttl.',
            ),
          );
          for (var i = 1; i < hopNodes.length - 1; i++) {
            final node = hopNodes[i];
            if (node.toLowerCase() == lastRouter.toLowerCase()) break;
            if (!_isRoutingCapable(intent, node)) continue;
            ttl--;
            events.add(
              PduEvent(
                kind: PduKind.routedHop,
                atDevice: node,
                fromDevice: hopNodes[i - 1],
                toDevice: hopNodes[i + 1],
                detail:
                    'ICMP echo request routed by $node from '
                    '${hopNodes[i - 1]} toward ${hopNodes[i + 1]} on '
                    'the way to $toName: TTL=$ttl.',
              ),
            );
          }
          final lastIdx = hopNodes.indexWhere(
            (n) => n.toLowerCase() == lastRouter.toLowerCase(),
          );
          return blockedAt(
            lastRouter,
            lastIdx > 0 ? hopNodes[lastIdx - 1] : fromName,
            lastIdx + 1 < hopNodes.length ? hopNodes[lastIdx + 1] : toName,
            'Blocked at $lastRouter: $reason',
            hopNodes,
          );
        }
      }

      // Every other failure stops the packet at the source: without a
      // cable path, usable addressing, a gateway in the source subnet
      // or a router between the subnets, no honest first hop exists.
      // The final event carries the reasoner's check and detail text.
      return blockedAt(fromName, fromName, toName, reason, hopNodes);
    }

    // Reachable. The reasoner's hop path is the walk; a reachable verdict
    // without one would leave nothing honest to narrate, so fail closed.
    final hopNodes = verdict.hopNodes;
    if (hopNodes.length < 2) {
      const reason =
          'TopologyReasoner reported the ping reachable but carried no '
          'hop path to walk, so no packet narrative can be derived '
          'from the plan.';
      return blockedAt(fromName, fromName, toName, reason, hopNodes);
    }

    // Source-LAN ARP target: the destination itself on a shared subnet,
    // otherwise the first routing hop on the path that holds an address
    // inside the source subnet (the gateway the plan would configure),
    // falling back to the immediate next hop in the source subnet.
    String? arpTargetName;
    String? arpTargetIp;
    var arpForGateway = false;
    if (sameSubnet) {
      arpTargetName = toName;
      arpTargetIp = toIp;
    } else {
      final gateway = _firstRoutingNode(intent, hopNodes);
      final gatewayIp = gateway == null
          ? null
          : _addressInSourceSubnet(intent, gateway, fromCidr);
      final nextHop = hopNodes[1];
      final nextHopIp = _addressInSourceSubnet(intent, nextHop, fromCidr);
      if (gateway != null && gatewayIp != null) {
        arpTargetName = gateway;
        arpTargetIp = gatewayIp;
        arpForGateway = true;
      } else if (nextHopIp != null) {
        arpTargetName = nextHop;
        arpTargetIp = nextHopIp;
        arpForGateway = true;
      } else if (gateway != null) {
        arpTargetName = gateway;
        arpTargetIp = _ipOf(_endpointCidr(intent, gateway));
        arpForGateway = true;
      } else {
        arpTargetName = nextHop;
        arpTargetIp = _ipOf(_endpointCidr(intent, nextHop));
      }
    }
    if (arpTargetIp == null) {
      final reason =
          'Cannot send the echo request from $fromName: the plan carries '
          'no usable address on the next hop toward $toName in the '
          'source subnet to ARP for.';
      return blockedAt(fromName, fromName, toName, reason, hopNodes);
    }
    addArpPair(arpTargetName, arpTargetIp, forGateway: arpForGateway);

    // ICMP echo request walk. Guards, in walk order: the hop limit
    // (maxHops edges), a repeated device (a cycle in the path), and TTL
    // expiry after a decrement. Any of them blocks at the device where
    // it trips, before any delivered event exists.
    var ttl = initialTtl;
    events.add(
      PduEvent(
        kind: PduKind.icmpEchoRequest,
        atDevice: fromName,
        fromDevice: fromName,
        toDevice: hopNodes[1],
        detail:
            'ICMP echo request from $fromName toward $toName'
            '${toIp == null ? '' : ' ($toIp)'} via '
            '${hopNodes.join(' -> ')}: TTL=$ttl.',
      ),
    );
    final seen = <String>{fromName.toLowerCase()};
    for (var i = 1; i < hopNodes.length - 1; i++) {
      final node = hopNodes[i];
      if (i > maxHops) {
        final reason =
            'Hop limit exceeded at $node after $i hops (simulation '
            'guard: maxHops=$maxHops) - the walk toward $toName was '
            'stopped instead of following an unbounded path.';
        return blockedAt(
          node,
          hopNodes[i - 1],
          hopNodes[i + 1],
          reason,
          hopNodes,
        );
      }
      if (seen.contains(node.toLowerCase())) {
        final reason =
            'Loop guard tripped at $node: the hop path revisits a '
            'device already walked, so the packet is cycling toward '
            '$toName instead of progressing.';
        return blockedAt(
          node,
          hopNodes[i - 1],
          hopNodes[i + 1],
          reason,
          hopNodes,
        );
      }
      seen.add(node.toLowerCase());
      if (!_isRoutingCapable(intent, node)) continue;
      ttl--;
      if (ttl <= 0) {
        final reason =
            'TTL expired at $node: the echo request toward $toName ran '
            'out of TTL (TTL=0) at this routed hop and was dropped.';
        return blockedAt(
          node,
          hopNodes[i - 1],
          hopNodes[i + 1],
          reason,
          hopNodes,
        );
      }
      events.add(
        PduEvent(
          kind: PduKind.routedHop,
          atDevice: node,
          fromDevice: hopNodes[i - 1],
          toDevice: hopNodes[i + 1],
          detail:
              'ICMP echo request routed by $node from ${hopNodes[i - 1]} '
              'toward ${hopNodes[i + 1]} on the way to $toName: TTL=$ttl.',
        ),
      );
      _addHopAnnotations(
        intent,
        node,
        hopNodes[i - 1],
        hopNodes[i + 1],
        fromIp,
        toIp,
        events,
      );
    }
    if (hopNodes.length - 1 > maxHops) {
      final at = hopNodes[maxHops];
      final reason =
          'Hop limit exceeded at $at after ${maxHops + 1} hops '
          '(simulation guard: maxHops=$maxHops) - the walk toward '
          '$toName was stopped instead of following an unbounded path.';
      return blockedAt(
        at,
        hopNodes[maxHops - 1],
        hopNodes[maxHops + 1],
        reason,
        hopNodes,
      );
    }

    events.add(
      PduEvent(
        kind: PduKind.delivered,
        atDevice: toName,
        fromDevice: hopNodes[hopNodes.length - 2],
        toDevice: toName,
        detail:
            'ICMP echo request delivered to $toName'
            '${toIp == null ? '' : ' ($toIp)'} after '
            '${hopNodes.join(' -> ')}: TTL=$ttl.',
      ),
    );

    // Echo reply: a fresh packet from the destination, TTL reset,
    // walking the same path in reverse and decrementing at the same
    // routers. Layer-2 hops stay silent; the walk ends back at the
    // source, which is what makes the ping itself a success below.
    var replyTtl = initialTtl;
    events.add(
      PduEvent(
        kind: PduKind.icmpEchoReply,
        atDevice: toName,
        fromDevice: toName,
        toDevice: hopNodes[hopNodes.length - 2],
        detail:
            'ICMP echo reply from $toName toward $fromName via '
            '${hopNodes.reversed.join(' -> ')}: TTL=$replyTtl.',
      ),
    );
    for (var i = hopNodes.length - 2; i >= 1; i--) {
      final node = hopNodes[i];
      if (!_isRoutingCapable(intent, node)) continue;
      replyTtl--;
      if (replyTtl <= 0) {
        final reason =
            'TTL expired at $node: the echo reply toward $fromName ran '
            'out of TTL (TTL=0) at this routed hop and was dropped, so '
            'the ping never completed.';
        return blockedAt(
          node,
          hopNodes[i + 1],
          hopNodes[i - 1],
          reason,
          hopNodes,
        );
      }
      events.add(
        PduEvent(
          kind: PduKind.icmpEchoReply,
          atDevice: node,
          fromDevice: hopNodes[i + 1],
          toDevice: hopNodes[i - 1],
          detail:
              'ICMP echo reply routed by $node from ${hopNodes[i + 1]} '
              'toward ${hopNodes[i - 1]} on the way back to $fromName: '
              'TTL=$replyTtl.',
        ),
      );
      _addHopAnnotations(
        intent,
        node,
        hopNodes[i + 1],
        hopNodes[i - 1],
        toIp,
        fromIp,
        events,
      );
    }
    events.add(
      PduEvent(
        kind: PduKind.icmpEchoReply,
        atDevice: fromName,
        fromDevice: hopNodes[1],
        toDevice: fromName,
        detail:
            'ICMP echo reply delivered to $fromName from $toName after '
            '${hopNodes.reversed.join(' -> ')}: TTL=$replyTtl.',
      ),
    );

    return PduTrace(
      delivered: true,
      events: List<PduEvent>.unmodifiable(events),
      hopNodes: List<String>.unmodifiable(hopNodes),
      blockedReason: null,
    );
  }

  /// The one blocked event of an unresolvable ping: no DNS, ARP or ICMP
  /// precedes it, because there is no honestly known device to emit
  /// them at or for.
  static PduTrace _singleBlocked({
    required String atDevice,
    String? fromDevice,
    String? toDevice,
    required String reason,
  }) => PduTrace(
    delivered: false,
    events: List<PduEvent>.unmodifiable([
      PduEvent(
        kind: PduKind.blocked,
        atDevice: atDevice,
        fromDevice: fromDevice,
        toDevice: toDevice,
        detail: reason,
      ),
    ]),
    hopNodes: const [],
    blockedReason: reason,
  );

  /// The ladder step that stopped the verdict: the first blocking step,
  /// else the first cannot-tell step, else (defensively) the last step.
  /// The reasoner stops at its first blocking finding, so in practice
  /// this is the ladder's last step.
  static ReasonStep? _findingStep(ReachabilityVerdict verdict) {
    for (final s in verdict.ladder) {
      if (s.blocked) return s;
    }
    for (final s in verdict.ladder) {
      if (s.cannotTell) return s;
    }
    return verdict.ladder.isEmpty ? null : verdict.ladder.last;
  }

  /// Resolve one endpoint argument: an exact node-name match
  /// (case-insensitive) wins; failing that, an IPv4 literal resolves to
  /// the first device whose addressing row owns it. Anything else -
  /// empty, unknown name, unowned IP - resolves to no device.
  static ({NetNode? node, bool isIpLiteral}) _resolveEndpoint(
    NetworkIntent intent,
    String raw,
  ) {
    final isIpLiteral = NetworkTools.ipToInt(raw) != null;
    for (final n in intent.nodes) {
      if (n.name.toLowerCase() == raw.toLowerCase() && raw.isNotEmpty) {
        return (node: n, isIpLiteral: isIpLiteral);
      }
    }
    if (isIpLiteral) {
      final wanted = NetworkTools.intToIp(NetworkTools.ipToInt(raw)!);
      for (final row in intent.addressing) {
        final ip = row.ipCidr.split('/').first.trim();
        final parsed = NetworkTools.ipToInt(ip);
        if (parsed == null || ip == '0.0.0.0') continue;
        if (NetworkTools.intToIp(parsed) != wanted) continue;
        for (final n in intent.nodes) {
          if (n.name.toLowerCase() == row.node.toLowerCase()) {
            return (node: n, isIpLiteral: true);
          }
        }
      }
    }
    return (node: null, isIpLiteral: isIpLiteral);
  }

  /// The first usable IPv4 CIDR the plan carries for [nodeName], or null
  /// when none parses - the same reading the reasoner's addressing step
  /// applies (0.0.0.0 and unparsable rows count as no address).
  static String? _endpointCidr(NetworkIntent intent, String nodeName) {
    for (final row in intent.addressing) {
      if (row.node.toLowerCase() != nodeName.toLowerCase()) continue;
      final ip = row.ipCidr.split('/').first.trim();
      if (ip.isEmpty || ip == '0.0.0.0') continue;
      if (NetworkTools.parseCidr(row.ipCidr) == null) return null;
      return row.ipCidr;
    }
    return null;
  }

  static String? _ipOf(String? cidr) => cidr?.split('/').first.trim();

  /// The IP of [nodeName]'s address lying in [referenceCidr]'s subnet -
  /// for a router, the interface facing the source LAN - or null when
  /// the device holds no address in that subnet (a switch holds none at
  /// all).
  static String? _addressInSourceSubnet(
    NetworkIntent intent,
    String nodeName,
    String? referenceCidr,
  ) {
    if (referenceCidr == null) return null;
    for (final row in intent.addressing) {
      if (row.node.toLowerCase() != nodeName.toLowerCase()) continue;
      if (NetworkTools.parseCidr(row.ipCidr) == null) continue;
      if (NetworkTools.sameSubnet(row.ipCidr, referenceCidr)) {
        return _ipOf(row.ipCidr);
      }
    }
    return null;
  }

  static bool _isRoutingCapable(NetworkIntent intent, String nodeName) {
    for (final n in intent.nodes) {
      if (n.name.toLowerCase() == nodeName.toLowerCase()) {
        return _routingCapable.contains(n.type.trim().toLowerCase());
      }
    }
    return false;
  }

  /// The first routing-capable device on [hopNodes] after the source
  /// endpoint - the gateway a source host would ARP for.
  static String? _firstRoutingNode(
    NetworkIntent intent,
    List<String> hopNodes,
  ) {
    for (var i = 1; i < hopNodes.length; i++) {
      if (_isRoutingCapable(intent, hopNodes[i])) return hopNodes[i];
    }
    return null;
  }

  /// The last routing-capable device on [hopNodes] - the router the
  /// reasoner's routing step says would answer for a missing route.
  static String? _lastRoutingNode(NetworkIntent intent, List<String> hopNodes) {
    for (var i = hopNodes.length - 1; i >= 0; i--) {
      if (_isRoutingCapable(intent, hopNodes[i])) return hopNodes[i];
    }
    return null;
  }

  static bool _isDhcpClient(NetworkIntent intent, String nodeName) {
    for (final n in intent.nodes) {
      if (n.name.toLowerCase() != nodeName.toLowerCase()) continue;
      final addressing = n.serviceRules['addressing'];
      return addressing is Map && addressing['mode'] == 'dhcp';
    }
    return false;
  }

  static NetNode? _dhcpServerNode(NetworkIntent intent) {
    for (final n in intent.nodes) {
      final type = n.type.trim().toLowerCase();
      if (type == 'server' &&
          n.services.any((s) => s.trim().toLowerCase() == 'dhcp')) {
        return n;
      }
      final rule = n.serviceRules['dhcp'];
      if (rule is Map && (rule['mode'] == 'server' || rule['pools'] is List)) {
        return n;
      }
    }
    return null;
  }

  /// DORA teaching trace (see the DHCP rule in the file doc): four events
  /// naming the client and the plan's DHCP server, with what the plan does
  /// and does not state about the lease.
  static void _addDhcpDora(
    NetworkIntent intent,
    String fromName,
    String? fromCidr,
    List<PduEvent> events,
  ) {
    if (!_isDhcpClient(intent, fromName)) return;
    final server = _dhcpServerNode(intent);
    if (server == null || server.name.toLowerCase() == fromName.toLowerCase()) {
      return;
    }
    final serverCidr = _endpointCidr(intent, server.name);
    final onLink =
        fromCidr != null &&
        serverCidr != null &&
        NetworkTools.sameSubnet(fromCidr, serverCidr);
    final String reach;
    if (onLink) {
      reach =
          '${server.name} is on the same subnet, so the broadcast reaches '
          'it directly';
    } else if (fromCidr == null) {
      reach =
          'the plan does not state a leased subnet for $fromName, so '
          'whether ${server.name} is on-link or reached through a relay is '
          'not claimed';
    } else {
      reach =
          '${server.name} is off-subnet, so the broadcast is relayed through '
          'the gateway (ip helper-address)';
    }
    events.add(
      PduEvent(
        kind: PduKind.dhcpDiscover,
        atDevice: fromName,
        fromDevice: fromName,
        toDevice: server.name,
        detail:
            'DHCP Discover (DORA 1/4): $fromName broadcasts "any DHCP '
            'server?" - $reach. The plan models $fromName as a DHCP client.',
      ),
    );
    events.add(
      PduEvent(
        kind: PduKind.dhcpOffer,
        atDevice: server.name,
        fromDevice: server.name,
        toDevice: fromName,
        detail:
            'DHCP Offer (DORA 2/4): ${server.name} offers a lease from its '
            'pool to $fromName. Lease length and pool maths are not '
            'simulated.',
      ),
    );
    events.add(
      PduEvent(
        kind: PduKind.dhcpRequest,
        atDevice: fromName,
        fromDevice: fromName,
        toDevice: server.name,
        detail:
            'DHCP Request (DORA 3/4): $fromName formally requests the offered '
            'lease from ${server.name}.',
      ),
    );
    events.add(
      PduEvent(
        kind: PduKind.dhcpAck,
        atDevice: server.name,
        fromDevice: server.name,
        toDevice: fromName,
        detail:
            'DHCP Ack (DORA 4/4): ${server.name} confirms the lease for '
            '$fromName; the client now has an address and gateway and can '
            'send the ping.',
      ),
    );
  }

  /// The interface on [device] cabled to [peer], or null when no link joins
  /// them.
  static String? _ifaceOnLink(
    NetworkIntent intent,
    String device,
    String peer,
  ) {
    for (final l in intent.links) {
      if (l.a.toLowerCase() == device.toLowerCase() &&
          l.b.toLowerCase() == peer.toLowerCase()) {
        return l.aIf;
      }
      if (l.b.toLowerCase() == device.toLowerCase() &&
          l.a.toLowerCase() == peer.toLowerCase()) {
        return l.bIf;
      }
    }
    return null;
  }

  /// ACL/NAT teaching notes for one routed hop (request or reply).
  static void _addHopAnnotations(
    NetworkIntent intent,
    String router,
    String prev,
    String next,
    String? srcIp,
    String? dstIp,
    List<PduEvent> events,
  ) {
    final inIface = _ifaceOnLink(intent, router, prev);
    final outIface = _ifaceOnLink(intent, router, next);
    final inCfg = inIface == null
        ? null
        : intent.interfaceConfigFor(router, inIface);
    final outCfg = outIface == null
        ? null
        : intent.interfaceConfigFor(router, outIface);
    final aclIn = inCfg?.aclIn?.trim();
    if (inIface != null && aclIn != null && aclIn.isNotEmpty) {
      events.add(
        PduEvent(
          kind: PduKind.aclCheck,
          atDevice: router,
          fromDevice: prev,
          toDevice: next,
          detail: _aclVerdict(
            intent,
            router,
            inIface,
            aclIn,
            inbound: true,
            srcIp: srcIp,
            dstIp: dstIp,
          ),
        ),
      );
    }
    _addNatAnnotation(intent, router, prev, next, srcIp, dstIp, events);
    final aclOut = outCfg?.aclOut?.trim();
    if (outIface != null && aclOut != null && aclOut.isNotEmpty) {
      events.add(
        PduEvent(
          kind: PduKind.aclCheck,
          atDevice: router,
          fromDevice: prev,
          toDevice: next,
          detail: _aclVerdict(
            intent,
            router,
            outIface,
            aclOut,
            inbound: false,
            srcIp: srcIp,
            dstIp: dstIp,
          ),
        ),
      );
    }
  }

  static bool _operandMatches(String operand, String? ip) {
    final words = operand.trim().toLowerCase().split(RegExp(r'\s+'));
    if (words.length == 1 && words.first == 'any') return true;
    final ipInt = ip == null ? null : NetworkTools.ipToInt(ip);
    if (ipInt == null) return false;
    if (words.length == 2 && words.first == 'host') {
      final host = NetworkTools.ipToInt(words[1]);
      return host != null && host == ipInt;
    }
    if (words.length == 2) {
      final net = NetworkTools.ipToInt(words[0]);
      final wildcard = NetworkTools.ipToInt(words[1]);
      if (net == null || wildcard == null) return false;
      final mask = 0xFFFFFFFF ^ wildcard;
      return (ipInt & mask) == (net & mask);
    }
    return false;
  }

  static bool _aclRuleMatchesIcmp(AclRule rule, String? srcIp, String? dstIp) {
    final proto = rule.protocol?.trim().toLowerCase();
    if (proto != null && proto != 'ip' && proto != 'icmp') return false;
    if (rule.eqPort != null) return false;
    return _operandMatches(rule.source, srcIp) &&
        _operandMatches(rule.destination, dstIp);
  }

  static String _aclVerdict(
    NetworkIntent intent,
    String device,
    String iface,
    String aclName, {
    required bool inbound,
    required String? srcIp,
    required String? dstIp,
  }) {
    AccessListConfig? acl;
    for (final a in intent.accessLists) {
      if (a.device.toLowerCase() == device.toLowerCase() &&
          a.name.toLowerCase() == aclName.toLowerCase()) {
        acl = a;
        break;
      }
    }
    final direction = inbound ? 'inbound' : 'outbound';
    final flow = 'ICMP ${srcIp ?? '?'} -> ${dstIp ?? '?'}';
    if (acl == null) {
      return 'ACL check on $device $iface $direction: access list $aclName is '
          'bound to the interface but the plan has no definition for it, so '
          'the verdict cannot be told.';
    }
    for (var i = 0; i < acl.rules.length; i++) {
      final rule = acl.rules[i];
      if (!_aclRuleMatchesIcmp(rule, srcIp, dstIp)) continue;
      final verdict = rule.action == 'permit' ? 'permitted' : 'denied';
      final proto = rule.protocol == null ? '' : ' ${rule.protocol}';
      final port = rule.eqPort == null ? '' : ' eq ${rule.eqPort}';
      return 'ACL check on $device $iface $direction ($aclName, rule '
          '${i + 1}): $flow $verdict by "${rule.action}$proto '
          '${rule.source} ${rule.destination}$port".';
    }
    return 'ACL check on $device $iface $direction ($aclName): $flow has no '
        'matching rule and is denied by the implicit deny at the end of the '
        'list.';
  }

  static bool _natSpecMatches(String spec, String? ip) {
    final s = spec.trim();
    if (s.isEmpty || ip == null) return false;
    if (s.contains('/')) return NetworkTools.contains(s, ip);
    return s == ip;
  }

  /// NAT teaching note for one routed hop: emitted only when the router has
  /// typed NAT rules and its ingress/egress interfaces are marked inside and
  /// outside, so the boundary crossing is read from the plan.
  static void _addNatAnnotation(
    NetworkIntent intent,
    String router,
    String prev,
    String next,
    String? srcIp,
    String? dstIp,
    List<PduEvent> events,
  ) {
    final rules = [
      for (final r in intent.natRules)
        if (r.device.toLowerCase() == router.toLowerCase() && r.kind != 'none')
          r,
    ];
    if (rules.isEmpty) return;
    final inIface = _ifaceOnLink(intent, router, prev);
    final outIface = _ifaceOnLink(intent, router, next);
    if (inIface == null || outIface == null) return;
    final inSide = intent
        .interfaceConfigFor(router, inIface)
        ?.natSide
        ?.trim()
        .toLowerCase();
    final outSide = intent
        .interfaceConfigFor(router, outIface)
        ?.natSide
        ?.trim()
        .toLowerCase();
    final String direction;
    if (inSide == 'inside' && outSide == 'outside') {
      direction = 'outbound (inside -> outside)';
    } else if (inSide == 'outside' && outSide == 'inside') {
      direction = 'inbound (outside -> inside)';
    } else {
      return;
    }
    NatRuleConfig? match;
    if (inSide == 'inside') {
      for (final r in rules) {
        if (_natSpecMatches(r.inside, srcIp)) {
          match = r;
          break;
        }
      }
    } else {
      for (final r in rules) {
        if (r.kind == 'static' && _natSpecMatches(r.outside, dstIp)) {
          match = r;
          break;
        }
      }
    }
    final flow = 'ICMP ${srcIp ?? '?'} -> ${dstIp ?? '?'}';
    final String outcome;
    if (match == null) {
      outcome =
          'no rule on $router matches $flow, so the packet crosses the NAT '
          'boundary unchanged';
    } else {
      final pool = match.poolName == null ? '' : ' pool ${match.poolName}';
      final overload = match.overloadInterface == null
          ? ''
          : ' overload ${match.overloadInterface}';
      final target = inSide == 'inside'
          ? 'the source ${srcIp ?? '?'}'
          : 'the destination ${dstIp ?? '?'}';
      outcome =
          'rule ${match.kind} ${match.inside} <-> ${match.outside}$pool'
          '$overload translates $target';
    }
    events.add(
      PduEvent(
        kind: PduKind.natTranslation,
        atDevice: router,
        fromDevice: prev,
        toDevice: next,
        detail:
            'NAT boundary on $router $direction ($inIface $inSide -> '
            '$outIface $outSide): $outcome.',
      ),
    );
  }

  static String _planNames(NetworkIntent intent) => intent.nodes.isEmpty
      ? 'no devices at all'
      : intent.nodes.map((n) => n.name).join(', ');
}
