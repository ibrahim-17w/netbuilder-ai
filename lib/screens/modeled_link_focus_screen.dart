import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../widgets/topology_canvas.dart';

class ModeledLinkFocusScreen extends StatefulWidget {
  const ModeledLinkFocusScreen({super.key, required this.plan});
  final NetworkIntent plan;

  @override
  State<ModeledLinkFocusScreen> createState() => _ModeledLinkFocusScreenState();
}

class _ModeledLinkFocusScreenState extends State<ModeledLinkFocusScreen> {
  int _selected = 0;
  bool get _ar => Localizations.maybeLocaleOf(context)?.languageCode == 'ar';
  String t(String en, String ar) => _ar ? ar : en;

  Widget _endpoint(String device, String port) {
    final plan = widget.plan;
    final owners = plan.nodes.where((n) => n.name == device).toList();
    final key = NetworkIntent.ifaceKey(port);
    final settings = plan.interfaces
        .where(
          (cfg) =>
              cfg.device == device && NetworkIntent.ifaceKey(cfg.iface) == key,
        )
        .toList();
    final addresses = plan.addressing
        .where(
          (row) =>
              row.node == device && NetworkIntent.ifaceKey(row.iface) == key,
        )
        .toList();
    final setting = settings.length == 1 && owners.length == 1 && key.isNotEmpty
        ? settings.single
        : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$device · $port',
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (owners.length != 1 || key.isEmpty)
              Text(
                t(
                  'Endpoint is missing or ambiguous.',
                  'نقطة النهاية مفقودة أو ملتبسة.',
                ),
              )
            else ...[
              if (owners.single.model case final model?)
                Text(t('Model: $model', 'الطراز: $model')),
              if (setting == null)
                Text(
                  settings.length > 1
                      ? t(
                          'Conflicting saved port settings.',
                          'إعدادات منفذ محفوظة متعارضة.',
                        )
                      : t(
                          'No typed settings recorded for this exact port.',
                          'لا توجد إعدادات مسجّلة لهذا المنفذ بعينه.',
                        ),
                )
              else ...[
                if (setting.description case final desc?) Text(desc),
                if (setting.mode case final mode?)
                  Text(t('Mode: $mode', 'الوضع: $mode')),
                if (setting.accessVlan case final vlan?)
                  Text(t('Access VLAN: $vlan', 'شبكة الوصول: $vlan')),
                if (setting.nativeVlan case final vlan?)
                  Text(t('Native VLAN: $vlan', 'الشبكة الأصلية: $vlan')),
                if (setting.trunkAllowedVlans.isNotEmpty)
                  Text(
                    t(
                      'Allowed VLANs: ${setting.trunkAllowedVlans.join(', ')}',
                      'الشبكات المسموح بها: ${setting.trunkAllowedVlans.join(', ')}',
                    ),
                  ),
                if (setting.shutdown case final shut?)
                  Text(
                    shut
                        ? t('Modeled shutdown', 'معطّل في المخطط')
                        : t(
                            'Modeled enabled (not measured)',
                            'مفعّل في المخطط دون قياس',
                          ),
                  ),
              ],
              if (addresses.isEmpty)
                Text(
                  t(
                    'No address recorded on this exact port.',
                    'لا يوجد عنوان مسجّل لهذا المنفذ بعينه.',
                  ),
                ),
              for (final addr in addresses) ...[
                if (addr.ipCidr.isNotEmpty)
                  Text(addr.ipCidr, textDirection: TextDirection.ltr),
                if (addr.ip6Cidr case final ip6? when ip6.isNotEmpty)
                  Text(ip6, textDirection: TextDirection.ltr),
              ],
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wires = widget.plan.links;
    String label(NetLink w) => '${w.a} ${w.aIf} ↔ ${w.b} ${w.bIf}';
    final wire = wires.isEmpty ? null : wires[_selected];
    return Scaffold(
      appBar: AppBar(title: Text(t('Link focus', 'تركيز على وصلة'))),
      body: wire == null
          ? Center(
              child: Text(t('No modeled links.', 'لا توجد وصلات في المخطط.')),
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  t(
                    'Modeled design only. No live link or reachability check.',
                    'من المخطط المحلي فقط. لا يوجد قياس حي للوصلة أو للوصول.',
                  ),
                ),
                DropdownButton<int>(
                  key: const Key('modeled-link-picker'),
                  value: _selected,
                  isExpanded: true,
                  items: [
                    for (var i = 0; i < wires.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          label(wires[i]),
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _selected = v);
                  },
                ),
                Text(
                  t(
                    'Cable: ${wire.cable ?? 'not specified'}',
                    'الكابل: ${wire.cable ?? 'غير محدد'}',
                  ),
                ),
                SizedBox(
                  height: 320,
                  child: TopologyCanvas(
                    key: const Key('modeled-link-canvas'),
                    intent: widget.plan,
                    layout: widget.plan.layout,
                    showLegend: false,
                    allowNodeDrag: false,
                    scopeNodes: {wire.a, wire.b},
                    focusedCable: wire,
                    focusRequest: (name: wire.a, request: _selected + 1),
                  ),
                ),
                _endpoint(wire.a, wire.aIf),
                _endpoint(wire.b, wire.bIf),
              ],
            ),
    );
  }
}
