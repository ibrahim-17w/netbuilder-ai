import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/modeled_equipment_list.dart';

class EquipmentPlanningScreen extends StatefulWidget {
  const EquipmentPlanningScreen({super.key, required this.plan});
  final NetworkIntent plan;

  @override
  State<EquipmentPlanningScreen> createState() =>
      _EquipmentPlanningScreenState();
}

class _EquipmentPlanningScreenState extends State<EquipmentPlanningScreen> {
  late final _inventory = EquipmentList(widget.plan);
  final _inputs = List.generate(4, (_) => TextEditingController());
  bool _estimated = false;

  String t(String en, String ar) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

  String _normalized(String input) => input
      .trim()
      .replaceAll('٫', '.')
      .replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (m) {
        final code = m[0]!.codeUnitAt(0);
        return (code - (code >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      });

  @override
  void dispose() {
    for (final input in _inputs) {
      input.dispose();
    }
    super.dispose();
  }

  Widget _estimator() {
    final labels = [
      t('Clients served by this uplink', 'عدد العملاء على وصلة الرفع هذه'),
      t('Concurrent clients (%)', 'العملاء النشطون في الوقت نفسه (٪)'),
      t('Demand per active client (Mbps)', 'الطلب لكل عميل نشط (ميغابت/ث)'),
      t(
        'Available uplink capacity (Mbps)',
        'السعة المتاحة لوصلة الرفع (ميغابت/ث)',
      ),
    ];
    final result = estimateUplink(
      clients: int.tryParse(_normalized(_inputs[0].text)),
      concurrentPercent: double.tryParse(_normalized(_inputs[1].text)),
      perActiveMbps: double.tryParse(_normalized(_inputs[2].text)),
      availableMbps: double.tryParse(_normalized(_inputs[3].text)),
    );
    String format(double n) =>
        n.toStringAsFixed(n == n.roundToDouble() ? 0 : 1);
    return ExpansionTile(
      key: const Key('uplink-estimator'),
      title: Text(t('Uplink demand estimate', 'تقدير الطلب على وصلة الرفع')),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            t(
              'Pick one uplink and one traffic direction. Enter your own assumptions; port counts and link names do not determine throughput. No live measurement. The estimate is not saved to the network.',
              'اختر وصلة رفع واحدة واتجاه مرور واحد. أدخل افتراضاتك؛ لا تحدد أعداد المنافذ وأسماء الوصلات سرعة النقل. لا يوجد قياس حي ولا يحفظ التقدير في الشبكة.',
            ),
          ),
        ),
        for (var i = 0; i < labels.length; i++)
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              key: Key('equipment-demand-$i'),
              controller: _inputs[i],
              maxLength: 16,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) {
                if (_estimated) setState(() => _estimated = false);
              },
              decoration: InputDecoration(
                labelText: labels[i],
                counterText: '',
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            key: const Key('equipment-estimate'),
            onPressed: () => setState(() => _estimated = true),
            child: Text(t('Estimate demand', 'قدّر الطلب')),
          ),
        ),
        if (_estimated)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              result == null
                  ? t(
                      'Enter valid counts, 0–100% concurrency, and a positive available capacity.',
                      'أدخل أعداداً صالحة وتزامناً من ٠ إلى ١٠٠٪ وسعة متاحة أكبر من الصفر.',
                    )
                  : t(
                      'Estimated demand: ${format(result.demandMbps)} Mbps. Capacity margin: ${format(result.marginMbps)} Mbps.',
                      'الطلب المقدّر: ${format(result.demandMbps)} ميغابت/ث. هامش السعة: ${format(result.marginMbps)} ميغابت/ث.',
                    ),
              key: const Key('equipment-demand-result'),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Equipment list', 'قائمة المعدات'))),
    body: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          t(
            'Counts from this local plan only. Catalog ports are not verified installed hardware.',
            'الأعداد من المخطط المحلي فقط. منافذ الفهرس ليست تحققاً من الأجهزة المركبة.',
          ),
        ),
        Text(
          t(
            '${widget.plan.nodes.length} devices • ${widget.plan.links.length} modeled cables',
            '${widget.plan.nodes.length} جهازاً • ${widget.plan.links.length} كابل مخطّط',
          ),
        ),
        _estimator(),
        const Divider(),
        Text(
          t(
            'Devices by modeled site and model',
            'الأجهزة حسب الموقع والطراز في المخطط',
          ),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final row in _inventory.groups)
          ListTile(
            dense: true,
            title: Text(
              '${row.role} · ${row.model ?? t('Model not set', 'الطراز غير محدد')} · ×${row.devices}',
            ),
            subtitle: Text(row.site ?? t('Site not set', 'الموقع غير محدد')),
          ),
        const Divider(),
        Text(
          t('Cables by specified type', 'الكابلات حسب النوع المحدد'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final row in _inventory.cableCounts.entries)
          ListTile(
            dense: true,
            title: Text(
              '${row.key ?? t('Type not specified', 'النوع غير محدد')} · ×${row.value}',
            ),
          ),
        const Divider(),
        Text(
          t('Per-device port evidence', 'أدلة المنافذ لكل جهاز'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final row in _inventory.portRows)
          ExpansionTile(
            title: Text(row.device.name),
            subtitle: Text(
              row.known.isEmpty
                  ? t(
                      'Known data port count unavailable',
                      'عدد منافذ البيانات المؤكدة غير متاح',
                    )
                  : t(
                      '${row.known.length} common catalog data ports',
                      '${row.known.length} منفذ بيانات مشترك في الفهرس',
                    ),
            ),
            children: [
              if (row.incomplete)
                ListTile(
                  dense: true,
                  title: Text(
                    t(
                      'Some port information is model-only, ambiguous or unconfirmed.',
                      'بعض معلومات المنافذ من الطراز فقط أو ملتبسة أو غير مؤكدة.',
                    ),
                  ),
                ),
              for (final port in row.known.entries)
                ListTile(
                  dense: true,
                  title: Text(port.value),
                  subtitle: Text(
                    row.connected.contains(port.key)
                        ? t('Cable modeled', 'يوجد كابل في المخطط')
                        : t('No cable modeled', 'لا كابل في المخطط'),
                  ),
                ),
              for (final port in row.connected.difference(
                row.known.keys.toSet(),
              ))
                ListTile(
                  dense: true,
                  title: Text(port),
                  subtitle: Text(
                    t(
                      'Cable modeled; port not catalog-confirmed',
                      'يوجد كابل في المخطط؛ المنفذ غير مؤكد في الفهرس',
                    ),
                  ),
                ),
            ],
          ),
      ],
    ),
  );
}
