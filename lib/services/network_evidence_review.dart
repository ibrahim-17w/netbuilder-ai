import 'config_explainer.dart';
import 'dhcp_troubleshooter.dart';
import 'labs/lab_evidence.dart';
import 'labs/lab_show_output.dart';
import 'labs/lab_submission_service.dart';
import 'stored_privacy.dart';

/// Offline review of IOS text supplied by the operator.
class NetworkEvidenceReview {
  const NetworkEvidenceReview._();

  static String reviewDhcpLab(LabFileInspection file, int? vlan) =>
      DhcpTroubleshooter(
        vlan,
      ).review(file.evidence, fileName: file.name, readAt: '');

  static String reviewOspfLab(LabEvidence evidence) {
    final findings = <String>[];
    for (final link in evidence.links) {
      final left = evidence.device(link.a);
      final right = evidence.device(link.b);
      if (left == null || right == null || !left.isRouter || !right.isRouter) {
        continue;
      }
      final a = left.portFor(link.aIf);
      final b = right.portFor(link.bIf);
      final ipA = LabIpv4.tryParse(a?.ipCidr ?? '');
      final ipB = LabIpv4.tryParse(b?.ipCidr ?? '');
      final path = '${link.a} ${link.aIf} ↔ ${link.b} ${link.bIf}';
      if (!left.configurationUsable ||
          !right.configurationUsable ||
          a == null ||
          b == null ||
          ipA == null ||
          ipB == null) {
        findings.add('$path has incomplete saved interface evidence.');
        continue;
      }
      if (a.isShutdown || b.isShutdown || !LabIpv4.sameSubnet(ipA, ipB)) {
        findings.add('$path has a shut interface or differing IPv4 subnets.');
        continue;
      }
      final areaA = _ospfArea(left, a, ipA);
      final areaB = _ospfArea(right, b, ipB);
      if (areaA == null || areaB == null) {
        findings.add('$path has no unambiguous saved OSPF area at both ends.');
      } else if (areaA != areaB) {
        findings.add(
          '$path has a saved area mismatch ($areaA and $areaB). '
          'Confirm the intended area before changing either endpoint.',
        );
      } else {
        final passive = [
          if (_ospfPassive(left, a)) '${left.name} ${a.name}',
          if (_ospfPassive(right, b)) '${right.name} ${b.name}',
        ];
        if (passive.isNotEmpty) {
          findings.add(
            '$path has matching saved area $areaA, but '
            '${passive.join(" and ")} is configured passive. '
            'Check the intended adjacency before changing passive policy.',
          );
        } else {
          findings.add('$path is configured for area $areaA at both ends.');
        }
      }
    }
    return [
      '**OSPF analysis of saved configuration**',
      if (!evidence.inventoryComplete) 'Some topology records were unreadable.',
      if (findings.isEmpty) 'No direct router-to-router link could be checked.',
      for (final finding in findings) '- $finding',
      '**Live adjacency is unverified.** Compare `show ip ospf interface` '
          'on both ends. Then check `show ip ospf neighbor` and '
          '`show ip route ospf` in Packet Tracer.',
    ].join('\n\n');
  }

  /// Apply passive-interface defaults and explicit exceptions only in the
  /// OSPF process that owns the facing interface.
  static bool _ospfPassive(LabDevice device, LabInterface port) {
    final matching = port.lines
        .map(
          (line) => RegExp(
            r'^ip ospf\s+(\d+)\s+area\s+\d+$',
            caseSensitive: false,
          ).firstMatch(line.trim()),
        )
        .whereType<RegExpMatch>()
        .toList();
    final rules = device.parsed.ospfPassiveRules;
    final process = matching.length == 1
        ? int.tryParse(matching.single[1]!)
        : matching.isEmpty && device.parsed.ospfProcesses == 1
        ? rules.keys.singleOrNull
        : null;
    bool defaultPassive = false;
    bool? override;
    for (final line in rules[process] ?? const <String>[]) {
      final rule = RegExp(
        r'^(no\s+)?passive-interface\s+(\S+)$',
      ).firstMatch(line);
      if (rule == null) continue;
      final enable = rule[1] == null;
      if (rule[2] == 'default') {
        defaultPassive = enable;
      } else if (canonicalInterface(rule[2]!) ==
          canonicalInterface(port.name)) {
        override = enable;
      }
    }
    return override ?? defaultPassive;
  }

