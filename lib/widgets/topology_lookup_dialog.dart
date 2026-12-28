import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/packet_tracer/catalog.dart';
import '../services/topology_scope.dart';

enum TopologyLookupKind { device, port, address, vlan }

class TopologyLookupHit {
  const TopologyLookupHit(
    this.kind,
    this.title,
    this.terms, {
    this.node,
    this.port,
    this.vlan,
    this.jumpOnly = false,
  });
  final TopologyLookupKind kind;
  final String title;
  final List<String> terms;
  final String? node, port;
  final int? vlan;
  final bool jumpOnly;
  TopologyLookupHit onCanvas() => TopologyLookupHit(
    kind,
    title,
    terms,
    node: node,
    port: port,
    vlan: vlan,
    jumpOnly: true,
  );
}

/// A local index of the immutable plan given to the dialog. No commands,
/// descriptions or key material are indexed.
class TopologyLookup {
  TopologyLookup(NetworkIntent plan) {
    final names = plan.nodes.map((n) => n.name).toSet();
    final ports = <(String, String), String>{};
    void port(String node, String raw) {
      if (names.contains(node) && raw.trim().isNotEmpty) {
        ports.putIfAbsent((node, ptPortName(raw)), () => raw);
      }
    }

    for (final n in plan.nodes) {
      _hits.add(
        TopologyLookupHit(TopologyLookupKind.device, n.name, [
          n.type,
          n.model ?? '',
          switch (n.type) {
            'router' => 'موجّه راوتر',
            'switch' => 'محوّل سويتش',
            'server' => 'خادم سيرفر',
            'pc' => 'حاسوب كمبيوتر',
            _ => 'جهاز',
          },
        ], node: n.name),
      );
      if (n.mgmtIp?.trim().isNotEmpty == true) {
        _hits.add(
          TopologyLookupHit(TopologyLookupKind.address, n.mgmtIp!, const [
            'management ip',
            'عنوان الإدارة',
          ], node: n.name),
        );
      }
    }
    for (final cable in plan.wiredLinks) {
      port(cable.a, cable.aIf);
      port(cable.b, cable.bIf);
    }
    for (final iface in plan.interfaces) {
      port(iface.device, iface.iface);
    }
    for (final addr in plan.addressing) {
      port(addr.node, addr.iface);
      if (!names.contains(addr.node)) continue;
      for (final value in [
        addr.ipCidr,
        if (addr.ip6Cidr != null) addr.ip6Cidr!,
      ]) {
        if (value.trim().isEmpty) continue;
        _hits.add(
          TopologyLookupHit(
            TopologyLookupKind.address,
            value,
            [addr.node, addr.iface, ptPortName(addr.iface), 'IP عنوان'],
            node: addr.node,
            port: addr.iface,
          ),
        );
      }
    }
    for (final row in ports.entries) {
      final (node, canonical) = row.key;
      _hits.add(
        TopologyLookupHit(
          TopologyLookupKind.port,
          row.value,
          [node, canonical, 'interface منفذ واجهة'],
          node: node,
          port: row.value,
        ),
      );
    }
    final vlans = {
      ...plan.vlans,
      ...TopologyScopeIndex(plan).vlans,
    }.where((id) => id >= 1 && id <= 4094).toList()..sort();
    for (final id in vlans) {
      _hits.add(
        TopologyLookupHit(TopologyLookupKind.vlan, 'VLAN $id', [
          '$id',
          'v$id',
          'شبكة $id',
          'شبكة افتراضية $id',
        ], vlan: id),
      );
    }
  }

