import '../l10n/localized_label.dart';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/file_dialogs.dart';
import '../services/network_tools.dart';
import '../services/pkt_analysis_chat.dart';

Map<String, dynamic> buildExpectedChecks({
  required String hash,
  required Map<String, dynamic> audit,
  required Iterable<String> endpointNames,
}) {
  final snapshot = PktAnalysisChat.snapshot(
    audit,
    path: '',
    name: 'built artifact',
    forPing: true,
  );
  final interfaces = (snapshot['interfaces'] as List).whereType<Map>();
  Map<String, dynamic> runtimeTarget(String destination) {
    final assigned = <Map>[];
    for (final row in interfaces) {
      if (row['device'] != destination) continue;
      final ip = (row['ip'] ?? '').toString();
      if (ip.isNotEmpty && ip != '0.0.0.0') assigned.add(row);
    }
    String? target;
    if (assigned.length == 1 && assigned.single['dhcp'] != true) {
      final ip = assigned.single['ip'].toString();
      final n = NetworkTools.ipToInt(ip);
      if (n != null &&
          NetworkTools.intToIp(n) == ip &&
          n >> 24 > 0 &&
          n >> 24 != 127 &&
          n >> 24 < 224 &&
          interfaces.where((r) => r['ip'] == ip).length == 1) {
        target = ip;
      }
    }
    return {
      'destinationIpv4': target,
      'nativeCommand': target == null ? null : 'ping $target',
      'destinationCheck': 'Run ipconfig on the destination in Packet Tracer.',
      'commandNote': target == null
          ? 'No unambiguous saved static target; use the appropriate live IPv4 from ipconfig.'
          : 'Run on the source only after confirming the destination still has this IPv4.',
    };
  }

  final names = endpointNames.toSet().toList();
  final pairs = names.length < 2
      ? <(String, String)>[]
      : [(names.first, names.last), (names.last, names.first)];
  return {
    'schemaVersion': 1,
    'artifactSha256': hash,
    'provenance': 'saved-file model, not a native observation',
    'simulatorBuild': null,
    'nativeStatus': 'pending',
    'scope': 'representative endpoint pair, not all pairs or declared policy',
    'orderedChecks': [
      {'id': 'open', 'kind': 'nativeOpen', 'observed': null},
      {'id': 'round-trip', 'kind': 'nativeSaveAsAndReopen', 'observed': null},
      for (final (index, (source, destination)) in pairs.indexed)
        {
          'id': 'ping-${index + 1}',
          'kind': 'ipv4Ping',
          'source': source,
          'destination': destination,
          ...runtimeTarget(destination),
          'modeledVerdict': PktAnalysisChat.checkPing(
            snapshot,
            source: source,
            destination: destination,
          ).pingStatus.name,
          'observed': null,
        },
    ],
  };
}

class SaveExpectedChecksButton extends StatelessWidget {
  final Map<String, dynamic> checks;
  const SaveExpectedChecksButton({super.key, required this.checks});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.fact_check_outlined),
    label: const LocalizedLabel(
      'Save expected checks JSON',
      'حفظ الفحوص المتوقعة بصيغة JSON',
    ),
    onPressed: () async {
      try {
        final saved = await FileDialogs.instance.saveFile(
          fileName: 'netbuilder-expected-checks.json',
          dialogTitle: 'Save expected checks',
          mimeType: 'application/json',
          bytes: utf8.encode(
            const JsonEncoder.withIndent('  ').convert(checks),
          ),
        );
        if (context.mounted && saved != null) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: LocalizedLabel(
                'Expected checks saved',
                'حُفظت الفحوص المتوقعة',
              ),
            ),
          );
        }
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: LocalizedLabel(
                'Could not save expected checks',
                'تعذر حفظ الفحوص المتوقعة',
              ),
            ),
          );
        }
      }
    },
  );
}
