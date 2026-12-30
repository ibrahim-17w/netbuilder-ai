import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/packet_tracer/catalog.dart';
import '../services/subnet_worksheet.dart';
import 'local_change_impact_views.dart';

class SubnetWorksheetScreen extends StatefulWidget {
  const SubnetWorksheetScreen({super.key, required this.plan});
  final NetworkIntent plan;

  @override
  State<SubnetWorksheetScreen> createState() => _SubnetWorksheetScreenState();
}

class _WorksheetRow {
  _WorksheetRow(this.device, this.port, String ip)
    : address = TextEditingController(text: ip);
  final String device, port;
  final TextEditingController address;
  final hosts = TextEditingController(text: '1');
  bool selected = false;
  void dispose() {
    address.dispose();
    hosts.dispose();
  }
}

class _SubnetWorksheetScreenState extends State<SubnetWorksheetScreen> {
  final _rows = <(String, String), _WorksheetRow>{};
  SubnetWorksheetResult? _review;
  String _query = '';
  @override
  void initState() {
    super.initState();
    void add(String device, String port, [String ip = '']) {
      if (device.isEmpty || port.isEmpty) return;
      _rows.putIfAbsent((
        device,
        ptPortName(port),
      ), () => _WorksheetRow(device, port, ip));
    }

    for (final item in widget.plan.addressing) {
      add(item.node, item.iface, item.ipCidr);
    }
    for (final item in widget.plan.interfaces) {
      add(item.device, item.iface);
    }
    for (final link in widget.plan.wiredLinks) {
      add(link.a, link.aIf);
      add(link.b, link.bIf);
    }
  }

  @override
  void dispose() {
    for (final row in _rows.values) {
      row.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _rows.values
        .where(
          (r) => '${r.device} ${r.port} ${r.address.text}'
              .toLowerCase()
              .contains(_query),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedLabel('Subnet worksheet', 'ورقة الشبكات الفرعية'),
        actions: [
          IconButton(
            tooltip: localizedCopy(
              context,
              'IPv4 allocation map',
              'خريطة تخصيص IPv4',
            ),
            icon: const Icon(Icons.stacked_bar_chart),
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => CidrMapScreen(plan: widget.plan),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: LocalizedLabel(
                'Select existing interfaces, enter IPv4 host/prefix and total required hosts. Identical subnets can be shared; differently sized overlapping subnets are blocked.',
                'اختر واجهات موجودة وأدخل عنوان IPv4 وطول البادئة وعدد المضيفين المطلوب. يمكن مشاركة الشبكات المتطابقة ويُمنع تداخل الشبكات المختلفة في الحجم.',
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                decoration: const InputDecoration(
                  label: LocalizedLabel(
                    'Filter worksheet interfaces',
                    'تصفية واجهات ورقة العمل',
                  ),
                ),
                onChanged: (text) =>
                    setState(() => _query = text.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final row = filtered[i];
                  final title = '${row.device} ${row.port}';
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CheckboxListTile(
                          title: Text(title),
                          value: row.selected,
                          onChanged: (value) => setState(() {
                            row.selected = value == true;
                            _review = null;
                          }),
                        ),
                        if (row.selected) ...[
                          TextField(
                            key: ValueKey('worksheet-address-$title'),
                            controller: row.address,
                            decoration: const InputDecoration(
                              label: LocalizedLabel(
                                'IPv4 host and prefix',
                                'عنوان مضيف IPv4 والبادئة',
                              ),
                            ),
                            onChanged: (_) => setState(() => _review = null),
                          ),
                          TextField(
                            key: ValueKey('worksheet-capacity-$title'),
                            controller: row.hosts,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              label: LocalizedLabel(
                                'Required hosts',
                                'عدد المضيفين المطلوب',
                              ),
                            ),
                            onChanged: (_) => setState(() => _review = null),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
            if (_review case final result?)
              SizedBox(
                height: 130,
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    for (final entry in [...result.errors, ...result.lines])
                      Text(entry),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => setState(
                      () =>
                          _review = SubnetWorksheetResult.review(widget.plan, [
                            for (final r in _rows.values)
                              if (r.selected)
                                WorksheetAllocation(
                                  r.device,
                                  r.port,
                                  r.address.text,
                                  r.hosts.text,
                                ),
                          ]),
                    ),
                    child: const LocalizedLabel(
                      'Check selected allocations',
                      'فحص التخصيصات المحددة',
                    ),
                  ),
                  FilledButton(
                    onPressed: _review?.plan == null
                        ? null
                        : () => Navigator.pop(context, _review!.plan),
                    child: const LocalizedLabel(
                      'Apply selected allocations',
                      'تطبيق التخصيصات المحددة',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
