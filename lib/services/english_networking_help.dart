import 'scope_gate.dart';
import 'semantic_intent_normalizer.dart';

typedef PingEndpoints = ({String source, String destination});

/// Recognizes underspecified English troubleshooting turns and reuses exact
/// device names from the active topology. It does not infer configuration.
class EnglishNetworkingHelp {
  const EnglishNetworkingHelp._();

  static const pingQuestion =
      'Which two devices are you trying to ping between?';

  static final _otherScript = RegExp(
    r'[\u0370-\u052f\u0590-\u08ff\u0900-\u0dff\u3040-\u30ff\u3400-\u9fff]',
  );
  static final _ping = RegExp(r'\bpings?\b');
  static final _requestChange = RegExp(
    r'^(?:(?:pls|please|now|can you|could you)\s+)*'
    r'(?:add|build|configure|connect|create|delete|disable|enable|make|'
    r'remove|rename|replace|set up|update|use)\b',
  );
  static final _fault = RegExp(
    r"\b(?:aint|borked|can't|cant|cannot|cooked|dead|ded|fail\w*|no|nope|not|stuck|"
    r'time(?:s|d)?\s*out|wont|won\x27t)\b',
  );
  static final _plainReport = RegExp(
    r"\b(?:borked|cooked|dead|ded|fail(?:s|ed|ing)?|"
    r'no\s+(?:reply|traffic|connectivity|lease|address|neighbors?)|'
    r'not\s+(?:working|responding|forming)|stuck|time(?:s|d)?\s*out)\b',
  );
  static final _rough = RegExp(
    r"\b(?:aint|borked|cooked|ded|frens?|lol|nope|rip|thru|thingy|wont|weird)\b|"
    r'\bgate\s+way\b|\b(?:trnik|exstart)\b',
  );
  static final _vlan = RegExp(r'\bvlan\s*([1-9]\d{0,3})\b');
  static final _shortPing = RegExp(
    r"^(?:pls |please )?(?:why (?:can(?:not|'?t) |(?:does|do)n'?t )"
    r'(?:it |they |this |that )?ping|'
    r'(?:it |they |this |that )?(?:can(?:not|\x27?t)|won\x27?t) ping|'
    r'ping(?: is)?(?: dead| ded| fail(?:s|ed|ing)?| no| nope| no reply)?|'
    r'no ping|ping (?:times?|timed) out)[?.!\s]*$',
  );
  static final _retry = RegExp(
    r'^(?:still (?:no|nope|fails?|dead|nothing|broken|not working|times? out)|'
    r'no(?:pe)?[, ]+still (?:nothing|fails?|no reply)|'
    r'nope|same (?:thing|issue|problem|result)|(?:request )?timed out)[.!?\s]*$',
  );
  static final _ack = RegExp(
    r'^(?:ok(?:ay)?|thanks?|thx|got it|yes|no|yep|nope)[!.?\s]*$',
  );

  static bool applies(String text) =>
      RegExp(r'[a-z]', caseSensitive: false).hasMatch(text) &&
      !_otherScript.hasMatch(text);

  static bool isVaguePing(String text) => _shortPing.hasMatch(_clean(text));

  static bool isRetry(String text) => _retry.hasMatch(_clean(text));

  static bool mentionsPing(String text) => _ping.hasMatch(_clean(text));

  static bool isShortAnswer(String text) => RegExp(
    r'^(?:yes|yeah|yep|yup|no|nope|nah)[.!?\s]*$',
  ).hasMatch(_clean(text));

  static bool followsDiagnostic(String text, Iterable<String> recentFirst) {
    if (!isRetry(text)) return false;
    final previous = previousRequest(text, recentFirst);
    if (previous == null) return false;
    if (mentionsPing(previous) || followupCheck(previous) != null) return true;
    final earlier = previousRequest(previous, recentFirst);
    return earlier != null &&
        isVaguePing(earlier) &&
        RegExp(r'\bto\b|->|→').hasMatch(previous.toLowerCase());
  }

  static String _clean(String text) => text
      .trim()
      .toLowerCase()
      .replaceAll('’', "'")
      .replaceAll(RegExp(r'\s+'), ' ');

  static String? previousRequest(String current, Iterable<String> recentFirst) {
    final now = _clean(current);
    for (final message in recentFirst.take(8)) {
      final prior = _clean(message);
      if (prior.isEmpty ||
          prior == now ||
          _ack.hasMatch(prior) ||
          isRetry(prior)) {
        continue;
      }
      return message;
    }
    return null;
  }

