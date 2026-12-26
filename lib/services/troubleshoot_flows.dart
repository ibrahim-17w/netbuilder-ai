import 'casual_english.dart';

/// Interactive troubleshooting flows: deterministic, multi-turn diagnostic
/// dialogues driven entirely by quick-reply taps. The assistant asks what a
/// verification command shows, the user taps the answer, the flow branches
/// and ends in a fix. No model, no plan needed - the ladder IS the
/// intelligence, and every branch ends in a fix so nothing dead-ends.
///
/// State is a JSON-serializable map of primitives ({'flow', 'step',
/// 'data'}) because it persists inside [SessionState.flowState] and must
/// survive a conversation reopen.
///
/// The parent wires these into the offline assistant: [matchStart] opens a
/// flow on a symptom, [TroubleshootFlowEngine.advance] continues one, and
/// the assistant renders [FlowTurn.options] as the turn's quick replies.
class FlowOption {
  /// What the chip shows - also what the user's message looks like when
  /// they tap it.
  final String label;

  /// What the step machine switches on.
  final String value;

  const FlowOption(this.label, this.value);
}

class FlowTurn {
  /// What the assistant asks now (or says, when [done]).
  final String prompt;

  /// The tappable answers; empty on the final turn.
  final List<FlowOption> options;

  /// True on the final turn - the parent ends (and clears) the flow.
  final bool done;

  /// The final, self-contained fix text (commands + one-line why). Set
  /// only when [done].
  final String? fix;

  /// The state to persist after this turn.
  final Map<String, dynamic> state;

  const FlowTurn({
    required this.prompt,
    this.options = const [],
    this.done = false,
    this.fix,
    required this.state,
  });
}

class TroubleshootFlows {
  const TroubleshootFlows._();

  /// The flow this symptom opens, or null. Canonicalization runs first so
  /// the full-name and paraphrase layer feeds the match ("no internet
  /// access" arrives as 'no connectivity'), but the RAW words decide WHICH
  /// flow: 'no internet' and 'no connectivity' both canonicalize to the
  /// same string, and they are different diagnoses.
  ///
  /// A symptom that NAMES ITS TARGET ("cannot ping the gateway", an IP
  /// address, "PC1 cannot ping PC2") returns null on purpose: a specific
  /// question gets the specific corpus ladder (or the plan reasoner when a
  /// plan stands), and the interactive flow is reserved for OPEN symptoms
  /// where the next question is genuinely "what do you see?".
  static String? matchStart(String text) {
    final raw = text.toLowerCase();
    final t = CasualEnglish.canonical(raw);
    if (_namesTarget.hasMatch(t)) return null;
    // The words may arrive apart after bridging ("pc ما في ping cannot"):
    // a ping plus any fault word is the same open symptom as "cannot ping".
    final pingFault =
        RegExp(r'\bping\b').hasMatch(t) &&
        RegExp(r"\b(?:cannot|can'?t|no|not|fail\w*)\b").hasMatch(t);
    final portDown = RegExp(
      r'\b(?:interface|port|link)\b[^.;\n]{0,24}\b(?:is\s+)?down\b',
    ).hasMatch(t);
    if (raw.contains('internet') && _troubleWord.hasMatch(raw)) {
      return 'no-internet';
    }
    // "vlan 20 hosts can't reach vlan 10 hosts": two VLANs that cannot talk
    // is the inter-VLAN ladder, not a switch-port questionnaire. It has to be
    // read before the generic connectivity flow claims "can't reach". The RAW
    // words are read as well as the canonical ones, because canonicalization
    // folds "cannot reach" to "no connectivity" first and the two-VLAN shape
    // disappeared before this check.
    if (_vlanToVlan.hasMatch(raw) || _vlanToVlan.hasMatch(t)) {
      return 'vlan-trunk-broken';
    }
    // A wifi symptom is not a switch-port symptom. The generic flow below
    // opens "start at the switch port the PC uses", which is the wrong first
    // step for a laptop on wireless - "my laptop won't connect to wifi" and
    // "wifi won't connect" both landed there, ahead of the wireless join
    // ladder that had already matched. With the medium named, the specific
    // ladders below and the scope answers own the symptom.
    if (pingFault ||
        portDown ||
        _any(t, const [
              'cannot ping',
              "can't ping",
              'cant ping',
              'no connectivity',
              'cannot reach',
              "can't reach",
              'cannot connect',
              'not connecting',
              'troubleshoot my connection',
              'troubleshoot my network',
              'troubleshoot connectivity',
              'debug my network',
              'help me debug my network',
              'diagnose my network',
            ]) &&
            !_wifiMedium.hasMatch(t)) {
      return 'pc-unreachable';
    }
    if (_any(t, const [
      'no internet',
      'internet is down',
      'internet not working',
      'no wan',
      'wan is down',
    ])) {
      return 'no-internet';
    }
    if (_any(t, const [
      'keeps dropping',
      'keeps disconnecting',
      'keep disconnecting',
      'intermittent',
      'drops out',
      'connection drops',
      'keeps cutting out',
      'flapping',
    ])) {
      return 'intermittent';
    }
    if (!_isConceptualOrConfigQuestion(raw)) {
      if (_any(t, const [
        'ospf no neighbor',
        'ospf neighbor down',
        'no ospf neighbor',
        'ospf neighbors down',
        'ospf not forming',
        'ospf not working',
        'ospf adjacency down',
      ])) {
        return 'ospf-no-neighbor';
      }
      if (_any(raw, const [
        '169.254',
        'apipa',
        'dhcp not working',
        'dhcp failing',
        'dhcp failed',
        'dhcp lease fail',
      ])) {
        return 'dhcp-apipa';
      }
      if (_any(t, const [
        'inter-vlan not working',
        'intervlan not working',
        'vlan not working',
        'trunk not working',
        'trunk is down',
        'vlan mismatch',
        'vlans not talking',
      ])) {
        return 'vlan-trunk-broken';
      }
      if (_any(t, const [
        'nat not working',
        'nat failing',
        'nat not translating',
        'no nat translations',
        'pat not working',
      ])) {
        return 'nat-failing';
      }
    }
    return null;
  }

