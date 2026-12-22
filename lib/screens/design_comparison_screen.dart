import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/design_comparison.dart';

class DesignComparisonScreen extends StatefulWidget {
  const DesignComparisonScreen({
    super.key,
    this.currentPlan,
    this.projectScope,
  });
  final String? projectScope;
  final NetworkIntent? currentPlan;

  @override
  State<DesignComparisonScreen> createState() => _DesignComparisonScreenState();
}

class _DesignComparisonScreenState extends State<DesignComparisonScreen> {
  late final _store = DesignComparisonStore(scope: widget.projectScope);
  final _legacy = <DesignSlot, DesignSnapshot>{};
  final _slots = <DesignSlot, DesignSnapshot>{};
  final _broken = <DesignSlot>{};
  var _busy = true;
  String? _from;
  String? _to;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    for (final slot in DesignSlot.values) {
      try {
        final snapshot = await _store.read(slot);
        if (!mounted) return;
        if (snapshot != null) {
          _slots[slot] = snapshot;
        } else if (widget.currentPlan case final NetworkIntent current) {
          final old = await _store.legacyMatch(slot, current);
          if (!mounted) return;
          if (old != null) _legacy[slot] = old;
        }
      } catch (_) {
        if (!mounted) return;
        _broken.add(slot);
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  bool get _ar => Localizations.localeOf(context).languageCode == 'ar';
  String _t(String en, String ar) => _ar ? ar : en;
  String _slot(DesignSlot slot) => slot.name.toUpperCase();

  Future<bool> _confirm(String title, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(
            _t(
              'Only this comparison slot changes. The working plan is unchanged.',
              'يتغير خيار المقارنة فقط. لا يتغير المخطط الحالي.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(_t('Cancel', 'إلغاء')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _copyLegacy(DesignSlot slot) async {
    final old = _legacy[slot];
    if (_busy || old == null || _slots.containsKey(slot)) return;
    if (!await _confirm(
      _t('Copy matching older snapshot?', 'نسخ اللقطة القديمة المطابقة؟'),
      _t('Copy', 'نسخ'),
    ))
      return;
    if (!mounted || _busy || _slots.containsKey(slot)) return;
    setState(() => _busy = true);
    try {
      await _store.save(slot, old);
      if (!mounted) return;
      setState(() {
        _slots[slot] = old;
        _legacy.remove(slot);
      });
    } catch (_) {
      if (mounted) _showError();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(DesignSlot slot) async {
    final active = widget.currentPlan;
    if (_busy || active == null || active.nodes.isEmpty) return;
    final label = _slot(slot);
    if ((_slots.containsKey(slot) || _broken.contains(slot)) &&
        !await _confirm(
          _t('Replace design ' + label + '?', 'استبدال التصميم ' + label + '؟'),
          _t('Replace', 'استبدال'),
        ))
      return;
    if (!mounted || _busy) return;
    setState(() => _busy = true);
    try {
      final value = DesignSnapshot.capture(active);
      await _store.save(slot, value);
      if (!mounted) return;
      setState(() {
        _slots[slot] = value;
        _broken.remove(slot);
        _keepValidEndpoints();
      });
    } catch (_) {
      if (mounted) _showError();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clear(DesignSlot slot) async {
    if (_busy) return;
    final label = _slot(slot);
    if (!await _confirm(
      _t('Clear design ' + label + '?', 'مسح التصميم ' + label + '؟'),
      _t('Clear', 'مسح'),
    ))
      return;
    if (!mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await _store.clear(slot);
      if (!mounted) return;
      setState(() {
        _slots.remove(slot);
        _broken.remove(slot);
        _keepValidEndpoints();
      });
    } catch (_) {
      if (mounted) _showError();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError() => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        _t(
          'Could not update the local comparison slot.',
          'تعذر تحديث خيار المقارنة المحلي.',
        ),
      ),
    ),
  );

  List<String> get _names => {
    for (final snapshot in _slots.values)
      for (final device in snapshot.plan.nodes) device.name,
  }.toList()..sort();

  void _keepValidEndpoints() {
    final names = _names;
    if (!names.contains(_from)) _from = null;
    if (!names.contains(_to)) _to = null;
  }

  Widget _slotCard(DesignSlot slot) {
    final value = _slots[slot];
    final label = _slot(slot);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _t('Design ' + label, 'التصميم ' + label),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            if (value != null) ...[
              Text(
                value.plan.projectName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                MaterialLocalizations.of(
                      context,
                    ).formatShortDate(value.capturedAt.toLocal()) +
                    ' · ' +
                    MaterialLocalizations.of(context).formatTimeOfDay(
                      TimeOfDay.fromDateTime(value.capturedAt.toLocal()),
                    ),
              ),
            ] else
              Text(
                _broken.contains(slot)
                    ? _t(
                        'Snapshot unavailable. Replace or clear it.',
                        'اللقطة غير متاحة. يمكنك استبدالها أو مسحها.',
                      )
                    : _t('No snapshot saved.', 'لا توجد لقطة محفوظة.'),
              ),
            Wrap(
              spacing: 4,
              children: [
                TextButton(
                  key: ValueKey('compare-save-' + slot.name),
                  onPressed:
                      _busy || widget.currentPlan?.nodes.isNotEmpty != true
                      ? null
                      : () => _save(slot),
                  child: Text(
                    _t(
                      'Save current as ' + label,
                      'حفظ الحالي كتصميم ' + label,
                    ),
                  ),
                ),
                if (value == null && _legacy.containsKey(slot))
                  TextButton(
                    onPressed: _busy ? null : () => _copyLegacy(slot),
                    key: ValueKey('compare-migrate-' + slot.name),
                    child: Text(
                      _t('Copy older snapshot', 'نسخ اللقطة القديمة'),
                    ),
                  ),
                if (value != null || _broken.contains(slot))
                  TextButton(
                    key: ValueKey('compare-clear-' + slot.name),
                    onPressed: _busy ? null : () => _clear(slot),
                    child: Text(_t('Clear', 'مسح')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _table(NetworkIntent a, NetworkIntent b) {
    final first = DesignMetrics.read(a);
    final second = DesignMetrics.read(b);
    final kinds = {
      ...first.countsByKind.keys,
      ...second.countsByKind.keys,
    }.toList()..sort();
    final labels = {
      'pc': _t('PCs', 'الحواسيب'),
      'router': _t('Routers', 'الموجّهات'),
      'switch': _t('Switches', 'المحوّلات'),
      'server': _t('Servers', 'الخوادم'),
    };
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(2),
        1: FlexColumnWidth(),
        2: FlexColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        _row(_t('Metric', 'المقياس'), 'A', 'B'),
        _row(
          _t('Total devices', 'إجمالي الأجهزة'),
          first.deviceCount,
          second.deviceCount,
        ),
        for (final kind in kinds)
          _row(
            labels[kind] ?? kind,
            first.countsByKind[kind] ?? 0,
            second.countsByKind[kind] ?? 0,
          ),
        _row(
          _t('Cable links', 'وصلات الشبكة'),
          first.cableCount,
          second.cableCount,
        ),
        _row(
          _t('IPv4 rows recorded', 'سطور IPv4 المسجّلة'),
          first.ipv4Rows,
          second.ipv4Rows,
        ),
        _row(
          _t('Unique IPv4 addresses', 'عناوين IPv4 المميّزة'),
          first.uniqueIpv4Addresses,
          second.uniqueIpv4Addresses,
        ),
        _row(
          _t('Unique IPv4 subnet prefixes', 'بادئات الشبكات الفرعية IPv4'),
          first.uniqueIpv4Subnets,
          second.uniqueIpv4Subnets,
        ),
        if (first.ipv4RowsNotParsed > 0 || second.ipv4RowsNotParsed > 0)
          _row(
            _t('Unparsed IPv4 rows', 'سطور IPv4 غير قابلة للقراءة'),
            first.ipv4RowsNotParsed,
            second.ipv4RowsNotParsed,
          ),
        _row(
          _t('Declared routing', 'التوجيه المعلن'),
          first.routing,
          second.routing,
        ),
      ],
    );
  }

  TableRow _row(String label, Object a, Object b) => TableRow(
    children: [
      for (final value in [label, a, b])
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          child: Text(value.toString()),
        ),
    ],
  );

  Widget _selector(bool from, List<String> names) => DropdownButton<String>(
    key: ValueKey(from ? 'compare-from' : 'compare-to'),
    isExpanded: true,
    value: from ? _from : _to,
    hint: Text(
      from
          ? _t('Source device', 'الجهاز المصدر')
          : _t('Destination device', 'الجهاز الوجهة'),
    ),
    items: [
      for (final name in names)
        DropdownMenuItem(
          value: name,
          child: Text(name, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (name) => setState(() {
      if (from) {
        _from = name;
      } else {
        _to = name;
      }
    }),
  );

  Widget _paths(DesignSnapshot a, DesignSnapshot b) {
    final names = _names;
    final from = _from;
    final to = _to;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _t('Compare a modeled path', 'مقارنة مسار حسب المخطط'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          _t(
            'Choose two device names. This is not a live connection test.',
            'اختر اسمَي جهازين. هذا ليس اختبار اتصال مباشر.',
          ),
        ),
        _selector(true, names),
        _selector(false, names),
        if (from != null && from == to)
          Text(_t('Choose two different devices.', 'اختر جهازين مختلفين.')),
        if (from != null && to != null && from != to)
          for (final (label, snapshot) in [('A', a), ('B', b)])
            _pathCard(label, DesignComparison.path(snapshot.plan, from, to)),
      ],
    );
  }

  Widget _pathCard(String label, DesignPath path) {
    final status = switch (path.status) {
      DesignPathStatus.modeledPass => _t(
        'Modeled path passes',
        'المسار صالح في المخطط',
      ),
      DesignPathStatus.modeledBlock => _t(
        'Modeled path blocked',
        'المسار معطّل في المخطط',
      ),
      DesignPathStatus.unknown => _t(
        'Not enough plan evidence',
        'بيانات المخطط غير كافية',
      ),
      DesignPathStatus.missingEndpoint => _t(
        'Device missing from design',
        'الجهاز غير موجود في التصميم',
      ),
    };
    return ListTile(
      dense: true,
      title: Text(label + ': ' + status),
      subtitle: Text(path.detail),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _slots[DesignSlot.a];
    final b = _slots[DesignSlot.b];
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      appBar: AppBar(title: Text(_t('Compare designs', 'مقارنة التصاميم'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _t(
                'Save a local snapshot to A. Change or open another plan, then save to B. These copies stay on this device until you clear them; they do not change your chat or simulator.',
                'احفظ لقطة محلية في A. عدّل المخطط أو افتح مخططاً آخر ثم احفظه في B. تبقى اللقطات على هذا الجهاز حتى مسحها، ولا تغيّر المحادثة أو المحاكي.',
              ),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (width < 600)
              ...DesignSlot.values.map(_slotCard)
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final slot in DesignSlot.values)
                    Expanded(child: _slotCard(slot)),
                ],
              ),
            if (a != null && b != null) ...[
              _table(a.plan, b.plan),
              const Divider(),
              _paths(a, b),
            ] else
              Text(
                _t(
                  'Save both designs to compare.',
                  'احفظ التصميمين لإجراء المقارنة.',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
