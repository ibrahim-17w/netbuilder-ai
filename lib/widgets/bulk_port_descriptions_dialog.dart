import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import '../services/packet_tracer/catalog.dart';

typedef _Port = ({String device, String name});

class BulkPortDescriptionsDialog extends StatefulWidget {
  const BulkPortDescriptionsDialog({
    super.key,
    required this.plan,
    this.devices = const {},
  });
  final NetworkIntent plan;
  final Set<String> devices;
  @override
  State<BulkPortDescriptionsDialog> createState() =>
      _BulkPortDescriptionsDialogState();
}

class _BulkPortDescriptionsDialogState
    extends State<BulkPortDescriptionsDialog> {
  final _pattern = TextEditingController(text: '{device} {port}');
  final _selected = <_Port>{};
  final _ports = <(String, String), _Port>{};
  NetworkIntent? _preview;
  List<String> _lines = [];
  String _error = '';

  @override
  void initState() {
    super.initState();
    final live = widget.plan.nodes.map((n) => n.name).toSet();
    void add(String device, String iface) {
      if (!live.contains(device) ||
          (widget.devices.isNotEmpty && !widget.devices.contains(device)) ||
          iface.trim().isEmpty) {
        return;
      }
      _ports.putIfAbsent((
        device,
        ptPortName(iface),
      ), () => (device: device, name: iface));
    }

    for (final row in widget.plan.interfaces) {
      add(row.device, row.iface);
    }
    for (final row in widget.plan.addressing) {
      add(row.node, row.iface);
    }
    for (final link in widget.plan.wiredLinks) {
      add(link.a, link.aIf);
      add(link.b, link.bIf);
    }
  }

  @override
  void dispose() {
    _pattern.dispose();
    super.dispose();
  }

  void _clear() {
    _preview = null;
    _lines = [];
    _error = '';
  }

  void _review() {
    _clear();
    if (_selected.isEmpty) {
      _error = 'Select at least one modeled port.';
      return;
    }
    final chosen = _ports.values.where(_selected.contains).toList();
    final keys = {for (final p in chosen) (p.device, ptPortName(p.name))};
    final proposed = <(String, String), InterfaceConfig>{};
    final taken = <String>{
      for (final row in widget.plan.interfaces)
        if (row.description?.trim().isNotEmpty == true &&
            !keys.contains((row.device, ptPortName(row.iface))))
          row.description!.trim().toLowerCase(),
    };
    for (var i = 0; i < chosen.length; i++) {
      final port = chosen[i];
      final key = (port.device, ptPortName(port.name));
      final label = _pattern.text
          .replaceAll('{device}', port.device)
          .replaceAll('{port}', port.name)
          .replaceAll('{n}', '${i + 1}')
          .trim();
      if (label.length > 80 ||
          label.contains('{') ||
          label.contains('}') ||
          !RegExp(r'^[A-Za-z0-9 _./:-]+$').hasMatch(label)) {
        _error =
            'Use 1-80 letters, digits, spaces or _./:-; tokens: {device}, {port}, {n}.';
        return;
      }
      if (!taken.add(label.toLowerCase())) {
        _error = 'Duplicate description: $label. Nothing will change.';
        return;
      }
      final old = widget.plan.interfaces
          .where(
            (r) => r.device == port.device && ptPortName(r.iface) == key.$2,
          )
          .toList();
      if (old.length > 1) {
        _error =
            'Multiple settings target ${port.device} ${port.name}. Nothing will change.';
        return;
      }
      if (old.firstOrNull?.description == label) continue;
      proposed[key] =
          (old.firstOrNull ??
                  InterfaceConfig(device: port.device, iface: port.name))
              .copyWith(description: label);
      _lines.add(
        '${port.device} ${port.name}: ${old.firstOrNull?.description ?? "none"} → $label',
      );
    }
    if (proposed.isEmpty) {
      _error = 'Nothing changed.';
      return;
    }
    final updated = <InterfaceConfig>[];
    for (final row in widget.plan.interfaces) {
      updated.add(proposed.remove((row.device, ptPortName(row.iface))) ?? row);
    }
    updated.addAll(proposed.values);
    _preview = widget.plan.copyWith(interfaces: updated);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Bulk port descriptions'),
    content: SizedBox(
      width: 470,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Labels only. This does not rename hardware ports or change cables, VLANs or addressing.',
          ),
          TextField(
            controller: _pattern,
            onChanged: (_) => setState(_clear),
            decoration: const InputDecoration(
              labelText: 'Description template',
            ),
          ),
          if (_ports.isEmpty)
            const Text('No modeled interfaces in this selection.'),
          SizedBox(
            height: 180,
            child: ListView(
              children: [
                for (final p in _ports.values)
                  CheckboxListTile(
                    title: Text('${p.device} ${p.name}'),
                    value: _selected.contains(p),
                    onChanged: (value) => setState(() {
                      if (value == true) {
                        _selected.add(p);
                      } else {
                        _selected.remove(p);
                      }
                      _clear();
                    }),
                  ),
              ],
            ),
          ),
          if (_error.isNotEmpty) Text(_error),
          if (_preview != null) ...[
            Text('${_lines.length} port descriptions to change'),
            for (final line in _lines) Text(line),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      OutlinedButton(
        onPressed: () => setState(_review),
        child: const Text('Preview descriptions'),
      ),
      FilledButton(
        onPressed: _preview == null
            ? null
            : () => Navigator.pop(context, _preview),
        child: const Text('Apply descriptions'),
      ),
    ],
  );
}