  static bool _isConceptualOrConfigQuestion(String raw) => RegExp(
    r'^(?:how\b|what\s+(?:is|are)\b|why\s+(?:is|do|does)\b|explain\b|define\b|compare\b|difference\b|configure\b|set\s+up\b|create\b|verify\b)',
    caseSensitive: false,
  ).hasMatch(raw.trim());

  static final RegExp _troubleWord = RegExp(
    r"\b(no|not|cannot|can'?t|cant|fail|fails|broken|down|issue|problem|"
    r'trouble|slow|nothing)\b',
  );

  /// A symptom that already names where the ping dies: the word gateway,
  /// an IPv4 address, or a numbered device (PC1, R2, switch 3). Those are
  /// specific questions - the corpus ladder and the topology reasoner own
  /// them; the flows ask the questions only an open symptom needs.
  static final RegExp _namesTarget = RegExp(
    r'\bgateway\b|\b\d{1,3}(?:\.\d{1,3}){3}\b|\b(?:pc|router|switch|'
    r'server|laptop)\s*\d+\b|'
    // Lab labels written the way the app names devices: "r1", "sw2", "ap3".
    // "the link between r1 and r2" is about that pair, and the generic flow
    // opened a switch-port questionnaire for it.
    r'\b(?:r|sw|pc|srv|ap|fw|cs)\d{1,3}\b|'
    // Naming the remedy is naming the target: "serial link down clock
    // rate" asks how clocking works, and the corpus ladder owns it - the
    // port-down flow must not claim it just because 'link down' appears.
    r'\bclock(?:\s*rate|ing)?\b',
  );

  static final RegExp _wifiMedium = RegExp(
    r'\b(?:wifi|wi-?fi|wireless|wlan)\b',
  );

  /// Two VLANs that cannot reach each other, in either order of mention.
  static final RegExp _vlanToVlan = RegExp(
    r'\bvlan\s*\d+\b[^.;\n]{0,60}?\b(?:cannot|can.t|can\s+not|unable\s+to)\s+'
    r'(?:reach|ping|talk\s+to|see|access)\b[^.;\n]{0,60}?\bvlan\s*\d+\b|'
    r'\b(?:cannot|can.t|can\s+not)\s+(?:reach|ping)\b[^.;\n]{0,40}?\bvlan\s*\d+'
    r'\b[^.;\n]{0,30}?\b(?:from|hosts?\s+in)\s+vlan\s*\d+\b',
  );

  static bool _any(String t, List<String> phrases) => phrases.any(t.contains);

  /// Initial state for a flow, or null for an unknown id.
  static Map<String, dynamic>? start(String flowId) {
    final flow = _flows[flowId];
    if (flow == null) return null;
    return {'flow': flowId, 'step': flow.first, 'data': <String, dynamic>{}};
  }

  /// The first turn of a flow - its opening question and options - or null
  /// for an unknown id. This is what the assistant renders when a symptom
  /// opens a flow, so the first turn needs no synthetic user answer.
  static FlowTurn? open(String flowId) {
    final flow = _flows[flowId];
    if (flow == null) return null;
    final step = flow.steps[flow.first]!;
    return FlowTurn(
      prompt: step.prompt,
      options: step.options,
      done: step.fix != null,
      fix: step.fix,
      state: {'flow': flowId, 'step': flow.first, 'data': <String, dynamic>{}},
    );
  }
}

class TroubleshootFlowEngine {
  const TroubleshootFlowEngine._();

  /// Advance a flow with the user's answer - the tapped chip label or free
  /// text. An unrecognized answer re-asks the same step with a hint rather
  /// than guessing; a corrupt state starts the conversation over honestly.
  static FlowTurn advance(Map<String, dynamic> state, String userText) {
    final flowId = '${state['flow'] ?? ''}';
    final flow = _flows[flowId];
    final stepId = '${state['step'] ?? ''}';
    final step = flow?.steps[stepId];
    if (flow == null || step == null) {
      return FlowTurn(
        prompt:
            'I lost the thread of that diagnosis - say the symptom '
            'again (for example "PC1 cannot ping PC2") and I will start '
            'it fresh.',
        done: true,
        state: const <String, dynamic>{},
      );
    }
    final data = Map<String, dynamic>.from(
      state['data'] as Map? ?? <String, dynamic>{},
    );
    final value = _matchOption(step.options, userText);
    if (value == null) {
      return FlowTurn(
        prompt:
            '${step.prompt}\n\n'
            '(Tap one of the options, or say what you see in your own '
            'words.)',
        options: step.options,
        state: {'flow': flowId, 'step': stepId, 'data': data},
      );
    }
    data[step.id] = value;
    final nextId = step.next[value];
    if (step.fix != null) {
      // A terminal step's fix is the answer; it should have been returned
      // when reached, but a persisted done-state must still reply sanely.
      return FlowTurn(
        prompt: step.fix ?? '',
        done: true,
        fix: step.fix,
        state: {'flow': flowId, 'step': stepId, 'data': data},
      );
    }
    final next = nextId == null ? null : flow.steps[nextId];
    if (next == null) {
      // A flow-definition bug (a value with no hop): fail closed to an
      // honest dead-end rather than an empty message.
      return FlowTurn(
        prompt:
            'That branch of the diagnosis ran out of road - tell me '
            'what you are seeing and I will pick the ladder up from '
            'there.',
        done: true,
        state: {'flow': flowId, 'step': stepId, 'data': data},
      );
    }
    return FlowTurn(
      prompt: next.prompt,
      options: next.options,
      done: next.fix != null,
      fix: next.fix,
      state: {'flow': flowId, 'step': next.id, 'data': data},
    );
  }

