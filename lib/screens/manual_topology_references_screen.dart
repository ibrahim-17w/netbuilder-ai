import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/network_intent.dart';
import '../services/file_dialogs.dart';
import '../services/manual_topology_references.dart';
import '../services/topology_draft_store.dart';

class DeviceCommandReferenceScreen extends StatefulWidget {
  const DeviceCommandReferenceScreen({
    super.key,
    required this.plan,
    required this.device,
  });
  final NetworkIntent plan;
  final NetNode device;

  @override
  State<DeviceCommandReferenceScreen> createState() =>
      _DeviceCommandReferenceScreenState();
}

class _DeviceCommandReferenceScreenState
    extends State<DeviceCommandReferenceScreen> {
  String? _port;
  String _command = '';

  @override
  Widget build(BuildContext context) {
    final name = widget.device.name;
    final ports = <String>{
      for (final row in widget.plan.addressing)
        if (row.node == name && row.iface.trim().isNotEmpty) row.iface,
      for (final row in widget.plan.interfaces)
        if (row.device == name && row.iface.trim().isNotEmpty) row.iface,
      for (final link in widget.plan.links) ...[
        if (link.a == name && link.aIf.trim().isNotEmpty) link.aIf,
        if (link.b == name && link.bIf.trim().isNotEmpty) link.bIf,
      ],
    }.toList()..sort();
    final commands = PacketTracerCommandReference.forDevice(
      widget.device,
      port: _port,
    );
    final filtered = commands
        .where((r) => r.syntax.toLowerCase().contains(_command))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Packet Tracer command reference')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            [
              name,
              widget.device.type,
              if (widget.device.model != null) widget.device.model!,
            ].join(' | '),
          ),
          const Text(
            'Offline NetBuilder reference for Packet Tracer-style syntax. Only the modeled, read-only examples are listed. An omitted command is unverified here, not necessarily unsupported by Packet Tracer or real hardware. Nothing is run.',
          ),
          if (ports.isNotEmpty)
            DropdownButton<String>(
              isExpanded: true,
              value: _port ?? '',
              items: [
                const DropdownMenuItem(
                  value: '',
                  child: Text('Device-wide commands'),
                ),
                for (final p in ports)
                  DropdownMenuItem(value: p, child: Text(p)),
              ],
              onChanged: (choice) =>
                  setState(() => _port = choice == '' ? null : choice),
            ),
          TextField(
            decoration: const InputDecoration(labelText: 'Find a command'),
            textDirection: TextDirection.ltr,
            onChanged: (typed) => setState(
              () => _command = typed.trim().toLowerCase().replaceAll(
                RegExp(r'\s+'),
                ' ',
              ),
            ),
          ),
          if (commands.isEmpty)
            const ListTile(
              title: Text('Device CLI profile unverified'),
              subtitle: Text(
                'This reference does not infer commands from a different device type.',
              ),
            )
          else if (filtered.isEmpty)
            const ListTile(
              title: Text('Command not verified for this view'),
              subtitle: Text(
                'Check spelling, device profile, interface, or command mode.',
              ),
            ),
          for (final row in filtered)
            ListTile(
              title: Text(row.syntax, textDirection: TextDirection.ltr),
              subtitle: Text(row.mode + ' | ' + row.purpose),
            ),
        ],
      ),
    );
  }
}

class PhysicalCableChecklistScreen extends StatefulWidget {
  const PhysicalCableChecklistScreen({
    super.key,
    required this.plan,
    this.projectScope,
  });
  final NetworkIntent plan;
  final String? projectScope;

  @override
  State<PhysicalCableChecklistScreen> createState() =>
      _PhysicalCableChecklistScreenState();
}