  static PingEndpoints? previousPingPair(
    String recent,
    Iterable<String> names,
    Iterable<String> recentFirst,
  ) {
    final direct = namedPing(recent, names);
    if (direct != null) return direct;
    final opener = previousRequest(recent, recentFirst);
    if (opener == null || !isVaguePing(opener)) return null;
    return namedPing(recent, names, answeringPingQuestion: true);
  }

  /// Only accepts a pair of names that occur explicitly in the request.
  /// "PC2 from PC1" is read in the specified direction.
  static PingEndpoints? namedPing(
    String text,
    Iterable<String> names, {
    bool answeringPingQuestion = false,
  }) {
    if (!applies(text)) return null;
    final input = _clean(text);
    if (_requestChange.hasMatch(input) ||
        (!_ping.hasMatch(input) && !answeringPingQuestion)) {
      return null;
    }
    final known = names.where((name) => name.isNotEmpty).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    if (known.isEmpty) return null;
    final byName = {for (final name in known) name.toLowerCase(): name};
    if (byName.length != known.length) return null;
    final matches = RegExp(
      r'(?<![a-z0-9_.-])(?:' +
          known.map((name) => RegExp.escape(name.toLowerCase())).join('|') +
          r')(?![a-z0-9_]|[.-][a-z0-9])',
    ).allMatches(input).toList();
    if (matches.length != 2) return null;
    final first = matches.first;
    final last = matches.last;
    final a = byName[first[0]]!;
    final b = byName[last[0]]!;
    if (a == b) return null;
    final between = input.substring(first.end, last.start);
    if (RegExp(r'\bfrom\s*$').hasMatch(between)) {
      return (source: b, destination: a);
    }
    if (_ping.hasMatch(between) || RegExp(r'\bto\b|->|→').hasMatch(between)) {
      return (source: a, destination: b);
    }
    return null;
  }

  static String askForPingEndpoints(Iterable<String> devices, {String? file}) {
    final names = devices.take(6).toList();
    final context = file == null ? '' : ' in `$file`';
    if (names.isEmpty) {
      return '$pingQuestion Tell me the device sending the ping and the destination name or IP address.';
    }
    return '$pingQuestion Pick a source and destination$context. '
        'Devices include ${names.map((name) => '`$name`').join(', ')}.';
  }

  static final _junos = RegExp(r'\b(?:junos|juniper)\b');
  static final _otherOspfPlatform = RegExp(
    r'\b(?:cisco|ios(?:-xe|-xr)?|nx-os|eos|arista|frr|routeros|mikrotik|'
    r'fortios|fortigate|huawei|vrp|vyos|bird)\b',
  );
  static final _ospf = RegExp(r'\b(?:ospf(?:[ -]?v?[23])?|exstart|exchange)\b');
  static final _ospfV3 = RegExp(r'\bospf[ -]?v?3\b');
  static final _ospfV2 = RegExp(r'\bospf[ -]?v?2\b');
  static final _dbdState = RegExp(r'\b(?:exstart|exchange)\b');

  static String? _junosOspfCheck(String input, {required bool followup}) {
    if (!_junos.hasMatch(input) || !_ospf.hasMatch(input)) return null;
    if (_otherOspfPlatform.hasMatch(input) ||
        RegExp(r'\bmixed[- ]vendor\b').hasMatch(input)) {
      return 'Which facing port and network OS are on each end of the OSPF '
          'link? Paste the neighbor state for each peer separately so the '
          'next check uses the right commands for each device.';
    }
    if (_ospfV2.hasMatch(input) && _ospfV3.hasMatch(input)) {
      return 'Is the affected adjacency OSPFv2 or OSPFv3? On Junos, '
          'use `show ospf neighbor` for v2 and `show ospf3 neighbor` for v3. '
          'Tell me which output shows the affected peer and on which port.';
    }
    final protocol = _ospfV3.hasMatch(input) ? 'ospf3' : 'ospf';
    final neighbor = '`show $protocol neighbor`';
    final interfaces = '`show $protocol interface detail`';
    if (_dbdState.hasMatch(input)) {
      return 'On the Junos router, use $neighbor to identify the affected '
          'peer and $interfaces to identify its local logical interface. '
          'Compare the IP MTU and router IDs at both ends; an MTU mismatch '
          'is one possible cause, not confirmed by the state alone. '
          'Paste the neighbor state and IP MTU from each facing interface.';
    }
    if (followup) {
      return 'What state does $neighbor show on the Junos router? Paste the '
          'affected peer line, or say if it is absent.';
    }
    return 'On the Junos router, start with $neighbor and $interfaces. '
        'Is the peer missing, or what state does it show? '
        'Include the logical interface and routing instance, if applicable.';
  }

