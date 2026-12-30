import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/network_intent.dart';
import '../services/config_drift_service.dart';
import '../services/config_explainer.dart';
import '../services/packet_simulation_service.dart';

bool _ar(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'ar';

class DiagnosePage extends StatefulWidget {
  final NetworkIntent plan;
  const DiagnosePage(this.plan, {super.key});
  @override
  State<DiagnosePage> createState() => _DiagnoseState();
}

class _DiagnoseState extends State<DiagnosePage> {
  late String name = widget.plan.nodes.first.name;
  final input = TextEditingController();
  ConfigDriftReport? report;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = _ar(context);
    final result = report;
    final valid = RegExp(
      r'^\s*(hostname|interface|router|ip route|vlan)\s+\S+',
      multiLine: true,
      caseSensitive: false,
    ).hasMatch(input.text);
    return Scaffold(
      appBar: AppBar(title: Text(ar ? 'تشخيص وإصلاح' : 'Diagnose & Fix')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              initialValue: name,
              isExpanded: true,
              items: [
                for (final n in widget.plan.nodes.map((e) => e.name).toSet())
                  DropdownMenuItem(value: n, child: Text(n)),
              ],
              onChanged: (v) {
                if (v != null && v != name) {
                  setState(() {
                    name = v;
                    input.clear();
                    report = null;
                  });
                }
              },
            ),
            Text(
              ar
                  ? 'الصق إعدادات الجهاز كاملة بعد حذف كلمات المرور. المقارنة محلية وتشمل ما تحدده الخطة فقط.'
                  : 'Paste the full running configuration with secrets removed. Only settings modeled in the plan are compared locally. Partial input can produce false alarms.',
            ),
            TextField(
              controller: input,
              minLines: 5,
              maxLines: 12,
              textDirection: TextDirection.ltr,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                hintText: 'show running-config',
              ),
              onChanged: (_) => setState(() => report = null),
            ),
            FilledButton(
              onPressed: !valid
                  ? null
                  : () => setState(() {
                      FocusScope.of(context).unfocus();
                      report = ConfigDriftService.compare(
                        widget.plan,
                        deviceName: name,
                        pastedConfig: input.text,
                      );
                    }),
              child: Text(ar ? 'قارن بالخطة' : 'Compare with plan'),
            ),
            if (result != null) ...[
              if (result.findings.isEmpty)
                Text(
                  ar
                      ? 'لم تظهر فروق في الإعدادات المفحوصة.'
                      : 'No differences found in the settings checked.',
                ),
              if (result.findings.isNotEmpty)
                Text(
                  ar
                      ? 'راجع الأوامر قبل استخدامها. قد تستبدل إعدادات موجودة.'
                      : 'Review before applying in configuration mode. Commands may replace existing settings.',
                ),
              for (final f in result.findings)
                Card(
                  child: ExpansionTile(
                    title: Text(f.message),
                    subtitle: Text(
                      ar ? 'شرح وخطوات التحقق' : 'Explain and verify',
                    ),
                    childrenPadding: const EdgeInsets.all(12),
                    children: [
                      if (f.fix.isNotEmpty) ...[
                        for (final section in ConfigExplainer.explain(
                          f.fix,
                          device: name,
                        ).localized(ar).sections)
                          Text(section.explanation),
                        SelectableText(
                          f.fix,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.copy),
                          label: Text(ar ? 'نسخ الأوامر' : 'Copy commands'),
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: f.fix));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ar ? 'تم النسخ' : 'Commands copied',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                      Text(
                        ar
                            ? 'تحقق من الجهاز ثم الصق الإعدادات الجديدة للمقارنة.'
                            : 'Verify on the device, then paste fresh output to check again.',
                      ),
                      SelectableText(
                        f.fix.contains('trunk')
                            ? 'show interfaces trunk'
                            : f.fix.contains('vlan')
                            ? 'show vlan brief'
                            : f.fix.contains('ip address')
                            ? 'show ip interface brief'
                            : f.fix.startsWith('ip route')
                            ? 'show ip route'
                            : 'show running-config',
                        textDirection: TextDirection.ltr,
                      ),
                    ],
                  ),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context, name),
                child: Text(ar ? 'عرض على المخطط' : 'Show on topology'),
              ),
              OutlinedButton(
                onPressed: () => setState(() {
                  input.clear();
                  report = null;
                }),
                child: Text(ar ? 'إعادة الفحص' : 'Check again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String packetLesson(PduKind kind, bool ar) {
  final (en, arabic) = switch (kind) {
    PduKind.arpRequest => (
      'ARP broadcasts on this VLAN to find the MAC of the local destination or next gateway.',
      'يبث الجهاز طلب ARP داخل الشبكة الافتراضية لمعرفة عنوان MAC للوجهة المحلية أو البوابة.',
    ),
    PduKind.arpReply => (
      'The reply supplies the MAC for the next frame. A switch learns source MAC addresses per VLAN on ingress.',
      'يوفر الرد عنوان MAC للإطار التالي. يتعلم المبدّل عنوان المصدر على منفذ الدخول لكل VLAN.',
    ),
    PduKind.routedHop => (
      'The router selects the longest matching prefix, decrements TTL and prepares a new link-layer header.',
      'يختار الموجّه أطول بادئة مطابقة ويخفض TTL ويجهز ترويسة ربط جديدة.',
    ),
    PduKind.aclCheck => (
      'ACL rules run in order. The first match decides, with an implicit deny at the end.',
      'تُفحص قواعد ACL بالترتيب وتُطبّق أول مطابقة مع منع ضمني في النهاية.',
    ),
    PduKind.natTranslation => (
      'NAT rewrites addresses using a translation mapping. Return traffic needs a matching mapping.',
      'يغيّر NAT العنوان ويحتاج الرد إلى ترجمة مطابقة.',
    ),
    PduKind.blocked => (
      'Check the stated failure first. Later hops cannot establish delivery.',
      'عالج سبب التوقف الموضح أولاً ثم أعد المحاكاة.',
    ),
    PduKind.delivered => (
      'This is the simulated outcome. Confirm with a live ping in Packet Tracer.',
      'هذه نتيجة المحاكاة. تحقق باستخدام ping في Packet Tracer.',
    ),
    PduKind.icmpEchoRequest => (
      'For a remote subnet the frame goes to the gateway while the IP destination stays the remote host.',
      'للشبكة البعيدة يُرسل الإطار إلى البوابة ويبقى عنوان IP للوجهة البعيدة.',
    ),
    PduKind.icmpEchoReply => (
      'The reply needs its own return route. A forward path alone cannot prove a ping succeeds.',
      'يحتاج الرد إلى مسار عودة مستقل لنجاح ping.',
    ),
    PduKind.modeledContext => (
      'This is a fact or limitation of the lab model, not a packet observed on the network.',
      'هذه معلومة أو قيد في نموذج المختبر، وليست حزمة رُصدت على الشبكة.',
    ),
    PduKind.dnsQuery || PduKind.dnsReply => (
      'DNS resolves a name to an address before the host can target it.',
      'يحوّل DNS الاسم إلى عنوان يمكن للجهاز استخدامه.',
    ),
    PduKind.dhcpDiscover ||
    PduKind.dhcpOffer ||
    PduKind.dhcpRequest ||
    PduKind.dhcpAck => (
      'DHCP negotiates a lease through discovery, offer, request and acknowledgement.',
      'يمر DHCP بمراحل الاكتشاف والعرض والطلب والتأكيد لتخصيص العنوان.',
    ),
  };
  return ar ? arabic : en;
}

Future<void> explainPacket(
  BuildContext context,
  List<PduEvent> events,
  int index,
) {
  final ar = _ar(context);
  return showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, update) {
        final e = events[index];
        return AlertDialog(
          scrollable: true,
          title: Text('${index + 1}/${events.length} · ${e.atDevice}'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.detail),
              const SizedBox(height: 12),
              Text(packetLesson(e.kind, ar)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(ar ? 'إغلاق' : 'Close'),
            ),
            TextButton(
              onPressed: index == 0 ? null : () => update(() => index--),
              child: Text(ar ? 'السابق' : 'Back'),
            ),
            FilledButton(
              onPressed: index + 1 == events.length
                  ? null
                  : () => update(() => index++),
              child: Text(ar ? 'التالي' : 'Next'),
            ),
          ],
        );
      },
    ),
  );
}
