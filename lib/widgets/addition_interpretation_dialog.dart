import 'package:flutter/material.dart';
import '../services/counted_addition.dart';

/// A proposal only. The chat's existing validator still decides if it can apply.
class AdditionInterpretationDialog extends StatefulWidget {
  const AdditionInterpretationDialog({
    super.key,
    required this.count,
    required this.kind,
    required this.arabic,
    required this.inventory,
  });

  final int? count;
  final String? kind;
  final bool arabic;
  final Map<String, int> inventory;

  @override
  State<AdditionInterpretationDialog> createState() =>
      _AdditionInterpretationDialogState();
}

class _AdditionInterpretationDialogState
    extends State<AdditionInterpretationDialog> {
  static const keys = ['pc', 'switch', 'router', 'server'];
  static const english = ['PCs', 'Switches', 'Routers', 'Servers'];
  static const arabic = ['حواسيب', 'سويتشات', 'راوترات', 'خوادم'];
  late String? _kind = widget.kind;
  late int? _count = widget.count;

  String tr(String en, String ar) => widget.arabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final label = widget.arabic ? arabic : english;
    final kind = _kind;
    final count = _count;
    final ready = kind != null && count != null;
    final existing = widget.inventory[kind] ?? 0;
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: AlertDialog(
        scrollable: true,
        title: Text(tr('Review network addition', 'راجع إضافة الأجهزة')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'Check what NetBuilder understood. Your current plan will not change until you confirm and the plan passes validation.',
                'راجع ما فهمه التطبيق. لن تتغير الشبكة الحالية قبل التأكيد والتحقق من صلاحية المخطط.',
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: const ValueKey('addition-preview-device'),
              initialValue: kind,
              decoration: InputDecoration(
                labelText: tr('Device type', 'نوع الأجهزة'),
              ),
              items: [
                for (var i = 0; i < keys.length; i++)
                  DropdownMenuItem(value: keys[i], child: Text(label[i])),
              ],
              onChanged: (value) => setState(() => _kind = value),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey('addition-preview-quantity'),
              initialValue: count?.toString(),
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr('Quantity to add', 'عدد الأجهزة للإضافة'),
                helperText: tr('1 to 999', 'من ١ إلى ٩٩٩'),
              ),
              onChanged: (value) =>
                  setState(() => _count = CountedAddition.quantity(value)),
            ),
            if (ready) ...[
              const SizedBox(height: 12),
              Text(
                tr(
                  'Current count: $existing. Proposed count: ${existing + count}.',
                  'العدد الحالي: $existing. العدد المقترح: ${existing + count}.',
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('addition-preview-cancel'),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Cancel', 'إلغاء')),
          ),
          FilledButton(
            key: const ValueKey('addition-preview-confirm'),
            onPressed: !ready
                ? null
                : () => Navigator.of(context).pop('add $count $kind'),
            child: Text(tr('Confirm addition', 'تأكيد الإضافة')),
          ),
        ],
      ),
    );
  }
}
