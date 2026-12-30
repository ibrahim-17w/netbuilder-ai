import '../l10n/localized_label.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/file_dialogs.dart';
import '../services/plan_resource_ledger.dart';

class PlanResourceScreen extends StatefulWidget {
  final NetworkIntent plan;
  const PlanResourceScreen(this.plan, {super.key});
  @override
  State<PlanResourceScreen> createState() => _Resources();
}

class _Resources extends State<PlanResourceScreen> {
  int growth = 0;
  late var ledger = PlanResourceLedger(widget.plan);
  String notice = '';
  Future<void> export() async {
    try {
      final uri = await FileDialogs.instance.saveFile(
        fileName: 'network-handoff.csv',
        bytes: Uint8List.fromList(utf8.encode(ledger.csv)),
        mimeType: 'text/csv',
      );
      if (mounted && uri != null) setState(() => notice = 'CSV saved.');
    } catch (_) {
      if (mounted) setState(() => notice = 'Could not save the CSV.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const LocalizedLabel(
        'Plan resource worksheet',
        'ورقة موارد المخطط',
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const LocalizedLabel(
          'Read-only plan evidence. Portable labels are for handoff only. Empty CSV fields mean unknown or not applicable. No devices are renamed or addressed.',
          'أدلة المخطط للقراءة فقط. التسميات المحمولة للتسليم فقط. تعني الحقول الفارغة في CSV أن القيمة مجهولة أو لا تنطبق. لن تتغير أسماء الأجهزة أو عناوينها.',
        ),
        TextField(
          decoration: const InputDecoration(
            label: LocalizedLabel(
              'What-if growth per subnet',
              'النمو المتوقع لكل شبكة فرعية',
            ),
          ),
          keyboardType: TextInputType.number,
          onChanged: (v) {
            final n = int.tryParse(v);
            if (n == null || n < 0) {
              setState(() => notice = 'Enter a nonnegative whole number.');
              return;
            }
            setState(() {
              growth = n;
              notice = '';
              ledger = PlanResourceLedger(widget.plan, growth: n);
            });
          },
        ),
        const LocalizedLabel(
          'Addresses and DHCP exclusions',
          'العناوين واستثناءات DHCP',
        ),
        for (final s in ledger.addresses) Text(s),
        const Divider(),
        const LocalizedLabel(
          'Physical capacity by compatible catalog variant (not confirmed installation)',
          'السعة الفعلية حسب الطراز المتوافق في الدليل دون تأكيد تركيبه',
        ),
        for (final s in ledger.hardware) Text(s),
        const Divider(),
        LocalizedLabel.message(
          '{0} device/port handoff rows',
          'عدد صفوف تسليم الأجهزة والمنافذ {0}',
          ['${ledger.rows.length}'],
        ),
        FilledButton(
          onPressed: export,
          child: const LocalizedLabel(
            'Export handoff CSV',
            'تصدير ملف تسليم CSV',
          ),
        ),
        Text(notice),
      ],
    ),
  );
}
