import 'package:flutter/material.dart';

typedef _Prompt = ({String en, String ar});
typedef _Lesson = ({
  String output,
  _Prompt topic,
  _Prompt question,
  List<_Prompt> choices,
  int correct,
  _Prompt evidence,
  _Prompt limit,
});

const _lessons = <_Lesson>[
  (
    topic: (en: 'Routes', ar: 'المسارات'),
    output:
        'Destination      10.18.40.77\nMatched prefix   Next hop\n10.18.0.0/16     10.0.0.1\n10.18.40.0/24    10.0.0.5',
    question: (
      en: 'Which next hop fits the displayed lookup?',
      ar: 'ما القفزة التالية التي يختارها هذا البحث؟',
    ),
    choices: [
      (
        en: '10.0.0.1 because its route is listed first',
        ar: '‎10.0.0.1‎ لأن مساره يظهر أولًا',
      ),
      (
        en: '10.0.0.5 because its matching prefix is longer',
        ar: '‎10.0.0.5‎ لأن بادئته المطابقة أطول',
      ),
      (
        en: 'Both hops, because both entries match',
        ar: 'كلتا القفزتين لأن السطرين يطابقان الوجهة',
      ),
    ],
    correct: 1,
    evidence: (
      en: 'Both lines cover 10.18.40.77, but /24 is a closer match than /16. List order does not select the hop.',
      ar: 'يشمل السطران العنوان ‎10.18.40.77‎، لكن مطابقة ‎/24‎ أدق من ‎/16‎. ترتيب السطور لا يحدد القفزة.',
    ),
    limit: (
      en: 'The lookup does not show whether that next hop answers, forwards the packet or has a return route.',
      ar: 'لا يثبت البحث أن القفزة التالية تستجيب أو تمرّر الحزمة أو أن مسار العودة موجود.',
    ),
  ),
  (
    topic: (en: 'VLAN path', ar: 'مسار الشبكة الافتراضية'),
    output:
        'PC-A access VLAN       32\nPC-B access VLAN       32\nSW-A -- SW-B link      up\nVLANs allowed          12, 40',
    question: (
      en: 'What can you conclude about a broadcast on VLAN 32?',
      ar: 'ماذا تستنتج عن البث على الشبكة ‎VLAN 32‎؟',
    ),
    choices: [
      (
        en: 'It will cross this link because the link is up',
        ar: 'سيعبر هذه الوصلة لأنها تعمل',
      ),
      (
        en: 'The output proves that both PCs are offline',
        ar: 'يثبت النص أن الجهازين غير متصلين',
      ),
      (
        en: 'It cannot cross this shown link',
        ar: 'لا يمكنه عبور الوصلة المعروضة',
      ),
    ],
    correct: 2,
    evidence: (
      en: 'The link is up, but its allowed list omits VLAN 32. Link status and VLAN forwarding are different checks.',
      ar: 'الوصلة تعمل لكن قائمة الشبكات المسموح بها لا تضم ‎VLAN 32‎. حالة الوصلة وتمرير الشبكات فحصان مختلفان.',
    ),
    limit: (
      en: 'This output says nothing about an alternative path or either PC’s power state.',
      ar: 'لا يبيّن النص وجود مسار بديل أو حالة تشغيل أيّ من الجهازين.',
    ),
  ),
  (
    topic: (en: 'Address leases', ar: 'إيجارات العناوين'),
    output:
        'Pool                    Room-B\nAssignable addresses          12\nActive leases                 12\nNew client                    No offer\nOther pools                   Not shown',
    question: (
      en: 'What should you check first in this excerpt?',
      ar: 'ما الذي ينبغي التحقق منه أولًا في هذا المقتطف؟',
    ),
    choices: [
      (
        en: 'Whether Room-B has any free addresses',
        ar: 'هل توجد عناوين متاحة في المجموعة ‎Room-B‎؟',
      ),
      (
        en: 'Whether DNS translated the pool name',
        ar: 'هل ترجم ‎DNS‎ اسم المجموعة؟',
      ),
      (
        en: 'Whether all DHCP servers are offline',
        ar: 'هل جميع خوادم ‎DHCP‎ متوقفة؟',
      ),
    ],
    correct: 0,
    evidence: (
      en: '12 assignable addresses and 12 active leases leave none free in this snapshot. That is concrete evidence to investigate first.',
      ar: 'يوجد ١٢ عنوانًا قابلًا للتخصيص و١٢ إيجارًا نشطًا، فلا يبقى عنوان متاح في هذه اللقطة. هذه أول قرينة تستحق الفحص.',
    ),
    limit: (
      en: 'The excerpt does not prove that this client reached the correct server or that other pools are full.',
      ar: 'لا يثبت المقتطف أن الجهاز وصل إلى الخادم الصحيح أو أن المجموعات الأخرى ممتلئة.',
    ),
  ),
];

/// Static original examples: no commands, provider, artifact import, or probes.
class SimulatorOutputPracticeScreen extends StatefulWidget {
  final bool arabic;
  const SimulatorOutputPracticeScreen({super.key, required this.arabic});

  @override
  State<SimulatorOutputPracticeScreen> createState() =>
      _SimulatorOutputPracticeScreenState();
}

class _SimulatorOutputPracticeScreenState
    extends State<SimulatorOutputPracticeScreen> {
  int _lesson = 0;
  int? _choice;
  bool _shown = false;

  String _t(String en, String ar) => widget.arabic ? ar : en;
  String _p(_Prompt p) => _t(p.en, p.ar);

  void _select(int value) => setState(() {
    _lesson = value;
    _choice = null;
    _shown = false;
  });

  @override
  Widget build(BuildContext context) {
    final lesson = _lessons[_lesson];
    final theme = Theme.of(context);
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('Read simulator output', 'اقرأ مخرجات المحاكاة')),
        ),
        body: ListView(
          key: const Key('output-practice-scroll'),
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _t(
                'Fictional, offline examples. Read the lines and decide what they prove. This does not run any commands.',
                'أمثلة افتراضية دون اتصال. اقرأ السطور وحدد ما تثبته. لا يتم تشغيل أي أوامر.',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (index, option) in _lessons.indexed)
                  ChoiceChip(
                    label: Text(_p(option.topic)),
                    selected: index == _lesson,
                    onSelected: (_) => _select(index),
                  ),
              ],
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(
                  lesson.output,
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ),
            Text(_p(lesson.question), style: theme.textTheme.titleMedium),
            for (final (index, option) in lesson.choices.indexed)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ChoiceChip(
                  key: ValueKey('output-choice-$index'),
                  label: Text(_p(option)),
                  selected: _choice == index,
                  onSelected: _shown
                      ? null
                      : (_) => setState(() => _choice = index),
                ),
              ),
            FilledButton(
              key: const Key('output-explain'),
              onPressed: _choice == null || _shown
                  ? null
                  : () => setState(() => _shown = true),
              child: Text(_t('Check the evidence', 'تحقّق من القرائن')),
            ),
            if (_shown) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  _choice == lesson.correct
                      ? _t('Correct', 'صحيح')
                      : _t('Not quite', 'ليست الإجابة الأدق'),
                ),
              ),
              Text(_p(lesson.evidence), key: const Key('output-evidence')),
              const SizedBox(height: 8),
              Text(_p(lesson.limit), key: const Key('output-limit')),
              TextButton(
                onPressed: () => _select((_lesson + 1) % _lessons.length),
                child: Text(_t('Next example', 'المثال التالي')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
