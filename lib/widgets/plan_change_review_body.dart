import 'package:flutter/material.dart';

import '../services/local_plan_diff.dart';
import '../services/plan_change_review.dart';

/// Used both before approval and when inspecting a saved local revision.
class PlanChangeReviewBody extends StatelessWidget {
  const PlanChangeReviewBody({
    super.key,
    required this.diff,
    this.contextNote,
    this.arabic = false,
  });

  final LocalPlanDiff diff;
  final String? contextNote;
  final bool arabic;

  @override
  Widget build(BuildContext context) {
    final before = diff.beforePlan;
    final review = before == null
        ? null
        : PlanChangeReview.between(before, diff.afterPlan);
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (contextNote != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(contextNote!),
            ),
          if (review != null) ...[
            Text(
              arabic
                  ? 'لم تتغير ${review.unchangedDevices} أجهزة و${review.unchangedLinks} وصلات.'
                  : 'Unchanged inventory: ${review.unchangedDevices} device records · ${review.unchangedLinks} links',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            for (final row in review.rows.take(24)) _detailTile(context, row),
            if (review.rows.length > 24)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  arabic ? 'بقية التغييرات' : 'Show remaining field changes',
                ),
                children: [
                  for (final row in review.rows.skip(24))
                    _detailTile(context, row),
                ],
              ),
          ],
          if (diff.lines.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(arabic ? 'ملخص التغييرات' : 'Change summary'),
              initiallyExpanded: true,
              children: [
                for (final line in diff.lines)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(line),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _detailTile(BuildContext context, PlanChangeRow row) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${row.object} · ${row.field}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        if (row.before case final String value)
          Text((arabic ? 'قبل: ' : 'Before: ') + value),
        if (row.after case final String value)
          Text((arabic ? 'بعد: ' : 'After: ') + value)
        else
          Text(arabic ? 'أُزيل' : 'Removed'),
      ],
    ),
  );
}
