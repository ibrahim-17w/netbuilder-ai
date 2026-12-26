import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/file_dialogs.dart';
import '../services/local_topology_sheets.dart';

String _s(BuildContext context, String en, String ar) =>
    Localizations.maybeLocaleOf(context)?.languageCode == 'ar' ? ar : en;

class LocalInventoryScreen extends StatefulWidget {
  final NetworkIntent plan;
  const LocalInventoryScreen({super.key, required this.plan});

  @override
  State<LocalInventoryScreen> createState() => _LocalInventoryScreenState();
}

class _LocalInventoryScreenState extends State<LocalInventoryScreen> {
  late final _rows = LocalTopologyInventory.rows(widget.plan);
  bool _byVlan = false;

  @override
  Widget build(BuildContext context) {
    final groups = LocalTopologyInventory.groups(_rows, byVlan: _byVlan);
    return Scaffold(
      appBar: AppBar(
        title: Text(_s(context, 'Grouped inventory', 'الجرد المجمّع')),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: DropdownButton<bool>(
              isExpanded: true,
              value: _byVlan,
              items: [
                DropdownMenuItem(
                  value: false,
                  child: Text(
                    _s(context, 'Group by site', 'التجميع حسب الموقع'),
                  ),
                ),
                DropdownMenuItem(
                  value: true,
                  child: Text(
                    _s(
                      context,
                      'Group by VLAN',
                      'التجميع حسب الشبكة الافتراضية',
                    ),
                  ),
                ),
              ],
              onChanged: (value) => setState(() => _byVlan = value ?? false),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              _s(
                context,
                'Read-only plan. Membership comes from explicit interface and wireless VLAN assignments; a trunk can appear in multiple groups.',
                'عرض المخطط فقط. تعتمد المجموعات على تعيينات الشبكات الافتراضية الصريحة؛ قد يظهر المنفذ الجذعي في عدة مجموعات.',
              ),
            ),
          ),
          Expanded(
            child: _rows.isEmpty
                ? Center(
                    child: Text(
                      _s(context, 'No planned devices', 'لا توجد أجهزة مخططة'),
                    ),
                  )
                : ListView.builder(
                    itemCount: groups.length,
                    itemBuilder: (context, i) {
                      final entry = groups.entries.elementAt(i);
                      final title = switch (entry.key) {
                        'Unassigned site' => _s(
                          context,
                          'Unassigned site',
                          'موقع غير معيّن',
                        ),
                        'No explicit VLAN' => _s(
                          context,
                          'No explicit VLAN',
                          'لا توجد شبكة افتراضية معيّنة',
                        ),
                        _ => entry.key,
                      };
                      return ExpansionTile(
                        key: PageStorageKey(_byVlan.toString() + entry.key),
                        title: Text(title),
                        trailing: Text(entry.value.length.toString()),
                        children: [
                          for (final row in entry.value)
                            ListTile(
                              title: Text(row.name),
                              subtitle: Text(
                                [
                                  row.type,
                                  if (row.model?.isNotEmpty == true) row.model!,
                                  if (row.ports.isNotEmpty)
                                    row.ports.join(', '),
                                ].join(' · '),
                                textDirection: TextDirection.ltr,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

Future<void> saveMonochromeTopology(
  BuildContext context,
  NetworkIntent plan,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final success = _s(
    context,
    'Diagram saved. Open the HTML file and choose Print.',
    'تم حفظ الرسم. افتح ملف HTML واختر الطباعة.',
  );
  final failure = _s(
    context,
    'Could not save the printable diagram.',
    'تعذّر حفظ الرسم القابل للطباعة.',
  );
  try {
    final uri = await FileDialogs.instance.saveFile(
      fileName: 'monochrome-topology.html',
      mimeType: 'text/html',
      bytes: Uint8List.fromList(utf8.encode(PrintableTopologyMap.html(plan))),
    );
    if (context.mounted && uri != null) {
      messenger.showSnackBar(SnackBar(content: Text(success)));
    }
  } catch (_) {
    if (context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    }
  }
}
