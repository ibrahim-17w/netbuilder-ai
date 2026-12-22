import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/packet_tracer/catalog.dart';
import '../services/packet_tracer/hardware_check.dart';

/// A read-only patch-panel view of the local plan, not a device poll.
class DevicePortRack extends StatelessWidget {
  const DevicePortRack({
    super.key,
    required this.plan,
    required this.device,
    this.focusPort,
  });

  final NetworkIntent plan;
  final NetNode device;
  final String? focusPort;

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String en, String arabic) => ar ? arabic : en;
    final variants = PtHardwareCheck.variantsForNode(device);
    final planned = <String, String>{};
    final occupied =
        <String, List<({String peer, String port, String cable})>>{};
    var unresolved = false;
    for (final link in plan.wiredLinks) {
      final sideA = link.a == device.name;
      if (!sideA && link.b != device.name) continue;
      final local = (sideA ? link.aIf : link.bIf).trim();
      if (local.isEmpty) {
        unresolved = true;
        continue;
      }
      final key = ptPortName(local);
      planned[key] = local;
      final cable = link.cable;
      (occupied[key] ??= []).add((
        peer: sideA ? link.b : link.a,
        port: sideA ? link.bIf : link.aIf,
        cable: cable == null || cable.isEmpty
            ? t('Unspecified cable', 'كابل غير محدد')
            : PacketTracerCatalog.instance.cable(cable)?.label ?? cable,
      ));
    }
    for (final link in plan.links) {
      if ((link.a == device.name && link.aIf.trim().isEmpty) ||
          (link.b == device.name && link.bIf.trim().isEmpty)) {
        unresolved = true;
      }
    }
    final modes = <String, Set<String>>{};
    for (final config in plan.interfaces) {
      if (config.device != device.name || config.iface.isEmpty) continue;
      final key = ptPortName(config.iface);
      planned.putIfAbsent(key, () => config.iface);
      if (config.mode == 'access' || config.mode == 'trunk') {
        (modes[key] ??= {}).add(config.mode!);
      }
    }

    final confirmed = <String>{};
    for (final port in variants.firstOrNull?.ports ?? const <PtPort>[]) {
      if (port.inferred || port.medium.isEmpty) continue;
      final key = ptPortName(port.name);
      if (variants.every(
        (v) => v.ports.any(
          (p) =>
              !p.inferred && p.medium.isNotEmpty && ptPortName(p.name) == key,
        ),
      )) {
        confirmed.add(key);
        planned.putIfAbsent(key, () => port.name);
      }
    }
    final order = planned.keys.toList()
      ..sort((a, b) => planned[a]!.compareTo(planned[b]!));

    return ExpansionTile(
      key: const ValueKey('device-port-rack'),
      initiallyExpanded: focusPort != null,
      title: Text(t('Port rack', 'لوحة المنافذ')),
      subtitle: Text(
        t(
          'Planned ports and cable endpoints',
          'المنافذ وأطراف الكابلات في المخطط',
        ),
      ),
      children: [
        if (variants.isEmpty || unresolved)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              t(
                'Some ports are unknown. Choose exact hardware and cable ports to confirm availability.',
                'بعض المنافذ غير معروفة. حدد الطراز وأطراف الكابلات لتأكيد توفرها.',
              ),
            ),
          ),
        if (order.isEmpty)
          Text(
            t(
              'No planned or confirmed physical ports.',
              'لا توجد منافذ مؤكدة أو مخططة.',
            ),
          ),
        for (final key in order)
          ListTile(
            dense: true,
            selected: focusPort != null && ptPortName(focusPort!) == key,
            leading: Icon(
              occupied.containsKey(key) ? Icons.cable : Icons.settings_ethernet,
            ),
            title: Text(planned[key]!, textDirection: TextDirection.ltr),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(switch (modes[key]?.singleOrNull) {
                  'access' => t('Access', 'وصول'),
                  'trunk' => t('Trunk', 'جذع'),
                  _ => t('Mode unknown', 'الوضع غير معروف'),
                }),
                for (final link in occupied[key] ?? const [])
                  Text(
                    '${link.peer} · ${link.port.isEmpty ? t("Port unknown", "منفذ غير معروف") : link.port} · ${link.cable}',
                  ),
              ],
            ),
            trailing: Text(
              occupied.containsKey(key)
                  ? t('Occupied', 'مشغول')
                  : confirmed.contains(key) && !unresolved
                  ? t('Free', 'متاح')
                  : t('Unknown', 'غير معروف'),
            ),
          ),
      ],
    );
  }
}