  /// Explicit Junos evidence takes precedence over the IOS-only OSPF ladder.
  static String? namedOspfCheck(String raw) {
    if (!applies(raw)) return null;
    final input = _clean(raw);
    if (!_junos.hasMatch(input) || _requestChange.hasMatch(input)) return null;
    if (!_fault.hasMatch(input) && !_dbdState.hasMatch(input)) {
      return null;
    }
    return _junosOspfCheck(input, followup: false);
  }

  /// A gateway ping proves a local exchange, not either inter-LAN direction.
  /// Treat a reported ping as evidence, not authorization to edit.
  static String? gatewayOnlyEvidence(String raw) {
    if (raw.length > 500 || raw.contains('\n') || !applies(raw)) return null;
    final input = _clean(raw);
    final contrast = RegExp(r'\b(?:but|yet)\b').firstMatch(input);
    if (_requestChange.hasMatch(input) || contrast == null) return null;
    final local = input.substring(0, contrast.start).trim();
    final remote = input.substring(contrast.end).trim();
    if (_fault.hasMatch(local) ||
        local.contains('?') ||
        !RegExp(
          r'^(?:both|each)\s+(?:pcs?|hosts?|clients?|endpoints?|devices?|computers?)\s+(?:can\s+)?(?:successfully\s+)?(?:reach|ping)\s+(?:their\s+|its\s+|the\s+)?(?:own\s+|local\s+)?(?:default\s+)?gateways?\b',
        ).hasMatch(local) ||
        RegExp(
          r'\b(?:if|maybe|might|could|possibly|assuming|think|unsure|unverified|supposed)\b',
        ).hasMatch(local) ||
        !RegExp(
          r"\b(?:can't|cant|cannot|can not|won't|wont|fails?|no|not)\b.{0,40}\b(?:ping|reach|respond|connect)\b|\bping\b.{0,45}\b(?:fails?|times? out)\b",
        ).hasMatch(remote)) {
      return null;
    }
    final pair = RegExp(
      r"\b(pc[-_.]?[a-z0-9]+)\s+(?:can't|cant|cannot|can not|won't|wont|does not)\s+(?:ping|reach)\s+(pc[-_.]?[a-z0-9]+)\b",
    ).firstMatch(remote);
    final peerFailure =
        RegExp(r'\b(?:each other|one another)\b').hasMatch(remote) ||
        RegExp(
          r'^(?:the )?end[- ]to[- ]end ping (?:fails?|times? out)[.!?]*$',
        ).hasMatch(remote) ||
        (pair != null && pair[1] != pair[2]);
    if (!peerFailure) return null;
    return 'Reaching each gateway confirms a local path, not the path between '
        'the two hosts. Check the route to the destination host on the source '
        'gateway, and the route back to the source host on the destination '
        'gateway. Paste both address-specific lookups with the router names '
        'and IPs, plus the VRF if you use one. On Cisco IOS, the read-only '
        'command is \u0060show ip route <host-IP>\u0060. '
        'Label the paste `Flow: R-A 192.0.2.10 -> R-B 198.51.100.10`, replacing the names and IPs with yours. '
        'There is not enough evidence yet to tell which direction failed '
        'or to propose a configuration change.';
  }

