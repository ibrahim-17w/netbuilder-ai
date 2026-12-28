import 'package:flutter/material.dart';
import '../services/labs/adaptive_exam_case.dart';

/// Isolated from exam persistence: practicing or leaving cannot change a submitted result.
class AdaptiveExamDrillScreen extends StatefulWidget {
  const AdaptiveExamDrillScreen({
    super.key,
    required this.skill,
    required this.label,
    required this.seed,
    required this.arabic,
  });
  final String skill, label;
  final int seed;
  final bool arabic;
  @override
  State<AdaptiveExamDrillScreen> createState() =>
      _AdaptiveExamDrillScreenState();
}

class _AdaptiveExamDrillScreenState extends State<AdaptiveExamDrillScreen> {
  int round = 0;
  int? choice;
  bool hint = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String tr(String en, String ar) => widget.arabic ? ar : en;
  String text(DrillText s) => tr(s.en, s.ar);
  @override
  Widget build(BuildContext context) {
    final item = AdaptiveExamCase.generate(widget.skill, widget.seed + round)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Guided practice', 'تدريب موجّه'))),
      body: SafeArea(
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${widget.label} · ${tr('Scenario', 'السيناريو')} ${round + 1}',
              style: theme.textTheme.titleLarge,
            ),
            Text(
              tr(
                'Ungraded practice. Your submitted exam result stays unchanged.',
                'تدريب غير مُقيَّم. لا تتغيّر نتيجة اختبارك المُسلّم.',
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SelectableText(text(item.evidence)),
              ),
            ),
            const SizedBox(height: 12),
            Text(text(item.prompt), style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (var i = 0; i < item.choices.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: OutlinedButton(
                  key: ValueKey('adaptive-choice-$i'),
                  onPressed: choice == null
                      ? () => setState(() => choice = i)
                      : null,
                  child: Text(
                    item.choices[i],
                    textDirection: TextDirection.ltr,
                  ),
                ),
              ),
            if (choice == null && !hint)
              TextButton.icon(
                onPressed: () => setState(() => hint = true),
                icon: const Icon(Icons.lightbulb_outline),
                label: Text(tr('Show a hint', 'عرض تلميح')),
              ),
            if (hint)
              Text(text(item.hint), key: const ValueKey('adaptive-hint')),
            if (choice != null) ...[
              const Divider(),
              Semantics(
                liveRegion: true,
                child: Text(
                  choice == item.answer
                      ? tr('Correct', 'إجابة صحيحة')
                      : tr(
                          'Not quite. Correct answer: ${item.choices[item.answer]}',
                          'ليست الإجابة الصحيحة. الصواب: ${item.choices[item.answer]}',
                        ),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              SelectableText(
                text(item.solution),
                key: const ValueKey('adaptive-solution'),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  if (_scroll.hasClients) _scroll.jumpTo(0);
                  setState(() {
                    round++;
                    choice = null;
                    hint = false;
                  });
                },
                icon: const Icon(Icons.replay),
                label: Text(tr('Try another variation', 'جرّب حالة أخرى')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
