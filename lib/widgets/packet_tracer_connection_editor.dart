import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/packet_tracer/catalog.dart';
import '../services/packet_tracer/hardware_check.dart';

class PacketTracerConnectionEditor extends StatefulWidget {
  final NetworkIntent intent;
  final String a, b;
  final NetLink? existing;
  final ValueChanged<NetLink>? onViewExisting;

  /// The cable the user already picked in the palette toolbar, when the
  /// direct connect could not use it. The popup must open on THAT cable,
  /// not silently substitute another one.
  final String? preferredCableId;
  const PacketTracerConnectionEditor({
    super.key,
    required this.intent,
    required this.a,
    required this.b,
    this.existing,
    this.onViewExisting,
    this.preferredCableId,
  });
  static Future<NetLink?> show(
    BuildContext context, {
    required NetworkIntent intent,
    required String a,
    required String b,
    NetLink? existing,
    ValueChanged<NetLink>? onViewExisting,
    String? preferredCableId,
  }) => showModalBottomSheet<NetLink>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: PacketTracerConnectionEditor(
        intent: intent,
        a: a,
        b: b,
        existing: existing,
        onViewExisting: onViewExisting,
        preferredCableId: preferredCableId,
      ),
    ),
  );
  @override
  State<PacketTracerConnectionEditor> createState() =>
      _PacketTracerConnectionEditorState();
}

