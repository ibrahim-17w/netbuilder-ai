import '../models/network_intent.dart';
import 'knowledge_index.dart';
import 'networking_catalog.dart';
import 'offline_assistant_service.dart';

enum _QuestionShape {
  comparison,
  opsAndMigration,
  troubleshoot,
  howtoConfig,
  designSizing,
  definition,
}

enum _NetworkDomain {
  physicalL1,
  switchingL2,
  routingL3,
  transportL4,
  security,
  wireless,
  netops,
  services,
  general,
}

/// Compositional domain-fallback layer for genuine networking questions that do
/// not hit an exact corpus entry verbatim.
///
/// Always answers with real engineering method, layer context, and actionable
/// verification checks — never emits coverage-wall phrasing.
class CompositionalFallback {
  const CompositionalFallback._();

  static const String _arabicLead =
      'أوامر الأجهزة إنجليزية، لذا سأعرض الخطوات الفنية بالإنجليزية مع إرشادك مباشرة:';

  static AssistantReply? compose({
    required String rawText,
    required String understood,
    required bool arabic,
    required List<KnowledgeHit> nearHits,
    NetworkIntent? plan,
    Map<String, dynamic>? pktAnalysis,
    String intent = 'missing',
  }) {
    final text = understood.trim().isEmpty
        ? rawText.trim().toLowerCase()
        : understood.trim().toLowerCase();
    if (text.isEmpty) return null;

    final shape = _classifyShape(text);
    final domain = _classifyDomain(text);

    final body = StringBuffer();
    final quickReplies = <String>[];

    if (arabic) {
      body
        ..writeln(_arabicLead)
        ..writeln();
    }

    switch (shape) {
      case _QuestionShape.comparison:
        _writeComparison(
          body,
          text,
          domain,
          nearHits,
          quickReplies,
          arabic: arabic,
        );
      case _QuestionShape.opsAndMigration:
        _writeOpsGuidance(
          body,
          text,
          domain,
          nearHits,
          quickReplies,
          arabic: arabic,
        );
      case _QuestionShape.troubleshoot:
        _writeTroubleshootGuidance(
          body,
          text,
          domain,
          nearHits,
          quickReplies,
          arabic: arabic,
        );
      case _QuestionShape.howtoConfig:
        _writeHowToGuidance(
          body,
          text,
          domain,
          nearHits,
          quickReplies,
          arabic: arabic,
        );
      case _QuestionShape.designSizing:
        _writeDesignGuidance(
          body,
          text,
          domain,
          nearHits,
          quickReplies,
          arabic: arabic,
        );
      case _QuestionShape.definition:
        _writeDefinitionGuidance(
          body,
          text,
          domain,
          nearHits,
          quickReplies,
          arabic: arabic,
        );
    }

    if (plan != null && plan.nodes.isNotEmpty) {
      body
        ..writeln()
        ..writeln(
          arabic
              ? '**سياق المختبر المفتوح:** `${plan.projectName}` يحتوي على '
                    '${plan.nodes.length} جهاز/أجهزة و${plan.links.length} وصلة '
                    '(التوجيه: ${plan.routing}).'
              : '**Active lab context:** `${plan.projectName}` has '
                    '${plan.nodes.length} device(s) and ${plan.links.length} link(s) '
                    '(routing: ${plan.routing}).',
        );
    } else if (pktAnalysis != null && pktAnalysis.isNotEmpty) {
      final name = '${pktAnalysis['name'] ?? 'capture.pkt'}';
      final devCount = pktAnalysis['deviceCount'] ?? 0;
      body
        ..writeln()
        ..writeln(
          arabic
              ? '**سياق الملف المفتوح:** الملف `$name` ($devCount جهاز/أجهزة) محمّل للفحص.'
              : '**Open file context:** `$name` ($devCount device(s)) is loaded '
                    'for inspection.',
        );
    }

    if (nearHits.isNotEmpty) {
      body
        ..writeln()
        ..writeln(
          arabic
              ? '**أدلة مرتبطة يمكنك فتحها فوراً:**'
              : '**Related guides you can open right away:**',
        );
      for (final hit in nearHits.take(2)) {
        final summary = _oneLine(hit);
        body.writeln(
          summary.isEmpty
              ? '- **${hit.title}**'
              : '- **${hit.title}** — $summary',
        );
        final sample = KnowledgeIndex.sampleQuestion(hit);
        if (!quickReplies.contains(sample) && quickReplies.length < 3) {
          quickReplies.add(sample);
        }
      }
    }

    body
      ..writeln()
      ..writeln(_narrowingQuestion(shape, domain, arabic: arabic));

    for (final chip in _defaultChips(domain, arabic: arabic)) {
      if (quickReplies.length >= 3) break;
      if (!quickReplies.contains(chip)) quickReplies.add(chip);
    }
    final notMeantChip = arabic ? 'ليس هذا ما أقصد' : 'Not what I meant?';
    if (!quickReplies.contains(notMeantChip)) {
      quickReplies.add(notMeantChip);
    }

    return AssistantReply(
      body.toString().trimRight(),
      quickReplies: quickReplies,
      intent: intent,
    );
  }

