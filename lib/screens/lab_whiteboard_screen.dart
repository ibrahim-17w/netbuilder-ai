import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/network_intent.dart';
import '../services/labs/graded_lab_catalog.dart';
import '../services/labs/lab_evidence.dart';
import '../services/pkt/on_device_pkt_builder.dart';
import '../widgets/topology_canvas.dart';

/// Practice-only drawing. References contain pictures of hardware and cables,
/// not configuration. The scratch model is never handed to the lab grader,
/// plan editor, draft store, file tools, or a simulator.
class LabWhiteboardScreen extends StatefulWidget {
  final GradedLab lab;
  final bool arabic;

  const LabWhiteboardScreen({
    super.key,
    required this.lab,
    required this.arabic,
  });

  static bool supports(GradedLab lab) =>
      lab.hasStarter ||
      lab.id == 'labs-campus-vlan-build' ||
      FieldLabScenario.byId(lab.id) != null;

  @override
  State<LabWhiteboardScreen> createState() => _LabWhiteboardScreenState();
}

class _LabWhiteboardScreenState extends State<LabWhiteboardScreen> {
  static const _kinds = ['router', 'switch', 'pc', 'server', 'wireless'];
  static const _prefix = {
    'router': 'R',
    'switch': 'SW',
    'pc': 'PC',
    'server': 'SRV',
    'wireless': 'AP',
  };
  late final Future<NetworkIntent?> _reference;
  NetworkIntent _scratch = const NetworkIntent(
    projectName: 'Whiteboard',
    routing: 'none',
  );
  int _tab = 1;
  String? _selected;
  String? _wireFrom;
  String? _notice;
  int _revision = 0;

