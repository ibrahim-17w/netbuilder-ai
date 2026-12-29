import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/labs/practice_skill_map.dart';
import '../services/labs/spaced_review.dart';
import '../services/labs/pinned_criterion_review.dart';
import '../services/memory_service.dart';

class SpacedReviewScreen extends StatefulWidget {
  const SpacedReviewScreen({super.key, this.arabic = false});
  final bool arabic;

  @override
  State<SpacedReviewScreen> createState() => _SpacedReviewScreenState();
}

class _SpacedReviewScreenState extends State<SpacedReviewScreen> {
  late final SpacedReviewStore _store;
  late final PinnedCriterionStore _pinned;
  late Future<({List<ReviewCard> regular, List<PinnedCriterion> pinned})?>
  _cards;
  int? _selected;
  bool _reveal = false, _busy = false;
  String _t(String en, String ar) => widget.arabic ? ar : en;

  @override
  void initState() {
    super.initState();
    final memory = context.read<MemoryService>();
    _store = SpacedReviewStore(memory);
    _pinned = PinnedCriterionStore(memory);
    _cards = _load();
  }

  Future<({List<ReviewCard> regular, List<PinnedCriterion> pinned})?>
  _load() async => await _store.enabled
      ? (regular: await _store.load(), pinned: await _pinned.load())
      : null;

  void _refresh() => setState(() {
    _reveal = false;
    _selected = null;
    _cards = _load();
  });

  Future<void> _do(Future<void> Function() change) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await change();
      if (mounted) _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _t(
                'Review progress could not be saved.',
                'تعذّر حفظ تقدّم المراجعة.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
    child: _page(),
  );

  Widget _page() => Scaffold(
    appBar: AppBar(title: Text(_t('Spaced review', 'المراجعة المتباعدة'))),
    body: FutureBuilder<({List<ReviewCard> regular, List<PinnedCriterion> pinned})?>(
      future: _cards,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: TextButton(
              onPressed: _refresh,
              child: Text(
                _t(
                  'Retry loading local assessments',
                  'أعد محاولة تحميل التقييمات المحلية',
                ),
              ),
            ),
          );
        }
        final cards = snap.data?.regular;
        final pins = snap.data?.pinned ?? const <PinnedCriterion>[];
        final now = DateTime.now();
        final due =
            cards?.where((card) => !card.dueAt.isAfter(now)).toList() ?? [];
        final card = due.firstOrNull;
        final question = card?.question;
        final choices = question == null
            ? const <String>[]
            : (widget.arabic ? question.choicesAr : question.choices);
        final duePins = pins.where((pin) => !pin.due.isAfter(now));
        final nextCard = cards?.firstOrNull?.dueAt;
        final nextPin = pins.firstOrNull?.due;
        final next = nextCard == null
            ? nextPin
            : (nextPin != null && nextPin.isBefore(nextCard)
                  ? nextPin
                  : nextCard);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _t(
                'Optional and local. Only confirmed misses with a matching practice card appear here. Reviews do not affect lab or exam grades.',
                'مراجعة اختيارية ومحلية. تظهر فقط الأخطاء المؤكدة التي لها بطاقة تدريبية مطابقة. لا تؤثر المراجعة في درجات المختبر أو الامتحان.',
              ),
            ),
            if (cards == null)
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _do(() => _store.setEnabled(true)),
                child: Text(
                  _t('Enable local reviews', 'فعّل المراجعة المحلية'),
                ),
              )
            else ...[
              Text(
                '${_t('Due now', 'مستحقة الآن')}: ${due.length + duePins.length}',
              ),
              if (cards.isEmpty && pins.isEmpty)
                Text(
                  _t(
                    'No assessed misses with a review card yet.',
                    'لا توجد أخطاء مقيّمة لها بطاقة مراجعة حتى الآن.',
                  ),
                )
              else if (card == null && duePins.isEmpty && next != null)
                Text(
                  '${_t('Next review', 'المراجعة التالية')}: ${MaterialLocalizations.of(context).formatShortDate(next.toLocal())} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(next.toLocal()))}',
                ),
              if (pins.isNotEmpty)
                Text(
                  _t(
                    'Pinned missed criteria',
                    'المعايير المثبّتة من المحاولات غير الناجحة',
                  ),
                ),
              if (duePins.firstOrNull case final pin?)
                Card(
                  key: const ValueKey('pinned-criterion-review-card'),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _t(
                            'Missed criterion ${pin.number}',
                            'المعيار ${pin.number} الذي لم تجتزه',
                          ),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(pin.feedback(widget.arabic)),
                        Text(
                          _t(
                            'Practice reminder only. No saved answers or grading rules.',
                            'تذكير للتدريب فقط، دون إجابات محفوظة أو قواعد تقييم.',
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: _busy
                                  ? null
                                  : () => _do(
                                      () => _pinned.answer(
                                        pin,
                                        remembered: false,
                                      ),
                                    ),
                              child: Text(
                                _t(
                                  'Retry in 10 minutes',
                                  'أعد المراجعة بعد 10 دقائق',
                                ),
                              ),
                            ),
                            FilledButton(
                              onPressed: _busy
                                  ? null
                                  : () => _do(
                                      () =>
                                          _pinned.answer(pin, remembered: true),
                                    ),
                              child: Text(
                                _t('Mark as remembered', 'علّم كمُتذكَّر'),
                              ),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _do(() => _pinned.remove(pin)),
                              child: Text(_t('Remove pin', 'أزل التثبيت')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              if (card != null && question != null) ...[
                const SizedBox(height: 16),
                Text(
                  PracticeSkillMap.label(card.skill, widget.arabic),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(widget.arabic ? question.promptAr : question.prompt),
                for (final line in question.topology)
                  Text(line, textDirection: TextDirection.ltr),
                RadioGroup<int>(
                  groupValue: _selected,
                  onChanged: (value) {
                    if (!_busy && !_reveal) setState(() => _selected = value);
                  },
                  child: Column(
                    children: [
                      for (final index in question.displayedChoiceIndices)
                        RadioListTile<int>(
                          value: index,
                          title: Text(choices[index]),
                          enabled: !_reveal && !_busy,
                        ),
                    ],
                  ),
                ),
                if (!_reveal)
                  FilledButton(
                    key: const ValueKey('spaced-review-check-choice'),
                    onPressed: _selected == null || _busy
                        ? null
                        : () => setState(() => _reveal = true),
                    child: Text(_t('Check answer', 'تحقّق من الإجابة')),
                  )
                else ...[
                  Text(
                    _selected == question.answer
                        ? _t('Correct', 'إجابة صحيحة')
                        : _t(
                            'Correct answer: ${choices[question.answer]}',
                            'الإجابة الصحيحة: ${choices[question.answer]}',
                          ),
                  ),
                  Text(
                    widget.arabic
                        ? question.explanationAr
                        : question.explanation,
                  ),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _do(
                            () => _store.answer(
                              card,
                              remembered: _selected == question.answer,
                            ),
                          ),
                    child: Text(
                      _selected == question.answer
                          ? _t('Schedule next review', 'جدول المراجعة التالية')
                          : _t('Again in 10 minutes', 'كرّر بعد 10 دقائق'),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 16),
              TextButton(
                onPressed: _refresh,
                child: Text(_t('Refresh due cards', 'حدّث البطاقات المستحقة')),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _do(() => _store.setEnabled(false)),
                child: Text(_t('Pause reviews', 'أوقف المراجعة مؤقتاً')),
              ),
            ],
          ],
        );
      },
    ),
  );
}