  static _QuestionShape _classifyShape(String t) {
    if (RegExp(
      r'\b(?:vs\.?|versus|difference\s+between|compare)\b',
    ).hasMatch(t)) {
      return _QuestionShape.comparison;
    }
    if (RegExp(
      r'\b(?:post-change|pre-change|change\s+window|validate\s+a?\s*change|'
      r'rollback|failover|brownfield|greenfield|migration|rack\s+elevation|'
      r'source\s+of\s+truth|digital\s+twin|intent-based|document(?:ation)?|'
      r'optical\s+lan|passive\s+optical)\b',
    ).hasMatch(t)) {
      return _QuestionShape.opsAndMigration;
    }
    if (RegExp(
      r'\b(?:troubleshoot|diagnos|debug|broken|failing|cannot|can.?t|'
      r'unreachable|timeout|timed\s+out|packet\s+loss|jitter|latency|slow|'
      r'drop(?:ping)?|flap(?:ping)?|err-?disable)\b',
    ).hasMatch(t)) {
      return _QuestionShape.troubleshoot;
    }
    if (RegExp(
      r'\b(?:plan|design|architect|hospital|campus|office|branch|scale|sizing)\b',
    ).hasMatch(t)) {
      return _QuestionShape.designSizing;
    }
    if (RegExp(
      r'\b(?:how\s+(?:do|can|should|would|to)|configure|setup|set\s+up|'
      r'enable|measure|test|build|deploy|implement)\b',
    ).hasMatch(t)) {
      return _QuestionShape.howtoConfig;
    }
    return _QuestionShape.definition;
  }

  static _NetworkDomain _classifyDomain(String t) {
    if (RegExp(
      r'\b(?:rack|elevation|fiber|fibre|optical|pon|gpon|pol|cable|cat6|'
      r'cat6a|transceiver|sfp|qsfp|duplex|rj45|patch\s+panel|l1)\b',
    ).hasMatch(t)) {
      return _NetworkDomain.physicalL1;
    }
    if (RegExp(
      r'\b(?:vlan|trunk|stp|rstp|mstp|pvst|etherchannel|lacp|pagp|switch|'
      r'switchport|bpdu|portfast|mac|l2)\b',
    ).hasMatch(t)) {
      return _NetworkDomain.switchingL2;
    }
    if (RegExp(
      r'\b(?:ospf|bgp|eigrp|isis|rip|route|routing|mpls|sd-wan|sdwan|vrf|'
      r'hsrp|vrrp|glbp|ecmp|pbr|failover|wan|l3)\b',
    ).hasMatch(t)) {
      return _NetworkDomain.routingL3;
    }
    if (RegExp(
      r'\b(?:jitter|latency|throughput|tcp|udp|quic|mss|mtu|qos|dscp|'
      r'iperf|bufferbloat|congestion|l4)\b',
    ).hasMatch(t)) {
      return _NetworkDomain.transportL4;
    }
    if (RegExp(
      r'\b(?:acl|firewall|vpn|ipsec|wireguard|tls|ssl|ssh|aaa|radius|'
      r'tacacs|802\.1x|ztna|nac|ddos|port\s+security|sase)\b',
    ).hasMatch(t)) {
      return _NetworkDomain.security;
    }
    if (RegExp(
      r'\b(?:wifi|wi-fi|wlan|ssid|wireless|access\s+point|wlc|roaming)\b',
    ).hasMatch(t)) {
      return _NetworkDomain.wireless;
    }
    if (RegExp(
      r'\b(?:digital\s+twin|source\s+of\s+truth|intent-based|post-change|'
      r'pre-change|change\s+window|brownfield|migration|document(?:ation)?|'
      r'ansible|netmiko|napalm|netconf|restconf|yang|telemetry)\b',
    ).hasMatch(t)) {
      return _NetworkDomain.netops;
    }
    if (RegExp(
      r'\b(?:dhcp|dns|ntp|nat|pat|snmp|syslog|netflow|http|https)\b',
    ).hasMatch(t)) {
      return _NetworkDomain.services;
    }
    return _NetworkDomain.general;
  }

  static void _writeComparison(
    StringBuffer b,
    String text,
    _NetworkDomain domain,
    List<KnowledgeHit> nearHits,
    List<String> quickReplies, {
    required bool arabic,
  }) {
    final sides = _extractComparisonSides(text);
    final left = sides.$1;
    final right = sides.$2;
    b
      ..writeln(
        arabic
            ? '**مقارنة $left مقابل $right**'
            : '**Comparing $left vs $right**',
      )
      ..writeln();

    final leftTech = _findCatalogByMention(left);
    final rightTech = _findCatalogByMention(right);
    if (leftTech != null) {
      b.writeln('- **${leftTech.name}:** ${leftTech.summary}');
    }
    if (rightTech != null) {
      b.writeln('- **${rightTech.name}:** ${rightTech.summary}');
    }

    if (text.contains('sd-wan') && text.contains('mpls')) {
      if (arabic) {
        b
          ..writeln(
            '- **الربط الأساسي مقابل الطبقة الذكية (Underlay vs Overlay):** تقنية MPLS توفر نقل WAN خاصاً مع اتفاقية جودة SLA ومسار ثابت، بينما تبني SD-WAN طبقة ذكية توجّه التطبيقات تلقائياً عبر الفايبر وLTE/5G وMPLS معاً.',
          )
          ..writeln(
            '- **التحكم والتكلفة:** تتطلب MPLS كلفة أعلى لكل ميجابايت وتنسيق BGP مع المزود، بينما توحّد SD-WAN السياسة المركزية وتخفض التكلفة عبر أنفاق IPsec مشفرة.',
          )
          ..writeln(
            '- **متى تجمعهما:** احتفظ بـ MPLS للمكالمات والأنظمة الحساسة للتأخير، وادمج معها خطوط الإنترنت عبر SD-WAN للتحمل المزدوج.',
          );
        quickReplies.add('كيف أعد نفق Site-to-Site IPsec VPN؟');
      } else {
        b
          ..writeln(
            '- **Underlay vs overlay:** MPLS is a carrier-managed WAN transport '
            'with private SLA guarantees and deterministic pathing; SD-WAN is an '
            'application-aware overlay that can steer traffic dynamically across '
            'broadband, LTE/5G, and MPLS.',
          )
          ..writeln(
            '- **Control & cost:** MPLS charges per circuit/Mbps with carrier '
            'BGP coordination; SD-WAN centralizes policy/orchestration and lowers '
            'branch bandwidth cost using encrypted IPsec tunnels.',
          )
          ..writeln(
            '- **When to combine:** Keep MPLS for latency-sensitive voice/ERP '
            'and pair it with broadband under SD-WAN for active-active failover.',
          );
        quickReplies.add('How does a site-to-site VPN work');
      }
    } else if (arabic) {
      b
        ..writeln(
          '- **النطاق والطبقة:** ${_domainRoleLine(domain, arabic: true)}',
        )
        ..writeln(
          '- **التحكم والتشغيل:** قارن بين طريقة إدارة الحالة (سياسة ثابتة أم توجيه ديناميكي)، وسرعة التحول عند التعطل، وتعقيد التشغيل.',
        )
        ..writeln(
          '- **قاعدة الاختيار:** اختر الحل الأبسط الذي يحقق متطلبات الفشل الاحتياطي والعزل والأمان.',
        );
    } else {
      b
        ..writeln('- **Scope & layer:** ${_domainRoleLine(domain)}')
        ..writeln(
          '- **Control & operations:** Compare how state is maintained '
          '(static policy vs dynamic control plane), failure convergence speed, '
          'and licensing/hardware overhead.',
        )
        ..writeln(
          '- **Decision rule:** Pick the simpler option that meets your '
          'failover, segmentation, and visibility requirements.',
        );
    }
  }