class _PacketTracerConnectionEditorState
    extends State<PacketTracerConnectionEditor> {
  late String _cable;
  late final TextEditingController _a, _b;
  String? _error;
  bool _unknownCable = false;
  final _catalog = PacketTracerCatalog.instance;
  @override
  void initState() {
    super.initState();
    final existingCable = _catalog.cable(widget.existing?.cable);
    _unknownCable = existingCable == null;
    _cable = existingCable?.id ?? 'unknown';
    _a = TextEditingController(text: widget.existing?.aIf ?? '');
    _b = TextEditingController(text: widget.existing?.bIf ?? '');
    if (!_unknownCable) {
      if (widget.existing == null) {
        // Default cable, in priority order: the one the user picked in the
        // palette (honoured even when no free port pair fits it yet, so the
        // popup never shows a different cable than the one chosen), then
        // the Packet Tracer rule for this device pair (crossover between
        // two routers/switches/hosts, straight-through otherwise - the
        // same rule wiredLinks applies), then the other copper kind, then
        // any remaining template-backed kind that physically fits.
        final needsCross = NetLink.pairNeedsCrossover(
          node(widget.a).type,
          node(widget.b).type,
        );
        final copperFirst = needsCross ? 'copper-cross' : 'copper';
        final copperSecond = needsCross ? 'copper' : 'copper-cross';
        final forced = widget.preferredCableId;
        final forcedCable = forced != null && forced != 'auto'
            ? _catalog.cable(forced)
            : null;
        final candidates = <String>[
          if (forcedCable != null) forcedCable.id,
          copperFirst,
          copperSecond,
          for (final c in _catalog.cables.where((c) => c.templateAvailable))
            c.id,
        ];
        final tried = <String>{};
        _cable = 'copper';
        for (final id in candidates) {
          if (!tried.add(id)) continue;
          final cable = _catalog.cable(id);
          if (cable == null) continue;
          _cable = id;
          if (forcedCable != null && id == forcedCable.id) break;
          final compatible = ports(widget.a).any(
            (a) => ports(widget.b).any(
              (b) =>
                  cable.mismatch(
                    a,
                    b,
                    modulesA: PtHardwareCheck.installedModules(node(widget.a)),
                    modulesB: PtHardwareCheck.installedModules(node(widget.b)),
                  ) ==
                  null,
            ),
          );
          if (compatible) break;
          _cable = 'copper';
        }
      }
      _defaults();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  NetNode node(String name) =>
      widget.intent.nodes.firstWhere((n) => n.name == name);
  PtDevice? device(String name) => _catalog.device(node(name).model ?? '');
  List<PtPort> ports(String name) {
    final variants = PtHardwareCheck.variantsForNode(node(name));
    final byName = <String, PtPort>{};
    for (final variant in variants) {
      for (final port in variant.ports) {
        byName.putIfAbsent(ptPortName(port.name), () => port);
      }
    }
    return byName.values
        .where((p) => _catalog.cable(_cable)?.accepts(p) ?? false)
        .where((p) => !occupied(name, p.name))
        .toList();
  }

  Iterable<NetLink> consumingLinks(String name, String port) {
    final key = ptPortName(port);
    if (key.isEmpty) return const [];
    return widget.intent.links.where(
      (l) =>
          !identical(l, widget.existing) &&
          ((l.a == name && ptPortName(l.aIf) == key) ||
              (l.b == name && ptPortName(l.bIf) == key)),
    );
  }

  bool occupied(String name, String port) =>
      consumingLinks(name, port).isNotEmpty;

  Widget _portConflicts(String name, String port) {
    final holders = consumingLinks(name, port).toList(growable: false);
    if (holders.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LocalizedLabel.message(
          '{0} / {1} is already in use.',
          'المنفذ {1} على {0} مستخدم بالفعل.',
          ['$name', '$port'],
        ),
        for (final link in holders)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${link.a} / ${link.aIf} → ${link.b} / ${link.bIf}',
              textDirection: TextDirection.ltr,
            ),
            subtitle: Text(
              _catalog.cable(link.cable)?.label ??
                  link.cable ??
                  'Existing cable',
            ),
            trailing: widget.onViewExisting == null
                ? null
                : const Icon(Icons.arrow_forward),
            onTap: widget.onViewExisting == null
                ? null
                : () {
                    final view = widget.onViewExisting!;
                    Navigator.pop(context);
                    Future<void>.microtask(() => view(link));
                  },
          ),
      ],
    );
  }

  void _defaults() {
    for (final pair in [(widget.a, _a), (widget.b, _b)]) {
      final values = ports(pair.$1);
      if (!values.any((p) => ptPortName(p.name) == ptPortName(pair.$2.text))) {
        pair.$2.text = values.firstOrNull?.name ?? '';
      }
    }
  }

  void _save() {
    if (_unknownCable) {
      setState(() => _error = 'Select a known cable type before saving.');
      return;
    }
    if ([node(widget.a), node(widget.b)].any(
      (n) => n.variantKey != null && PtHardwareCheck.variantsForNode(n).isEmpty,
    )) {
      setState(
        () => _error =
            'The pinned hardware is invalid. Select a valid variant before saving.',
      );
      return;
    }
    final cable = _catalog.cable(_cable)!;
    final a = ports(
      widget.a,
    ).where((p) => ptPortName(p.name) == ptPortName(_a.text)).firstOrNull;
    final b = ports(
      widget.b,
    ).where((p) => ptPortName(p.name) == ptPortName(_b.text)).firstOrNull;
    String? error;
    if (_a.text.trim().isEmpty || _b.text.trim().isEmpty) {
      error = 'Select a port at each end.';
    } else if (occupied(widget.a, _a.text) || occupied(widget.b, _b.text)) {
      error = 'A selected port already carries another cable.';
    } else if ((cable.templateAvailable ||
            node(widget.a).variantKey != null ||
            node(widget.b).variantKey != null) &&
        (a == null || b == null)) {
      error =
          'This hardware has no compatible free port. Choose another model or module.';
    } else if (a != null && b != null) {
      error = cable.mismatch(
        a,
        b,
        modulesA: PtHardwareCheck.installedModules(node(widget.a)),
        modulesB: PtHardwareCheck.installedModules(node(widget.b)),
      );
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(
      context,
      NetLink(
        a: widget.a,
        aIf: _a.text.trim(),
        b: widget.b,
        bIf: _b.text.trim(),
        cable: _cable,
        exactPorts: true,
        dce: _cable == 'serial-dte'
            ? 'b'
            : _cable.startsWith('serial')
            ? 'a'
            : null,
      ),
    );
  }

  Widget _portField(String name, TextEditingController controller) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: '$name port',
          hint: LocalizedLabel(
            'Select a compatible port',
            'اختيار منفذ متوافق',
          ),
          suffixIcon: PopupMenuButton<String>(
            tooltip: localizedCopy(
              context,
              'Free compatible ports',
              'المنافذ المتوافقة المتاحة',
            ),
            onSelected: (v) => setState(() => controller.text = v),
            itemBuilder: (_) => [
              for (final port in ports(name))
                PopupMenuItem(value: port.name, child: Text(port.name)),
            ],
            icon: const Icon(Icons.arrow_drop_down),
          ),
        ),
        onChanged: (_) => setState(() => _error = null),
      ),
      _portConflicts(name, controller.text),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final cable = _catalog.cable(_cable);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.a} → ${widget.b}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          const LocalizedLabel(
            'Choose the cable and the exact port at each end.',
            'اختر الكابل وحدد المنفذ في كل طرف.',
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _cable,
            isExpanded: true,
            decoration: const InputDecoration(
              label: LocalizedLabel('Cable type', 'نوع الكابل'),
            ),
            items: [
              if (_unknownCable)
                DropdownMenuItem(
                  value: 'unknown',
                  child: LocalizedLabel.message(
                    'Unknown: {0}',
                    'غير معروف — {0}',
                    ['${widget.existing?.cable}'],
                  ),
                ),
              for (final c in _catalog.cables)
                DropdownMenuItem(value: c.id, child: Text(c.label)),
            ],
            onChanged: (v) => setState(() {
              _cable = v ?? _cable;
              _unknownCable = _cable == 'unknown';
              _error = null;
              if (!_unknownCable) _defaults();
            }),
          ),
          const SizedBox(height: 12),
          _portField(widget.a, _a),
          const SizedBox(height: 12),
          _portField(widget.b, _b),
          const SizedBox(height: 12),
          Text(
            _unknownCable
                ? 'This cable is unknown. Select its type to keep the connection accurate.'
                : cable!.templateAvailable
                ? '${ports(widget.a).length} free compatible ports on ${widget.a}; ${ports(widget.b).length} on ${widget.b}.'
                : 'This cable is understood. You can save the connection in your plan, but building it requires desktop support.',
          ),
          if (_cable.startsWith('serial'))
            LocalizedLabel.message(
              'Clocking (DCE) end: {0}',
              'طرف التوقيت DCE — {0}',
              ['${_cable == 'serial-dte' ? widget.b : widget.a}'],
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.cable),
            label: Text(
              widget.existing == null ? 'Add connection' : 'Save connection',
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
        ],
      ),
    );
  }
}
