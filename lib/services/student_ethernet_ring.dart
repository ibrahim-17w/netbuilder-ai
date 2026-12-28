import '../models/network_intent.dart';

/// Exact small isolated Ethernet ring with requested per-switch client roles.
class StudentEthernetRing {
  /// Describe the same model used by the chat draft, not an independently guessed topology.
  static String describe(
    NetworkIntent plan, {
    required bool arabic,
    required bool saved,
  }) {
    final switches = plan.nodes
        .where((n) => n.type == 'switch')
        .map((n) => n.name)
        .toSet();
    final pcs = plan.nodes.where((n) => n.type == 'pc').length;
    final backbone = plan.links
        .where((l) => switches.contains(l.a) && switches.contains(l.b))
        .toList();
    final cycle = [
      backbone.first.a,
      for (final cable in backbone) cable.b,
    ].join(' → ');
    final count = switches.length;
    final cables = plan.links.length;
    if (arabic) {
      final status = saved
          ? 'حُفظ المخطط محلياً.'
          : 'هذا اقتراح فقط؛ لم يُحفظ مخطط.';
      return '$status\n$count سويتش، $pcs حاسوب، $cables كابلاً: ${backbone.length} للحلقة و$pcs لتوصيل الحواسيب. مسار الحلقة: $cycle. '
          'يوصل كل سويتش حاسوباً واحداً، ويضاف حاسوبان على SW1. يبقى الكابلان المتصلان به في مكانهما. '
          'الجذر المقصود لـ STP في VLAN 1 هو SW1. يمنع STP حلقة إعادة التوجيه بحجب مسار زائد منطقياً، وليس بإزالة كابل. لم تُقَس حالة التقارب في المحاكي، ولم يُصدَّر ملف أو يُعدّل أي جهاز فعلي.';
    }
    final status = saved ? 'Draft saved locally.' : 'Proposed only; not saved.';
    return '$status\n$count switches, $pcs PCs, $cables cables: ${backbone.length} inter-switch and $pcs access. Ring: $cycle. '
        'Attach one PC per switch, plus two more to SW1. Keep both physical links to SW1. '
        'SW1 is the intended STP root for VLAN 1. STP blocks a redundant forwarding path without removing a cable. '
        'Convergence was not measured; no file was exported or hardware changed.';
  }

  static NetworkIntent? draft(String project, String raw) {
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[\u0660-\u0669]'),
      (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString(),
    );
    bool h(String p) => RegExp(p).hasMatch(t);
    if (!h(
          r'\b(?:sketch|draft|design) an isolated\b|ارسم حلقة ethernet بمختبرر? وهمي',
        ) ||
        !h(r'\b(?:ethernet|ethenret) ring\b|حلقة ethernet') ||
        !h(r'\b(?:closed ring)\b|حلقة مغلقة') ||
        !h(r'\bspanning[- ]tree\b') ||
        !h(
          r'\b(?:one|1) pc on every switch\b|(?:كمبيوتر|كمبويتر) بكل (?:سويتش|سوتش)',
        ) ||
        !h(
          r'\b(?:two|2) additional pcs only on switch 1\b|كمبيوترين زيادة بس على السويتش الأول',
        ) ||
        !h(r'\bswitch 1 the intended root\b|الأول root') ||
        h(
          r'\b(?:no draft|do not (?:sketch|draft|create)|configure real|replace|add a router|export now)\b|لا ترسم|لا تحفظ|استبدل',
        )) {
      return null;
    }
    final m = RegExp(
      r'\b(\d+)\s+(?:switches|swtiches)\b|(\d+)\s+(?:سويتش|سوتش)',
    ).allMatches(t).toList();
    if (m.length != 1) return null;
    final count = int.tryParse((m.single[1] ?? m.single[2])!);
    if (count == null || count < 3 || count > 24) return null;
    final nodes = <NetNode>[];
    final links = <NetLink>[];
    for (var i = 1; i <= count; i++) {
      nodes.add(NetNode(name: 'SW$i', type: 'switch', model: '2960-24TT'));
      final next = i == count ? 1 : i + 1;
      links.add(
        NetLink(
          a: 'SW$i',
          aIf: 'FastEthernet0/1',
          b: 'SW$next',
          bIf: 'FastEthernet0/2',
          cable: 'copper-cross',
          exactPorts: true,
        ),
      );
    }
    for (var i = 1; i <= count + 2; i++) {
      nodes.add(NetNode(name: 'PC$i', type: 'pc', model: 'PC-PT'));
      final sw = i <= count ? i : 1;
      final port = i <= count ? 3 : i - count + 3;
      links.add(
        NetLink(
          a: 'SW$sw',
          aIf: 'FastEthernet0/$port',
          b: 'PC$i',
          bIf: 'FastEthernet0',
          cable: 'copper',
          exactPorts: true,
        ),
      );
    }
    return NetworkIntent(
      projectName: project,
      nodes: nodes,
      links: links,
      routing: 'none',
      security: const SecurityIntent(spanningTree: true),
      notes: const [
        'SW1 is the intended STP root for VLAN 1. Physical cycle remains intact. Simulator convergence not measured.',
      ],
    );
  }
}