  static void _writeOpsGuidance(
    StringBuffer b,
    String text,
    _NetworkDomain domain,
    List<KnowledgeHit> nearHits,
    List<String> quickReplies, {
    required bool arabic,
  }) {
    if (text.contains('digital twin')) {
      b
        ..writeln(
          arabic
              ? '**التوأم الرقمي للشبكة (Network Digital Twin)**'
              : '**Network Digital Twin — Core Concept & Practice**',
        )
        ..writeln()
        ..writeln(
          arabic
              ? 'التوأم الرقمي نموذج افتراضي متزامن للشبكة وإعداداتها وجداول التوجيه لاختبار أثر أي تعديل قبل تطبيقه في الإنتاج.'
              : 'A network digital twin is a live-synchronized virtual model of '
                    'your topology, device configs, and forwarding state used to test '
                    'changes and blast radius before touching production.',
        )
        ..writeln(
          arabic
              ? '- **المدخلات:** ملفات الإعدادات وجداول التوجيه والـ MAC/ARP ومخطط الكابلات.'
              : '- **Inputs:** Device configs, routing/MAC/ARP tables, and physical '
                    'link inventory.',
        )
        ..writeln(
          arabic
              ? '- **الاستخدامات:** فحص الوصول قبل التغيير، وتحليل أثر الجدار الناري، ومحاكاة الفشل (في المختبرات عبر Packet Tracer أو GNS3).'
              : '- **Primary uses:** Pre-change reachability validation, ACL/firewall '
                    'impact analysis, and failover simulation (for labs, Packet Tracer or '
                    'GNS3/Containerlab serve as the modeling sandbox).',
        );
      return;
    }
    if (text.contains('source of truth')) {
      b
        ..writeln(
          arabic
              ? '**مصدر الحقيقة الوحيد للشبكة (Network Source of Truth / SoT)**'
              : '**Network Source of Truth (SoT)**',
        )
        ..writeln()
        ..writeln(
          arabic
              ? 'هو قاعدة البيانات المعتمدة (مثل NetBox أو Nautobot) التي توثق البادئات والـ VLANs وأرقام AS والكابلات وأدوار الأجهزة.'
              : 'A Source of Truth is the authoritative database (such as NetBox or '
                    'Nautobot, or a version-controlled YAML/JSON inventory) defining '
                    'intended prefixes, VLANs, ASNs, cabling, and device roles.',
        )
        ..writeln(
          arabic
              ? '- **القاعدة الذهبية:** الأجهزة تعكس الـ SoT، ولا يُعتمد الانحراف الحي على الأجهزة كمرجع.'
              : '- **Golden rule:** Devices reflect the SoT — never treat live '
                    'running-config drift as the authoritative record.',
        )
        ..writeln(
          arabic
              ? '- **سير العمل:** نمذجة IPAM/VLANs -> توليد الإعدادات -> النشر -> تدقيق الحالة الفعلية.'
              : '- **Workflow:** Model IPAM/VLANs -> generate configs -> deploy -> '
                    'audit actual state against intended state.',
        );
      return;
    }
    if (text.contains('intent-based')) {
      b
        ..writeln(
          arabic
              ? '**الشبكات القائمة على النوايا (Intent-Based Networking)**'
              : '**Intent-Based Networking (IBN)**',
        )
        ..writeln()
        ..writeln(
          arabic
              ? 'تحوّل الشبكات القائمة على النوايا أهداف العمل والأمان (مثل عزل الضيوف أو ضمان جودة الصوت) إلى إعدادات محققة ومراقبة مستمرة.'
              : 'Intent-based networking translates high-level business/security '
                    'outcomes (such as isolating guest traffic or guaranteeing voice SLA) '
                    'into validated device configurations and continuous state checks.',
        )
        ..writeln(
          arabic
              ? '- **المراحل الأربع:** ترجمة النية -> التحقق قبل التنفيذ -> الأتمتة -> مراقبة التطابق باستمرار.'
              : '- **Four stages:** Translate intent -> validate pre-deploy -> '
                    'automate rollout -> continuously assure telemetry matches intent.',
        );
      return;
    }
    if (text.contains('brownfield')) {
      b
        ..writeln(
          arabic
              ? '**منهجية التحديث المتدرج (Brownfield Migration)**'
              : '**Brownfield Network Migration Approach**',
        )
        ..writeln()
        ..writeln(
          arabic
              ? 'ترقية شبكة قائمة حية على مراحل آمنة دون انقطاع كامل للخدمة.'
              : 'A brownfield migration modernizes an existing live network in '
                    'phases without a clean-slate outage.',
        )
        ..writeln(
          arabic
              ? '1. **الاكتشاف والمرجع الأساسي:** احفظ الإعدادات وجداول التوجيه والـ ARP/MAC قبل أي تعديل.'
              : '1. **Discover & baseline:** Export configs, ARP/MAC tables, and '
                    'routing neighbors before changing anything.',
        )
        ..writeln(
          arabic
              ? '2. **التعايش والربط المؤقت:** صل الشبكة القديمة بالجديدة عبر وصلات ترانك أو طبقة ثالثة.'
              : '2. **Bridge & coexist:** Interconnect new core/VLANs via tagged '
                    'trunks or routed transit links with temporary redistribution or '
                    'higher-priority static/HSRP cutover.',
        )
        ..writeln(
          arabic
              ? '3. **الترحيل والتحقق:** انقل كل قسم في نافذة صيانة مع خطة تراجع مختبرة.'
              : '3. **Cutover & verify:** Move one segment per change window and '
                    'retain a tested rollback path.',
        );
      return;
    }
    if (text.contains('rack elevation')) {
      b
        ..writeln(
          arabic
              ? '**كيفية توثيق ترتيب الخزانة (Rack Elevation)**'
              : '**How to Document Rack Elevation**',
        )
        ..writeln()
        ..writeln(
          arabic
              ? '1. **توثيق وحدات U من الأسفل للأعلى:** سجّل كل جهاز (UPS، لوحة توصيل، سويتشات، راوترات) مع ارتفاعه.'
              : '1. **Record U-positions (bottom-up):** Map each chassis (e.g., U1 '
                    'UPS, U10 patch panel, U12 access switch, U20 core/router) with '
                    'height in rack units (1U/2U).',
        )
        ..writeln(
          arabic
              ? '2. **البيانات الفيزيائية:** الاسم البرمجي والرقم التسلسلي ومغذيات الطاقة A/B واتجاه التهوية.'
              : '2. **Label physical attributes:** Hostname, serial/asset tag, '
                    'power circuit (PDU A/B), and front-to-back airflow.',
        )
        ..writeln(
          arabic
              ? '3. **الربط بجدول المنافذ:** اربط المخطط بمصفوفة التوصيل ونوع الألياف/الكابلات.'
              : '3. **Pair with a port-mapping sheet:** Document uplink ports, '
                    'transceiver types (SFP/DAC/Cat6a), and patch-panel numbers.',
        );
      return;
    }
    if (text.contains('passive optical') || text.contains('optical lan')) {
      b
        ..writeln(
          arabic
              ? '**الشبكة الضوئية السلبية (Passive Optical LAN / GPON)**'
              : '**Passive Optical LAN (POL / GPON in Enterprise)**',
        )
        ..writeln()
        ..writeln(
          arabic
              ? 'تستبدل الشبكة الضوئية السلبية خزائن التوزيع النحاسية بوحدة OLT مركزية ومقسّمات ألياف خاملة ووحدات ONT طرفية.'
              : 'A Passive Optical LAN replaces traditional copper access-switch '
                    'closets with centralized Optical Line Terminals (OLTs), unpowered '
                    'fiber splitters, and edge Optical Network Terminals (ONTs) at desks '
                    'or APs.',
        )
        ..writeln(
          arabic
              ? '- **المزايا:** مدى يصل إلى 20 كم، وتقليل عدد الخزائن والطاقة والتبريد.'
              : '- **Pros:** Long fiber reach (up to 20 km), fewer IDF closets/UPS '
                    'units, lower power/cooling.',
        )
        ..writeln(
          arabic
              ? '- **الاعتبارات:** مشاركة السعة على المقسّم والحاجة لإدارة خاصة بنظام PON.'
              : '- **Trade-offs:** Shared splitter bandwidth and specialized PON '
                    'management compared to standard Ethernet switches.',
        );
      return;
    }
    if (text.contains('failover')) {
      b
        ..writeln(
          arabic
              ? '**اختبار التحول الاحتياطي (Failover) دون التسبب بانقطاع**'
              : '**Testing Failover Without Causing an Outage**',
        )
        ..writeln()
        ..writeln(
          arabic
              ? '1. **التحقق من الجاهزية المسبقة:** افحص المسارات البديلة وحالة `show standby brief` ومسارات STP الاحتياطية قبل فصل أي وصلة.'
              : '1. **Pre-verify standby readiness:** Confirm secondary routes, '
                    'HSRP/VRRP standby state (`show standby brief`), and spanning-tree '
                    'alternate paths before pulling a link.',
        )
        ..writeln(
          arabic
              ? '2. **تصريف الحركة بسلاسة:** ارفع كلفة OSPF أو فعّل الإغلاق المتدرج قبل فصل المنفذ لتنتقل الجلسات دون فقد حزم.'
              : '2. **Use controlled graceful drain:** Lower OSPF cost / BGP '
                    'local-pref or enable graceful shutdown (`g-shut`) before shutting a '
                    'physical port so flows shift before link loss.',
        )
        ..writeln(
          arabic
              ? '3. **الاختبار مع مراقبة مستمرة:** شغّل `ping` و`iperf3` وتحقق من تماثل مسار الذهاب والعودة.'
              : '3. **Test in a maintenance window with continuous probes:** Run '
                    'continuous `ping` / `iperf3` and verify symmetric return paths, '
                    'then fail back and confirm counters settle.',
        );
      quickReplies.add(arabic ? 'كيف أضبط HSRP؟' : 'How do I configure HSRP');
      return;
    }
    if (text.contains('post-change') ||
        text.contains('validate') ||
        text.contains('change window') ||
        text.contains('document')) {
      b
        ..writeln(
          arabic
              ? '**التحقق قبل وبعد التغيير وتوثيق الشبكة**'
              : '**Change Validation, Documentation & Post-Change Review**',
        )
        ..writeln()
        ..writeln(
          arabic
              ? '1. **حفظ الحالة الأساسية قبل التعديل:** انسخ مخرجات `show running-config` و`show ip interface brief` و`show ip route` و`show ip ospf neighbor` و`show interfaces trunk`.'
              : '1. **Pre-change baseline:** Save `show running-config`, '
                    '`show ip interface brief`, `show ip route`, `show ip ospf neighbor`, '
                    'and `show interfaces trunk` outputs before any edit.',
        )
        ..writeln(
          arabic
              ? '2. **الفحص أثناء نافذة التغيير:** تحقق من جيران التوجيه والوصول عبر `ping`/`tracert` وعمل DNS والخدمات.'
              : '2. **In-window verification:** Validate control-plane adjacency, '
                    'end-to-end ping/traceroute, and application/DNS resolution against '
                    'success criteria.',
        )
        ..writeln(
          arabic
              ? '3. **ما بعد التغيير والتوثيق:** قارن المخرجات، وحدّث جدول العناوين والمخطط، واحفظ الإعدادات بأمر `write memory`.'
              : '3. **Post-change & documentation:** Diff pre vs post outputs, '
                    'update topology diagrams + IPAM/rack notes, save startup-config '
                    '(`write memory`), and record rollback lessons.',
        );
      return;
    }

    b
      ..writeln(
        arabic
            ? '**منهجية الهندسة والتشغيل**'
            : '**Network Engineering Method**',
      )
      ..writeln()
      ..writeln('- ${_domainRoleLine(domain, arabic: arabic)}')
      ..writeln('- ${_domainVerifyLine(domain, arabic: arabic)}');
  }

