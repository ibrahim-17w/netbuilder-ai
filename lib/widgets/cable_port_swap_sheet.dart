import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/cable_port_swap.dart';

Future<CablePortSwap?> showCablePortSwap({
  required BuildContext context,
  required NetLink first,
  required List<CablePortSwap> choices,
  required bool arabic,
}) {
  String label(String en, String ar) => arabic ? ar : en;
  CablePortSwap? selected;
  String leg(NetLink l) => '${l.a} ${l.aIf} ↔ ${l.b} ${l.bIf}';
  return showModalBottomSheet<CablePortSwap>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(
      builder: (ctx, refresh) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label('Swap two exact cable ports', 'تبديل منفذي كابل محددين'),
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            Text(leg(first), textDirection: TextDirection.ltr),
            Text(
              label(
                'Choose the second occupied port on the same device. Device and port settings are not moved.',
                'اختر المنفذ المشغول الثاني على الجهاز نفسه. لن تتغيّر إعدادات الأجهزة أو المنافذ.',
              ),
            ),
            if (choices.isEmpty)
              Text(
                label(
                  'No other exact occupied port is compatible with both cables. Nothing changed.',
                  'لا يوجد منفذ مشغول محدد آخر يتوافق مع الكابلين. لم يتغيّر شيء.',
                ),
              ),
            if (choices.isNotEmpty)
              DropdownButtonFormField<int>(
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: label('Second cable port', 'منفذ الكابل الثاني'),
                ),
                items: [
                  for (var i = 0; i < choices.length; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(
                        '${choices[i].device} ${choices[i].secondPort}',
                        textDirection: TextDirection.ltr,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (i) =>
                    refresh(() => selected = i == null ? null : choices[i]),
              ),
            if (selected case final v?) ...[
              Text(label('Review both moves', 'راجع التبديل')),
              Text(
                '${v.device}: ${v.firstPort} ↔ ${v.secondPort}',
                textDirection: TextDirection.ltr,
              ),
              Text(leg(v.second), textDirection: TextDirection.ltr),
              Text(
                label(
                  'Only the local design changes. Nothing is sent to Packet Tracer.',
                  'سيتغيّر المخطط المحلي فقط. لن يُرسل شيء إلى Packet Tracer.',
                ),
              ),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(sheet),
                  child: Text(label('Cancel', 'إلغاء')),
                ),
                FilledButton(
                  onPressed: selected == null
                      ? null
                      : () => Navigator.pop(sheet, selected),
                  child: Text(
                    label('Apply local swap', 'تطبيق التبديل المحلي'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
