import '../l10n/localized_label.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/material.dart';

/// The adviser cannot edit a lab: both access-port evidence and the intended
/// VLAN must be confirmed by the operator before it can present a proposal.
class VerifiedAccessVlanProposal extends StatefulWidget {
  const VerifiedAccessVlanProposal({super.key, this.onTrial});
  final Future<({String path, String comparison})> Function(String, int, int)?
  onTrial;
  @override
  State<VerifiedAccessVlanProposal> createState() => _VlanProposal();
}

class _VlanProposal extends State<VerifiedAccessVlanProposal> {
  bool verified = false, preview = false, writing = false;
  String? receipt, candidatePath;
  String port = '', current = '', expected = '';
  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String e, String a) => ar ? a : e;
    int? vlan(String s) {
      final n = int.tryParse(s.trim());
      return n != null && n >= 1 && n <= 4094 ? n : null;
    }

    final a = vlan(current), b = vlan(expected);
    final valid =
        verified && port.trim().isNotEmpty && a != null && b != null && a != b;
    Widget field(
      String label,
      String arLabel,
      String key,
      ValueChanged<String> changed, {
      bool number = false,
    }) => TextField(
      key: ValueKey(key),
      maxLength: number ? 4 : 80,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(
        labelText: t(label, arLabel),
        counterText: '',
      ),
      onChanged: (v) => setState(() {
        changed(v);
        preview = false;
      }),
    );
    return ExpansionTile(
      title: Text(
        t(
          'Review a verified access VLAN mismatch',
          'مراجعة اختلاف VLAN المثبت',
        ),
      ),
      children: [
        Text(
          t(
            'Use only for the destination host’s confirmed access port, never a trunk or router link. Compare show interfaces switchport with your approved VLAN design.',
            'هذه المراجعة لمنفذ الوصول المؤكد لجهاز الوجهة فقط، وليست لوصلة بينية أو وصلة موجّه. قارن show interfaces switchport بمخطط VLAN المعتمد.',
          ),
        ),
        field(
          'Destination switch and port',
          'مبدّل الوجهة والمنفذ',
          'edge-id',
          (v) => port = v,
        ),
        field(
          'Observed access VLAN',
          'شبكة VLAN المرصودة',
          'edge-current',
          (v) => current = v,
          number: true,
        ),
        field(
          'Intended access VLAN',
          'شبكة VLAN المقصودة',
          'edge-expected',
          (v) => expected = v,
          number: true,
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: verified,
          onChanged: (v) => setState(() {
            verified = v ?? false;
            preview = false;
          }),
          title: Text(
            t(
              'I confirmed the host cable, access mode and intended VLAN assignment.',
              'تحققت من كابل الجهاز ووضع منفذ الوصول وشبكة VLAN المقصودة.',
            ),
          ),
        ),
        OutlinedButton(
          onPressed: valid ? () => setState(() => preview = true) : null,
          child: Text(t('Preview correction', 'معاينة التصحيح')),
        ),
        if (preview && valid)
          SelectableText(
            '${t('Proposed change for ', 'التغيير المقترح للمنفذ ')}${port.trim()}: VLAN $a → VLAN $b. ${t('Review this change in a separate lab copy. Retest both gateways and the original ping. This mismatch may not be the only fault. Nothing was applied.', 'راجع التغيير في نسخة منفصلة من المختبر. أعد اختبار البوابتين والاتصال الأصلي. قد لا يكون هذا الخلل الوحيد. لم يُطبّق أي تغيير.')}',
          ),
        if (preview && valid && widget.onTrial != null)
          FilledButton(
            onPressed: writing
                ? null
                : () async {
                    setState(() {
                      writing = true;
                      receipt = null;
                      candidatePath = null;
                    });
                    try {
                      final trial = await widget.onTrial!(port.trim(), a, b);
                      if (mounted) {
                        setState(() {
                          candidatePath = trial.path;
                          receipt =
                              'Verified separate copy: ${trial.path}\n${trial.comparison}\nRetest in Packet Tracer. Original unchanged.';
                        });
                      }
                    } catch (e) {
                      if (mounted) {
                        setState(() => receipt = 'No verified trial: $e');
                      }
                    } finally {
                      if (mounted) setState(() => writing = false);
                    }
                  },
            child: const LocalizedLabel(
              'Create separate trial .pkt',
              'إنشاء ملف ‎.pkt تجريبي مستقل',
            ),
          ),
        if (receipt != null) SelectableText(receipt!),
        if (candidatePath != null)
          TextButton.icon(
            onPressed: () async {
              try {
                await SharePlus.instance.share(
                  ShareParams(files: [XFile(candidatePath!)]),
                );
              } catch (_) {
                if (mounted) {
                  setState(
                    () => receipt =
                        'Sharing unavailable. Verified copy: $candidatePath',
                  );
                }
              }
            },
            icon: const Icon(Icons.share_outlined),
            label: const LocalizedLabel(
              'Share trial file…',
              'مشاركة الملف التجريبي…',
            ),
          ),
      ],
    );
  }
}