  static void _writeTroubleshootGuidance(
    StringBuffer b,
    String text,
    _NetworkDomain domain,
    List<KnowledgeHit> nearHits,
    List<String> quickReplies, {
    required bool arabic,
  }) {
    if (text.contains('jitter')) {
      b
        ..writeln(
          arabic
              ? '**قياس الـ Jitter وتذبذب التأخير على وصلة WAN**'
              : '**Measuring Jitter & Packet Delay Variation on a WAN Link**',
        )
        ..writeln()
        ..writeln(
          arabic
              ? 'الـ Jitter هو تذبذب زمن وصول الحزم، ويؤثر على الصوت والفيديو قبل امتلاء السعة الترددية.'
              : 'Jitter is the variation in packet inter-arrival delay, which breaks '
                    'real-time voice/video before raw bandwidth runs out.',
        )
        ..writeln(
          arabic
              ? '1. **اختبار UDP فعال:** نفّذ `iperf3 -c <target> -u -b 10M` لقراءة قيمة `Jitter (ms)` ونسبة الفقد بدقة.'
              : '1. **Active UDP test:** Run `iperf3 -c <target> -u -b 10M` — '
                    'the server report prints exact `Jitter (ms)` and packet loss %.',
        )
        ..writeln(
          arabic
              ? '2. **مسبار Cisco IP SLA:** فعّل `udp-jitter` وتابع `show ip sla statistics`.'
              : '2. **Cisco IP SLA probe:** Configure `udp-jitter` IP SLA (`show ip '
                    'sla statistics`) for continuous WAN MOS/jitter visibility.',
        )
        ..writeln(
          arabic
              ? '3. **فحص سريع:** نفّذ `mtr -r -c 100 <host>` وافحص سقوط الطوابير عبر `show policy-map interface`.'
              : '3. **Quick sanity:** Run `mtr -r -c 100 <host>` or extended ping '
                    'and inspect min/avg/max RTT spread and queuing drops on WAN '
                    'interfaces (`show policy-map interface`).',
        );
      return;
    }
    if (arabic) {
      b
        ..writeln('**خطة التشخيص المطبّقة حسب الطبقات**')
        ..writeln()
        ..writeln(
          '1. **تحديد نطاق العطل:** هل المشكلة في جهاز واحد أم في VLAN أم في الموقع بالكامل؟',
        )
        ..writeln(
          '2. **العزل حسب الطبقة:** ${_domainVerifyLine(domain, arabic: true)}',
        )
        ..writeln(
          '3. **مراجعة آخر تغيير:** قارن حالة المنافذ ووسوم VLAN وجداول التوجيه وعدادات ACL بين المسار العامل والمعطل.',
        );
    } else {
      b
        ..writeln('**Layered Diagnostic Plan**')
        ..writeln()
        ..writeln(
          '1. **Scope the blast radius:** One host, one VLAN, or the whole site?',
        )
        ..writeln('2. **Isolate by layer:** ${_domainVerifyLine(domain)}')
        ..writeln(
          '3. **Check recent changes:** Compare working vs failing path '
          'interfaces, VLAN tags, routes, and ACL hit counters.',
        );
    }
  }

