import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/site_capacity_budget.dart';
import 'site_growth_forecast_screen.dart';

class SiteCapacityScreen extends StatefulWidget {
  const SiteCapacityScreen({
    super.key,
    required this.scope,
    required this.projectName,
  });

  final String scope;
  final String projectName;

  @override
  State<SiteCapacityScreen> createState() => _SiteCapacityScreenState();
}

class _SiteCapacityScreenState extends State<SiteCapacityScreen> {
  List<SiteCapacityBudget>? _budgets;
  bool _readError = false;
  bool _writing = false;

  bool get _ar => Localizations.localeOf(context).languageCode == 'ar';
  String _t(String en, String ar) => _ar ? ar : en;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await SiteCapacityStore.read(widget.scope);
      if (mounted) {
        setState(() {
          _readError = false;
          _budgets = rows;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _readError = true);
    }
  }

  String _resource(CapacityResource resource) => switch (resource) {
    CapacityResource.ports => _t('Data switch ports', 'منافذ المحوّل للبيانات'),
    CapacityResource.addresses => _t(
      'Usable host addresses',
      'عناوين الأجهزة القابلة للاستخدام',
    ),
  };

  Future<void> _save(List<SiteCapacityBudget> rows) async {
    setState(() => _writing = true);
    try {
      await SiteCapacityStore.save(widget.scope, rows);
      if (mounted) setState(() => _budgets = rows);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _t(
                'Could not save. Existing budgets were kept.',
                'تعذر الحفظ. بقيت الميزانيات السابقة.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _edit([SiteCapacityBudget? previous]) async {
    final existing = _budgets!;
    final updated = await Navigator.of(context).push<SiteCapacityBudget>(
      MaterialPageRoute(
        builder: (_) => _CapacityForm(
          previous: previous,
          existing: existing
              .where((b) => b.identity != previous?.identity)
              .map((b) => b.identity)
              .toSet(),
        ),
      ),
    );
    if (!mounted || updated == null) return;
    await _save([
      for (final b in existing)
        if (b.identity == previous?.identity) updated else b,
      if (previous == null) updated,
    ]);
  }

  Future<void> _remove(SiteCapacityBudget budget) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_t('Remove this budget?', 'هل تحذف هذه الميزانية؟')),
        content: Text(budget.site),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_t('Cancel', 'إلغاء')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_t('Remove', 'حذف')),
          ),
        ],
      ),
    );
    if (mounted && accepted == true) {
      await _save(
        _budgets!.where((b) => b.identity != budget.identity).toList(),
      );
    }
  }

  Widget _item(SiteCapacityBudget budget) {
    final info = budget.result;
    final date = MaterialLocalizations.of(
      context,
    ).formatShortDate(budget.reviewed);
    final material = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(budget.site, style: Theme.of(context).textTheme.titleMedium),
            Text(_resource(budget.resource)),
            Text(_t('Reviewed $date', 'تاريخ المراجعة $date')),
            const SizedBox(height: 8),
            if (info == null)
              Text(
                _t(
                  'Unknown: one or more counts are unconfirmed.',
                  'غير معلوم: لم تؤكّد كل الأعداد.',
                ),
              )
            else ...[
              Text(
                info.now < 0
                    ? _t('Already over capacity', 'تجاوزت السعة الحالية')
                    : info.margin < 0
                    ? _t('Projected shortfall', 'عجز متوقع')
                    : _t('Meets spare target', 'تحقق الاحتياطي المطلوب'),
                style: TextStyle(
                  color: info.margin < 0 ? material.error : material.primary,
                ),
              ),
              Text(_t('Free now: ${info.now}', 'المتاح الآن: ${info.now}')),
              Text(
                _t(
                  'After growth: ${info.afterGrowth}',
                  'بعد النمو: ${info.afterGrowth}',
                ),
              ),
              Text(
                _t(
                  'Margin vs target: ${info.margin}',
                  'الهامش عن الهدف: ${info.margin}',
                ),
              ),
            ],
            Wrap(
              children: [
                TextButton(
                  onPressed: _writing ? null : () => _edit(budget),
                  child: Text(_t('Edit', 'تعديل')),
                ),
                TextButton(
                  onPressed: _writing ? null : () => _remove(budget),
                  child: Text(_t('Remove', 'حذف')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _budgets;
    return Scaffold(
      appBar: AppBar(
        title: Text(_t('Site capacity', 'سعة المواقع')),
        actions: [
          if (rows != null && rows.isNotEmpty && !_readError)
            IconButton(
              tooltip: _t('Site growth forecast', 'توقّع التوسّع للمواقع'),
              icon: const Icon(Icons.trending_up),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) =>
                      SiteGrowthForecastScreen(rows: List.unmodifiable(rows)),
                ),
              ),
            ),
        ],
      ),
      body: _readError
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _t(
                      'Could not read local budgets.',
                      'تعذرت قراءة الميزانيات المحلية.',
                    ),
                  ),
                  TextButton(
                    onPressed: _load,
                    child: Text(_t('Retry', 'إعادة المحاولة')),
                  ),
                ],
              ),
            )
          : rows == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  widget.projectName,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  _t(
                    'Local planning only. Nothing is measured or applied to the topology.',
                    'للتخطيط المحلي فقط. لا يجرى قياس ولا يطبّق أي تغيير على المخطط.',
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    key: const Key('site-capacity-add'),
                    onPressed:
                        _writing || rows.length >= SiteCapacityStore.maxRows
                        ? null
                        : _edit,
                    icon: const Icon(Icons.add),
                    label: Text(_t('Add site budget', 'أضف ميزانية موقع')),
                  ),
                ),
                if (rows.isEmpty)
                  Text(
                    _t(
                      'No budgets yet. Add a site and confirm its counts.',
                      'لا توجد ميزانيات بعد. أضف موقعاً وأكّد أعداده.',
                    ),
                  ),
                for (final budget in rows) _item(budget),
              ],
            ),
    );
  }
}