  String _t(String en, String ar) => widget.arabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _reference = _loadReference(widget.lab);
  }

  static Future<NetworkIntent?> _loadReference(GradedLab lab) async {
    final local = lab.id == 'labs-campus-vlan-build'
        ? GradedLabCatalog.campusVlanReferencePlan
        : FieldLabScenario.byId(lab.id)?.topology;
    Iterable<NetNode> nodes;
    Iterable<NetLink> links;
    if (local != null) {
      nodes = local.nodes;
      links = local.links;
    } else {
      final path = lab.starterAsset;
      if (path == null) return null;
      final data = await rootBundle.load(path);
      final evidence = LabEvidence.fromAudit(
        await OnDevicePktBuilder.auditReportInBackground(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          includeConfigs: false,
        ),
      );
      if (!evidence.decoded || evidence.devices.isEmpty) return null;
      nodes = evidence.devices.map(
        (device) =>
            NetNode(name: device.name, type: device.type, model: device.model),
      );
      links = evidence.links.map(
        (link) => NetLink(
          a: link.a,
          b: link.b,
          aIf: link.aIf,
          bIf: link.bIf,
          cable: link.cable,
        ),
      );
    }
    final hardware = List<NetNode>.unmodifiable(
      nodes.map(
        (node) => NetNode(name: node.name, type: node.type, model: node.model),
      ),
    );
    final names = {for (final node in hardware) node.name};
    return NetworkIntent(
      projectName: 'Read-only hardware reference',
      routing: 'none',
      nodes: hardware,
      links: List<NetLink>.unmodifiable(
        links.where((link) => names.contains(link.a) && names.contains(link.b)),
      ),
    );
  }

  String _kindLabel(String kind) => switch (kind) {
    'router' => _t('Router', 'موجّه'),
    'switch' => _t('Switch', 'مبدّل'),
    'server' => _t('Server', 'خادم'),
    'wireless' => _t('Access point', 'نقطة وصول'),
    _ => _t('PC', 'حاسوب'),
  };

  void _add(String kind) {
    if (_scratch.nodes.length >= 24) return;
    var index = 1;
    final prefix = _prefix[kind]!;
    final names = {for (final node in _scratch.nodes) node.name};
    while (names.contains('$prefix$index')) {
      index++;
    }
    setState(() {
      final name = '$prefix$index';
      _scratch = _scratch.copyWith(
        nodes: [
          ..._scratch.nodes,
          NetNode(name: name, type: kind),
        ],
        layout: const {},
      );
      _selected = name;
      _wireFrom = null;
      _notice = null;
    });
  }

  void _select(String name) {
    setState(() {
      final start = _wireFrom;
      _selected = name;
      _notice = null;
      if (start == null) return;
      if (start == name) {
        _notice = _t('Choose a different device.', 'اختر جهازًا آخر.');
        return;
      }
      _wireFrom = null;
      if (_scratch.links.any(
        (link) =>
            (link.a == start && link.b == name) ||
            (link.a == name && link.b == start),
      )) {
        _notice = _t(
          'These devices are already linked.',
          'الجهازان متصلان بالفعل.',
        );
        return;
      }
      _scratch = _scratch.copyWith(
        links: [
          ..._scratch.links,
          NetLink(a: start, b: name, aIf: '', bIf: '', cable: 'copper'),
        ],
      );
      _notice = _t('Linked $start and $name.', 'تم ربط $start و$name.');
    });
  }

  void _remove() {
    final name = _selected;
    if (name == null) return;
    setState(() {
      _scratch = _scratch.copyWith(
        nodes: _scratch.nodes.where((node) => node.name != name).toList(),
        links: _scratch.links
            .where((link) => link.a != name && link.b != name)
            .toList(),
        layout: {..._scratch.layout}..remove(name),
      );
      _selected = null;
      _wireFrom = null;
      _notice = null;
    });
  }

  void _clear() => setState(() {
    _scratch = const NetworkIntent(projectName: 'Whiteboard', routing: 'none');
    _selected = null;
    _wireFrom = null;
    _notice = null;
    _revision++;
  });

  void _showHints() => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: FractionallySizedBox(
        heightFactor: 0.75,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              _t('Sketching hints', 'تلميحات الرسم'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(
              _t(
                '1. Start with the switches and routers. Add the end devices after.',
                '١. ابدأ بالمبدّلات والموجّهات ثم أضف الأجهزة الطرفية.',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _t(
                '2. Choose a device, tap Connect, then choose a second device.',
                '٢. اختر جهازًا واضغط «ربط» ثم اختر الجهاز الثاني.',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _t(
                '3. Use the reference for hardware and cables only. Explain what your sketch is meant to accomplish.',
                '٣. استخدم المرجع للأجهزة والكابلات فقط. اشرح ما الذي يهدف رسمك إلى تحقيقه.',
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _t('Lab outcomes', 'نتائج المختبر'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final outcome
                in widget.arabic
                    ? widget.lab.outcomesAr
                    : widget.lab.outcomesEn)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(outcome),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _referencePane() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading(
        _t('Read-only reference', 'مرجع للقراءة فقط'),
        Icons.lock_outline,
      ),
      Expanded(
        child: FutureBuilder<NetworkIntent?>(
          future: _reference,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final intent = snapshot.data;
            if (intent == null) {
              return Center(
                child: Text(
                  _t(
                    'Reference unavailable. Your scratch canvas still works.',
                    'المرجع غير متاح. يمكنك متابعة الرسم على اللوحة.',
                  ),
                  textAlign: TextAlign.center,
                ),
              );
            }
            return TopologyCanvas(
              key: const Key('lab-whiteboard-reference'),
              intent: intent,
              allowNodeDrag: false,
              onNodeTap: (_) {}, // Do not open the general config inspector.
              showLegend: false,
            );
          },
        ),
      ),
    ],
  );

  Widget _heading(String label, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Row(
      children: [
        Icon(icon, size: 17),
        const SizedBox(width: 6),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.titleSmall),
        ),
      ],
    ),
  );

  Widget _scratchPane() {
    final actionable = _selected != null && _scratch.nodes.length > 1;
    final status = _wireFrom != null
        ? _notice ?? _t('Choose a second device.', 'اختر الجهاز الثاني.')
        : _notice ??
              _t(
                '${_scratch.nodes.length} devices · ${_scratch.links.length} links',
                'الأجهزة: ${_scratch.nodes.length}، الروابط: ${_scratch.links.length}',
              );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          _t('Your scratch canvas', 'لوحة الرسم الخاصة بك'),
          Icons.draw_outlined,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Wrap(
            spacing: 4,
            children: [
              PopupMenuButton<String>(
                key: const Key('lab-whiteboard-add'),
                enabled: _scratch.nodes.length < 24,
                tooltip: _t('Add device', 'إضافة جهاز'),
                onSelected: _add,
                itemBuilder: (_) => [
                  for (final kind in _kinds)
                    PopupMenuItem(
                      value: kind,
                      key: ValueKey('lab-whiteboard-kind-$kind'),
                      child: Text(_kindLabel(kind)),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                  child: Text(_t('+ Add device', '+ إضافة جهاز')),
                ),
              ),
              TextButton(
                key: const Key('lab-whiteboard-connect'),
                onPressed: !actionable
                    ? null
                    : () => setState(() {
                        _wireFrom = _wireFrom == null ? _selected : null;
                        _notice = null;
                      }),
                child: Text(
                  _wireFrom == null
                      ? _t('Connect', 'ربط')
                      : _t('Cancel link', 'إلغاء الربط'),
                ),
              ),
              IconButton(
                tooltip: _t('Remove selected device', 'إزالة الجهاز المحدد'),
                onPressed: _selected == null ? null : _remove,
                icon: const Icon(Icons.delete_outline),
              ),
              IconButton(
                tooltip: _t('Clear scratch canvas', 'مسح لوحة الرسم'),
                onPressed: _scratch.nodes.isEmpty ? null : _clear,
                icon: const Icon(Icons.restart_alt),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 38,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(status, maxLines: 2),
            ),
          ),
        ),
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: TopologyCanvas(
                  key: ValueKey('lab-whiteboard-scratch-$_revision'),
                  intent: _scratch,
                  selectedNode: _selected,
                  onNodeTap: _select,
                  onLayoutChanged: (layout) {
                    _scratch = _scratch.copyWith(layout: layout);
                  },
                  showLegend: false,
                ),
              ),
              if (_scratch.nodes.isEmpty)
                IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _t('Start with a device.', 'ابدأ بإضافة جهاز.'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
    child: Scaffold(
      appBar: AppBar(
        title: Text(_t('Lab whiteboard', 'لوحة المختبر')),
        actions: [
          IconButton(
            tooltip: _t('Sketching hints', 'تلميحات الرسم'),
            onPressed: _showHints,
            icon: const Icon(Icons.lightbulb_outline),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Text(
              _t(
                'Drawing only. No live network, simulator commands, or grades. The sketch clears when you leave.',
                'للرسم فقط. لا توجد شبكة حية أو أوامر محاكاة أو درجات. يُمسح الرسم عند المغادرة.',
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 760) {
                  return Row(
                    children: [
                      Expanded(child: _referencePane()),
                      const VerticalDivider(width: 1),
                      Expanded(child: _scratchPane()),
                    ],
                  );
                }
                return Column(
                  children: [
                    SegmentedButton<int>(
                      segments: [
                        ButtonSegment(
                          value: 0,
                          label: Text(_t('Reference', 'المرجع')),
                        ),
                        ButtonSegment(
                          value: 1,
                          label: Text(_t('Scratch', 'الرسم')),
                        ),
                      ],
                      selected: {_tab},
                      onSelectionChanged: (tabs) =>
                          setState(() => _tab = tabs.single),
                    ),
                    Expanded(
                      child: IndexedStack(
                        index: _tab,
                        sizing: StackFit.expand,
                        children: [_referencePane(), _scratchPane()],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
