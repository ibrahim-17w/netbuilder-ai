import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/saved_plan_fields.dart';

/// Shared by both saved-history comparison entrances; contains no restore.
class SavedPlanFieldsPanel extends StatefulWidget {
  const SavedPlanFieldsPanel({
    super.key,
    required this.before,
    required this.after,
  });

  final NetworkIntent before;
  final NetworkIntent after;

  @override
  State<SavedPlanFieldsPanel> createState() => _SavedPlanFieldsPanelState();
}

class _SavedPlanFieldsPanelState extends State<SavedPlanFieldsPanel> {
  static const _pageSize = 20;
  late final List<SavedPlanField> _changes = compareSavedPlanFields(
    widget.before,
    widget.after,
  );
  int _shown = _pageSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      key: const ValueKey('saved-plan-field-changes'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LocalizedLabel(
          'Changes in the saved plan',
          'تغييرات المخطط المحفوظ',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const LocalizedLabel(
          'Saved network fields only. Credentials, free-text notes and generated commands are not compared. Nothing is restored.',
          'تقتصر المقارنة على حقول الشبكة المحفوظة وتستثني بيانات الاعتماد والملاحظات والأوامر المولدة. لا تُستعاد بيانات.',
        ),
        if (_changes.isEmpty)
          const LocalizedLabel(
            'No differences in the compared fields.',
            'لا توجد اختلافات في الحقول المقارنة.',
          )
        else ...[
          LocalizedLabel.message(
            '{0} changed fields',
            'عدد الحقول المتغيرة {0}',
            ['${_changes.length}'],
          ),
          for (final change in _changes.take(_shown))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: BorderDirectional(
                    start: BorderSide(color: colors.outlineVariant, width: 2),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        change.label,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      Text('A: ${change.before ?? "Not set"}'),
                      Text('B: ${change.after ?? "Not set"}'),
                    ],
                  ),
                ),
              ),
            ),
          if (_shown < _changes.length)
            TextButton(
              onPressed: () => setState(() => _shown += _pageSize),
              child: LocalizedLabel.message(
                'Show more ({0} remaining)',
                'عرض المزيد (المتبقي {0})',
                ['${_changes.length - _shown}'],
              ),
            ),
        ],
      ],
    );
  }
}
