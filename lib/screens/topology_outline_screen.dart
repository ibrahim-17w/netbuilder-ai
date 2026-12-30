import '../l10n/localized_label.dart';
import '../services/topology_scope.dart';
import 'manual_topology_references_screen.dart';
import 'local_topology_sheets_screen.dart';
import 'equipment_planning_screen.dart';
import 'interface_address_coverage_screen.dart';
import '../widgets/topology_scope_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/network_intent.dart';
import 'brief_evidence_screen.dart';
import '../widgets/accessible_readout.dart';

class TopologyOutlineScreen extends StatefulWidget {
  const TopologyOutlineScreen({
    super.key,
    required this.plan,
    this.projectScope,
  });
  final NetworkIntent plan;
  final String? projectScope;

  @override
  State<TopologyOutlineScreen> createState() => _TopologyOutlineScreenState();
}

class _TopologyOutlineScreenState extends State<TopologyOutlineScreen> {
  String _query = '';
  late final Map<String, List<InterfaceAddr>> _addresses;
  late final Map<String, List<NetLink>> _links;
  final _search = TextEditingController();

  Future<void> _browseResults(List<NetNode> nodes) async {
    if (nodes.isEmpty) return;
    var current = 0;
    await showDialog<void>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, change) {
          final node = nodes[current];
          final addresses = _addresses[node.name] ?? const <InterfaceAddr>[];
          final links = _links[node.name] ?? const <NetLink>[];
          void move(int delta) => change(() {
            current = (current + delta).clamp(0, nodes.length - 1);
          });
          return CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                  move(-1),
              const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                  move(1),
              const SingleActivator(LogicalKeyboardKey.home): () =>
                  change(() => current = 0),
              const SingleActivator(LogicalKeyboardKey.end): () =>
                  change(() => current = nodes.length - 1),
            },
            child: Focus(
              autofocus: true,
              child: AlertDialog(
                scrollable: true,
                title: Semantics(
                  liveRegion: true,
                  child: Text(
                    '${node.name} (${current + 1} of ${nodes.length})',
                  ),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LocalizedLabel(
                      'Left and Right move through results. Home or End jumps to the first or last device. Tab reaches the actions.',
                      'تنقّل بين النتائج بالسهمين. ينتقل Home وEnd لأول جهاز وآخر جهاز، ويصل Tab إلى الإجراءات.',
                    ),
                    Text(node.type),
                    for (final a in addresses)
                      Text('${a.iface}: ${a.ipCidr} ${a.ip6Cidr ?? ""}'),
                    if (addresses.isEmpty)
                      const LocalizedLabel(
                        'No saved address rows.',
                        'لا توجد عناوين محفوظة.',
                      ),
                    for (final l in links)
                      Text(
                        l.a == node.name
                            ? '${l.aIf} connects to ${l.b} ${l.bIf}'
                            : '${l.bIf} connects to ${l.a} ${l.aIf}',
                      ),
                    if (links.isEmpty)
                      const LocalizedLabel(
                        'No saved cable peers.',
                        'لا توجد أطراف كابلات محفوظة.',
                      ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: current > 0 ? () => move(-1) : null,
                    child: const LocalizedLabel(
                      'Previous device',
                      'الجهاز السابق',
                    ),
                  ),
                  TextButton(
                    onPressed: current < nodes.length - 1
                        ? () => move(1)
                        : null,
                    child: const LocalizedLabel('Next device', 'الجهاز التالي'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const LocalizedLabel(
                      'Close device browser',
                      'إغلاق مستعرض الأجهزة',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _addresses = {};
    _links = {};
    for (final row in widget.plan.addressing) {
      (_addresses[row.node] ??= []).add(row);
    }
    for (final link in widget.plan.links) {
      (_links[link.a] ??= []).add(link);
      if (link.b != link.a) (_links[link.b] ??= []).add(link);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  TopologyScope _scope = (site: null, vlan: null);

  bool _matches(NetNode node) =>
      _query.isEmpty ||
      [
        node.name,
        node.type,
        node.model ?? '',
        node.mgmtIp ?? '',
        for (final a in _addresses[node.name] ?? const []) ...[
          a.ipCidr,
          a.ip6Cidr ?? '',
          a.iface,
        ],
        for (final link in _links[node.name] ?? const []) ...[
          link.a,
          link.b,
          link.aIf,
          link.bIf,
        ],
      ].any((value) => value.toLowerCase().contains(_query));

  String _t(BuildContext context, String en, String ar) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'ar' ? ar : en;

  String _type(BuildContext context, String type) => switch (type) {
    'router' => _t(context, 'Router', 'موجّه'),
    'switch' => _t(context, 'Switch', 'مبدّل'),
    'server' => _t(context, 'Server', 'خادم'),
    'pc' => _t(context, 'Computer', 'حاسوب'),
    'ap' => _t(context, 'Access point', 'نقطة وصول'),
    _ => type,
  };

  @override
  Widget build(BuildContext context) {
    final allowed = TopologyScopeIndex(widget.plan).matching(_scope);
    final nodes = widget.plan.nodes
        .where(
          (node) =>
              (allowed == null || allowed.contains(node.name)) &&
              _matches(node),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(_t(context, 'Topology outline', 'قائمة المخطط الشبكي')),
        actions: [
          IconButton(
            icon: const Icon(Icons.keyboard),
            tooltip: localizedCopy(
              context,
              'Browse matching devices with keyboard',
              'تصفّح الأجهزة المطابقة بلوحة المفاتيح',
            ),
            onPressed: nodes.isEmpty ? null : () => _browseResults(nodes),
          ),
          PopupMenuButton<String>(
            tooltip: _t(context, 'Inventory and printing', 'الجرد والطباعة'),
            icon: const Icon(Icons.inventory_2_outlined),
            onSelected: (selected) {
              if (selected == 'brief-evidence') {
                Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => BriefEvidenceScreen(plan: widget.plan),
                  ),
                );
              } else if (selected == 'coverage') {
                Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        InterfaceAddressCoverageScreen(plan: widget.plan),
                  ),
                );
              } else if (selected == 'equipment-list') {
                Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => EquipmentPlanningScreen(plan: widget.plan),
                  ),
                );
              } else if (selected == 'inventory') {
                Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LocalInventoryScreen(plan: widget.plan),
                  ),
                );
              } else {
                saveMonochromeTopology(context, widget.plan);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'brief-evidence',
                child: Text(
                  _t(context, 'Requirement coverage', 'تغطية المتطلبات'),
                ),
              ),
              PopupMenuItem(
                value: 'coverage',
                child: Text(
                  _t(
                    context,
                    'Interface address coverage',
                    'تغطية عناوين الواجهات',
                  ),
                ),
              ),
              PopupMenuItem(
                value: 'equipment-list',
                child: Text(_t(context, 'Equipment list', 'قائمة المعدات')),
              ),
              PopupMenuItem(
                value: 'inventory',
                child: Text(_t(context, 'Grouped inventory', 'الجرد المجمّع')),
              ),
              PopupMenuItem(
                value: 'print',
                child: Text(
                  _t(
                    context,
                    'Save monochrome diagram',
                    'حفظ مخطط أحادي اللون',
                  ),
                ),
              ),
            ],
          ),
          IconButton(
            tooltip: localizedCopy(
              context,
              'Physical cable checklist',
              'قائمة فحص الكابلات الفعلية',
            ),
            icon: const Icon(Icons.checklist),
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => PhysicalCableChecklistScreen(
                  plan: widget.plan,
                  projectScope: widget.projectScope,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: _t(
              context,
              'Filter outline by VLAN or site',
              'رشّح القائمة حسب VLAN أو الموقع',
            ),
            icon: const Icon(Icons.filter_alt_outlined),
            onPressed: () async {
              final next = await chooseTopologyScope(
                context,
                widget.plan,
                _scope,
              );
              if (mounted && next != null) setState(() => _scope = next);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: FocusTraversalGroup(
          policy: WidgetOrderTraversalPolicy(),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    labelText: _t(
                      context,
                      'Search devices, addresses, ports or peers',
                      'ابحث عن الأجهزة أو العناوين أو المنافذ أو الأجهزة المتصلة',
                    ),
                  ),
                  onChanged: (text) =>
                      setState(() => _query = text.trim().toLowerCase()),
                ),
              ),
              AccessibleReadout(
                live: true,
                label: _t(
                  context,
                  'Devices in the outline: ${nodes.length}',
                  'عدد الأجهزة في القائمة: ${nodes.length}',
                ),
                child: Text(
                  _t(
                    context,
                    'Devices: ${nodes.length}',
                    '${nodes.length} جهاز',
                  ),
                ),
              ),
              Expanded(
                child: nodes.isEmpty
                    ? Center(
                        child: Text(
                          _t(
                            context,
                            'No devices match.',
                            'لا توجد أجهزة مطابقة.',
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: nodes.length,
                        itemBuilder: (_, i) {
                          final node = nodes[i];
                          final links = _links[node.name] ?? const <NetLink>[];
                          final addresses =
                              _addresses[node.name] ?? const <InterfaceAddr>[];
                          return ExpansionTile(
                            key: ValueKey('outline-${node.name}'),
                            title: Semantics(
                              header: true,
                              child: Text(node.name),
                            ),
                            subtitle: Text(
                              _t(
                                context,
                                '${_type(context, node.type)} · ${links.length} planned links',
                                '${_type(context, node.type)} · الوصلات المخططة: ${links.length}',
                              ),
                            ),
                            children: [
                              ListTile(
                                title: const LocalizedLabel(
                                  'Packet Tracer command reference',
                                  'مرجع أوامر Packet Tracer',
                                ),
                                onTap: () => Navigator.push<void>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        DeviceCommandReferenceScreen(
                                          plan: widget.plan,
                                          device: node,
                                        ),
                                  ),
                                ),
                              ),
                              for (final row in addresses)
                                ListTile(
                                  title: Text(
                                    _t(
                                      context,
                                      'Address on ${row.iface}',
                                      'العنوان على المنفذ ${row.iface}',
                                    ),
                                  ),
                                  subtitle: Text(
                                    [
                                      row.ipCidr,
                                      row.ip6Cidr ?? '',
                                    ].where((s) => s.isNotEmpty).join(' · '),
                                    textDirection: TextDirection.ltr,
                                  ),
                                ),
                              if (links.isEmpty)
                                ListTile(
                                  title: Text(
                                    _t(
                                      context,
                                      'No planned peers',
                                      'لا توجد أجهزة متصلة في المخطط',
                                    ),
                                  ),
                                ),
                              for (final link in links) ...[
                                ListTile(
                                  title: Text(
                                    _t(
                                      context,
                                      'Peer: ${link.a == node.name ? link.b : link.a}',
                                      'الجهاز المتصل: ${link.a == node.name ? link.b : link.a}',
                                    ),
                                  ),
                                  subtitle: Text(
                                    _t(
                                      context,
                                      '${link.a} ${link.aIf.isEmpty ? 'port unknown' : link.aIf} to ${link.b} ${link.bIf.isEmpty ? 'port unknown' : link.bIf} · ${link.cable?.isNotEmpty == true ? link.cable : 'cable unspecified'}',
                                      'من ${link.a} ${link.aIf.isEmpty ? 'منفذ غير معروف' : link.aIf} إلى ${link.b} ${link.bIf.isEmpty ? 'منفذ غير معروف' : link.bIf} · ${link.cable?.isNotEmpty == true ? link.cable : 'نوع الكابل غير محدد'}',
                                    ),
                                  ),
                                  trailing: const Icon(Icons.search),
                                  onTap: () {
                                    final peer = link.a == node.name
                                        ? link.b
                                        : link.a;
                                    setState(() {
                                      _search.text = peer;
                                      _query = peer.toLowerCase();
                                    });
                                  },
                                ),
                              ],
                              ListTile(
                                title: Text(
                                  _t(
                                    context,
                                    'Open ${node.name} inspector',
                                    'افتح تفاصيل ${node.name}',
                                  ),
                                ),
                                onTap: () => Navigator.pop(context, node.name),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
