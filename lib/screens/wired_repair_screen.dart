import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import '../services/labs/wired_repair_case.dart';
import '../widgets/topology_canvas.dart';

class WiredRepairScreen extends StatefulWidget {
  const WiredRepairScreen({super.key, required this.arabic});
  final bool arabic;
  @override
  State<WiredRepairScreen> createState() => _WiredRepairState();
}

class _WiredRepairState extends State<WiredRepairScreen> {
  final ip = TextEditingController(text: '10.24.9.42/24'),
      prediction = TextEditingController();
  bool cable = true, addressCase = true;
  int hints = 0;
  ({bool passed, String en, String ar})? verdict;
  String t(String en, String ar) => widget.arabic ? ar : en;
  void reset(bool addr) {
    setState(() {
      addressCase = addr;
      cable = addr;
      ip.text = addr ? '10.24.9.42/24' : '10.24.8.42/24';
      prediction.clear();
      hints = 0;
      verdict = null;
    });
  }

  @override
  void dispose() {
    ip.dispose();
    prediction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = WiredRepairCase.plan(ip.text.trim(), cable);
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(t('Repair workbench', 'مختبر الإصلاح'))),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              t(
                'Desk cannot reach Files or Print after an office move. Restore both round trips. This is a local model, not Packet Tracer.',
                'لا يصل جهاز المكتب إلى خادم الملفات أو الطابعة بعد نقل المكتب. أصلح المسارين في الاتجاهين. هذا نموذج محلي وليس Packet Tracer.',
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(t('Desk A', 'المكتب أ')),
                  selected: addressCase,
                  onSelected: (_) => reset(true),
                ),
                ChoiceChip(
                  label: Text(t('Desk B', 'المكتب ب')),
                  selected: !addressCase,
                  onSelected: (_) => reset(false),
                ),
              ],
            ),
            SizedBox(
              height: 190,
              child: TopologyCanvas(intent: model, allowNodeDrag: false),
            ),
            LocalizedLabel(
              'Files: 10.24.8.2/24   ·   Print: 10.24.8.200/24',
              'الملفات ‎10.24.8.2/24 · الطباعة ‎10.24.8.200/24',
            ),
            TextField(
              controller: prediction,
              decoration: InputDecoration(
                labelText: t(
                  'Your prediction (optional)',
                  'توقّع سبب العطل (اختياري)',
                ),
              ),
            ),
            TextButton(
              onPressed: hints >= 3 ? null : () => setState(() => hints++),
              child: Text('${t('Next hint', 'التلميح التالي')} ($hints/3)'),
            ),
            if (hints >= 1)
              Text(
                t(
                  '1. Test the path one layer at a time: physical link, then IPv4.',
                  '١. افحص المسار طبقة تلو الأخرى: الوصلة ثم عنوان IPv4.',
                ),
              ),
            if (hints >= 2)
              Text(
                addressCase
                    ? t(
                        '2. Compare the network prefix at each end.',
                        '٢. قارن بادئة الشبكة عند كل طرف.',
                      )
                    : t(
                        '2. Trace the first cable from Desk.',
                        '٢. تتبّع الوصلة الأولى من جهاز المكتب.',
                      ),
              ),
            if (hints >= 3)
              Text(
                addressCase
                    ? t(
                        '3. Give Desk a free host address in the same /24 as both peers.',
                        '٣. أعطِ الجهاز عنوان مضيف غير مستخدم ضمن شبكة الجهازين /24.',
                      )
                    : t(
                        '3. Reconnect Desk to the access switch and test again.',
                        '٣. أعد توصيل جهاز المكتب بالمبدّل ثم أعد الاختبار.',
                      ),
              ),
            TextField(
              controller: ip,
              onChanged: (_) => setState(() => verdict = null),
              decoration: InputDecoration(
                labelText: t('Desk IPv4 / prefix', 'عنوان المكتب / البادئة'),
              ),
            ),
            SwitchListTile(
              title: Text(t('Desk cable connected', 'كابل المكتب موصول')),
              value: cable,
              onChanged: (v) => setState(() {
                cable = v;
                verdict = null;
              }),
            ),
            FilledButton(
              onPressed: () =>
                  setState(() => verdict = WiredRepairCase.grade(model)),
              child: Text(t('Test repair', 'اختبر الإصلاح')),
            ),
            if (verdict != null && prediction.text.trim().isNotEmpty)
              Text(
                '${t("Your prediction", "توقّعك")}: ${prediction.text.trim()}',
              ),
            if (verdict != null)
              Semantics(
                liveRegion: true,
                child: ListTile(
                  leading: Icon(
                    verdict!.passed ? Icons.check_circle : Icons.error_outline,
                  ),
                  title: Text(t(verdict!.en, verdict!.ar)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
