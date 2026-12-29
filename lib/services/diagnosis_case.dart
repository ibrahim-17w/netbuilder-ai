import 'dart:convert';

/// One command already read in a troubleshooting case, with what it proved
/// and what the reader suggested next.
class DiagnosisCheck {
  final String command;
  final List<String> findings;
  final List<String> nextCommands;
  final List<String> facts;
  final String at;

  const DiagnosisCheck({
    required this.command,
    required this.findings,
    required this.nextCommands,
    this.facts = const [],
    this.at = '',
  });

  Map<String, dynamic> toJson() => {
    'command': command,
    'findings': findings,
    'nextCommands': nextCommands,
    if (facts.isNotEmpty) 'facts': facts,
    'at': at,
  };

  factory DiagnosisCheck.fromJson(Map<String, dynamic> json) => DiagnosisCheck(
    command: (json['command'] ?? '').toString(),
    findings: _strings(json['findings']),
    nextCommands: _strings(json['nextCommands']),
    facts: _strings(json['facts']),
    at: (json['at'] ?? '').toString(),
  );

  static List<String> _strings(Object? value) =>
      value is List ? [for (final item in value) '$item'] : const <String>[];
}

/// A possible connection between observations in one [DiagnosisCase].
/// Separate fact tags do not establish a shared device, VLAN, or flow.
class DiagnosisCorrelation {
  final String title;
  final String explanation;
  final List<String> nextCommands;

  const DiagnosisCorrelation({
    required this.title,
    required this.explanation,
    this.nextCommands = const [],
  });
}

/// A persisted troubleshooting case: the evidence already read, so "I already
/// did that" advances to the next check instead of restarting at step one.
///
/// Only commands and findings are stored - no credentials, no configuration
/// bodies. The cap keeps a long case readable; the newest checks survive.
class DiagnosisCase {
  static const int maxChecks = 20;

  final List<DiagnosisCheck> checks;

  const DiagnosisCase({this.checks = const []});

  bool get isEmpty => checks.isEmpty;

  /// Commands already run in this case, newest last.
  List<String> get checkedCommands => [
    for (final check in checks)
      if (check.command.isNotEmpty) check.command,
  ];

  /// The first read-only command the last check proposed, or null when the
  /// case has no next step yet.
  String? get nextCommand {
    for (final check in checks.reversed) {
      for (final command in check.nextCommands) {
        if (command.trim().isNotEmpty) return command.trim();
      }
    }
    return null;
  }

  /// All accumulated fact tags across checks in this case.
  Set<String> get allFacts => {for (final check in checks) ...check.facts};

