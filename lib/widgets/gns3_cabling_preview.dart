import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/adapters/gns3_adapter.dart';

/// Every push entry point shows the same offline map that the adapter applies.
Future<bool> confirmGns3Cabling(
  BuildContext context,
  NetworkIntent plan,
  String server,
) async {
  final preview = Gns3Adapter.cablingPreview(plan);
  final valid = preview['valid'] == true;
  final wires = preview['links'] as List;
  final issues = preview['errors'] as List;
  String label(Map e) =>
      '${e['node']}:${e['iface']} → ${e['template']} [adapter ${e['adapter_number']}, port ${e['port_number']}]';
  return await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: Text(
            valid ? 'Review GNS3 cabling' : 'Cabling needs attention',
          ),
          content: SizedBox(
            width: 480,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LocalizedLabel.message(
                  'Project: {0}\nServer: {1}\n{2} nodes · {3} links',
                  'المشروع — {0}\nالخادم — {1}\n{2} عقد · {3} وصلات',
                  [
                    '${plan.projectName}',
                    '$server',
                    '${plan.nodes.length}',
                    '${plan.links.length}',
                  ],
                ),
                const Divider(),
                if (!valid) ...[
                  const LocalizedLabel(
                    'Nothing will be sent. Correct these endpoints:',
                    'لن يُرسل شيء. صحّح هذه الأطراف',
                  ),
                  for (final issue in issues) Text('• $issue'),
                ],
                for (final wire in wires)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text('${label(wire['a'])}\n↔ ${label(wire['b'])}'),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: Text(valid ? 'Cancel' : 'Close'),
            ),
            if (valid)
              FilledButton(
                onPressed: () => Navigator.of(c).pop(true),
                child: const LocalizedLabel('Push to GNS3', 'إرسال إلى GNS3'),
              ),
          ],
        ),
      ) ??
      false;
}
