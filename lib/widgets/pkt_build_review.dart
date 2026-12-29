import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../screens/plan_engineering_review.dart';
import '../services/dhcp_pool_plan.dart';
import '../services/ipv6_tools.dart';
import '../services/network_tools.dart';
import '../services/network_math.dart';
import '../services/request_understanding/build_readiness.dart';

/// Read-only snapshot of the plan about to be compiled. The caller owns
/// validation, checks the plan identity again after approval, and only then
/// starts its builder or resolves an output folder.
class PktBuildReview extends StatelessWidget {
  const PktBuildReview({
    super.key,
    required this.plan,
    required this.readiness,
    this.replacingFile = false,
    this.copyInsteadOfReplacing = false,
    this.arabic = false,
  });

  final NetworkIntent plan;
  final BuildReadinessResult readiness;
  final bool replacingFile;
  final bool copyInsteadOfReplacing;
  final bool arabic;

  static Future<bool> show(
    BuildContext context, {
    required NetworkIntent plan,
    required BuildReadinessResult readiness,
    bool replacingFile = false,
    bool copyInsteadOfReplacing = false,
    bool? arabic,
  }) async {
    final rtl =
        arabic ??
        (Localizations.localeOf(context).languageCode == 'ar' ||
            Directionality.of(context) == TextDirection.rtl);
    return await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => PktBuildReview(
              plan: plan,
              readiness: readiness,
              replacingFile: replacingFile,
              copyInsteadOfReplacing: copyInsteadOfReplacing,
              arabic: rtl,
            ),
          ),
        ) ??
        false;
  }

  String _t(String en, String ar) => arabic ? ar : en;

  static const _rowLimit = 30;

  String _defaultModel(NetNode node) => node.model?.trim().isNotEmpty == true
      ? node.model!.trim()
      : deviceKindOf(node.type)?.models.firstOrNull ?? '';

  Iterable<String> _dhcpRows() sync* {
    for (final node in plan.nodes) {
      final addressing = node.serviceRules['addressing'];
      if (addressing is Map && addressing['mode'] == 'dhcp') {
        yield '${node.name} — ${_t('DHCP client (address assigned at runtime)', 'عميل DHCP (يُعيَّن العنوان أثناء التشغيل)')}';
      }
      for (final role in node.services) {
        if (role.toLowerCase() == 'dhcpv6') yield '${node.name} — DHCPv6';
        if (role.toLowerCase() != 'dhcp') continue;
        yield '${node.name} — ${_t('DHCP provider', 'مزود DHCP')}';
        if (node.serviceRules['dhcp'] is! Map &&
            node.serviceRules['dhcp'] != null) {
          continue;
        }
        final dhcp = DhcpPoolPlan.configFor(plan, node.name);
        final pools = dhcp?['pools'];
        // Only explicit DHCP fields. Never show a generated running config,
        // request text, arbitrary notes, passwords, or service payloads.
        if (pools is! List) continue;
        for (final pool in pools.whereType<Map>()) {
          final start = pool['startIp'];
          final mask = pool['mask'];
          final gateway = pool['gateway'] ?? pool['defaultRouter'];
          final subnet = pool['network'];
          final prefix = mask is String
              ? NetworkMath.prefixFromMask(mask)
              : null;
          final ipv4 = start is String && prefix != null
              ? NetworkTools.subnet('$start/$prefix')
              : null;
          final fields = [
            if (subnet is String)
              subnet
            else if (ipv4 != null)
              '${ipv4.network}/${ipv4.prefix}',
            if (start is String) '${_t('start', 'البداية')} $start',
            if (gateway is String) '${_t('gateway', 'البوابة')} $gateway',
          ];
          if (fields.isNotEmpty) yield '${node.name} — ${fields.join(' · ')}';
        }
      }
    }
  }

  List<String> _routingRows() => [
    _t(
      'Plan routing: ${plan.routing.toUpperCase()}',
      'توجيه الخطة: ${plan.routing.toUpperCase()}',
    ),
    for (final route in plan.routingInstances) ...[
      [
        route.device,
        route.protocol.toUpperCase(),
        if (route.processId != null) 'PID ${route.processId}',
        if (route.autonomousSystem != null) 'AS ${route.autonomousSystem}',
        if (route.ospfAreas.isNotEmpty)
          '${_t('areas', 'المناطق')} ${route.ospfAreas.join(', ')}',
        if (route.ospfInterfaceAreas.isNotEmpty)
          route.ospfInterfaceAreas.entries
              .map((e) => '${e.key}: ${e.value}')
              .join(', '),
        if (route.networks.isNotEmpty) route.networks.join(', '),
      ].join(' · '),
      for (final entry in [...route.staticRoutes, ...route.ipv6StaticRoutes])
        '${route.device}: ${entry.prefix}/${entry.prefixLength} → ${entry.nextHop}'
            '${entry.administrativeDistance == null ? '' : '  (AD ${entry.administrativeDistance})'}',
    ],
  ];

  String _endpoint(String node, String port) =>
      '$node: ${port.trim().isEmpty ? _t('port not specified', 'المنفذ غير محدد') : port}';

  List<String> _limitRows() => [
    _t(
      'This is an offline file build. It does not open Packet Tracer, verify live routes, acquire DHCP leases, or prove that a ping works.',
      'هذا إنشاء ملف دون اتصال. لا يفتح Packet Tracer ولا يتحقق من المسارات الفعلية أو الحصول على عناوين DHCP أو نجاح اختبار ping.',
    ),
    _t(
      'NetBuilder’s drawing details are preview-only. Packet Tracer draws its own cables. The written file must be checked separately.',
      'تفاصيل الرسم في NetBuilder للمعاينة فقط. يرسم Packet Tracer الكابلات بنفسه، ويجب فحص الملف بعد إنشائه.',
    ),
    if (plan.planningSource == 'packet-tracer-import')
      _t(
        'These imported port labels describe the source plan. Port matching depends on the available device templates; check any reported differences after building.',
        'أسماء هذه المنافذ من الخطة المستوردة. تعتمد مطابقة المنافذ على قوالب الأجهزة المتاحة؛ راجع أي اختلاف بعد الإنشاء.',
      ),
    if (plan.addressing.any((a) => a.ip6Cidr?.isNotEmpty == true))
      _t(
        'IPv6 simulation does not verify that every IPv6 address or route is saved or active in Packet Tracer.',
        'محاكاة IPv6 لا تتحقق من حفظ جميع عناوين أو مسارات IPv6 أو عملها في Packet Tracer.',
      ),
  ];

  Iterable<String> _repairRows(BuildReadinessBlocker blocker) sync* {
    yield blocker.reason;
    if (blocker.alternatives.isNotEmpty) {
      yield* blocker.alternatives;
    } else {
      final reason = blocker.reason.toLowerCase();
      if (reason.contains('port') &&
          (reason.contains('only') ||
              reason.contains('capacity') ||
              reason.contains('enough'))) {
        yield _t(
          'In chat, ask: “Add another switch at the site named above and spread its PCs across both switches.”',
          'اطلب في المحادثة: «أضف مبدلاً آخر في الموقع المذكور ووزع أجهزته على المبدلين».',
        );
      } else if (reason.contains('port') || reason.contains('interface')) {
        yield _t(
          'Edit this connection and select a free, compatible port on each device. Keep the requested hardware unless you choose a replacement.',
          'عدّل الوصلة واختر منفذاً متاحاً ومتوافقاً على كل جهاز. احتفظ بالطراز المطلوب ما لم تختر بديلاً.',
        );
      }
    }
  }

  Widget _section(
    BuildContext context,
    String title,
    Iterable<String> rows, {
    bool initiallyExpanded = false,
    bool fixedOrder = false,
  }) {
    final entries = rows.toList();
    var visibleRows = _rowLimit;
    return StatefulBuilder(
      builder: (_, updateRows) => ExpansionTile(
        title: Text('$title (${entries.length})'),
        initiallyExpanded: initiallyExpanded && entries.length <= 8,
        childrenPadding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (entries.isEmpty)
            Text(_t('None specified.', 'لا توجد تفاصيل محددة.')),
          for (final row in entries.take(visibleRows))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                row,
                textDirection: fixedOrder ? TextDirection.ltr : null,
              ),
            ),
          if (entries.length > visibleRows)
            TextButton(
              onPressed: () => updateRows(() => visibleRows += _rowLimit),
              child: Text(
                _t(
                  'Showing $visibleRows of ${entries.length} · Show ${math.min(_rowLimit, entries.length - visibleRows)} more',
                  'تظهر $visibleRows من أصل ${entries.length} · عرض ${math.min(_rowLimit, entries.length - visibleRows)} أخرى',
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final links = plan.wiredLinks;
    final subnets = <String>{
      for (final address in plan.addressing)
        if (NetworkTools.subnet(address.ipCidr) case final info?)
          if (info.network != '0.0.0.0' || info.prefix == 0)
            '${info.network}/${info.prefix}',
      for (final address in plan.addressing)
        if (Ipv6Tools.prefixInfo(address.ip6Cidr ?? '') case final ipv6?)
          '${ipv6['network']}${ipv6['prefix']}',
    };
    final blockers = readiness.blockers;
    return Directionality(
      textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('Review .pkt build', 'مراجعة إنشاء ملف .pkt')),
        ),
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 740),
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Text(
                    plan.projectName,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    _t(
                      '${plan.nodes.length} devices · ${links.length} links · ${plan.vlans.length} VLANs · ${subnets.length} subnets',
                      '${plan.nodes.length} أجهزة · ${links.length} وصلات · ${plan.vlans.length} شبكات VLAN · ${subnets.length} شبكات فرعية',
                    ),
                  ),
                  if (copyInsteadOfReplacing)
                    Text(
                      _t(
                        'This builds a separate copy of the reviewed plan. It does not overwrite or confirm the contents of the previously selected file.',
                        'يُنشئ هذا نسخة منفصلة من الخطة المراجَعة ولا يستبدل الملف السابق أو يؤكد محتوياته.',
                      ),
                    )
                  else if (replacingFile)
                    Text(
                      _t(
                        'Continuing requests a rewrite of the existing file. Cancel leaves that file alone.',
                        'المتابعة تطلب إعادة كتابة الملف الحالي. الإلغاء يبقي الملف كما هو.',
                      ),
                    ),
                  if (!readiness.canBuild)
                    _section(
                      context,
                      _t('Fix before building', 'ما يجب إصلاحه قبل الإنشاء'),
                      blockers.expand(_repairRows),
                      initiallyExpanded: true,
                      fixedOrder: true,
                    ),
                  if (readiness.warnings.isNotEmpty)
                    _section(
                      context,
                      _t('Warnings to review', 'تحذيرات للمراجعة'),
                      readiness.warnings.expand(
                        (b) => [b.reason, ...b.alternatives],
                      ),
                      initiallyExpanded: true,
                      fixedOrder: true,
                    ),
                  _section(
                    context,
                    _t('Devices and models', 'الأجهزة والطرازات'),
                    plan.nodes.map((node) {
                      final model = _defaultModel(node);
                      return '${node.name} — ${node.type} · ${model.isEmpty ? _t('model not specified', 'الطراز غير محدد') : model}'
                          '${node.variantKey == null ? '' : ' · ${node.variantKey}'}'
                          '${node.modules.isEmpty ? '' : ' + ${node.modules.join(', ')}'}';
                    }),
                    initiallyExpanded: true,
                    fixedOrder: true,
                  ),
                  _section(
                    context,
                    _t('Connections and cables', 'الوصلات والكابلات'),
                    links.map(
                      (link) =>
                          '${_endpoint(link.a, link.aIf)} ↔ ${_endpoint(link.b, link.bIf)}'
                          ' · ${link.cable ?? _t('cable not specified', 'نوع الكابل غير محدد')}'
                          '${link.dce == null ? '' : ' · DCE: ${link.dce}'}',
                    ),
                    initiallyExpanded: true,
                    fixedOrder: true,
                  ),
                  _section(
                    context,
                    _t('VLANs and subnets', 'شبكات VLAN والشبكات الفرعية'),
                    [
                      for (final vlan in plan.vlans) 'VLAN $vlan',
                      for (final subnet in subnets) subnet,
                      for (final iface in plan.interfaces)
                        if (iface.accessVlan != null ||
                            iface.nativeVlan != null ||
                            iface.mode == 'trunk' ||
                            iface.trunkAllowedVlans.isNotEmpty)
                          [
                            '${iface.device} ${iface.iface}',
                            if (iface.mode != null) iface.mode!,
                            if (iface.accessVlan != null)
                              'VLAN ${iface.accessVlan}',
                            if (iface.nativeVlan != null)
                              '${_t('native', 'الأصلية')} ${iface.nativeVlan}',
                            if (iface.trunkAllowedVlans.isNotEmpty)
                              iface.trunkAllowedVlans.join(', '),
                          ].join(' · '),
                      for (final address in plan.addressing)
                        [
                          '${address.node} ${address.iface}:',
                          if (address.ipCidr != '0.0.0.0/0' &&
                              address.ipCidr.isNotEmpty)
                            address.ipCidr,
                          if (address.ip6Cidr?.isNotEmpty == true)
                            address.ip6Cidr!,
                        ].join(' '),
                    ],
                    fixedOrder: true,
                  ),
                  _section(context, 'DHCP', _dhcpRows(), fixedOrder: true),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      key: const ValueKey('pkt-review-service-evidence'),
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => PlanEngineeringReview(
                            plan: plan,
                            brief: '',
                            style: 'campus',
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.fact_check_outlined),
                      label: Text(
                        _t(
                          'Check planned services and expected behavior',
                          'تحقّق من الخدمات والسلوك المتوقع في الخطة',
                        ),
                      ),
                    ),
                  ),

                  _section(
                    context,
                    _t('Routing', 'التوجيه'),
                    _routingRows(),
                    fixedOrder: true,
                  ),
                  _section(
                    context,
                    _t(
                      'What this build cannot verify',
                      'ما لا يمكن التحقق منه أثناء الإنشاء',
                    ),
                    _limitRows(),
                    initiallyExpanded: true,
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(_t('Cancel', 'إلغاء')),
                ),
                if (readiness.canBuild)
                  FilledButton.icon(
                    key: const ValueKey('approve-pkt-build'),
                    icon: const Icon(Icons.description_outlined),
                    onPressed: () => Navigator.pop(context, true),
                    label: Text(
                      replacingFile
                          ? _t('Rebuild .pkt', 'إعادة إنشاء .pkt')
                          : copyInsteadOfReplacing
                          ? _t('Build a copy', 'بناء نسخة')
                          : _t('Build .pkt', 'إنشاء .pkt'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