  /// The option value a user's text answers with, or null. Exact label and
  /// value first (chips send their label verbatim), then containment for
  /// multi-word labels, then a word-boundary match so a single-word label
  /// like 'no' cannot ride inside 'not working'. Both sides run through
  /// the same cleaner - a label with dots or punctuation ('a 169.254.x.x
  /// address') must compare equal to the same words typed back.
  static String? _matchOption(List<FlowOption> options, String userText) {
    // Structural cleaning only. [CasualEnglish.canonical] rewrites fault
    // phrases into knowledge-table triggers, which collapses two DIFFERENT
    // answers onto one string ("request timed out" and "destination host
    // unreachable" both became "no connectivity"), so the first option won
    // and a timeout was diagnosed as a routing fault.
    String clean(String s) => s
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[.!?,;:]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final text = clean(userText);
    for (final o in options) {
      if (text == clean(o.label) || text == clean(o.value)) return o.value;
    }
    final polarity = switch (text) {
      'yes' || 'yeah' || 'yep' || 'yup' => 'yes',
      'no' || 'nope' || 'nah' => 'no',
      _ => null,
    };
    if (polarity != null) {
      final matches = options.where((option) {
        final label = clean(option.label);
        return option.value == polarity ||
            label == polarity ||
            label.startsWith('$polarity ');
      }).toList();
      if (matches.length == 1) return matches.single.value;
    }
    for (final o in options) {
      final label = clean(o.label);
      if (label.contains(' ') && text.contains(label)) return o.value;
      final value = clean(o.value);
      if (value.contains(' ') && text.contains(value)) return o.value;
    }
    for (final o in options) {
      final word = o.value.split(' ').last;
      if (word.length >= 2 &&
          RegExp('\\b${RegExp.escape(word)}\\b').hasMatch(text)) {
        return o.value;
      }
    }
    // FREE TEXT: "it says destination host unreachable", "the lights are
    // green", "both down", "crcs are climbing" - how people answer the
    // question when they type instead of tapping. Only answers THIS step
    // offers are considered, and the longest phrase wins, so "no reply"
    // beats the bare "no" of a different option.
    String? best;
    var bestLength = 0;
    for (final o in options) {
      for (final phrase in _synonyms[o.value] ?? const <String>[]) {
        if (phrase.length <= bestLength) continue;
        if (!RegExp(
          '(?:^|[^a-z0-9])${RegExp.escape(phrase)}(?:[^a-z0-9]|\$)',
        ).hasMatch(text)) {
          continue;
        }
        best = o.value;
        bestLength = phrase.length;
      }
    }
    return best;
  }

  /// The words people type for each option value, across the flows. A value
  /// that means "it works" in one flow means the same in the next, so the
  /// table is keyed by value; whether an answer is offered at all is
  /// decided by the step's own options.
  static const Map<String, List<String>> _synonyms = {
    'upup': [
      'up and up',
      'up up',
      'both up',
      'all up',
      'both interfaces up',
      'green',
      'lights are green',
      'looks good',
      'healthy',
      'fine',
    ],
    'updown': [
      'up and down',
      'up down',
      'up/down',
      'line protocol down',
      'link up but protocol',
    ],
    'downdown': [
      'down and down',
      'down down',
      'both down',
      'no link',
      'no link light',
      'link is dead',
      'dead',
      'nothing',
    ],
    'admindown': [
      'administratively down',
      'admin down',
      'shutdown',
      'shut down',
      'disabled',
      'manually shut',
      'someone shut it',
    ],
    'apipa': [
      '169.254',
      'apipa',
      'automatic private',
      'self assigned',
      'self-assigned',
      'no address',
      'no ip',
      'dhcp failed',
      'dhcp never answered',
      'dhcp did not answer',
    ],
    'realip': [
      'real address',
      'real ip',
      'has an address',
      'got an address',
      'has an ip',
      'got an ip',
      'dhcp works',
      'in its lan',
    ],
    'yes': [
      'it replies',
      'replies',
      'responds',
      'it works',
      'works',
      'working',
      'succeeds',
      'success',
      'pings',
      'it pings',
      'can ping it',
      'reachable',
    ],
    'no': [
      'it fails',
      'fails',
      'failed',
      'does not',
      'doesnt',
      'no reply',
      'nothing back',
      'cannot',
    ],
    'timeout': [
      'request timed out',
      'timed out',
      'times out',
      'timeout',
      'no reply',
      'nothing comes back',
      'no response',
      'silent',
    ],
    'timedout': [
      'request timed out',
      'timed out',
      'times out',
      'timeout',
      'no reply',
      'nothing comes back',
      'no response',
    ],
    'unreachable': [
      'destination host unreachable',
      'host unreachable',
      'destination unreachable',
      'unreachable',
      'no route',
      'gateway says',
      'reply from the gateway',
    ],
    'replies': [
      'it replies',
      'replies',
      'ping succeeds',
      'it works',
      'works',
      'success',
      'both directions',
    ],
    'entries': [
      'shows translations',
      'has translations',
      'translations',
      'nat works',
      'translating',
    ],
    'empty': ['no translations', 'nothing', 'blank', 'none', 'empty list'],
    'wired': ['wired', 'cable', 'ethernet', 'lan cable', 'rj45'],
    'wifi': ['wifi', 'wi-fi', 'wireless', 'wlan'],
    'errors': [
      'errors climbing',
      'error counters',
      'input errors',
      'crcs',
      'crc',
      'climbing',
      'errors are climbing',
      'dropping counters',
    ],
    'clean': [
      'counters clean',
      'no errors',
      'zero errors',
      '0 errors',
      'nothing climbing',
      'counters are clean',
      'flat counters',
    ],
    'load': [
      'under load',
      'file copy',
      'during transfers',
      'large files',
      'when busy',
      'heavy use',
    ],
    'idle': [
      'at random',
      'random',
      'idle',
      'nothing happening',
      'just sitting',
      'not doing anything',
    ],
    'joins': [
      'another device',
      'new device',
      'joins',
      'someone connects',
      'when a device',
      'new phone',
    ],
    'tcn': [
      'topology changes',
      'topology change',
      'tcn',
      'stp changes',
      'spanning tree changes',
    ],
  };
}