  static String? arabicGatewayOnlyEvidence(String raw) {
    if (raw.length > 500 || raw.contains('\n')) return null;
    final split = RegExp(
      "(?:^|[\\s\u060c,])(?:\u0644\u0643\u0646|\u0628\u0633|\u0648\u0644\u0643\u0646)[\\s\u060c,:]+",
    ).firstMatch(raw);
    if (split == null) return null;
    final local = raw.substring(0, split.start);
    final remote = raw.substring(split.end);
    if (local.contains('?') ||
        local.contains('\u061f') ||
        RegExp(
          '(?:^|\\s)(?:\u0647\u0644|\u0644\u0648|\u0625\u0630\u0627|\u0627\u0630\u0627|\u0631\u0628\u0645\u0627|\u0623\u0638\u0646|\u0627\u0638\u0646|\u0645\u0645\u0643\u0646)(?:\\s|\$)',
        ).hasMatch(local)) {
      return null;
    }
    final failure = RegExp(
      "(?:\u0645\u0627 \u0628\u064a\u0642\u062f\u0631|\u0645\u0627 \u0628\u0642\u062f\u0631|\u0645\u0627 \u0641\u064a|\u0645\u0627 \u0639\u0645|\u0645\u0627 \u0628\u064a\u0631\u062f|\u0644\u0627 \u064a\u0645\u0643\u0646|\u0644\u0627 \u064a\u0633\u062a\u0637\u064a\u0639|\u0645\u0627 \u0628\u064a\u0646\u062c\u062d|\u0644\u0627 \u064a\u0646\u062c\u062d|\u0641\u0634\u0644|\u064a\u0641\u0634\u0644|\u0628\u064a\u0641\u0634\u0644|\u0645\u0634 \u0634\u063a\u0627\u0644|\u0645\u0648 \u0634\u063a\u0627\u0644|\u0644\u0627 \u064a\u0639\u0645\u0644|\u0644\u0627 \u064a\u0635\u0644)",
    );
    if (!RegExp(
          "(?:\u0643\u0644\u0627|\u0627\u0644\u062c\u0647\u0627\u0632\u064a\u0646|\u0627\u0644\u062c\u0647\u0627\u0632\u0627\u0646|\u0627\u0644\u0627\u062a\u0646\u064a\u0646|\u0627\u0644\u0627\u062b\u0646\u064a\u0646|\u0643\u0644 \u0648\u0627\u062d\u062f|\u0643\u0644 \u062c\u0647\u0627\u0632)",
        ).hasMatch(local) ||
        !RegExp(
          "(?:\u0627\u0644\u0628\u0648\u0627\u0628[\u0647\u0629]|\u062c\u064a\u062a\\s?\u0648\u0627\u064a|gateway)",
          caseSensitive: false,
        ).hasMatch(local) ||
        !RegExp(
          "(?:\u0628\u064a\u0642\u062f\u0631|\u064a\u0642\u062f\u0631|\u064a\u0635\u0644|\u0628\u0648\u0635\u0644|\u0628\u064a\u0648\u0635\u0644|\u0628\u0646\u062c\u062d|\u064a\u0646\u062c\u062d|\u0646\u0627\u062c\u062d|\u0634\u063a\u0627\u0644|\u0628\u064a\u0631\u062f|\u064a\u0631\u062f|\u0628\u064a\u0639\u0645\u0644|\u064a\u0639\u0645\u0644)",
        ).hasMatch(local) ||
        failure.hasMatch(local) ||
        !failure.hasMatch(remote) ||
        !RegExp(
          "(?:\u0644\u0628\u0639\u0636|\u0645\u0639 \u0628\u0639\u0636|\u0628\u064a\u0646\u0647\u0645\u0627|\u0628\u064a\u0646\u0647\u0645|\u0628\u0639\u0636\u0647\u0646|\u0628\u064a\u0646 \u0627\u0644\u062c\u0647\u0627\u0632\u064a\u0646|\u0627\u0644\u062c\u0647\u0627\u0632 \u0627\u0644\u062b\u0627\u0646\u064a|\u0644\u0644\u062c\u0647\u0627\u0632 \u0627\u0644\u062b\u0627\u0646\u064a)",
        ).hasMatch(remote) ||
        !RegExp(
          "(?:\u0627\u062a\u0635\u0627\u0644|\u0627\u062a\u0635\u0644|\u062a\u0648\u0627\u0635\u0644|\u064a\u062a\u0648\u0627\u0635\u0644|ping|\u0628\u064a\u0646\u063a|\u0628\u0646\u062c|\u0631\u062f|\u0627\u0644\u0648\u0635\u0648\u0644|\u064a\u0635\u0644|\u0628\u0648\u0635\u0644)",
          caseSensitive: false,
        ).hasMatch(remote)) {
      return null;
    }
    return "\u0646\u062c\u0627\u062d \u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u0628\u0648\u0627\u0628\u0629 \u0643\u0644 \u062c\u0647\u0627\u0632 \u064a\u0624\u0643\u062f \u0627\u0644\u0645\u0633\u0627\u0631 \u0627\u0644\u0645\u062d\u0644\u064a \u0641\u0642\u0637\u060c \u0648\u0644\u064a\u0633 \u0627\u0644\u0627\u062a\u0635\u0627\u0644 \u0628\u064a\u0646 \u0627\u0644\u062c\u0647\u0627\u0632\u064a\u0646. \u0627\u0641\u062d\u0635 \u0627\u0644\u0645\u0633\u0627\u0631 \u0625\u0644\u0649 \u0639\u0646\u0648\u0627\u0646 \u0627\u0644\u062c\u0647\u0627\u0632 \u0627\u0644\u0648\u062c\u0647\u0629 \u0639\u0644\u0649 \u0628\u0648\u0627\u0628\u0629 \u0627\u0644\u0645\u0635\u062f\u0631\u060c \u062b\u0645 \u0627\u0644\u0645\u0633\u0627\u0631 \u0627\u0644\u0639\u0643\u0633\u064a \u0625\u0644\u0649 \u0639\u0646\u0648\u0627\u0646 \u062c\u0647\u0627\u0632 \u0627\u0644\u0645\u0635\u062f\u0631 \u0639\u0644\u0649 \u0628\u0648\u0627\u0628\u0629 \u0627\u0644\u0648\u062c\u0647\u0629. \u0623\u0631\u0633\u0644 \u0646\u0627\u062a\u062c \u0627\u0644\u0627\u0633\u062a\u0639\u0644\u0627\u0645\u064a\u0646 \u0645\u0639 \u0627\u0633\u0645\u064a \u0627\u0644\u0645\u0648\u062c\u0651\u0647\u064a\u0646 \u0648\u0639\u0646\u0627\u0648\u064a\u0646\u0647\u0645\u0627 \u0648\u0627\u0633\u0645 VRF \u0625\u0646 \u0648\u062c\u062f. \u0639\u0644\u0649 Cisco IOS \u0627\u0633\u062a\u062e\u062f\u0645 `show ip route <host-IP>` \u0644\u0644\u0642\u0631\u0627\u0621\u0629 \u0641\u0642\u0637. \u0644\u0627 \u062a\u0643\u0641\u064a \u0647\u0630\u0647 \u0627\u0644\u0645\u0639\u0644\u0648\u0645\u0629 \u0644\u062a\u062d\u062f\u064a\u062f \u0627\u062a\u062c\u0627\u0647 \u0627\u0644\u0639\u0637\u0644 \u0623\u0648 \u0627\u0642\u062a\u0631\u0627\u062d \u062a\u0639\u062f\u064a\u0644.";
  }

