import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

String nativeAcceptancePack(
  String revision,
  String a,
  String? ai,
  String? ag,
  String b,
  String? bi,
  String? bg,
) => [
  'Packet Tracer native checks | saved file: $revision',
  'NOT RUN. Use a disposable copy of this revision. Record actual output and time per check. No network or device changes are applied by this checklist.',
  for (final endpoint in [(a, ai, ag, b, bi), (b, bi, bg, a, ai)]) ...[
    '\nOn ${endpoint.$1} (expected address: ${endpoint.$2 ?? "not recorded"}):',
    '1. Desktop > Command Prompt: ipconfig /all. DHCP client only: ipconfig /renew, then ipconfig /all. Record assigned address, mask, gateway and DNS. Static client: mark renewal not applicable.',
    '2. ping ${endpoint.$3 ?? "<gateway shown by ipconfig>"}; record replies/attempts.',
    '3. For an existing DNS record, nslookup <configured hostname>; record returned IP and compare with the intended DNS record. If unsupported, use ping <hostname> and record the address resolved separately from echo replies. No configured DNS requirement: mark not applicable.',
    '4. From ${endpoint.$1} to ${endpoint.$4}: expected by policy [allow / isolate / unspecified]; ping ${endpoint.$5 ?? "<verified peer IP>"}; record sent, received and result. An unanswered ping alone does not prove isolation.',
  ],
  '\nIf DHCP changed an address, use the new address for the peer test. Repeat after address resolution if the first echo timed out. Test each declared allow and isolate pair separately. Do not substitute a self-ping or offline estimate for a native result.',
].join('\n');

class PktAcceptancePackButton extends StatelessWidget {
  final String pack;
  const PktAcceptancePackButton(this.pack, {super.key});
  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.checklist),
    label: const LocalizedLabel(
      'Packet Tracer acceptance checklist',
      'قائمة القبول في Packet Tracer',
    ),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const LocalizedLabel(
          'Native acceptance checklist',
          'قائمة القبول في التطبيق الأصلي',
        ),
        content: SingleChildScrollView(child: SelectableText(pack)),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: pack)),
            child: const LocalizedLabel('Copy checklist', 'نسخ قائمة الفحص'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const LocalizedLabel('Close', 'إغلاق'),
          ),
        ],
      ),
    ),
  );
}