  static void _writeHowToGuidance(
    StringBuffer b,
    String text,
    _NetworkDomain domain,
    List<KnowledgeHit> nearHits,
    List<String> quickReplies, {
    required bool arabic,
  }) {
    if (text.contains('jitter')) {
      _writeTroubleshootGuidance(
        b,
        text,
        domain,
        nearHits,
        quickReplies,
        arabic: arabic,
      );
      return;
    }
    if (arabic) {
      b
        ..writeln('**قائمة التنفيذ والتحقق العملي**')
        ..writeln()
        ..writeln(
          '- **النطاق الهندسي:** ${_domainRoleLine(domain, arabic: true)}',
        )
        ..writeln(
          '- **ترتيب التطبيق:** احفظ نسخة احتياطية -> اضبط الروابط وVLANs -> اضبط العناوين والتوجيه -> طبّق سياسات الأمان.',
        )
        ..writeln(
          '- **أوامر التحقق:** ${_domainVerifyLine(domain, arabic: true)}',
        );
    } else {
      b
        ..writeln('**Implementation & Verification Checklist**')
        ..writeln()
        ..writeln('- **Design scope:** ${_domainRoleLine(domain)}')
        ..writeln(
          '- **Rollout order:** Backup config -> apply L1/L2 links & VLANs -> '
          'configure L3 addressing/routing -> enforce security policy.',
        )
        ..writeln('- **Verify read-only:** ${_domainVerifyLine(domain)}');
    }
  }

