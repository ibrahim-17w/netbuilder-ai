import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/modeled_flow_comparison.dart';
import '../widgets/modeled_flow_result.dart';

class ModeledWhatIfScreen extends StatefulWidget {
  const ModeledWhatIfScreen({super.key, required this.plan});
  final NetworkIntent plan;
  @override
  State<ModeledWhatIfScreen> createState() => _ModeledWhatIfScreenState();
}

class _ModeledWhatIfScreenState extends State<ModeledWhatIfScreen> {
  String? _from, _to, _device;
  int? _cable;
  bool _deviceMode = false;
  bool _restore = false;

  Widget _field<T>(
    String label,
    T? value,
    Iterable<DropdownMenuItem<T>> choices,
    ValueChanged<T?> changed,
  ) => DropdownButtonFormField<T>(
    key: ValueKey('$label:$value'),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: choices.toList(),
    onChanged: changed,
  );
  DropdownMenuItem<T> _item<T>(T value, String label) => DropdownMenuItem<T>(
    value: value,
    child: Text(label, overflow: TextOverflow.ellipsis),
  );

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final devices = plan.nodes.map((n) => n.name).toSet().toList()..sort();
    final from = _from, to = _to;
    final scratch = _deviceMode
        ? (_device == null
              ? null
              : ModeledFlowComparison.withoutDevice(plan, _device!))
        : (_cable == null
              ? null
              : ModeledFlowComparison.withoutCable(plan, _cable!));
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedLabel(
          'Modeled path what-if',
          'محاكاة تغييرات المسار',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const LocalizedLabel(
            'Compare the same flow before and after masking one cable or device. This scratch test does not change or save your plan, send packets, or contact a simulator.',
            'قارن التدفق نفسه قبل تعطيل كابل أو جهاز وبعده. لن تتغير الخطة أو تُحفظ ولن تُرسل حزم أو يُتصل بمحاكي.',
          ),
          _field(
            'Flow source',
            from,
            devices.map((n) => _item(n, n)),
            (value) => setState(() => _from = value),
          ),
          _field(
            'Flow destination',
            to,
            devices.map((n) => _item(n, n)),
            (value) => setState(() => _to = value),
          ),
          _field(
            'Mask type',
            _deviceMode,
            [_item(false, 'One cable'), _item(true, 'One device')],
            (value) => setState(() => _deviceMode = value ?? false),
          ),
          if (_deviceMode)
            _field(
              'Device to mask',
              _device,
              devices.map((n) => _item(n, n)),
              (value) => setState(() => _device = value),
            )
          else
            _field(
              'Cable to mask',
              _cable,
              [
                for (final (i, link) in plan.links.indexed)
                  _item(
                    i,
                    '${i + 1}. ${link.a} ${link.aIf} ↔ ${link.b} ${link.bIf}',
                  ),
              ],
              (value) => setState(() {
                _cable = value;
                _restore = false;
              }),
            ),
          if (!_deviceMode && _cable != null)
            SwitchListTile(
              title: const LocalizedLabel(
                'Restore selected cable on scratch copy',
                'استعادة الكابل المحدد في نسخة مؤقتة',
              ),
              subtitle: const LocalizedLabel(
                'Compare the masked path with the restored plan; this does not measure protocol convergence.',
                'قارن المسار بعد التعطيل بالمخطط المستعاد. لا يقيس ذلك زمن تقارب البروتوكول.',
              ),
              value: _restore,
              onChanged: (v) => setState(() => _restore = v),
            ),
          if (from != null && to != null && from == to)
            const LocalizedLabel(
              'Choose two different flow endpoints.',
              'اختر طرفين مختلفين لتدفق البيانات.',
            ),
          if (scratch != null && from != null && to != null && from != to)
            ModeledFlowResult(
              result: !_deviceMode && _restore
                  ? ModeledFlowComparison.run(scratch, plan, from, to)
                  : ModeledFlowComparison.run(plan, scratch, from, to),
              beforeLabel: !_deviceMode && _restore ? 'Masked' : 'Original',
              afterLabel: !_deviceMode && _restore ? 'Restored' : 'Masked',
            ),
        ],
      ),
    );
  }
}