// --- the flow definitions --------------------------------------------------

class _Step {
  final String id;
  final String prompt;
  final List<FlowOption> options;

  /// value -> next step id. Absent for terminal values.
  final Map<String, String> next;

  /// Set on terminal steps: the self-contained fix (commands + why).
  final String? fix;

  const _Step(
    this.id,
    this.prompt,
    this.options, {
    this.next = const {},
    this.fix,
  });
}

class _Flow {
  final String first;
  final Map<String, _Step> steps;
  const _Flow(this.first, this.steps);
}

const String _updown =
    'The port shows up/down - the switch sees the cable '
    'but the line protocol is down. That is a speed/duplex mismatch or a '
    'dead neighbor side, not addressing:\n'
    '1. `show run interface <port>` - if it is hard-set (for example '
    '`speed 10` / `duplex half`), set BOTH ends to auto, or both to the '
    'same fixed speed.\n'
    '2. Swap the cable - a marginal cable negotiates up and dies.\n'
    '3. `show interfaces <port>` - the port should reach up/up.\n'
    'Verify with `show ip interface brief` - the port must read up/up '
    'before addressing matters.';

const String _downdown =
    'The port shows down/down - layer 1 is dead, so '
    'nothing above it can work. No IP change will fix this:\n'
    '1. Reseat both cable ends; try a known-good cable.\n'
    '2. `show cdp neighbors` - if the neighbor is not listed at all, the '
    'cable or the port is dead, not the config.\n'
    '3. Move the cable to a spare switch port and re-check.\n'
    'Verify with `show ip interface brief` - the port must read up/up.';

const String _admindown =
    'The port reads administratively down - someone '
    '(or a port-security err-disable) shut it:\n'
    '1. `show run interface <port>` - look for `shutdown`.\n'
    '2. In the interface config: `no shutdown`.\n'
    '3. If it err-disables again, `show port-security interface <port>` - '
    'a security violation shut it; clear with `errdisable recovery` or '
    '`shutdown` + `no shutdown` after fixing the violation.\n'
    'Verify with `show ip interface brief` - up/up.';

const String _apipa =
    'The PC self-assigned a 169.254.x.x address - that is '
    'APIPA, and it means DHCP never answered:\n'
    '1. On the DHCP server (or router pool): `show ip dhcp binding` - is '
    'the pool handing out leases at all?\n'
    '2. If the server sits behind a router, the LAN interface needs '
    '`ip helper-address <server-ip>` - DHCP broadcasts do not cross '
    'routers alone.\n'
    '3. Check the pool network matches the PC subnet, and that the server '
    'service is on (Services > DHCP in Packet Tracer).\n'
    'Verify with `ipconfig` on the PC after `ipconfig /renew` - a real '
    'address in the pool range, with the right gateway.';

const String _gatewayTimeout =
    'The PC cannot ping its own gateway, so the '
    'fault is still local - do not chase routing yet:\n'
    '1. `ipconfig` - is the default gateway in the SAME subnet as the PC '
    '(a 192.168.2.x PC needs a 192.168.2.x gateway, not .1.x)?\n'
    '2. Does the gateway address exist? `show ip interface brief` on the '
    'router - the LAN interface must be up/up with that exact address.\n'
    '3. Wrong mask on the PC puts the gateway "outside" the subnet - fix '
    'the mask first.\n'
    'Verify with `ping <gateway>` from the PC - it must answer before any '
    'further test means anything.';

const String _routingUnreachable =
    'The reply is "destination host '
    'unreachable" - that is a ROUTER saying it has no route. Local '
    'addressing is fine; routing is the fault:\n'
    '1. On the last router in the path: `show ip route` - the far subnet '
    'must be listed.\n'
    '2. If it is not: add the route (`ip route <far-subnet> <mask> '
    '<next-hop>`) or bring up the routing protocol between the routers '
    '(`router ospf 1` + `network` statements per subnet).\n'
    '3. Remember routes are needed BOTH ways - the return path too.\n'
    'Verify with `show ip route` (far subnet listed) and then the original '
    'ping.';