  static void _writeDesignGuidance(
    StringBuffer b,
    String text,
    _NetworkDomain domain,
    List<KnowledgeHit> nearHits,
    List<String> quickReplies, {
    required bool arabic,
  }) {
    if (text.contains('hospital')) {
      if (arabic) {
        b
          ..writeln('**مخطط تصميم شبكة مستشفى صغير**')
          ..writeln()
          ..writeln(
            '1. **العزل الصارم عبر VLAN:** افصل شبكات الأجهزة الطبية، والموظفين، والهواتف (مع أولوية QoS)، وكاميرات CCTV، وشبكة الضيوف المعزولة بالكامل.',
          )
          ..writeln(
            '2. **الاعتمادية والطاقة:** خطا إنترنت WAN مع جدار ناري احتياطي، وسويتشات PoE+ مدعومة بـ UPS لنقاط الوصول والكاميرات، ووصلات صعود مزدوجة (LACP + RSTP).',
          )
          ..writeln(
            '3. **الأمان والامتثال:** مصادقة 802.1X أو عزل المنافذ، وحماية DHCP Snooping + DAI، وإدارة مشفرة عبر SSH وVPN فقط.',
          );
        quickReplies.add('2 routers, 2 switches and 8 PCs with OSPF and VLANs');
      } else {
        b
          ..writeln('**Small Hospital Network Design Blueprint**')
          ..writeln()
          ..writeln(
            '1. **Strict VLAN Segmentation:** Separate Clinical/Medical IoT, '
            'Staff/Admin, Voice (QoS priority), Security/CCTV, and Guest Wi-Fi '
            '(isolated from internal subnets).',
          )
          ..writeln(
            '2. **Resilience & Power:** Dual WAN ISPs with firewall failover, '
            'UPS-backed PoE+ access switches for APs/phones/cameras, and '
            'redundant uplinks (LACP + RSTP).',
          )
          ..writeln(
            '3. **Security & Compliance:** 802.1X / NAC on wired/wireless, '
            'DHCP Snooping + Dynamic ARP Inspection, and encrypted remote '
            'access (SSH/VPN only).',
          );
        quickReplies.add('2 routers, 2 switches and 8 PCs with OSPF and VLANs');
      }
      return;
    }
    if (arabic) {
      b
        ..writeln('**إطار تصميم الشبكة**')
        ..writeln()
        ..writeln(
          '1. **التقسيم الهرمي والعزل:** افصل شبكات المستخدمين والخوادم والإدارة والضيوف في VLANs وشبكات فرعية مستقلة.',
        )
        ..writeln(
          '2. **المرونة والسعة:** تجنب نقطة الفشل الوحيدة في وصلات الكور وبوابات الـ WAN.',
        )
        ..writeln('3. **التحقق:** ${_domainVerifyLine(domain, arabic: true)}');
    } else {
      b
        ..writeln('**Network Design Framework**')
        ..writeln()
        ..writeln(
          '1. **Hierarchy & segmentation:** Separate user, server, management, '
          'and guest traffic into distinct VLANs/subnets.',
        )
        ..writeln(
          '2. **Redundancy & capacity:** Avoid single points of failure on '
          'core uplinks and WAN gateways.',
        )
        ..writeln('3. **Verification:** ${_domainVerifyLine(domain)}');
    }
  }

  static void _writeDefinitionGuidance(
    StringBuffer b,
    String text,
    _NetworkDomain domain,
    List<KnowledgeHit> nearHits,
    List<String> quickReplies, {
    required bool arabic,
  }) {
    if (arabic) {
      b
        ..writeln('**السياق الشبكي والنقاط الأساسية**')
        ..writeln()
        ..writeln('- **الدور:** ${_domainRoleLine(domain, arabic: true)}')
        ..writeln(
          '- **أوامر الفحص:** ${_domainVerifyLine(domain, arabic: true)}',
        );
    } else {
      b
        ..writeln('**Networking Context & Key Takeaways**')
        ..writeln()
        ..writeln('- **Role:** ${_domainRoleLine(domain)}')
        ..writeln('- **How to inspect:** ${_domainVerifyLine(domain)}');
    }
  }