  final _hits = <TopologyLookupHit>[];
  static final _marks = RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u0640]');
  static final _space = RegExp(r'\s+');
  static String _normalize(String value) {
    const digits = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    var out = value.toLowerCase().trim().replaceAll(_marks, '');
    for (var i = 0; i < digits.length; i++) {
      out = out.replaceAll(digits[i], '${i % 10}');
    }
    return out.replaceAll(_space, ' ');
  }

  List<TopologyLookupHit> match(String query) {
    final normalized = _normalize(query);
    if (normalized.isEmpty) {
      return _hits
          .where(
            (h) =>
                h.kind == TopologyLookupKind.device ||
                h.kind == TopologyLookupKind.vlan,
          )
          .toList();
    }
    final parts = normalized.split(' ');
    final matches = <(int, int, TopologyLookupHit)>[];
    for (var i = 0; i < _hits.length; i++) {
      final hit = _hits[i];
      final values = [hit.title, ...hit.terms].map(_normalize).toList();
      final joined = values.join(' ');
      final exactAddress =
          hit.kind == TopologyLookupKind.address &&
          _normalize(hit.title.split('/').first) == normalized;
      final exactPort =
          hit.kind == TopologyLookupKind.port &&
          ptPortName(hit.title) == ptPortName(normalized);
      final exact =
          exactAddress || exactPort || _normalize(hit.title) == normalized;
      if (exact ||
          parts.every(
            (part) =>
                joined.contains(part) ||
                (hit.port != null && ptPortName(part) == ptPortName(hit.port!)),
          )) {
        matches.add((
          exact
              ? 0
              : values.contains(normalized)
              ? 1
              : 2,
          i,
          hit,
        ));
      }
    }
    matches.sort(
      (a, b) => a.$1 == b.$1 ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1),
    );
    return matches.map((r) => r.$3).toList(growable: false);
  }
}

class TopologyLookupDialog extends StatefulWidget {
  const TopologyLookupDialog({
    super.key,
    required this.plan,
    required this.arabic,
  });
  final NetworkIntent plan;
  final bool arabic;
  @override
  State<TopologyLookupDialog> createState() => _TopologyLookupDialogState();
}

class _TopologyLookupDialogState extends State<TopologyLookupDialog> {
  late final _index = TopologyLookup(widget.plan);
  var _query = '';
  String _t(String en, String ar) => widget.arabic ? ar : en;

  String _type(TopologyLookupKind kind) => switch (kind) {
    TopologyLookupKind.device => _t('Device', 'جهاز'),
    TopologyLookupKind.port => _t('Interface', 'منفذ'),
    TopologyLookupKind.address => _t('Address', 'عنوان'),
    TopologyLookupKind.vlan => _t(
      'Filter exact VLAN',
      'تصفية حسب الشبكة الافتراضية',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final matches = _index.match(_query);
    return AlertDialog(
      title: Text(_t('Search topology', 'البحث في المخطط')),
      content: SizedBox(
        width: 470,
        height: 340,
        child: Column(
          children: [
            TextField(
              key: const ValueKey('topology-lookup-query'),
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: _t(
                  'Device, interface, IP, or VLAN',
                  'جهاز، منفذ، عنوان IP، أو VLAN',
                ),
              ),
              onChanged: (query) => setState(() => _query = query),
              onSubmitted: (_) {
                if (matches.length == 1) Navigator.pop(context, matches.single);
              },
            ),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Text(
                        _t('No matching items', 'لا توجد نتائج مطابقة'),
                      ),
                    )
                  : ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, i) {
                        final item = matches[i];
                        return ListTile(
                          key: ValueKey((
                            'topology-lookup-hit',
                            item.kind,
                            item.node,
                            item.port,
                            item.title,
                            i,
                          )),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(switch (item.kind) {
                            TopologyLookupKind.device => Icons.devices_outlined,
                            TopologyLookupKind.port => Icons.settings_ethernet,
                            TopologyLookupKind.address => Icons.tag,
                            TopologyLookupKind.vlan => Icons.layers_outlined,
                          }),
                          title: Text(item.title),
                          subtitle: Text(
                            [
                              _type(item.kind),
                              if (item.node != null && item.title != item.node)
                                item.node!,
                              if (item.kind == TopologyLookupKind.address &&
                                  item.port != null)
                                item.port!,
                            ].join(' · '),
                          ),
                          trailing: item.node == null
                              ? null
                              : IconButton(
                                  tooltip: _t(
                                    'Show on canvas',
                                    'إظهار على المخطط',
                                  ),
                                  icon: const Icon(Icons.my_location),
                                  onPressed: () =>
                                      Navigator.pop(context, item.onCanvas()),
                                ),
                          onTap: () => Navigator.pop(context, item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_t('Close', 'إغلاق')),
        ),
      ],
    );
  }
}