class _CapacityForm extends StatefulWidget {
  const _CapacityForm({required this.previous, required this.existing});

  final SiteCapacityBudget? previous;
  final Set<String> existing;

  @override
  State<_CapacityForm> createState() => _CapacityFormState();
}

class _CapacityFormState extends State<_CapacityForm> {
  final _form = GlobalKey<FormState>();
  late final _site = TextEditingController(text: widget.previous?.site ?? '');
  late final _fields = List.generate(
    5,
    (i) => TextEditingController(
      text: widget.previous?.counts[i]?.toString() ?? '',
    ),
  );
  late var _resource = widget.previous?.resource ?? CapacityResource.ports;

  String _t(String en, String ar) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

  String _ascii(String value) =>
      value.replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (m) {
        final code = m[0]!.codeUnitAt(0);
        return (code - (code >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      });

  @override
  void dispose() {
    _site.dispose();
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  void _confirm() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      SiteCapacityBudget(
        _site.text.trim(),
        _resource,
        List.unmodifiable(
          _fields.map((f) => int.tryParse(_ascii(f.text.trim()))),
        ),
        DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final labels = [
      _t('Total usable capacity', 'إجمالي السعة القابلة للاستخدام'),
      _t('Already in use', 'المستخدم حالياً'),
      _t('Reserved but not in use', 'محجوز وغير مستخدم'),
      _t('Additional committed growth', 'النمو الإضافي الملتزم به'),
      _t('Desired spare after growth', 'الاحتياطي المطلوب بعد النمو'),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(_t('Site budget', 'ميزانية الموقع'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _site,
              maxLength: 80,
              key: const Key('site-capacity-name'),
              decoration: InputDecoration(
                labelText: _t('Site name', 'اسم الموقع'),
              ),
              validator: (raw) {
                final site = raw?.trim() ?? '';
                if (site.isEmpty) {
                  return _t('Enter a site name.', 'أدخل اسم الموقع.');
                }
                if (widget.existing.contains(
                  '${site.toLowerCase()}:${_resource.name}',
                )) {
                  return _t(
                    'This resource already has a budget for this site.',
                    'توجد ميزانية لهذا المورد في الموقع.',
                  );
                }
                return null;
              },
            ),
            DropdownButtonFormField<CapacityResource>(
              initialValue: _resource,
              decoration: InputDecoration(labelText: _t('Resource', 'المورد')),
              onChanged: (value) {
                if (value != null) setState(() => _resource = value);
              },
              items: [
                DropdownMenuItem(
                  value: CapacityResource.ports,
                  child: Text(
                    _t('Data switch ports', 'منافذ المحوّل للبيانات'),
                  ),
                ),
                DropdownMenuItem(
                  value: CapacityResource.addresses,
                  child: Text(
                    _t(
                      'Usable host addresses',
                      'عناوين الأجهزة القابلة للاستخدام',
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                _t(
                  'Leave unknown counts blank. Count each unit once; do not include reserved units again in growth. Omit unusable units from the total.',
                  'اترك الأعداد المجهولة فارغة. احسب كل وحدة مرة واحدة ولا تعد المحجوز ضمن النمو. لا تدرج الوحدات غير القابلة للاستخدام في الإجمالي.',
                ),
              ),
            ),
            for (var i = 0; i < labels.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextFormField(
                  key: Key('site-capacity-count-$i'),
                  controller: _fields[i],
                  decoration: InputDecoration(labelText: labels[i]),
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹]')),
                    LengthLimitingTextInputFormatter(8),
                  ],
                  validator: (raw) {
                    if (raw == null || raw.trim().isEmpty) return null;
                    final n = int.tryParse(_ascii(raw.trim()));
                    return n == null || n < 0 || n > SiteCapacityBudget.maxUnits
                        ? _t(
                            'Enter a whole number up to 16,777,216.',
                            'أدخل عدداً صحيحاً لا يتجاوز ١٦٧٧٧٢١٦.',
                          )
                        : null;
                  },
                ),
              ),
            FilledButton(
              key: const Key('site-capacity-confirm'),
              onPressed: _confirm,
              child: Text(
                _t('Confirm and save counts', 'أكّد الأعداد واحفظها'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
