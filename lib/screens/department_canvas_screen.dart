import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../widgets/topology_canvas.dart';

/// Read-only viewport. Membership is taken only from explicit site assignment.
class DepartmentCanvasScreen extends StatefulWidget {
  const DepartmentCanvasScreen({
    super.key,
    required this.plan,
    required this.arabic,
  });
  final NetworkIntent plan;
  final bool arabic;
  @override
  State<DepartmentCanvasScreen> createState() => _DepartmentCanvasState();
}

class _DepartmentCanvasState extends State<DepartmentCanvasScreen> {
  String? site, focus;
  bool expanded = false;
  String t(String en, String ar) => widget.arabic ? ar : en;
  String? group(NetNode n) {
    final s = n.siteId?.trim();
    return s == null || s.isEmpty ? null : s;
  }

  late final groups = <String?, List<NetNode>>{};
  @override
  void initState() {
    super.initState();
    for (final n in widget.plan.nodes) {
      groups.putIfAbsent(group(n), () => []).add(n);
    }
  }

  void open(String? selected, [String? device]) => setState(() {
    site = selected;
    focus = device;
    expanded = true;
  });
  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final nodes = expanded
        ? (groups[site] ?? const <NetNode>[])
        : const <NetNode>[];
    final members = nodes.map((n) => n.name).toSet();
    final visible = focus == null ? members : <String>{focus!};
    final links = expanded
        ? plan.links
              .where(
                (l) => focus == null
                    ? (members.contains(l.a) && members.contains(l.b))
                    : (l.a == focus || l.b == focus),
              )
              .toList()
        : <NetLink>[];
    if (focus != null) {
      for (final link in links) {
        visible.addAll([link.a, link.b]);
      }
    }
    final boundary = expanded
        ? plan.links
              .where((l) => members.contains(l.a) != members.contains(l.b))
              .length
        : 0;
    return Scaffold(
      appBar: AppBar(title: Text(t('Department canvas', 'مخطط الأقسام'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Autocomplete<NetNode>(
              displayStringForOption: (n) => n.name,
              optionsBuilder: (v) {
                final q = v.text.trim().toLowerCase();
                return q.isEmpty
                    ? const <NetNode>[]
                    : plan.nodes
                          .where((n) => n.name.toLowerCase().contains(q))
                          .take(15);
              },
              fieldViewBuilder: (ctx, controller, node, submit) => TextField(
                controller: controller,
                focusNode: node,
                onSubmitted: (_) => submit(),
                decoration: InputDecoration(
                  labelText: t(
                    'Find device and its neighbors',
                    'ابحث عن جهاز وجيرانه',
                  ),
                ),
              ),
              onSelected: (n) => open(group(n), n.name),
            ),
          ),
          if (!expanded)
            Expanded(
              child: ListView(
                children: [
                  if (groups.isEmpty)
                    ListTile(
                      title: Text(
                        t(
                          'No devices in this plan.',
                          'لا توجد أجهزة في المخطط.',
                        ),
                      ),
                    ),
                  for (final g in groups.entries)
                    ListTile(
                      leading: const Icon(Icons.account_tree_outlined),
                      title: Text(g.key ?? t('Unassigned', 'غير معيّن')),
                      trailing: Text('${g.value.length}'),
                      onTap: () => open(g.key),
                    ),
                ],
              ),
            )
          else ...[
            ListTile(
              title: Text(focus ?? site ?? t('Unassigned', 'غير معيّن')),
              subtitle: Text(
                focus == null
                    ? '$boundary ${t("links to other groups (not drawn)", "وصلات إلى مجموعات أخرى غير معروضة")}'
                    : t(
                        'Selected device and direct neighbors only',
                        'الجهاز المحدد وجيرانه المباشرون فقط',
                      ),
              ),
              trailing: IconButton(
                tooltip: t('Collapse groups', 'طي المجموعات'),
                icon: const Icon(Icons.unfold_less),
                onPressed: () => setState(() {
                  expanded = false;
                  focus = null;
                }),
              ),
            ),
            Expanded(
              child: TopologyCanvas(
                key: ValueKey((site, focus)),
                intent: NetworkIntent(
                  projectName: plan.projectName,
                  nodes: plan.nodes
                      .where((n) => visible.contains(n.name))
                      .toList(),
                  links: links,
                ),
                allowNodeDrag: false,
                selectedNode: focus,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
