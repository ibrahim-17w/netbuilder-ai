import 'package:flutter/material.dart';

enum _Link { ab, ac, bc }

extension on _Link {
  String get label => switch (this) {
    _Link.ab => 'A ↔ B',
    _Link.ac => 'A ↔ C',
    _Link.bc => 'B ↔ C',
  };
}

class RedundantLinkLessonScreen extends StatefulWidget {
  const RedundantLinkLessonScreen({super.key, this.arabic = false});
  final bool arabic;
  @override
  State<RedundantLinkLessonScreen> createState() => _RedundantLinkLessonState();
}

class _RedundantLinkLessonState extends State<RedundantLinkLessonScreen> {
  _Link? _guess, _down;
  bool _checked = false;
  String _t(String en, String ar) => widget.arabic ? ar : en;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          _t('Redundant links and STP', 'الروابط الاحتياطية وبروتوكول STP'),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _t(
                'Offline example. Three switches are physically cabled in a triangle. A is the root; link costs are equal. B and C each prefer their direct link to A.',
                'مثال دون اتصال. ثلاثة محوّلات موصولة على شكل مثلث. المحوّل A هو الجذر، وتكاليف الروابط متساوية. يفضّل كل من B وC الرابط المباشر إلى A.',
              ),
            ),
            const SizedBox(height: 12),
            const Center(
              child: Text(
                '     A\n   ╱   ╲\n  B ─── C',
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 24, fontFamily: 'monospace'),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _t(
                'Which physical link is not part of the initial forwarding tree?',
                'أي رابط مادي لا ينتمي إلى شجرة التمرير الأولية؟',
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final link in _Link.values)
                  ChoiceChip(
                    label: Text(link.label, textDirection: TextDirection.ltr),
                    selected: _guess == link,
                    onSelected: (_) => setState(() {
                      _guess = link;
                      _checked = false;
                      _down = null;
                    }),
                  ),
              ],
            ),
            FilledButton(
              onPressed: _guess == null
                  ? null
                  : () => setState(() => _checked = true),
              child: Text(_t('Check prediction', 'تحقق من التوقع')),
            ),
            if (_checked) ...[
              Text(
                _guess == _Link.bc
                    ? _t(
                        'Correct. B ↔ C is connected but not forwarding end to end.',
                        'صحيح. الرابط بين B وC موصول لكنه لا يمرّر الإطارات بين الطرفين.',
                      )
                    : _t(
                        'Not quite. Both direct links to A are used. B ↔ C is the non-forwarding edge.',
                        'ليس تماماً. يُستخدم الرابطان المباشران إلى A، ولا يمرّر الرابط بين B وC الإطارات بين الطرفين.',
                      ),
              ),
              const Divider(),
              Text(
                _t(
                  'Model one cable loss after reconvergence:',
                  'حاكِ انقطاع كابل واحد بعد إعادة استقرار الشجرة:',
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final link in _Link.values)
                    ChoiceChip(
                      key: ValueKey('stp-loss-${link.name}'),
                      label: Text(link.label, textDirection: TextDirection.ltr),
                      selected: _down == link,
                      onSelected: (on) =>
                          setState(() => _down = on ? link : null),
                    ),
                  TextButton(
                    onPressed: _down == null
                        ? null
                        : () => setState(() => _down = null),
                    child: Text(_t('Restore cable', 'أعد توصيل الكابل')),
                  ),
                ],
              ),
              for (final link in _Link.values)
                ListTile(
                  dense: true,
                  leading: Icon(
                    _down == link
                        ? Icons.link_off
                        : _down == null && link == _Link.bc
                        ? Icons.pause_circle_outline
                        : Icons.alt_route,
                  ),
                  title: Text(link.label, textDirection: TextDirection.ltr),
                  subtitle: Text(
                    _down == link
                        ? _t('Cable absent', 'الكابل منقطع')
                        : _down == null && link == _Link.bc
                        ? _t(
                            'Cable present • non-forwarding edge',
                            'الكابل موجود • الرابط لا يمرّر بين الطرفين',
                          )
                        : _t(
                            'Cable present • forwarding edge',
                            'الكابل موجود • الرابط يمرّر الإطارات',
                          ),
                  ),
                ),
              if (_down != null)
                Text(switch (_down!) {
                  _Link.ab => _t(
                    'B now reaches A via C.',
                    'يصل B الآن إلى A عبر C.',
                  ),
                  _Link.ac => _t(
                    'C now reaches A via B.',
                    'يصل C الآن إلى A عبر B.',
                  ),
                  _Link.bc => _t(
                    'Both direct routes stay active; only redundancy is lost.',
                    'يبقى المساران المباشران نشطين؛ فُقد المسار الاحتياطي فقط.',
                  ),
                }),
              const SizedBox(height: 12),
              Text(
                _t(
                  'This model shows the settled tree, not BPDUs, timers, port roles at both ends, or exact convergence behavior. No hardware is contacted.',
                  'يوضح النموذج الشجرة بعد استقرارها، لا رسائل BPDU أو المؤقتات أو أدوار المنافذ عند الطرفين أو تفاصيل الاستقرار. لا يتصل بأي جهاز.',
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