class _PhysicalCableChecklistScreenState
    extends State<PhysicalCableChecklistScreen> {
  late final _checklist = PhysicalCableChecklist.fromPlan(widget.plan);
  String? get _storageKey => widget.projectScope == null
      ? null
      : 'physical_cables_v1.' +
            LocalProjectScope.storageKey(widget.projectScope!);
  SharedPreferences? _prefs;
  final _marked = <String>{};
  bool _changed = false;
  bool _busy = true;
  bool _savingFile = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final key = _storageKey;
      if (key == null) return;
      _prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(_prefs!.getString(key) ?? '{}');
      if (saved is Map && saved['revision'] == _checklist.revision) {
        final marks = saved['marks'];
        if (marks is List) {
          final allowed = marks.whereType<String>().toSet();
          _marked.addAll(
            _checklist.rows
                .where((r) => r.markable && allowed.contains(r.id))
                .map((r) => r.id),
          );
        }
      } else if (saved is Map && saved.containsKey('revision')) {
        _changed = true;
        if (!await _persist()) throw StateError('Could not persist revision');
      }
    } catch (_) {
      if (mounted) _message('Could not restore previous cable marks.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _persist() async {
    final key = _storageKey;
    if (key == null) return true;
    return await _prefs?.setString(
          key,
          jsonEncode({
            'revision': _checklist.revision,
            'marks': _marked.toList(),
          }),
        ) ??
        false;
  }

  Future<void> _mark(String id, bool checked) async {
    final prior = _marked.contains(id);
    setState(() {
      _busy = true;
      if (checked) {
        _marked.add(id);
      } else {
        _marked.remove(id);
      }
    });
    try {
      if (!await _persist()) throw StateError('Could not store mark');
    } catch (_) {
      if (mounted) {
        setState(() {
          if (prior) {
            _marked.add(id);
          } else {
            _marked.remove(id);
          }
        });
        _message('Could not save cable mark.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _savePrintable() async {
    setState(() => _savingFile = true);
    try {
      final uri = await FileDialogs.instance.saveFile(
        fileName: 'physical-cable-checklist.html',
        mimeType: 'text/html',
        bytes: Uint8List.fromList(
          utf8.encode(_checklist.printable(widget.plan.projectName, _marked)),
        ),
      );
      if (mounted && uri != null)
        _message('Checklist saved. Open it and use Print.');
    } catch (_) {
      if (mounted) _message('Could not save the printable checklist.');
    } finally {
      if (mounted) setState(() => _savingFile = false);
    }
  }

  String _endpoint(CableEndpoint e) =>
      e.device + ' / ' + (e.port.isEmpty ? 'port unknown' : e.port);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Physical cable checklist'),
      actions: [
        IconButton(
          tooltip: 'Save printable checklist',
          icon: const Icon(Icons.print_outlined),
          onPressed: _busy || _savingFile ? null : _savePrintable,
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text('Physical revision ' + _checklist.revision.substring(0, 12)),
        const Text(
          'Manual check-off only. Nothing in the simulator is read or changed. Verify the endpoint names and cable first.',
        ),
        if (_storageKey == null)
          const Text(
            'This temporary plan has no saved project scope. Marks last only on this screen.',
          ),
        if (_changed)
          const Text(
            'Cable mapping or hardware changed; prior revision marks were cleared.',
          ),
        if (_checklist.rows.isEmpty)
          const ListTile(title: Text('No planned physical cables')),
        for (final (i, r) in _checklist.rows.indexed)
          CheckboxListTile(
            key: ValueKey('cable-check-$i'),
            value: _marked.contains(r.id),
            onChanged: !_busy && r.markable
                ? (checked) => _mark(r.id, checked == true)
                : null,
            title: Text(
              (i + 1).toString() +
                  '. ' +
                  _endpoint(r.first) +
                  ' → ' +
                  _endpoint(r.second),
              textDirection: TextDirection.ltr,
            ),
            subtitle: Text(
              r.cable +
                  (r.clockDevice == null ? '' : ' | DCE: ' + r.clockDevice!) +
                  (r.markable ? '' : ' | Confirm mapping first'),
            ),
          ),
      ],
    ),
  );
}
