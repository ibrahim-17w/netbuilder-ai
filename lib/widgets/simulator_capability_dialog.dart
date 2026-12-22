import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/adapters/cisco_adapter.dart';

/// Local, advisory preview. Never contacts a simulator or starts a job.
class SimulatorCapabilityDialog extends StatelessWidget {
  const SimulatorCapabilityDialog({
    super.key,
    required this.intent,
    required this.isGns3,
  });

  final NetworkIntent intent;
  final bool isGns3;

  @override
  Widget build(BuildContext context) {
    final generated = intent.nodes
        .where((n) => CiscoAdapter.cliTypes.contains(n.type))
        .map((n) => n.name)
        .join(', ');
    final unsupported = isGns3
        ? intent.nodes
              .where((n) => !const {'router', 'switch', 'pc'}.contains(n.type))
              .map((n) => '${n.name} (${n.type})')
              .join(', ')
        : '';
    final target = isGns3 ? 'GNS3' : 'Packet Tracer';
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    String t(String en, String ar) => arabic ? ar : en;
    return AlertDialog(
      title: Text('$target compatibility'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _row(
              'Offline model',
              '${intent.nodes.length} devices, ${intent.links.length} links. '
                  'An app simulation does not prove simulator support.',
            ),
            _row(
              'Generated output',
              generated.isEmpty
                  ? 'No router or switch IOS configuration is generated for this plan.'
                  : 'Router and switch IOS text: $generated. '
                        'Generated text is not a verified running configuration.',
            ),
            _row(
              t(
                'Selected release: not verified here',
                'الإصدار المحدد: لم يُتحقَّق منه هنا',
              ),
              t(
                'Standards and vendor guides explain expected behavior. The selected target is not evidence that a particular release or device supports this plan.',
                'تشرح المعايير وأدلة الشركات السلوك المتوقع. اختيار المحاكي لا يثبت أن إصدارًا أو جهازًا محددًا يدعم هذه الخطة.',
              ),
            ),
            _row(
              'Requires manual verification',
              isGns3
                  ? 'The push creates topology only. Templates must already exist. '
                        'Apply configurations and check links and services in GNS3.'
                  : 'Exact device, module, and command support depends on your version. '
                        'Check the build report for skipped commands and verify connectivity in Packet Tracer.',
            ),
            _row(
              unsupported.isNotEmpty
                  ? 'Unsupported device mappings'
                  : 'Not verified',
              unsupported.isNotEmpty
                  ? '$unsupported. NetBuilder has no dedicated GNS3 mapping for these device types.'
                  : 'Neither active service operation nor exact simulator command parity has been verified.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Back'),
        ),
        if (unsupported.isEmpty)
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
      ],
    );
  }

  Widget _row(String label, String detail) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(detail),
      ],
    ),
  );
}