  /// A first check for a loosely worded fault. Strong CLI and topology
  /// results take precedence in the callers.
  static String? firstCheck(String raw) {
    if (!applies(raw)) return null;
    final input = _clean(raw);
    final normalized = _clean(SemanticIntentNormalizer.normalize(raw))
        .replaceAll(RegExp(r'\bgate\s+way\b'), 'gateway')
        .replaceAll(RegExp(r'\btrnik\b'), 'trunk');
    if (_requestChange.hasMatch(normalized)) return null;
    if (RegExp(r'\b(?:ipv6\s*[- ]?only|only\s+ipv6)\b').hasMatch(normalized) &&
        RegExp(r'\bno\s+(?:ip(?:v4)?|address)\b').hasMatch(normalized)) {
      return 'An IPv6-only network can work without an IPv4 address. '
          'For an IPv6 connectivity problem, does the client have only a '
          '`fe80::` link-local address, or does it also have an address '
          'that can be used beyond the local link?';
    }
    if (RegExp(
      r'\b(?:neighbors?|neighbours?)\s+(?:of|on|for)\s+(?:a |the |my )?switch\b',
    ).hasMatch(normalized)) {
      return 'On a Cisco switch, run `show cdp neighbors` for directly connected '
          'CDP peers or `show lldp neighbors` for LLDP peers. '
          'Check the local and remote port columns to identify the connection.';
    }
    if (_rough.hasMatch(input) &&
        !_fault.hasMatch(input) &&
        RegExp(r'\bvlan\b').hasMatch(normalized) &&
        RegExp(r'\b(?:thing|thingy|stuff)\b').hasMatch(normalized)) {
      return clarification(normalized);
    }
    final hasFault = _fault.hasMatch('$input $normalized');
    final hasSlang = _rough.hasMatch(input);
    if (!hasFault && !hasSlang) {
      return null;
    }
    final junosOspf = _junosOspfCheck('$input $normalized', followup: false);
    if (junosOspf != null) return junosOspf;
    if (RegExp(r'\bexstart\b').hasMatch(normalized)) {
      return 'If the OSPF neighbor is stuck in EXSTART, compare the IP MTU '
          'on the two facing interfaces. On Cisco IOS, start with '
          '`show ip ospf interface` and `show interfaces <port>` on both routers.';
    }
    if (!hasSlang &&
        (input.split(' ').length > 6 || !_plainReport.hasMatch(normalized))) {
      return null;
    }
    if (RegExp(r'\bospf\b').hasMatch(normalized)) {
      return 'On a Cisco router, run `show ip ospf neighbor` on both routers. '
          'Is the peer absent, or does it appear with a state such as INIT, '
          'EXSTART, or FULL? Paste that line and the two facing interfaces.';
    }
    if (!RegExp(r'\b(?:dhcpv6|ipv6|slaac)\b').hasMatch(normalized) &&
        RegExp(r'\bdhcp(?:ing)?\b|\bno ip\b').hasMatch(normalized)) {
      final id = _vlan.firstMatch(normalized)?[1];
      final vlan = id == null ? 'that VLAN' : 'VLAN $id';
      return 'First check the affected client’s IP address and mask. '
          'On a Windows or Packet Tracer PC, use `ipconfig`. A 169.254.x.x '
          'address suggests the client did not get a DHCP lease. '
          'Is one client affected or every client on $vlan?';
    }
    if (RegExp(r'\b(?:trunk|vlans?)\b').hasMatch(normalized)) {
      final id = _vlan.firstMatch(normalized)?[1];
      final vlan = id == null ? 'the affected VLAN' : 'VLAN $id';
      return 'On Cisco switches, run `show interfaces trunk` at both ends. '
          'Check whether $vlan is allowed and forwarding on the uplink. '
          'Which two ports are connected?';
    }
    if (RegExp(r'\bgateway\b').hasMatch(normalized)) {
      return 'First compare the client’s IP address and subnet mask with its '
          'default gateway. The gateway normally belongs in the same subnet. '
          'What IP address, mask, and gateway does the client show?';
    }
    return null;
  }