  static (String, String) _extractComparisonSides(String text) {
    final m = RegExp(
      r'(?:difference\s+between|compare)\s+([a-z0-9_.-]+(?:\s+[a-z0-9_.-]+)?)\s+(?:and|vs\.?|versus|و)\s+([a-z0-9_.-]+(?:\s+[a-z0-9_.-]+)?)',
    ).firstMatch(text);
    if (m != null) {
      return (
        m.group(1)!.trim().toUpperCase(),
        m.group(2)!.trim().toUpperCase(),
      );
    }
    final vs = RegExp(
      r'([a-z0-9_.-]+)\s+(?:vs\.?|versus)\s+([a-z0-9_.-]+)',
    ).firstMatch(text);
    if (vs != null) {
      return (
        vs.group(1)!.trim().toUpperCase(),
        vs.group(2)!.trim().toUpperCase(),
      );
    }
    return ('Option A', 'Option B');
  }

  static NetworkTech? _findCatalogByMention(String label) {
    final low = label.toLowerCase();
    for (final tech in networkCatalog) {
      if (tech.id == low ||
          tech.name.toLowerCase() == low ||
          tech.aliases.any((a) => a.toLowerCase() == low)) {
        return tech;
      }
    }
    return null;
  }

  static String _domainRoleLine(_NetworkDomain domain, {bool arabic = false}) =>
      arabic
      ? switch (domain) {
          _NetworkDomain.physicalL1 =>
            'الطبقة الأولى (L1) تغطي الكابلات والألياف الضوئية ووحدات SFP وطاقة PoE وترتيب الخزائن.',
          _NetworkDomain.switchingL2 =>
            'الطبقة الثانية (L2) تدير التبديل عبر MAC، وعزل VLAN، ووسم 802.1Q، ومنع الحلقات عبر STP/RSTP، وتجميع الوصلات LACP.',
          _NetworkDomain.routingL3 =>
            'الطبقة الثالثة (L3) تدير توجيه IP وبروتوكولات OSPF وEIGRP وBGP وربط الفروع والـ HSRP/VRRP.',
          _NetworkDomain.transportL4 =>
            'الطبقة الرابعة والأداء تقيس التأخير والـ Jitter وفقد الحزم وMTU/MSS وأولوية QoS.',
          _NetworkDomain.security =>
            'أمان الشبكات يفرض العزل وقوائم ACL/الجدران النارية والأنفاق المشفرة ومصادقة المنافذ.',
          _NetworkDomain.wireless =>
            'الشبكات اللاسلكية تدير القنوات والترددات وتشفير WPA2/WPA3 وتجوال العملاء.',
          _NetworkDomain.netops =>
            'تشغيل الشبكات (NetOps) يغطي التوثيق المرجعي والتحقق قبل التغيير وبعده والتراجع الآمن.',
          _NetworkDomain.services =>
            'خدمات البنية التحتية توفر توزيع DHCP وحل الأسماء DNS والترجمة NAT والمراقبة عبر SNMP/Syslog.',
          _NetworkDomain.general =>
            'افحص الحدود بين الطبقات بالتسلسل (L1 الكابل -> L2 الترانك/VLAN -> L3 العنونة والتوجيه -> L4 السياسات) قبل التعديل.',
        }
      : switch (domain) {
          _NetworkDomain.physicalL1 =>
            'Layer 1 covers cabling, fiber/copper media, optics, PoE power, and physical rack/port layout.',
          _NetworkDomain.switchingL2 =>
            'Layer 2 handles Ethernet frame switching, VLAN tagging (802.1Q), Spanning Tree loop prevention, and EtherChannel link aggregation.',
          _NetworkDomain.routingL3 =>
            'Layer 3 handles IP prefix forwarding, dynamic routing (OSPF/EIGRP/BGP), WAN overlays, and gateway redundancy.',
          _NetworkDomain.transportL4 =>
            'Layer 4 and performance engineering measure end-to-end latency, jitter, packet loss, MTU/MSS, and QoS queuing.',
          _NetworkDomain.security =>
            'Network security enforces segmentation, least-privilege ACL/firewall policy, encrypted tunnels, and L2/AAA port access control.',
          _NetworkDomain.wireless =>
            'Wireless networking manages RF channels, SSID security (WPA2/WPA3/802.1X), AP power/placement, and client roaming.',
          _NetworkDomain.netops =>
            'Network operations covers source-of-truth inventory, pre/post-change validation, automation, and safe rollback.',
          _NetworkDomain.services =>
            'Infrastructure services provide IP allocation (DHCP), name resolution (DNS), address translation (NAT), and observability (SNMP/Syslog).',
          _NetworkDomain.general =>
            'Check the layer boundary (L1 link -> L2 VLAN/trunk -> L3 IP/route -> L4 policy/service) before changing device configuration.',
        };

