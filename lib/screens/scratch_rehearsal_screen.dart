import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import '../services/local_rehearsal.dart';

class ScratchRehearsalScreen extends StatefulWidget {
  const ScratchRehearsalScreen({super.key, required this.original});

  final NetworkIntent original;

  @override
  State<ScratchRehearsalScreen> createState() => _ScratchRehearsalScreenState();
}

class _ScratchRehearsalScreenState extends State<ScratchRehearsalScreen> {
  late final _scratch = LocalRehearsal(
    widget.original,
    copy: (plan) => NetworkIntent.fromJson(
      jsonDecode(jsonEncode(plan.toJson())) as Map<String, dynamic>,
    ),
  );
  bool _changed = false;
  bool _exiting = false;

  String _t(String en, String ar) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

  Future<void> _leave() async {
    if (_exiting) return;
    _exiting = true;
    final confirm =
        !_changed ||
        await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: Text(_t('Discard rehearsal?', 'التخلّي عن التمرين؟')),
                content: Text(
                  _t(
                    'Scratch edits and checkpoints will be discarded. The original plan will not change.',
                    'ستُحذف تعديلات النسخة المؤقتة ونقاطها المرجعية. لن تتغير الخطة الأصلية.',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: Text(_t('Keep rehearsing', 'متابعة التمرين')),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: Text(_t('Discard rehearsal', 'التخلّي عن التمرين')),
                  ),
                ],
              ),
            ) ==
            true;
    if (!mounted) return;
    _exiting = false;
    if (confirm) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _scratch.discard();
    super.dispose();
  }

  Future<void> _checkpoint() async {
    var label = '';
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(_t('Name this checkpoint', 'سمِّ هذه النقطة المرجعية')),
        content: TextField(
          autofocus: true,
          maxLength: 80,
          onChanged: (value) => label = value,
          onSubmitted: (_) {
            if (label.trim().isNotEmpty) Navigator.pop(c, label);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(_t('Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () {
              if (label.trim().isNotEmpty) Navigator.pop(c, label);
            },
            child: Text(_t('Save checkpoint', 'حفظ النقطة المرجعية')),
          ),
        ],
      ),
    );
    if (!mounted || name == null) return;
    setState(() {
      _scratch.addCheckpoint(name);
      _changed = true;
    });
  }

  void _setShutdown(String device, String port, bool shutdown) {
    setState(() {
      _scratch.edit((p) {
        final list = [...p.interfaces];
        final i = list.indexWhere(
          (item) => item.device == device && item.iface == port,
        );
        if (i < 0) {
          list.add(
            InterfaceConfig(device: device, iface: port, shutdown: shutdown),
          );
        } else {
          list[i] = list[i].copyWith(shutdown: shutdown);
        }
        return p.copyWith(interfaces: list);
      });
      _changed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final plan = _scratch.working;
    final ports = <(String, String)>{
      for (final port in plan.interfaces) (port.device, port.iface),
      for (final port in plan.addressing) (port.node, port.iface),
      for (final cable in plan.links) ...[
        (cable.a, cable.aIf),
        (cable.b, cable.bIf),
      ],
    }.where((p) => p.$1.isNotEmpty && p.$2.isNotEmpty);
    final configured = <(String, String), bool?>{
      for (final port in plan.interfaces)
        (port.device, port.iface): port.shutdown,
    };
    final checkpoints = _scratch.checkpoints;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('Scratch rehearsal', 'تمرين على نسخة مؤقتة')),
          leading: BackButton(onPressed: _leave),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _t(
                'Practice changing planned port state. This temporary workspace does not save to the original, control simulators, or verify reachability.',
                'تدرّب على تغيير حالة المنافذ المخططة. لا تحفظ هذه النسخة في الأصل، ولا تتحكم بالمحاكيات، ولا تتحقق من قابلية الوصول.',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: checkpoints.length >= 20 ? null : _checkpoint,
                  child: Text(_t('Add checkpoint', 'إضافة نقطة مرجعية')),
                ),
                OutlinedButton(
                  onPressed: !_changed
                      ? null
                      : () => setState(_scratch.resetToStart),
                  child: Text(
                    _t('Restore starting state', 'استعادة الحالة الابتدائية'),
                  ),
                ),
                TextButton(
                  onPressed: _leave,
                  child: Text(_t('Discard rehearsal', 'التخلّي عن التمرين')),
                ),
              ],
            ),
            for (final checkpoint in checkpoints)
              ListTile(
                leading: Text('${checkpoint.id}'),
                title: Text(checkpoint.name),
                trailing: TextButton(
                  onPressed: () =>
                      setState(() => _scratch.restore(checkpoint.id)),
                  child: Text(_t('Restore', 'استعادة')),
                ),
              ),
            const Divider(),
            if (ports.isEmpty)
              Text(
                _t(
                  'No modeled interfaces in this plan.',
                  'لا توجد واجهات ممثلة في هذه الخطة.',
                ),
              ),
            for (final port in ports)
              ListTile(
                title: Text(
                  '${port.$1} · ${port.$2}',
                  textDirection: TextDirection.ltr,
                ),
                subtitle: Text(switch (configured[port]) {
                  true => _t('Planned down', 'مخطط: معطّل'),
                  false => _t('Planned up', 'مخطط: مفعّل'),
                  null => _t('Not specified', 'غير محدد'),
                }),
                trailing: TextButton(
                  onPressed: () =>
                      _setShutdown(port.$1, port.$2, configured[port] != true),
                  child: Text(
                    configured[port] == true
                        ? _t('Plan up', 'تخطيط التفعيل')
                        : _t('Plan down', 'تخطيط التعطيل'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
