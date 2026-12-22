import 'package:flutter/material.dart';

import '../services/site_capacity_budget.dart';

class SiteGrowthForecastScreen extends StatefulWidget {
  const SiteGrowthForecastScreen({super.key, required this.rows});
  final List<SiteCapacityBudget> rows;

  @override
  State<SiteGrowthForecastScreen> createState() =>
      _SiteGrowthForecastScreenState();
}

class _SiteGrowthForecastScreenState extends State<SiteGrowthForecastScreen> {
  final _additional = <String, int>{};

  String _t(String en, String ar) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

  String _resource(CapacityResource resource) => switch (resource) {
    CapacityResource.ports => _t('switch ports', 'منافذ التبديل'),
    CapacityResource.addresses => _t(
      'usable addresses',
      'عناوين قابلة للاستخدام',
    ),
  };

  int? _demand(String raw) {
    final value = int.tryParse(
      String.fromCharCodes(
        raw.trim().runes.map((r) {
          if (r >= 0x660 && r <= 0x669) return r - 0x660 + 48;
          if (r >= 0x6f0 && r <= 0x6f9) return r - 0x6f0 + 48;
          return r;
        }),
      ),
    );
    return value != null && value >= 0 && value <= SiteCapacityBudget.maxUnits
        ? value
        : null;
  }

  int? _spare(SiteCapacityBudget budget) {
    final base = budget.result;
    final extra = _additional[budget.identity];
    return base == null || extra == null ? null : base.afterGrowth - extra;
  }

  @override
  Widget build(BuildContext context) {
    final exhausted = widget.rows.where((b) => (_spare(b) ?? 1) <= 0);
    final unknown = widget.rows.where((b) => _spare(b) == null).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(_t('Site growth forecast', 'توقّع التوسّع للمواقع')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            _t(
              'Read-only what-if. Start from each reviewed budget after already committed growth. Enter additional ports and addresses separately; devices do not imply a port count. Blank means unknown. Nothing is saved.',
              'سيناريو للقراءة فقط يبدأ من الميزانية المراجَعة بعد النمو الملتزم به. أدخل المنافذ والعناوين الإضافية كلًا على حدة؛ لا نحسب منفذًا تلقائيًا لكل جهاز. الفراغ يعني غير معروف، ولا يُحفظ شيء.',
            ),
          ),
          if (exhausted.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_t('At capacity or short', 'بلغت السعة أو تجاوزتها')),
            for (final row in exhausted)
              Text('${row.site} · ${_resource(row.resource)}'),
          ],
          Text(
            _t(
              'Unassessed budgets: $unknown',
              'ميزانيات غير مقيَّمة: $unknown',
            ),
          ),
          for (final row in widget.rows) ...[
            const Divider(height: 28),
            Text(
              '${row.site} · ${_resource(row.resource)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (row.result case final result?) ...[
              Text(
                _t(
                  'Reviewed spare after committed growth: ${result.afterGrowth}',
                  'المتبقّي بعد النمو الملتزم به: ${result.afterGrowth}',
                ),
              ),
              TextField(
                key: ValueKey('growth-extra-${row.identity}'),
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: _t(
                    'Additional units in this scenario',
                    'وحدات إضافية في هذا السيناريو',
                  ),
                ),
                onChanged: (raw) => setState(() {
                  final amount = _demand(raw);
                  if (amount == null) {
                    _additional.remove(row.identity);
                  } else {
                    _additional[row.identity] = amount;
                  }
                }),
              ),
              if (_spare(row) case final spare?)
                Text(
                  spare < 0
                      ? _t(
                          'Forecast shortage: ${-spare}',
                          'العجز المتوقّع: ${-spare}',
                        )
                      : _t(
                          'Forecast spare: $spare',
                          'المتبقّي المتوقّع: $spare',
                        ),
                ),
              if (_spare(row) case final spare?)
                Text(
                  _t(
                    'Margin vs reviewed spare goal: ${spare - row.counts[4]!}',
                    'الهامش مقابل الاحتياط المراجَع: ${spare - row.counts[4]!}',
                  ),
                ),
            ] else
              Text(
                _t(
                  'Reviewed budget incomplete; cannot forecast.',
                  'الميزانية المراجَعة غير مكتملة؛ لا يمكن التوقّع.',
                ),
              ),
          ],
        ],
      ),
    );
  }
}