const String _aclTimeout =
    'The ping times out silently with addressing and '
    'routes in place - that shape is filtering, not routing:\n'
    '1. `show access-lists` on every router in the path - look for a '
    'permit/deny that matches this traffic.\n'
    '2. Remember the implicit "deny any": an ACL that permits only some '
    'traffic silently drops the rest.\n'
    '3. Check the FAR host is actually up and its firewall off (a PC that '
    'never answers looks exactly like a filtered route).\n'
    'Verify by re-running the ping after each ACL removal - the one that '
    'changes the result is the guilty one.';

const String _allGood =
    'Every rung checked out: link up/up, real address, '
    'gateway answers, far end replies. The path works NOW - re-run your '
    'original test. If the fault comes back intermittently, say '
    '"the network keeps dropping" and I will run the intermittent-drop '
    'ladder instead.';

const String _noGateway =
    'The PC cannot even reach its own gateway, so the '
    'internet is not the problem yet - the local LAN is. Run the local '
    'ladder first: check the switch port (`show ip interface brief`), then '
    '`ipconfig` on the PC (a 169.254.x.x address means DHCP never '
    'answered), then `ping <gateway>`. Say "PC cannot ping anything" and I '
    'will walk it with you step by step.';

const String _wanDown =
    'The router itself cannot reach the ISP edge, so '
    'nothing downstream matters yet:\n'
    '1. `show ip interface brief` - the WAN interface must be up/up with '
    'the right address.\n'
    '2. `show ip route` - is there a default route (`0.0.0.0/0`)? Without '
    'one: `ip route 0.0.0.0 0.0.0.0 <isp-next-hop>`.\n'
    '3. Ping the ISP next hop FROM the router - if that works but PCs '
    'still fail, NAT is next, not the WAN.\n'
    'Verify with `ping <isp-ip>` from the router itself.';

const String _noNat =
    'No translations in `show ip nat translations` - the '
    'PCs\' private addresses are reaching the router but never leave as a '
    'public one. Configure PAT overload:\n'
    '1. On the LAN interfaces: `ip nat inside`.\n'
    '2. On the WAN interface: `ip nat outside`.\n'
    '3. `access-list 1 permit <lan-subnet> <wildcard>`.\n'
    '4. `ip nat inside source list 1 interface <wan> overload`.\n'
    'Verify with a PC browsing while you run `show ip nat translations` - '
    'entries must appear.';

const String _natOkDns =
    'NAT is translating, so routing and address '
    'translation work - DNS is the usual last suspect:\n'
    '1. From the PC: `nslookup cisco.com` - if names fail but '
    '`ping 8.8.8.8` works, DNS is the fault.\n'
    '2. Hand out a DNS server: in the DHCP pool add `dns-server <ip>` (or '
    'on the router `ip name-server <ip>` + `ip dns server`).\n'
    '3. In Packet Tracer, the server\'s DNS service must be ON with the '
    'records you expect.\n'
    'Verify with `nslookup cisco.com` from the PC - a resolved address, '
    'then the original browse.';

const String _wifiDrops =
    'Wifi drops are usually RF, not config:\n'
    '1. Same SSID on all APs with roaming in mind - check channels do not '
    'overlap (1/6/11 on 2.4 GHz).\n'
    '2. Signal strength at the drop spot - a client clinging to a far AP '
    'at -80 dBm drops exactly like this; add an AP instead of fighting '
    'it.\n'
    '3. In Packet Tracer, check the AP\'s Port 1 channel and the SSID '
    'settings match across APs.\n'
    'Verify by watching the client - it should roam between APs without '
    'losing the association.';

const String _crcErrors =
    'Climbing input errors / CRCs on a switch port is '
    'a physical-layer fault dressed as an intermittent one:\n'
    '1. Replace the cable first - marginal cables CRC exactly like this.\n'
    '2. Match speed/duplex: auto on BOTH ends, or the same fixed value on '
    'both - a half/full mismatch runs "fine" until load exposes it.\n'
    '3. If the port keeps erroring on a known-good cable, the port itself '
    'is failing - move to a spare.\n'
    'Verify with `show interfaces <port>` after the swap - counters stay '
    'flat under load.';

const String _duplicateIp =
    'It drops when another device joins - that is '
    'the classic duplicate-address signature: two hosts answer ARP for one '
    'address, and which one wins changes per reply:\n'
    '1. `show arp` on the switch/router - look for one MAC flapping '
    'between ports for the same IP.\n'
    '2. `show ip dhcp conflict` if DHCP hands addresses out statically '
    'too.\n'
    '3. Fix the static host: move it into the DHCP pool\'s excluded range '
    'or give it a reserved lease.\n'
    'Verify with `show arp` - one IP, one MAC, stable.';

const String _tcnLoop =
    'Topology changes in the logs mean a link is '
    'flapping or a loop is being pruned - STP is doing its job, badly for '
    'you:\n'
    '1. `show spanning-tree` - which port keeps going through listening/'
    'learning? That is the flapping link.\n'
    '2. `spanning-tree portfast` on ACCESS ports only (never trunks) so '
    'end devices stop causing TCNs on link bounce.\n'
    '3. Hunt the physical cause: the flapping port\'s cable, or two '
    'cables accidentally forming a loop.\n'
    'Verify with `show spanning-tree` over a few minutes - one stable '
    'root, no repeated topology changes.';

