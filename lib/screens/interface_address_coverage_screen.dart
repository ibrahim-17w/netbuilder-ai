import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/interface_address_coverage.dart';

class InterfaceAddressCoverageScreen extends StatefulWidget {
  final NetworkIntent plan;
  const InterfaceAddressCoverageScreen({super.key, required this.plan});
  @override
  State<InterfaceAddressCoverageScreen> createState() =>
      _InterfaceAddressCoverageScreenState();
}

class _InterfaceAddressCoverageScreenState
    extends State<InterfaceAddressCoverageScreen> {
  late final _rows = InterfaceAddressCoverage.fromPlan(widget.plan);
  InterfaceFamilies? _filter;
  String t(BuildContext context, String en, String ar) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'ar' ? ar : en;
  String label(BuildContext context, InterfaceFamilies family) =>
      switch (family) {
        InterfaceFamilies.ipv4Only => t(context, 'IPv4 only', 'IPv4 فقط'),
        InterfaceFamilies.ipv6Only => t(context, 'IPv6 only', 'IPv6 فقط'),
        InterfaceFamilies.dualStack => t(
          context,
          'Dual-stack',
          'IPv4 وIPv6 معاً',
        ),
        InterfaceFamilies.unaddressed => t(
          context,
          'Unaddressed',
          'بدون عنوان معيّن',
        ),
      };
  @override
  Widget build(BuildContext context) {
    final visible = _rows
        .where((r) => _filter == null || r.family == _filter)
        .toList(growable: false);
    final counts = <InterfaceFamilies, int>{};
    for (final r in _rows) {
      counts.update(r.family, (n) => n + 1, ifAbsent: () => 1);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          t(context, 'Interface address coverage', 'تغطية عناوين الواجهات'),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              t(
                context,
                'Read-only planned addresses by explicit interface. Unaddressed means no valid static address is modeled here; DHCP, SLAAC, reachability, and live state are not checked.',
                'عرض عناوين الواجهات المخططة فقط. بدون عنوان تعني عدم وجود عنوان ثابت صالح في المخطط؛ لا يتم فحص العناوين التلقائية أو الاتصال الفعلي.',
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: DropdownButton<InterfaceFamilies?>(
              isExpanded: true,
              value: _filter,
              hint: Text(t(context, "All interfaces", "كل الواجهات")),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(t(context, 'All interfaces', 'كل الواجهات')),
                ),
                for (final f in InterfaceFamilies.values)
                  DropdownMenuItem(
                    value: f,
                    child: Text(
                      label(context, f) +
                          ' (' +
                          (counts[f] ?? 0).toString() +
                          ')',
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _filter = value),
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Text(
                      t(
                        context,
                        'No matching modeled interfaces',
                        'لا توجد واجهات مطابقة',
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: visible.length,
                    itemBuilder: (context, i) {
                      final row = visible[i];
                      return ListTile(
                        title: Text(
                          row.device + ' / ' + row.iface,
                          textDirection: TextDirection.ltr,
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label(context, row.family)),
                            if (row.ipv4.isNotEmpty)
                              Text(
                                row.ipv4.join(', '),
                                textDirection: TextDirection.ltr,
                              ),
                            if (row.ipv6.isNotEmpty)
                              Text(
                                row.ipv6.join(', '),
                                textDirection: TextDirection.ltr,
                              ),
                            if (row.invalid > 0)
                              Text(
                                t(
                                      context,
                                      'Invalid address entries omitted: ',
                                      'عناوين غير صالحة: ',
                                    ) +
                                    row.invalid.toString(),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