  /// Suggests read-only checks for hypotheses raised by separate captures.
  /// Untyped fact tags must not be treated as proof of the same incident.
  List<DiagnosisCorrelation> correlate() {
    final facts = allFacts;
    if (facts.isEmpty) return const [];
    final out = <DiagnosisCorrelation>[];

    if (facts.contains('apipa_169') && facts.contains('trunk_missing_vlan')) {
      out.add(
        const DiagnosisCorrelation(
          title: 'APIPA and a possible missing VLAN on trunk',
          explanation:
              'Confirm the link-local address is on the affected client adapter '
              'and the missing VLAN serves that same client on this trunk '
              'toward its DHCP server or relay. Separate captures do not establish that link.',
          nextCommands: ['show interfaces trunk', 'show vlan id <vlan-id>'],
        ),
      );
    }
    if (facts.contains('apipa_169') &&
        (facts.contains('iface_admin_down') ||
            facts.contains('err_disabled') ||
            facts.contains('port_security_violation'))) {
      out.add(
        const DiagnosisCorrelation(
          title: 'APIPA and a reported down or err-disabled port',
          explanation:
              'Confirm the reported port serves the affected client or carries its VLAN. '
              'The link-local address and port observation do not establish the same failure.',
          nextCommands: [
            'show interfaces <iface>',
            'show interfaces status err-disabled',
          ],
        ),
      );
    }
    if (facts.contains('ping_timeout') && facts.contains('no_default_route')) {
      out.add(
        const DiagnosisCorrelation(
          title: 'Ping timeout and possible missing default/return route',
          explanation:
              'Check the route to the actual ping destination on the forward path '
              'and to the source on the return path, in the correct table or VRF. '
              'A missing default does not rule out a more-specific route.',
          nextCommands: [
            'show ip route <destination>',
            'show ip route <source>',
          ],
        ),
      );
    }
    if (facts.contains('ping_timeout') && facts.contains('acl_deny_hits')) {
      out.add(
        const DiagnosisCorrelation(
          title: 'Ping timeout and reported ACL deny counters',
          explanation:
              'Confirm which ACL is applied to the affected interface and direction, '
              'then compare before-and-after counters for the same source and destination. '
              'A cumulative deny count does not identify the ping.',
          nextCommands: ['show ip interface <iface>', 'show access-lists'],
        ),
      );
    }
    if (facts.contains('ospf_stuck_exstart') &&
        facts.contains('mtu_mismatch')) {
      out.add(
        const DiagnosisCorrelation(
          title: 'OSPF EXSTART and MTU mismatch reported separately',
          explanation:
              'Verify the recurrence and compare the IP MTU on both ends of '
              'the same affected link before associating these observations.',
          nextCommands: [
            'show ip ospf interface <iface>',
            'show interfaces <iface>',
          ],
        ),
      );
    }
    if (facts.contains('nat_no_translations') &&
        (facts.contains('no_default_route') ||
            facts.contains('acl_deny_hits'))) {
      out.add(
        const DiagnosisCorrelation(
          title: 'NAT count and a possible routing or ACL issue',
          explanation:
              'Check whether the route or ACL observation applies to the same '
              'source, destination, and test flow before blaming NAT.',
          nextCommands: ['show ip nat statistics', 'show ip route'],
        ),
      );
    }
    if (facts.contains('bgp_stuck_active') &&
        (facts.contains('no_default_route') ||
            facts.contains('no_route_to_peer') ||
            facts.contains('ping_timeout'))) {
      out.add(
        const DiagnosisCorrelation(
          title: 'BGP Active state and a possible reachability issue',
          explanation:
              'Confirm the failed check used the same BGP peer, source, and '
              'routing table before linking it to the Active state.',
          nextCommands: [
            'show ip route <peer-ip>',
            'show ip bgp neighbors <peer-ip>',
          ],
        ),
      );
    }
    if (facts.contains('etherchannel_suspended') &&
        facts.contains('trunk_mismatch')) {
      out.add(
        const DiagnosisCorrelation(
          title: 'EtherChannel suspension and trunk mismatch both reported',
          explanation:
              'Check whether the trunk mismatch is on the affected bundle and '
              'its peer before treating the mismatch as the cause.',
          nextCommands: ['show etherchannel detail', 'show interfaces trunk'],
        ),
      );
    }

    return out;
  }

  DiagnosisCase add(DiagnosisCheck check) {
    final next = [...checks, check];
    if (next.length > maxChecks) next.removeRange(0, next.length - maxChecks);
    return DiagnosisCase(checks: next);
  }

  Map<String, dynamic> toJson() => {
    'checks': [for (final check in checks) check.toJson()],
  };

  String encode() => jsonEncode(toJson());

  factory DiagnosisCase.fromJson(Map<String, dynamic> json) {
    final rows = json['checks'];
    if (rows is! List) return const DiagnosisCase();
    return DiagnosisCase(
      checks: [
        for (final row in rows)
          if (row is Map)
            DiagnosisCheck.fromJson(Map<String, dynamic>.from(row)),
      ],
    );
  }

  static DiagnosisCase decode(String raw) {
    if (raw.trim().isEmpty) return const DiagnosisCase();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const DiagnosisCase();
      return DiagnosisCase.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return const DiagnosisCase();
    }
  }
}
