import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/local_study_views.dart';
import '../services/modeled_route_decision.dart';
import '../widgets/topology_canvas.dart';

class LocalStudyViewsScreen extends StatefulWidget {
  const LocalStudyViewsScreen({super.key, required this.plan});
  final NetworkIntent plan;
  @override
  State<LocalStudyViewsScreen> createState() => _LocalStudyViewsState();
}

enum _Mode { routes, branch, glossary }

class _LocalStudyViewsState extends State<LocalStudyViewsScreen> {
  _Mode mode = _Mode.routes;
  String? device, site;
  String destination = '', explanation = '', query = '';
  bool get ar => Localizations.localeOf(context).languageCode == 'ar';
  String tr(String en, String arText) => ar ? arText : en;
  String get limit => tr(
    'Saved design only. No live state was read.',
    'المخطط المحفوظ فقط. لم تُقرأ حالة تشغيلية مباشرة.',
  );

  static const terms = [
    (
      'Default gateway',
      'البوابة الافتراضية',
      'The local router address used to reach other subnets.',
      'عنوان الموجّه المحلي للوصول إلى الشبكات الفرعية الأخرى.',
    ),
    (
      'Longest prefix match',
      'أطول بادئة مطابقة',
      'A more specific installed matching prefix wins over a broader one.',
      'تفوز البادئة المطابقة المثبتة الأكثر تحديدًا على البادئة الأعم.',
    ),
    (
      'Administrative distance',
      'المسافة الإدارية',
      'A routing source preference for equivalent destinations on platforms that implement it.',
      'تفضيل بين مصادر التوجيه للوجهة نفسها على المنصات التي تدعمه.',
    ),
    (
      'Interface state',
      'حالة الواجهة',
      'Saved administrative intent does not prove that a link is physically operating.',
      'التهيئة الإدارية المحفوظة لا تثبت أن الوصلة تعمل فعليًا.',
    ),
    (
      'Subnet mask',
      'قناع الشبكة الفرعية',
      'Identifies which IPv4 address bits represent the subnet.',
      'يحدد بتات عنوان IPv4 التي تمثل الشبكة الفرعية.',
    ),
    (
      'VLAN',
      'شبكة محلية افتراضية',
      'A separate Layer 2 broadcast domain when correctly configured.',
      'نطاق بث مستقل في الطبقة الثانية عند تهيئته بشكل صحيح.',
    ),
    (
      'DHCP lease',
      'إيجار DHCP',
      'A lease is assigned state; a saved pool only describes configuration.',
      'الإيجار حالة تخصيص؛ المجمع المحفوظ يصف التهيئة فقط.',
    ),
    (
      'DNS record',
      'سجل DNS',
      'A stored name mapping is not a successful DNS response.',
      'ربط الاسم في السجل المحفوظ لا يثبت نجاح استجابة DNS.',
    ),
    (
      'Branch boundary',
      'حدود الفرع',
      'A modeled cable with only one endpoint inside the explicitly owned group.',
      'كابل ممثل في المخطط يقع طرف واحد منه فقط داخل المجموعة المعرّفة.',
    ),
    (
      'Modeled evidence',
      'دليل من النموذج',
      'A conclusion from saved design facts rather than an observed packet.',
      'استنتاج من بيانات المخطط المحفوظ وليس من حزمة مرصودة.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Study views', 'عروض الدراسة'))),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (value, label) in [
                  (_Mode.routes, tr('Routing table', 'جدول التوجيه')),
                  (_Mode.branch, tr('Branch focus', 'عرض الفرع')),
                  (_Mode.glossary, tr('Glossary', 'قاموس المصطلحات')),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: mode == value,
                    onSelected: (_) => setState(() => mode = value),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              key: ValueKey(mode),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                if (mode != _Mode.glossary) Text(limit),
                ...switch (mode) {
                  _Mode.routes => routeWidgets(),
                  _Mode.branch => branchWidgets(),
                  _Mode.glossary => glossaryWidgets(),
                },
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> routeWidgets() {
    final plan = widget.plan;
    final names = [
      for (final n in plan.nodes)
        if ({'router', 'firewall'}.contains(n.type) &&
            plan.nodes.where((d) => d.name == n.name).length == 1)
          n.name,
    ];
    final rows = device == null
        ? const <MobileRoute>[]
        : LocalStudyViews.routes(plan, device!);
    return [
      DropdownButtonFormField<String>(
        key: const ValueKey('routing-device'),
        initialValue: device,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: tr('Routing device', 'جهاز التوجيه'),
        ),
        items: [
          for (final n in names)
            DropdownMenuItem(
              value: n,
              child: Text(n, textDirection: TextDirection.ltr),
            ),
        ],
        onChanged: names.isEmpty
            ? null
            : (v) => setState(() {
                device = v;
                explanation = '';
              }),
      ),
      if (names.isEmpty)
        Text(
          tr(
            'No uniquely named routing device.',
            'لا يوجد جهاز توجيه باسم فريد.',
          ),
        ),
      if (device != null) ...[
        Text(
          tr(
            'Connected prefixes and explicit static entries. Learned routes and forwarding state are unknown.',
            'البادئات المتصلة والمسارات الثابتة الصريحة. المسارات المتعلّمة وحالة تمرير الحزم غير معروفتين.',
          ),
        ),
        if (rows.isEmpty)
          Text(
            tr(
              'No address or explicit static route saved for this device.',
              'لا يوجد عنوان أو مسار ثابت صريح محفوظ لهذا الجهاز.',
            ),
          ),
        for (final row in rows.take(80))
          Card(
            child: ListTile(
              title: Text(row.prefix, textDirection: TextDirection.ltr),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(row.via, textDirection: TextDirection.ltr),
                  Text(switch (row.kind) {
                    'static' => tr('Saved static route', 'مسار ثابت محفوظ'),
                    'interface-v6' => tr(
                      'IPv6 interface address only',
                      'عنوان واجهة IPv6 فقط',
                    ),
                    _ => tr(
                      'Configured connected IPv4 prefix',
                      'بادئة IPv4 متصلة مُهيّأة',
                    ),
                  }),
                  Text(
                    row.kind == 'static'
                        ? tr(
                            'Explicit distance: ${row.state}',
                            'المسافة الصريحة: ${row.state}',
                          )
                        : tr(
                            'Saved admin state: ${row.state}',
                            'الحالة الإدارية المحفوظة: ${row.state}',
                          ),
                  ),
                ],
              ),
            ),
          ),
        if (rows.length > 80)
          Text(
            tr(
              'Only the first 80 saved rows are shown.',
              'يُعرض أول 80 إدخالًا محفوظًا فقط.',
            ),
          ),
        TextField(
          textDirection: TextDirection.ltr,
          maxLength: 15,
          decoration: InputDecoration(
            labelText: tr('IPv4 destination', 'وجهة IPv4'),
          ),
          onChanged: (value) => setState(() {
            destination = value;
            explanation = '';
          }),
        ),
        OutlinedButton(
          onPressed: destination.trim().isEmpty
              ? null
              : () => setState(() {
                  explanation = ModeledRouteDecision.explain(
                    plan,
                    device!,
                    destination,
                  ).explanation;
                }),
          child: Text(
            tr('Explain saved IPv4 choice', 'شرح اختيار IPv4 المحفوظ'),
          ),
        ),
        if (explanation.isNotEmpty)
          Text(explanation, textDirection: TextDirection.ltr),
      ],
    ];
  }

  List<Widget> branchWidgets() {
    final plan = widget.plan;
    final sites = LocalStudyViews.sites(plan);
    final focus = site == null ? null : LocalStudyViews.branch(plan, site!);
    return [
      DropdownButtonFormField<String>(
        key: const ValueKey('branch-site'),
        initialValue: site,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: tr('Explicit site', 'الموقع المحدد'),
        ),
        items: [
          for (final name in sites)
            DropdownMenuItem(value: name, child: Text(name)),
        ],
        onChanged: sites.isEmpty ? null : (s) => setState(() => site = s),
      ),
      if (sites.isEmpty)
        Text(
          tr(
            'No explicit site ownership. No branch was inferred.',
            'لا توجد ملكية موقع صريحة. لم يُستنتج أي فرع.',
          ),
        ),
      if (focus != null) ...[
        Text(
          tr(
            '${focus.names.length} devices · ${focus.internal} internal cables · ${focus.boundary} boundary cables hidden',
            'الأجهزة: ${focus.names.length}، الكابلات الداخلية: ${focus.internal}، كابلات الحدود المخفية: ${focus.boundary}',
          ),
        ),
        if (focus.names.isNotEmpty)
          SizedBox(
            height: 265,
            child: TopologyCanvas(
              key: ValueKey(site),
              allowNodeDrag: false,
              showLegend: false,
              intent: plan.copyWith(
                nodes: [
                  for (final n in plan.nodes)
                    if (focus.names.contains(n.name)) n,
                ],
                links: [
                  for (final l in plan.links)
                    if (focus.names.contains(l.a) && focus.names.contains(l.b))
                      l,
                ],
                addressing: [
                  for (final a in plan.addressing)
                    if (focus.names.contains(a.node)) a,
                ],
                layout: const {},
                notes: const [],
              ),
            ),
          ),
        Text(
          tr(
            'Display only; the original topology and layout are unchanged.',
            'للعرض فقط؛ لم تتغير طوبولوجيا المخطط أو إحداثياته الأصلية.',
          ),
        ),
      ],
    ];
  }

  List<Widget> glossaryWidgets() => [
    TextField(
      decoration: InputDecoration(
        labelText: tr('Search either language', 'ابحث بأي من اللغتين'),
      ),
      onChanged: (q) => setState(() => query = q.trim().toLowerCase()),
    ),
    for (final row in terms.where(
      (t) => t.$1.toLowerCase().contains(query) || t.$2.contains(query),
    ))
      Card(
        child: ExpansionTile(
          title: Text(ar ? row.$2 : row.$1),
          subtitle: Text(
            ar ? row.$1 : row.$2,
            textDirection: ar ? TextDirection.ltr : TextDirection.rtl,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(ar ? row.$4 : row.$3),
            ),
          ],
        ),
      ),
    if (!terms.any(
      (t) => t.$1.toLowerCase().contains(query) || t.$2.contains(query),
    ))
      Text(tr('No matching term.', 'لا يوجد مصطلح مطابق.')),
  ];
}