  static bool hasNetworkingContext(String text) =>
      applies(text) && (ScopeGate.isNetworking(text) || isVaguePing(text));

  static bool isTroubleReport(String text) {
    final input = _clean(text);
    return hasNetworkingContext(input) &&
        !_requestChange.hasMatch(input) &&
        _plainReport.hasMatch(input);
  }

  static String? followupCheck(String previous) {
    if (!_fault.hasMatch(_clean(previous)) || firstCheck(previous) == null) {
      return null;
    }
    final topic = _clean(
      SemanticIntentNormalizer.normalize(previous),
    ).replaceAll('gate way', 'gateway').replaceAll('trnik', 'trunk');
    final junosOspf = _junosOspfCheck(
      '${_clean(previous)} $topic',
      followup: true,
    );
    if (junosOspf != null) return junosOspf;
    if (RegExp(r'\b(?:ospf|exstart)\b').hasMatch(topic)) {
      return 'What does `show ip ospf neighbor` show on each router? '
          'Paste the state column or tell me if the peer is absent.';
    }
    if (RegExp(r'\bdhcp\b|\bno ip\b').hasMatch(topic)) {
      return 'What IPv4 address does the affected client show in `ipconfig`? '
          'Paste the IPv4 Address line.';
    }
    if (RegExp(r'\b(?:trunk|vlans?)\b').hasMatch(topic)) {
      final id = _vlan.firstMatch(topic)?[1];
      final vlan = id == null ? 'the affected VLAN' : 'VLAN $id';
      return 'Does $vlan appear under allowed and forwarding VLANs in '
          '`show interfaces trunk` on both switches?';
    }
    if (RegExp(r'\bgateway\b').hasMatch(topic)) {
      return 'What IP address, subnet mask, and default gateway does the affected client show?';
    }
    return null;
  }

  static String clarification(String text) {
    final input = _clean(text);
    if (RegExp(r'\b(?:vlans?|trunk)\b').hasMatch(input)) {
      return 'What are you trying to do with the VLAN: assign an access port, '
          'carry it over a trunk, or route between VLANs?';
    }
    if (RegExp(r'\bospf\b').hasMatch(input)) {
      return 'Are you setting up OSPF, diagnosing a missing neighbor, or '
          'checking why a route is missing?';
    }
    if (RegExp(r'\bdhcp\b').hasMatch(input)) {
      return 'Is the DHCP client getting no address, the wrong address, or '
          'the right address with the wrong gateway?';
    }
    return 'Which device or connection is involved, and what are you trying '
        'to do or seeing on it?';
  }
}
