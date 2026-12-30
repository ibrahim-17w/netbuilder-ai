import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

import '../services/context_budget.dart';
import '../services/context_report.dart';
import '../theme/app_kit.dart';
import '../theme/app_theme.dart';

/// Opens the on-demand context budget & request breakdown bottom sheet.
void showChatContextReportSheet({
  required BuildContext context,
  required ContextPlan plan,
  required RequestReport? report,
  required String windowHint,
  required String memoriesBlock,
  required String memoriesText,
}) {
  final theme = Theme.of(context);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.s16,
            0,
            AppTheme.s16,
            AppTheme.s16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: LocalizedLabel(
                    'Context report',
                    'تقرير السياق',
                    style: Theme.of(sheetContext).textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: AppTheme.s8),
                child: Text(
                  '${_formatThousands(plan.tokensUsed)} of '
                  '${_formatThousands(plan.windowTokens)} tokens used'
                  '${plan.summarized ? ' · ${plan.turnsSummarized} earlier '
                            '${plan.turnsSummarized == 1 ? 'turn' : 'turns'} summarized' : ''}.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              ChatContextDetail(
                report: report,
                windowHint: windowHint,
                memoriesBlock: memoriesBlock,
                memoriesText: memoriesText,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Detail panel showing what the last request carried into the model window.
class ChatContextDetail extends StatelessWidget {
  final RequestReport? report;
  final String windowHint;
  final String memoriesBlock;
  final String memoriesText;

  const ChatContextDetail({
    super.key,
    required this.report,
    required this.windowHint,
    required this.memoriesBlock,
    required this.memoriesText,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lines = <String>[
      if (report != null) report!.toText(),
      if (report == null)
        'No request sent yet in this session. The numbers above are the plan '
            'for the message in the box.',
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: AppPanel(
        dense: true,
        icon: Icons.tune,
        title: 'Context detail',
        children: [
          AppCodeBlock(
            text: lines.join('\n\n'),
            title: 'What the last request carried',
            maxHeight: 260,
          ),
          if (windowHint.trim().isNotEmpty) ...[
            const SizedBox(height: AppTheme.s10),
            Text(
              windowHint,
              style: TextStyle(fontSize: 11, color: scheme.tertiary),
            ),
          ],
          if (memoriesBlock.isNotEmpty) ...[
            const SizedBox(height: AppTheme.s8),
            LocalizedLabel.message(
              'Long-term memory injected this turn:\n{0}',
              'الذاكرة طويلة الأمد المستخدمة في هذه الرسالة\n{0}',
              ['$memoriesText'],
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

String _formatThousands(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}