  static int? _ospfArea(LabDevice device, LabInterface port, LabIpv4 ip) {
    final interfaceRules = port.lines
        .where(
          (line) => RegExp(
            r'^ip ospf\s+\d+\s+area\b',
            caseSensitive: false,
          ).hasMatch(line),
        )
        .toList();
    if (interfaceRules.isNotEmpty) {
      if (interfaceRules.length != 1) return null;
      final match = RegExp(
        r'^ip ospf \d+ area (\d+)$',
        caseSensitive: false,
      ).firstMatch(interfaceRules.single);
      return int.tryParse(match?.group(1) ?? '');
    }
    if (device.parsed.ospfProcesses != 1) return null;
    final areas = device.parsed.ospfNetworks
        .where((rule) => rule.covers(ip.address))
        .map((rule) => rule.area)
        .toSet();
    return areas.length == 1 ? areas.single : null;
  }

  static String review({
    required String config,
    required String output,
    Iterable<int> requiredVlans = const [],
  }) {
    final expected = requiredVlans.toSet();
    final sections = <String>[];
    if (config.trim().isNotEmpty) {
      sections.add(ConfigExplainer.explain(config).toMarkdown(readOnly: true));
    }
    if (output.trim().isNotEmpty) {
      final findings = LabShowOutput.review(output, requiredVlans: expected);
      sections.add(
        [
          '**Supplied command output**',
          if (findings.isEmpty)
            'No supported trunk, OSPF neighbor, DHCP, or ping rows were found.',
          for (final finding in findings) '- $finding',
        ].join('\n'),
      );
    }
    final savedFindings = <String>[];
    final suggestions = <String>[];
    if (expected.isNotEmpty && config.trim().isNotEmpty) {
      for (final port in LabConfig.parse(config).interfaces.values) {
        if (!port.isTrunk) continue;
        final disabled = port.isShutdown;
        if (disabled) {
          savedFindings.add(
            '**${port.name}** is shut down in the supplied configuration. '
            'An allow-list change alone cannot restore this link. Confirm '
            'whether the shutdown was intentional before changing it.',
          );
          continue;
        }
        if (!port.trunkAllowListKnown) {
          savedFindings.add(
            '**${port.name}** has an unreadable saved allow-list. Verify the '
            'effective rules with the full trunk output; no edit was proposed.',
          );
          continue;
        }
        final allowed = port.trunkAllowed;
        if (allowed == null) continue;
        final missing = (expected.difference(allowed).toList()..sort());
        if (missing.isEmpty) continue;
        final lines = port.lines.where(_simpleAllowedList.hasMatch).toList();
        final commands = port.lines.where(
          (line) =>
              line.toLowerCase().startsWith('switchport trunk allowed vlan') ||
              line.toLowerCase().startsWith('no switchport trunk allowed vlan'),
        );
        if (lines.length != 1 || commands.length != 1) {
          savedFindings.add(
            '**${port.name}** is missing VLANs ${missing.join(", ")} in its '
            'effective saved allow-list. The list is not a single explicit '
            'numeric rule, so no automatic change or rollback was drafted.',
          );
          continue;
        }
        suggestions.add(
          [
            '**${port.name}** currently has `${lines.single}`. '
                'The supplied requirements also call for VLANs ${missing.join(', ')}.',
            'Confirm the VLANs exist on both switches and verify the peer port.',
            'Proposed change on `${port.name}` · `switchport trunk allowed vlan add ${missing.join(',')}`',
            'Rollback on `${port.name}` · `${lines.single}`',
            'Verify with `show interfaces trunk` on both switches and endpoint traffic for the affected VLANs.',
          ].join('\n\n'),
        );
      }
    }
    if (savedFindings.isNotEmpty) {
      sections.add('**Saved trunk findings**\n\n${savedFindings.join("\n\n")}');
    }
    if (suggestions.isNotEmpty) {
      sections.add(
        '**Proposed changes for review**\n\n${suggestions.join('\n\n')}',
      );
    }
    if (sections.isEmpty) {
      return 'Paste an IOS configuration or command output to review.';
    }
    return StoredPrivacy.redact(sections.join('\n\n')).toString();
  }

  static final _simpleAllowedList = RegExp(
    r'^switchport trunk allowed vlan \d+(?:-\d+)?(?:,\d+(?:-\d+)?)*$',
    caseSensitive: false,
  );
}