  static String _domainVerifyLine(
    _NetworkDomain domain, {
    bool arabic = false,
  }) => arabic
      ? switch (domain) {
          _NetworkDomain.physicalL1 =>
            'افحص حالة المنفذ وعدادات الأخطاء بـ `show interfaces <port>` وطاقة PoE عبر `show power inline`.',
          _NetworkDomain.switchingL2 =>
            'نفّذ `show vlan brief` و`show interfaces trunk` و`show spanning-tree` و`show etherchannel summary`.',
          _NetworkDomain.routingL3 =>
            'نفّذ `show ip interface brief` و`show ip route` و`show ip ospf neighbor` أو `show ip bgp summary`.',
          _NetworkDomain.transportL4 =>
            'استخدم `iperf3` و`mtr` و`ping <ip> size 1472 df-bit` لاختبار الـ MTU.',
          _NetworkDomain.security =>
            'نفّذ `show access-lists` و`show port-security` و`show crypto isakmp sa`.',
          _NetworkDomain.wireless =>
            'راجع إشارة RSSI/SNR وتداخل القنوات وحصول العميل على DHCP وDNS.',
          _NetworkDomain.netops =>
            'سجّل مخرجات `show` قبل التعديل وبعده واحفظ الإعدادات بعد التأكد.',
          _NetworkDomain.services =>
            'افحص `ipconfig` و`show ip dhcp binding` و`show ip nat translations` و`nslookup`.',
          _NetworkDomain.general =>
            'ابدأ بـ `show ip interface brief` و`show ip route` واختبار `ping` و`tracert`.',
        }
      : switch (domain) {
          _NetworkDomain.physicalL1 =>
            'Check link LEDs, `show interfaces <port>` error/CRC counters, and `show power inline` for PoE.',
          _NetworkDomain.switchingL2 =>
            'Run `show vlan brief`, `show interfaces trunk`, `show spanning-tree`, and `show etherchannel summary`.',
          _NetworkDomain.routingL3 =>
            'Run `show ip interface brief`, `show ip route`, and `show ip ospf neighbor` / `show ip bgp summary`.',
          _NetworkDomain.transportL4 =>
            'Run `iperf3` (with `-u` for jitter/loss), `mtr`, and `ping <ip> size 1472 df-bit` for MTU.',
          _NetworkDomain.security =>
            'Run `show access-lists`, `show port-security`, `show crypto isakmp sa`, and inspect firewall hit counts.',
          _NetworkDomain.wireless =>
            'Inspect client RSSI/SNR, channel overlap, DHCP/DNS reachability, and AP/WLC association logs.',
          _NetworkDomain.netops =>
            'Capture pre/post `show` baselines, verify routing/interface state, and save running-config after validation.',
          _NetworkDomain.services =>
            'Check `ipconfig`, `show ip dhcp binding`, `show ip nat translations`, and DNS resolution (`nslookup`/`dig`).',
          _NetworkDomain.general =>
            'Start with `show ip interface brief`, `show ip route`, and a targeted `ping` / `traceroute`.',
        };

  static List<String> _defaultChips(
    _NetworkDomain domain, {
    bool arabic = false,
  }) => arabic
      ? switch (domain) {
          _NetworkDomain.physicalL1 => const ['ما الفرق بين Hub و Switch؟'],
          _NetworkDomain.switchingL2 => const [
            'كيف تعمل VLAN؟',
            'كيف يعمل Spanning Tree؟',
          ],
          _NetworkDomain.routingL3 => const [
            'كيف أتحقق من جيران OSPF؟',
            'كيف يعمل BGP؟',
          ],
          _NetworkDomain.transportL4 => const ['ما هو MTU؟', 'ما هو QoS؟'],
          _NetworkDomain.security => const [
            'كيف أعد Site-to-Site VPN؟',
            'ما هي قوائم ACL؟',
          ],
          _NetworkDomain.wireless => const [
            'كيف أؤمّن شبكة الواي فاي بـ WPA2؟',
          ],
          _NetworkDomain.netops => const ['كيف أنسخ الإعدادات احتياطياً؟'],
          _NetworkDomain.services => const [
            'كيف يعمل DHCP؟',
            'كيف أضبط PAT overload؟',
          ],
          _NetworkDomain.general => const ['ما هو OSPF؟', 'كيف تعمل VLAN؟'],
        }
      : switch (domain) {
          _NetworkDomain.physicalL1 => const [
            'What is the difference between a hub and a switch',
          ],
          _NetworkDomain.switchingL2 => const [
            'How do VLANs work',
            'How does spanning tree work',
          ],
          _NetworkDomain.routingL3 => const [
            'How do I verify OSPF neighbors',
            'How does BGP work',
          ],
          _NetworkDomain.transportL4 => const ['What is MTU', 'What is QoS'],
          _NetworkDomain.security => const [
            'How do I configure a site-to-site VPN',
            'What is an ACL',
          ],
          _NetworkDomain.wireless => const ['How to secure wifi with WPA2'],
          _NetworkDomain.netops => const ['How do I back up the configuration'],
          _NetworkDomain.services => const [
            'How does DHCP work',
            'How do I configure PAT overload',
          ],
          _NetworkDomain.general => const [
            'What is OSPF?',
            'How do VLANs work',
          ],
        };

  static String _narrowingQuestion(
    _QuestionShape shape,
    _NetworkDomain domain, {
    required bool arabic,
  }) {
    if (arabic) {
      return 'أي جزء تريده الآن: الشرح التفصيلي، أو أوامر التطبيق والتحقق، أو تصميم مخطط شبكة؟';
    }
    return switch (shape) {
      _QuestionShape.comparison =>
        'Which environment are you choosing for (branch WAN, campus core, or lab) so I can tailor the trade-off?',
      _QuestionShape.opsAndMigration =>
        'Are you applying this on Cisco IOS, multi-vendor gear, or a Packet Tracer lab?',
      _QuestionShape.troubleshoot =>
        'What exact symptom, CLI output, or device/link is showing the issue?',
      _QuestionShape.howtoConfig =>
        'Which device model or simulator are you configuring this on?',
      _QuestionShape.designSizing =>
        'How many users, VLANs, or sites should this design cover?',
      _QuestionShape.definition =>
        'Would you like the theory, the configuration commands, or verification checks next?',
    };
  }

  static String _oneLine(KnowledgeHit hit) {
    final raw =
        hit.playbook?.meaning ?? hit.fact?.answer ?? hit.topic?.summary ?? '';
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final stop = trimmed.indexOf('. ');
    final cut = stop < 0 || stop > 140 ? trimmed.length : stop + 1;
    return trimmed.substring(0, cut);
  }
}
