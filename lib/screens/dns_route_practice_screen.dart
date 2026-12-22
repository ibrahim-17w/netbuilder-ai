import 'package:flutter/material.dart';
import '../services/labs/dns_route_practice.dart';

class DnsCachePracticeScreen extends StatefulWidget {
  const DnsCachePracticeScreen({super.key, required this.arabic});
  final bool arabic;
  @override
  State<DnsCachePracticeScreen> createState() => _DnsCachePracticeScreenState();
}

class _DnsCachePracticeScreenState extends State<DnsCachePracticeScreen> {
  var _cache = TeachingDnsCache();
  var _selected = TeachingDnsName.studio;
  TeachingDnsResult? _result;
  String t(String en, String ar) => widget.arabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final answer = result == null
        ? null
        : switch (result.status) {
            TeachingDnsStatus.answer => t(
              'Address: ${result.address}',
              'العنوان: ${result.address}',
            ),
            TeachingDnsStatus.notFound => t(
              'NXDOMAIN: this name does not exist.',
              'الاسم غير موجود (NXDOMAIN).',
            ),
            TeachingDnsStatus.resolverUnavailable => t(
              'Resolver unavailable. No valid cached result.',
              'خادم الأسماء غير متاح ولا توجد نتيجة صالحة في الذاكرة.',
            ),
          };
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(t('DNS cache practice', 'تمرين ذاكرة DNS'))),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              t(
                'This is a fictional local exercise. Query once, change the record, and query again before and after the cache expires.',
                'هذا تمرين محلي بأسماء وهمية. استعلم مرة، ثم غيّر السجل وأعد الاستعلام قبل انتهاء صلاحية الذاكرة المؤقتة وبعدها.',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              t(
                'Simulated time: ${_cache.now}s',
                'الوقت المحاكى: ${_cache.now} ث',
              ),
            ),
            Text(
              t(
                'Source record: ${_cache.studioAddress}',
                'عنوان السجل الأصلي: ${_cache.studioAddress}',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TeachingDnsName>(
              key: const Key('dns-name'),
              initialValue: _selected,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: t('Name to resolve', 'الاسم المطلوب'),
              ),
              items: [
                for (final name in TeachingDnsName.values)
                  DropdownMenuItem(
                    value: name,
                    child: Text(name.label, textDirection: TextDirection.ltr),
                  ),
              ],
              onChanged: (name) => setState(() {
                if (name != null) _selected = name;
                _result = null;
              }),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: () =>
                      setState(() => _result = _cache.query(_selected)),
                  child: Text(t('Query', 'استعلم')),
                ),
                OutlinedButton(
                  onPressed: _cache.studioAddress == TeachingDnsCache.newAddress
                      ? null
                      : () => setState(_cache.updateRecord),
                  child: Text(t('Change source record', 'غيّر السجل الأصلي')),
                ),
                OutlinedButton(
                  onPressed: () => setState(() {
                    _cache.advance();
                    _result = null;
                  }),
                  child: Text(t('Advance 10 seconds', 'قدّم الوقت ١٠ ثوانٍ')),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _cache = TeachingDnsCache();
                    _result = null;
                  }),
                  child: Text(
                    t('Reset cache and clock', 'أعد ضبط الذاكرة والوقت'),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('Resolver available', 'خادم الأسماء متاح')),
              value: _cache.resolverOnline,
              onChanged: (value) => setState(() {
                _cache.resolverOnline = value;
                _result = null;
              }),
            ),
            if (answer != null && result != null)
              Semantics(
                liveRegion: true,
                child: Card(
                  child: ListTile(
                    title: Text(answer),
                    subtitle: result.remaining == null
                        ? null
                        : Text(
                            result.fromCache
                                ? t(
                                    'Cached result · expires in ${result.remaining}s',
                                    'نتيجة مخزّنة · تنتهي بعد ${result.remaining} ث',
                                  )
                                : t(
                                    'New result · cache lifetime ${result.remaining}s',
                                    'نتيجة جديدة · صلاحيتها ${result.remaining} ث',
                                  ),
                          ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class RouteSelectionPracticeScreen extends StatefulWidget {
  const RouteSelectionPracticeScreen({super.key, required this.arabic});
  final bool arabic;
  @override
  State<RouteSelectionPracticeScreen> createState() =>
      _RouteSelectionPracticeScreenState();
}

class _RouteSelectionPracticeScreenState
    extends State<RouteSelectionPracticeScreen> {
  var _target = TeachingRouteTarget.specific;
  var _includeTie = false;
  String? _choice;
  bool _checked = false;
  String t(String en, String ar) => widget.arabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final options = TeachingRouteWorksheet.options(_includeTie);
    final winners = TeachingRouteWorksheet.winners(_target, _includeTie);
    final expected = winners.length > 1
        ? TeachingRouteWorksheet.undecidable
        : winners.single.id;
    final correct = _choice == expected;
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t('Route selection practice', 'تمرين اختيار المسار')),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              t(
                'Pick an entry for the destination. Prefer the longest matching prefix. This table does not specify a tie-breaking policy.',
                'اختر مسارًا للوجهة. تُفضَّل أطول بادئة مطابقة، ولا يحدّد الجدول قاعدة لحسم التعادل.',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TeachingRouteTarget>(
              key: const Key('route-dest'),
              isExpanded: true,
              initialValue: _target,
              decoration: InputDecoration(
                labelText: t('Destination', 'الوجهة'),
              ),
              items: [
                for (final target in TeachingRouteTarget.values)
                  DropdownMenuItem(
                    value: target,
                    child: Text(target.label, textDirection: TextDirection.ltr),
                  ),
              ],
              onChanged: (target) => setState(() {
                if (target != null) _target = target;
                _choice = null;
                _checked = false;
              }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                t('Add an equally specific route', 'أضف مسارًا بالطول نفسه'),
              ),
              value: _includeTie,
              onChanged: (value) => setState(() {
                _includeTie = value;
                _choice = null;
                _checked = false;
              }),
            ),
            RadioGroup<String>(
              groupValue: _choice,
              onChanged: (value) => setState(() {
                _choice = value;
                _checked = false;
              }),
              child: Column(
                children: [
                  for (final route in options)
                    RadioListTile<String>(
                      key: ValueKey('route-${route.id}'),
                      contentPadding: EdgeInsets.zero,
                      value: route.id,
                      title: Text(
                        '${route.label} → ${route.nextHop}',
                        textDirection: TextDirection.ltr,
                      ),
                      subtitle: !_checked
                          ? null
                          : Text(
                              !route.matches(_target.address)
                                  ? t(
                                      'Does not match the destination',
                                      'لا يطابق الوجهة',
                                    )
                                  : winners.contains(route)
                                  ? t(
                                      'Longest matching prefix',
                                      'أطول بادئة مطابقة',
                                    )
                                  : t(
                                      'Matches, but its prefix is shorter',
                                      'يطابق الوجهة، لكن بادئته أقصر',
                                    ),
                            ),
                    ),
                  if (_includeTie)
                    RadioListTile<String>(
                      key: const Key('route-undecidable'),
                      contentPadding: EdgeInsets.zero,
                      value: TeachingRouteWorksheet.undecidable,
                      title: Text(
                        t(
                          'No single winner from this table',
                          'لا يكفي الجدول لاختيار مسار واحد',
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _choice == null
                  ? null
                  : () => setState(() => _checked = true),
              child: Text(t('Check my choice', 'تحقّق من اختياري')),
            ),
            if (_checked)
              Semantics(
                liveRegion: true,
                child: Text(
                  correct
                      ? t('Correct.', 'إجابة صحيحة.')
                      : t(
                          'Not quite. Compare the matching prefixes above.',
                          'جرّب مجددًا وقارن البادئات المطابقة أعلاه.',
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
