import 'config_explainer.dart';
import 'labs/lab_evidence.dart';
import 'labs/lab_show_output.dart';
import 'stored_privacy.dart';

/// Offline review of IOS text supplied by the operator.
class NetworkEvidenceReview {
  const NetworkEvidenceReview._();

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
    final suggestions = <String>[];
    if (expected.isNotEmpty && config.trim().isNotEmpty) {
      for (final port in LabConfig.parse(config).interfaces.values) {
        final allowed = port.trunkAllowed;
        if (!port.isTrunk || allowed == null) continue;
        final missing = (expected.difference(allowed).toList()..sort());
        if (missing.isEmpty) continue;
        final lines = port.lines.where(_simpleAllowedList.hasMatch).toList();
        final commands = port.lines.where(
          (line) =>
              line.toLowerCase().startsWith('switchport trunk allowed vlan '),
        );
        if (lines.length != 1 || commands.length != 1) continue;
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
