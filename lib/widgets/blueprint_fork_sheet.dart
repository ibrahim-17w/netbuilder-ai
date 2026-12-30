import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/packet_tracer/catalog.dart';
import '../services/blueprint_design_edits.dart';

Future<NetworkIntent?> previewBlueprintFork(
  BuildContext context,
  NetworkIntent plan, {
  required bool department,
}) async {
  final names = department
      ? plan.nodes.map((n) => n.siteId).whereType<String>().toSet().toList()
      : plan.nodes.map((n) => n.name).toSet().toList();
  final uplinks = plan.nodes
      .where((n) => n.type == 'switch')
      .map((n) => n.name)
      .toList();
  String? selection = names.firstOrNull, destination, variantKey;
  PtDevice? target;
  String port = '', label = '';
  BlueprintEdit? preview;
  return showDialog<NetworkIntent>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        void changed(void Function() f) => refresh(() {
          f();
          preview = null;
        });
        final kind = plan.nodes
            .where((n) => n.name == selection)
            .firstOrNull
            ?.type;
        Widget choices(
          String title,
          List<String> options,
          String? current,
          ValueChanged<String?> update,
        ) => DropdownButtonFormField<String>(
          key: ValueKey('$title:$current'),
          isExpanded: true,
          initialValue: current,
          decoration: InputDecoration(labelText: title),
          items: options
              .map(
                (s) => DropdownMenuItem(
                  value: s,
                  child: Text(s, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (s) => changed(() => update(s)),
        );
        return AlertDialog(
          title: Text(department ? 'Reuse a department' : 'Replace hardware'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                choices(
                  department ? 'Source department' : 'Device',
                  names,
                  selection,
                  (s) {
                    selection = s;
                    target = null;
                    variantKey = null;
                  },
                ),
                if (names.isEmpty)
                  Text(
                    department
                        ? 'No devices have a named department in this blueprint.'
                        : 'No devices in this blueprint.',
                  ),
                if (department) ...[
                  TextField(
                    decoration: const InputDecoration(
                      label: LocalizedLabel(
                        'New department name',
                        'اسم القسم الجديد',
                      ),
                    ),
                    onChanged: (s) => changed(() => label = s),
                  ),
                  choices(
                    'External uplink switch',
                    uplinks,
                    destination,
                    (s) => destination = s,
                  ),
                  TextField(
                    decoration: const InputDecoration(
                      label: LocalizedLabel(
                        'Free switch port',
                        'منفذ متاح في المبدّل',
                      ),
                      hintText: 'GigabitEthernet0/2',
                    ),
                    onChanged: (s) => changed(() => port = s.trim()),
                  ),
                ] else ...[
                  choices(
                    'New model',
                    PacketTracerCatalog.instance.devices
                        .where(
                          (d) =>
                              d.type.toLowerCase() == kind?.toLowerCase() &&
                              d.placeable,
                        )
                        .map((d) => d.model)
                        .toSet()
                        .toList(),
                    target?.model,
                    (s) {
                      target = PacketTracerCatalog.instance.device(s ?? '');
                      variantKey = target?.variants.firstOrNull?.key;
                    },
                  ),
                  choices(
                    'Hardware variant',
                    target?.variants.map((v) => v.key).toSet().toList() ?? [],
                    variantKey,
                    (s) => variantKey = s,
                  ),
                ],
                if (preview != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(preview!.detail),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const LocalizedLabel('Cancel', 'إلغاء'),
            ),
            TextButton(
              onPressed:
                  selection == null ||
                      (department ? destination == null : variantKey == null)
                  ? null
                  : () => refresh(
                      () => preview = department
                          ? BlueprintDesignEdits.addDepartment(
                              plan,
                              selection!,
                              label,
                              destination!,
                              port,
                            )
                          : BlueprintDesignEdits.swap(
                              plan,
                              selection!,
                              target!,
                              target!.variants.firstWhere(
                                (v) => v.key == variantKey,
                              ),
                            ),
                    ),
              child: const LocalizedLabel('Preview', 'معاينة'),
            ),
            FilledButton(
              onPressed: preview?.candidate == null
                  ? null
                  : () => Navigator.pop(ctx, preview!.candidate),
              child: const LocalizedLabel(
                'Use in new project',
                'استخدام في مشروع جديد',
              ),
            ),
          ],
        );
      },
    ),
  );
}