const String _idleDrops =
    'Random idle drops with clean counters and no '
    'topology changes point away from the LAN itself:\n'
    '1. Power saving: NIC power management and PoE budget '
    '(`show power inline`) - a port that brownouts drops exactly like '
    'this.\n'
    '2. `terminal monitor` + watch the logs while it drops - the log line '
    'at the moment of the drop names the cause.\n'
    '3. Swap the patch cable and port as a control experiment - cheap and '
    'rules out the last physical suspect.\n'
    'Verify: correlation - the drop time in the client\'s log matches one '
    'named cause in the switch log.';

final Map<String, _Flow> _flows = {
  'pc-unreachable': _Flow('s1', {
    's1': _Step(
      's1',
      'Start at the switch port the PC uses: run `show ip interface '
          'brief` (or read the port lights). What does that port show?',
      const [
        FlowOption('up/up', 'upup'),
        FlowOption('up/down', 'updown'),
        FlowOption('down/down', 'downdown'),
        FlowOption('administratively down', 'admindown'),
        FlowOption('I cannot see it yet', 'unknown'),
      ],
      next: {
        'upup': 's2',
        'updown': 'fix_updown',
        'downdown': 'fix_downdown',
        'admindown': 'fix_admindown',
        'unknown': 's1help',
      },
    ),
    // The answer nobody should be punished for: the user cannot read the port
    // state yet. The two columns are named and the same ladder continues - a
    // flow that re-asks the same question unchanged is a dead end wearing a
    // question mark.
    's1help': _Step(
      's1help',
      'On the switch run `show ip interface brief`. The last two columns '
          'are Status and Protocol, and every row reads like "up  up", '
          '"up  down", "down  down" or "administratively down  down". '
          'Which row matches the PC\'s port?',
      const [
        FlowOption('up  up', 'upup'),
        FlowOption('up  down', 'updown'),
        FlowOption('down  down', 'downdown'),
        FlowOption('administratively down  down', 'admindown'),
      ],
      next: {
        'upup': 's2',
        'updown': 'fix_updown',
        'downdown': 'fix_downdown',
        'admindown': 'fix_admindown',
      },
    ),
    'fix_updown': _Step('fix_updown', '', const [], fix: _updown),
    'fix_downdown': _Step('fix_downdown', '', const [], fix: _downdown),
    'fix_admindown': _Step('fix_admindown', '', const [], fix: _admindown),
    's2': _Step(
      's2',
      'Layer 1 is good. On the PC run `ipconfig`: does it hold a real '
          'address in its LAN, or a 169.254.x.x one?',
      const [
        FlowOption('a 169.254.x.x address', 'apipa'),
        FlowOption('a real address', 'realip'),
      ],
      next: {'apipa': 'fix_apipa', 'realip': 's3'},
    ),
    'fix_apipa': _Step('fix_apipa', '', const [], fix: _apipa),
    's3': _Step(
      's3',
      'Addressing looks right. Can the PC ping its own gateway '
          '(`ping <gateway>`)?',
      const [
        FlowOption('it replies', 'yes'),
        FlowOption('timed out', 'timeout'),
      ],
      next: {'yes': 's4', 'timeout': 'fix_gwtimeout'},
    ),
    'fix_gwtimeout': _Step('fix_gwtimeout', '', const [], fix: _gatewayTimeout),
    's4': _Step(
      's4',
      'The local LAN is healthy - the PC reaches its gateway. Now ping '
          'the far device from the PC. What comes back?',
      const [
        FlowOption('it replies', 'replies'),
        FlowOption('destination host unreachable', 'unreachable'),
        FlowOption('request timed out', 'timedout'),
      ],
      next: {
        'replies': 'fix_allgood',
        'unreachable': 'fix_routing',
        'timedout': 'fix_acl',
      },
    ),
    'fix_allgood': _Step('fix_allgood', '', const [], fix: _allGood),
    'fix_routing': _Step('fix_routing', '', const [], fix: _routingUnreachable),
    'fix_acl': _Step('fix_acl', '', const [], fix: _aclTimeout),
  }),
  'no-internet': _Flow('s1', {
    's1': _Step(
      's1',
      'First, can the PC ping its own LAN gateway (for example '
          '`ping 192.168.1.1`)?',
      const [FlowOption('yes', 'yes'), FlowOption('no', 'no')],
      next: {'yes': 's2', 'no': 'fix_local'},
    ),
    'fix_local': _Step('fix_local', '', const [], fix: _noGateway),
    's2': _Step(
      's2',
      'The LAN is fine. On the edge router, can it reach the ISP side '
          '(`ping <isp-next-hop>` from the router)?',
      const [FlowOption('yes', 'yes'), FlowOption('timed out', 'timeout')],
      next: {'yes': 's3', 'timeout': 'fix_wan'},
    ),
    'fix_wan': _Step('fix_wan', '', const [], fix: _wanDown),
    's3': _Step(
      's3',
      'Routing reaches the ISP. Is NAT actually translating? Run '
          '`show ip nat translations` while a PC tries to browse.',
      const [
        FlowOption('it shows translations', 'entries'),
        FlowOption('it is empty', 'empty'),
      ],
      next: {'entries': 's4', 'empty': 'fix_nat'},
    ),
    'fix_nat': _Step('fix_nat', '', const [], fix: _noNat),
    's4': _Step(
      's4',
      'NAT works. Last rung: does DNS resolve? `nslookup cisco.com` on '
          'the PC.',
      const [FlowOption('it resolves', 'yes'), FlowOption('it fails', 'no')],
      next: {'yes': 'fix_done', 'no': 'fix_dns'},
    ),
    'fix_done': _Step('fix_done', '', const [], fix: _allGood),
    'fix_dns': _Step('fix_dns', '', const [], fix: _natOkDns),
  }),
  'intermittent': _Flow('s1', {
    's1': _Step(
      's1',
      'Is the device that drops wired, or on wifi?',
      const [FlowOption('wired', 'wired'), FlowOption('wifi', 'wifi')],
      next: {'wired': 's2', 'wifi': 'fix_wifi'},
    ),
    'fix_wifi': _Step('fix_wifi', '', const [], fix: _wifiDrops),
    's2': _Step(
      's2',
      'On its switch port: do the error counters climb? '
          '(`show interfaces <port>` - watch input errors and CRCs.)',
      const [
        FlowOption('errors climbing', 'errors'),
        FlowOption('counters clean', 'clean'),
      ],
      next: {'errors': 'fix_crc', 'clean': 's3'},
    ),
    'fix_crc': _Step('fix_crc', '', const [], fix: _crcErrors),
    's3': _Step(
      's3',
      'Counters are clean. When exactly does it drop?',
      const [
        FlowOption('under load (file copy)', 'load'),
        FlowOption('at random idle moments', 'idle'),
        FlowOption('when another device joins', 'joins'),
      ],
      next: {'load': 'fix_crc', 'idle': 's4', 'joins': 'fix_dupip'},
    ),
    'fix_idle': _Step('fix_idle', '', const [], fix: _idleDrops),
    'fix_dupip': _Step('fix_dupip', '', const [], fix: _duplicateIp),
    's4': _Step(
      's4',
      'One more check before the physical hunt: do the logs show '
          'spanning-tree topology changes? (`show spanning-tree`, and watch '
          'for "topology changed" lines.)',
      const [
        FlowOption('yes, topology changes', 'tcn'),
        FlowOption('no changes', 'clean'),
      ],
      next: {'tcn': 'fix_tcn', 'clean': 'fix_idle'},
    ),
    'fix_tcn': _Step('fix_tcn', '', const [], fix: _tcnLoop),
  }),
  'ospf-no-neighbor': _Flow('s1', {
    's1': _Step(
      's1',
      'Run `show ip ospf neighbor` and `show ip ospf interface brief`. '
          'Does the shared link appear in OSPF at all?',
      const [
        FlowOption('interface not listed', 'missing'),
        FlowOption('stuck in INIT / 2WAY / EXSTART', 'stuck'),
      ],
      next: {'missing': 'fix_missing', 'stuck': 's2'},
    ),
    'fix_missing': _Step(
      'fix_missing',
      '',
      const [],
      fix:
          'OSPF is not active on that interface yet:\n'
          '1. Verify the router ID and OSPF area (`router ospf 1`).\n'
          '2. Add a matching `network <net> <wildcard> area <id>` (or `ip ospf 1 area <id>` on the interface).\n'
          '3. Ensure `no passive-interface <port>` is set on router-to-router links.\n'
          'Verify with `show ip ospf neighbor` until state reaches `FULL`.',
    ),
    's2': _Step(
      's2',
      'What does the stuck adjacency point to when you run `debug ip ospf adj` '
          'or compare `show ip ospf interface` on both routers?',
      const [
        FlowOption('INIT or timer/area mismatch', 'mismatch'),
        FlowOption('stuck in EXSTART / EXCHANGE', 'mtu'),
      ],
      next: {'mismatch': 'fix_mismatch', 'mtu': 'fix_mtu'},
    ),
    'fix_mismatch': _Step(
      'fix_mismatch',
      '',
      const [],
      fix:
          'OSPF Hello parameters or areas differ between peers:\n'
          '1. Ensure both ends are in the same subnet and same `area`.\n'
          '2. Match Hello/Dead timers (`ip ospf hello-interval`, `ip ospf dead-interval`) and authentication.\n'
          'Verify with `show ip ospf neighbor` (should transition to `FULL`).',
    ),
    'fix_mtu': _Step(
      'fix_mtu',
      '',
      const [],
      fix:
          'Adjacency stuck in EXSTART indicates an MTU or duplicate Router-ID mismatch:\n'
          '1. Check `show interfaces` MTU on both ends and match `ip mtu 1500`.\n'
          '2. Check `show ip ospf` for unique `router-id` values on each router.\n'
          'Verify with `clear ip ospf process` then `show ip ospf neighbor`.',
    ),
  }),
  'dhcp-apipa': _Flow('s1', {
    's1': _Step(
      's1',
      'Is the DHCP server on the same LAN/VLAN as the PC, or behind a router?',
      const [
        FlowOption('same subnet / VLAN', 'local'),
        FlowOption('on a remote subnet behind a router', 'remote'),
      ],
      next: {'local': 's2', 'remote': 'fix_relay'},
    ),
    'fix_relay': _Step(
      'fix_relay',
      '',
      const [],
      fix:
          'DHCP Discover broadcasts do not cross routers automatically:\n'
          '1. On the router LAN interface facing the PC: `ip helper-address <dhcp-server-ip>`.\n'
          '2. Verify the server has a pool whose `network` & `mask` match that LAN and has a default gateway.\n'
          'Verify by running `ipconfig /renew` on the PC.',
    ),
    's2': _Step(
      's2',
      'On the DHCP server/router, is `Services > DHCP` enabled and does the pool '
          'still have free addresses (`show ip dhcp binding`)?',
      const [
        FlowOption('service off or pool full', 'pool'),
        FlowOption('service and pool look fine', 'port'),
      ],
      next: {'pool': 'fix_pool', 'port': 'fix_port'},
    ),
    'fix_pool': _Step(
      'fix_pool',
      '',
      const [],
      fix:
          'Fix the DHCP scope and turn on the service:\n'
          '1. Enable DHCP (`service dhcp` on IOS or Services > DHCP > On in Packet Tracer).\n'
          '2. Confirm start IP, mask, and max users cover the host count and exclude gateway/server IPs.\n'
          'Verify with `ipconfig /renew` on the client.',
    ),
    'fix_port': _Step(
      'fix_port',
      '',
      const [],
      fix:
          'Check L2 access switching along the path:\n'
          '1. Put PC port and DHCP port in the right access VLAN (`switchport access vlan <id>`).\n'
          '2. Enable `spanning-tree portfast` on PC ports so DHCP Discover does not time out during STP listening/learning.\n'
          'Verify with `ipconfig /renew`.',
    ),
  }),
  'vlan-trunk-broken': _Flow('s1', {
    's1': _Step(
      's1',
      'Run `show interfaces trunk` on the switches. Is the inter-switch or '
          'router uplink listed as a trunk?',
      const [
        FlowOption('not listed as a trunk', 'notrunk'),
        FlowOption('listed as trunk, traffic still fails', 'allowed'),
      ],
      next: {'notrunk': 'fix_notrunk', 'allowed': 's2'},
    ),
    'fix_notrunk': _Step(
      'fix_notrunk',
      '',
      const [],
      fix:
          'Configure both sides of the uplink as 802.1Q trunks:\n'
          '1. On each switch uplink: `switchport trunk encapsulation dot1q` (if L3 switch), then `switchport mode trunk`.\n'
          '2. On router-on-a-stick uplinks, ensure the physical port has `no shutdown` and dot1Q subinterfaces (`encapsulation dot1q <vlan>`).\n'
          'Verify with `show interfaces trunk`.',
    ),
    's2': _Step(
      's2',
      'Are all required VLANs created in `show vlan brief` and allowed on the '
          'trunk with matching native VLANs?',
      const [
        FlowOption('VLAN missing from trunk or switch', 'vlan'),
        FlowOption('native VLAN mismatch / routing', 'roas'),
      ],
      next: {'vlan': 'fix_vlan', 'roas': 'fix_roas'},
    ),
    'fix_vlan': _Step(
      'fix_vlan',
      '',
      const [],
      fix:
          'Add missing VLANs to every switch in the path and to the trunk allowed list:\n'
          '1. `vlan <id>` globally on each switch.\n'
          '2. `switchport trunk allowed vlan add <id>` on the trunk links.\n'
          'Verify with `show vlan brief` and `show interfaces trunk`.',
    ),
    'fix_roas': _Step(
      'fix_roas',
      '',
      const [],
      fix:
          'Align native VLANs and verify router subinterfaces / SVI gateways:\n'
          '1. Match `switchport trunk native vlan <id>` on both switches.\n'
          '2. Confirm each VLAN has an `ip address` on its subinterface or `interface Vlan<id>` (`ip routing` enabled on L3 switch).\n'
          'Verify with `show ip interface brief`.',
    ),
  }),
  'nat-failing': _Flow('s1', {
    's1': _Step(
      's1',
      'Run `show ip nat statistics`. Are both `ip nat inside` (LAN) and '
          '`ip nat outside` (WAN) marked on the right interfaces?',
      const [
        FlowOption('inside/outside missing or reversed', 'dir'),
        FlowOption('inside/outside are correct', 'acl'),
      ],
      next: {'dir': 'fix_dir', 'acl': 's2'},
    ),
    'fix_dir': _Step(
      'fix_dir',
      '',
      const [],
      fix:
          'Label the NAT boundary interfaces correctly:\n'
          '1. On every LAN interface (or subinterface): `ip nat inside`.\n'
          '2. On the ISP-facing WAN interface: `ip nat outside`.\n'
          'Verify with `show ip nat statistics`.',
    ),
    's2': _Step(
      's2',
      'Check `show access-lists` and `show run | section ip nat`. Does the NAT '
          'ACL permit all LAN subnets and reference `overload`?',
      const [
        FlowOption('ACL wrong or missing overload', 'acl'),
        FlowOption('ACL & overload look fine', 'route'),
      ],
      next: {'acl': 'fix_acl_nat', 'route': 'fix_route_nat'},
    ),
    'fix_acl_nat': _Step(
      'fix_acl_nat',
      '',
      const [],
      fix:
          'Fix the PAT overload ACL and translation rule:\n'
          '1. `access-list 1 permit <lan-net> <wildcard>` for each inside subnet.\n'
          '2. `ip nat inside source list 1 interface <wan-if> overload`.\n'
          'Verify with `show ip nat translations` while pinging across WAN.',
    ),
    'fix_route_nat': _Step(
      'fix_route_nat',
      '',
      const [],
      fix:
          'Routing toward the outside or return path is missing:\n'
          '1. Ensure `ip route 0.0.0.0 0.0.0.0 <isp-next-hop>` exists on the NAT router.\n'
          '2. Confirm PCs point their default gateway to the inside NAT interface.\n'
          'Verify with `show ip nat translations`.',
    ),
  }),
};
