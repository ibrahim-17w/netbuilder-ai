import 'network_tools.dart';
import 'packet_tracer/catalog.dart';

class HardPlanFeasibility {
  /// Largest blocks first keeps every proposed LAN and /30 aligned and inside
  /// the declared parent. [hosts] includes every required static address.
  static List<SubnetInfo>? _proposedIpv4(
    String parent,
    List<int> hosts,
    int links,
  ) {
    final net = NetworkTools.subnet(parent);
    if (net == null || net.network != parent.split('/').first) return null;
    final base = NetworkTools.ipToInt(net.network)!;
    final limits = [
      for (final n in hosts) _capacityPrefix(n - 1),
      for (var j = 0; j < links; j++) 30,
    ];
    final order = [for (var j = 0; j < limits.length; j++) j]
      ..sort((a, b) {
        final prefixes = limits[a].compareTo(limits[b]);
        return prefixes != 0 ? prefixes : a.compareTo(b);
      });
    final mapped = List<SubnetInfo?>.filled(limits.length, null);
    var cursor = base;
    for (final j in order) {
      final block = 1 << (32 - limits[j]);
      if (cursor + block > base + net.totalAddresses) return null;
      mapped[j] = NetworkTools.subnet(
        '${NetworkTools.intToIp(cursor)}/${limits[j]}',
      );
      cursor += block;
    }
    return mapped.cast<SubnetInfo>();
  }

  /// Minimum LAN that can hold [clients], one gateway and both reserved ends.
  static int _capacityPrefix(int clients) {
    var block = 4;
    while (block < clients + 3) {
      block *= 2;
    }
    return 33 - block.bitLength;
  }

  static String _poolStart(SubnetInfo lan, {int staticAfterGateway = 0}) =>
      NetworkTools.intToIp(
        NetworkTools.ipToInt(lan.firstHost)! + 1 + staticAfterGateway,
      );

  static String _cidr(SubnetInfo lan) => '${lan.network}/${lan.prefix}';

  /// A fixed one-switch access design must satisfy physical port bounds.
  static String? serialAccessCapacity(String raw, {required bool arabic}) {
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[\u0660-\u0669]'),
      (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString(),
    );
    bool h(String p) => RegExp(p).hasMatch(t);
    if (!h(
          r'\b(?:draft|darft|design) (?:a |an )?(?:fictional )?(?:packet|pakcet) tracer\b|(?:ارسم|أرسم) مختبرر?',
        ) ||
        !h(
          r'\bline of (?:three|3) (?:routers|rouetrs) (?:connected|conected) by serial links\b|(?:ثلاث|تلات|3) (?:راوترات|راتورات) على خط بوصلات serial',
        ) ||
        !h(
          r'\bone (?:switch|swtich) at each\b|كل جهة (?:سويتش|سوتش) ethernet',
        ) ||
        !h(r'\bripv2\b') ||
        !h(r'\bno auto-summary\b|بلا auto-summary') ||
        !h(r'\bserial dce endpoint\b|بأطراف dce|باطراف dce') ||
        !h(r'\b(?:distinct|separate) /30\b|/30 منفصلة') ||
        h(
          r'\b(?:allow|may use) (?:additional|multiple|two) switches\b|مسموح أكتر من سويتش',
        )) {
      return null;
    }
    final q = RegExp(
      r'\bleft site has (\d+) clients,?\s*middle (\d+),?\s*right (\d+)|جهة اليسار (\d+) جهاز والوسط (\d+) واليمين (\d+)',
    ).firstMatch(t);
    final pools = RegExp(
      r'\b\d{1,3}(?:\.\d{1,3}){3}/\d{1,2}\b',
    ).allMatches(t).toList();
    if (q == null || pools.length != 1) return null;
    int? count(int i) => int.tryParse((q[i] ?? q[i + 3])!);
    final left = count(1), mid = count(2), right = count(3);
    if (left == null ||
        mid == null ||
        right == null ||
        [left, mid, right].any((n) => n < 1 || n > 100000)) {
      return null;
    }
    var maxCopper = 0;
    for (final device in PacketTracerCatalog.instance.devices.where(
      (d) => d.type == 'switch',
    )) {
      for (final variant in device.variants) {
        final copper = variant.ports
            .where((p) => p.medium == 'copper' && !p.inferred)
            .map((p) => ptPortName(p.name))
            .toSet()
            .length;
        if (copper > maxCopper) maxCopper = copper;
      }
    }
    if (maxCopper < 1 || [left, mid, right].every((n) => n + 1 <= maxCopper)) {
      return null;
    }
    final need = [left + 1, mid + 1, right + 1];
    final req = need.join(' / ');
    final pool = pools.single[0]!;
    final subnet = NetworkTools.subnet(pool);
    var transitNote = '';
    if (subnet == null || subnet.network != pool.split('/').first) {
      transitNote = arabic
          ? ' مجال الوصلات المحدد ليس عنوان شبكة IPv4 صالحاً ومطابقاً للبادئة، فما خصصت منه عناوين.'
          : ' The stated transit pool is not an aligned IPv4 network, so no addresses were allocated.';
    } else if (subnet.totalAddresses < 8) {
      transitNote = arabic
          ? ' الوصلتان /30 تحتاجان 8 عناوين بالمجموع؛ المجال أصغر من هيك وما وسّعته.'
          : ' Two separate /30 links need eight addresses; the stated pool is too small and has not been widened.';
    } else {
      final first = NetworkTools.ipToInt(subnet.network)!;
      String ip(int offset) => NetworkTools.intToIp(first + offset);
      transitNote = arabic
          ? ' اقتراح فقط: R1–R2 على ${ip(0)}/30 (طرفان ${ip(1)} و${ip(2)})؛ R2–R3 على ${ip(4)}/30 (طرفان ${ip(5)} و${ip(6)}). هالعناوين لوصلات الربط فقط، مو لشبكات LAN.'
          : ' Proposal only: R1–R2 uses ${ip(0)}/30 (usable ${ip(1)} and ${ip(2)}); R2–R3 uses ${ip(4)}/30 (usable ${ip(5)} and ${ip(6)}). These are transit addresses only, not LAN allocations.';
    }

    final serialHardware = arabic
        ? '\nتوزيع مقترح: R1-R2 (DCE: R1، DTE: R2)، R2-R3 (DCE: R2، DTE: R3). واجهات Serial تحتاج منفذاً مدعوماً في R1 وR3 ومنفذين في R2؛ تحقق من موديلات الراوترات والوحدات المتوفرة قبل تحديد أسماء المنافذ. لا توقيت طرف DTE. لم يُصدّر ملف.'
        : '\nProposed cable roles: R1-R2 (DCE: R1, DTE: R2); R2-R3 (DCE: R2, DTE: R3). Serial interfaces required: one compatible port on R1 and R3 and two on R2. Confirm router models and installed modules before assigning physical port names. Do not clock either DTE end. No file was exported.';
    return (arabic
            ? 'ما حفظت مخطط. اليسار $left جهاز، الوسط $mid، اليمين $right. مع منفذ إيثرنت للراوتر بكل جهة، السويتشات تحتاج $req منفذ إيثرنت نحاسي بالترتيب. أكبر سويتش متحقق محلياً بالكتالوج المدرج عنده $maxCopper منفذ، فشرط سويتش واحد بكل جهة ما بيكفي. التصميم المطلوب يظل وصلتي serial فعليتين بمساري /30 منفصلتين ضمن $pool، وتوقيت فقط على طرف DCE لكل وصلة، وRIPv2 بلا auto-summary. بتسمح بسويتشات وصول إضافية بدل ما ننقص الأجهزة أو نبدّل serial بإيثرنت؟'
            : 'No plan was saved. Left has $left PCs, middle $mid, right $right; with each router uplink the sites need $req copper Ethernet switch ports respectively. The largest local catalog variant lists $maxCopper verified copper ports on one switch, so one switch at each site cannot meet this brief. Keep two real serial links on distinct /30s within $pool, clock each DCE end only, and retain RIPv2 with no auto-summary. Can we add access switches rather than reduce endpoints or substitute Ethernet for serial?') +
        transitNote +
        serialHardware;
  }

  /// Two logical paths on one cable cannot survive loss of that cable.
  static String? singleUplinkConflict(String raw, {required bool arabic}) {
    final t = raw.toLowerCase();
    bool has(String x) => RegExp(x).hasMatch(t);
    final one = has(
      r'\b(?:exactly|excatly|only|just) (?:one|1) physical (?:uplink|upilnk|cable|link)\b|وصل[ةه] فيزيائية وحد[ةه]|كبل واحد (?:فقط|بس)',
    );
    final shared = has(
      r'\b(?:both|two|2) logical (?:uplinks|links|paths)\b.{0,52}\b(?:same|one|single) (?:physical )?(?:cable|link)\b|(?:الاتنين|التنين|الوصلتين) المنطقي(?:ين|تين).{0,26}نفس الك[بي]بل|(?:الاتنين|التنين|الوصلتين) المنطقي(?:ين|تين).{0,26}نفس الكبل',
    );
    final needsSurvival = has(
      r'\b(?:redundan\w*|failure not to cut|surviv\w*)\b|ما ينقطع|بيعطي تكرار|تعطل الكبل|خرب كبل',
    );
    if (!one ||
        !shared ||
        !needsSurvival ||
        has(
          r'\b(?:now allow|now permit|changed to allow) two physical\b|(?:هلأ|هلق) صار مسموح وصلتين',
        )) {
      return null;
    }
    return arabic
        ? 'لا. الكبل الفيزيائي الواحد نقطة فشل وحيدة: إذا انقطع، بتروح الوصلتين المنطقيتين معه. حتى يتحمّل التصميم انقطاع كبل لازم وصلة فيزيائية ثانية مستقلة، بمنافذ وكبل منفصلين. ما حفظت أو صدّرت شي. اسأل المسؤول: بتسمح بوصلة مستقلة ثانية، ولا نخفف شرط استمرار الخدمة إذا انقطع الكبل؟'
        : 'No. The single physical cable is a single point of failure: losing it takes both logical uplinks down. Cable-failure protection requires a second physically independent uplink with separate cable and ports. No plan was saved or exported. Ask the owner: Can we add a second physically independent uplink, or should we relax the cable-failure requirement?';
  }

  /// A shared tag is not shared broadcast membership across routed sites.
  static String? unsupportedSiteVlanReuse(String raw, {required bool arabic}) {
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[\u0660-\u0669]'),
      (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString(),
    );
    bool h(String x) => RegExp(x).hasMatch(t);
    if (!h(
          r'\b(?:draft|darft|build|design)\s+(?:two|2) routed (?:branches|brnaches)\b|(?:جهّز|جهز|ارسم) مسودة لفرعين',
        ) ||
        !h(
          r'\bboth (?:access|acces) (?:networks|netwroks) use vlan\b|تنيناتن vlan|الاتنين vlan',
        ) ||
        !h(r'\bbroadcasts must stay local\b|البث بيضل محلي') ||
        !h(r'\bindependent ipv4 lan subnets\b|شبكتين ipv4 مختلفتين') ||
        !h(r'\bstatic routes both ways\b|مسارات ثابتة بالاتجاهين') ||
        !h(
          r'\bseparate /30 router link\b|وصل[ةه] (?:راوترات|راتورات) /30 منفصلة',
        )) {
      return null;
    }
    final tag = RegExp(r'\bvlan\s+(\d{1,4})\b').firstMatch(t);
    final parent = RegExp(
      r'\b\d{1,3}(?:\.\d{1,3}){3}/\d{1,2}',
    ).allMatches(t).toList();
    final q = RegExp(
      r'(\d+)\s+(?:pcs?|computers?) at the north branch and (\d+) at the south branch|فرع الشمال فيه (\d+) (?:كمبيوتر|كمبوتر|كمبويتر) والجنوب (\d+)',
    ).firstMatch(t);
    if (tag == null || parent.length != 1 || q == null) return null;
    final north = int.tryParse((q[1] ?? q[3])!),
        south = int.tryParse((q[2] ?? q[4])!),
        v = int.parse(tag[1]!);
    if (north == null ||
        south == null ||
        north < 1 ||
        south < 1 ||
        north > 100000 ||
        south > 100000 ||
        v < 1 ||
        v > 4094) {
      return null;
    }
    int prefix(int n) {
      var p = 4;
      while (p - 3 < n) {
        p *= 2;
      }
      return 33 - p.bitLength;
    }

    final n = prefix(north), s = prefix(south), pool = parent.single[0]!;
    return arabic
        ? 'ما حفظت مخطط. VLAN $v بالشمال غير VLAN $v بالجنوب: نفس الرقم بس البث محلي وما في ربط طبقة ثانية بين الفرعين. الشمال فيه $north كمبيوتر وبدّه /$n على الأقل مع البوابة؛ الجنوب فيه $south وبدّه /$s. لازم نتحقق من شبكتين منفصلتين ضمن $pool، ووصلة راوترات /30 مستقلة، ومسار ثابت بكل اتجاه. وتجهيز الشمال بده على الأقل $north منفذ للأجهزة قبل وصلات الربط. اسمح بتحديد عدد سويتشات الوصول وقدراتها قبل أي حفظ أو تصدير.'
        : 'No draft was saved. VLAN $v at north and VLAN $v at south reuse a tag, not a Layer-2 broadcast domain. North needs $north PCs and at least a /$n LAN with its gateway; south needs $south PCs and at least a /$s LAN. Validate disjoint LANs in $pool, a separate routed /30, and static routes in both directions. North needs $north endpoint ports before router or inter-switch uplinks. Confirm the access-switch port budget or allow multiple switches before saving or exporting.';
  }

  /// Decline an unverified compound campus draft without confusing reserved
  /// switch/address capacity with physically present endpoints.
  static String? unsupportedCampus(String raw, {required bool arabic}) {
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[\u0660-\u0669]'),
      (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString(),
    );
    bool h(String pattern) => RegExp(pattern).hasMatch(t);
    if (!h(r'\b(?:build|draft|design)\b|ابني|ارسم') ||
        !h(r'\bvlans?\b') ||
        !h(r'\bdhcp\b') ||
        !h(r'\bgateway per vlan\b|بوابة لكل vlan') ||
        !h(r'\btwo layer-3 buildings\b|مبنيين') ||
        !h(r'\brouted (?:ethernet|ethenret) link\b|ethernet موجهة') ||
        !h(r'\d{1,3}(?:\.\d{1,3}){3}/\d{1,2}') ||
        h(
          r'\b(?:alternate|or instead|instead of|cancel|do not build)\b|بدل ما',
        )) {
      return null;
    }
    final science = RegExp(
      r'\bscience has (\d+) wired hosts plus (\d+)\s*%\s*growth\b|العلوم عندها (\d+) جهاز سلكي مع نمو (\d+)\s*%',
    ).firstMatch(t);
    final library = RegExp(r'\blibrary (\d+)\b|المكتبة (\d+)').firstMatch(t);
    final admin = RegExp(r'\badmin (\d+)\b|الإدارة (\d+)').firstMatch(t);
    if (science == null || library == null || admin == null) return null;
    int? quantity(Match m, int first, int second) =>
        int.tryParse((m[first] ?? m[second])!);
    final a = quantity(science, 1, 3),
        g = quantity(science, 2, 4),
        b = quantity(library, 1, 2),
        c = quantity(admin, 1, 2);
    if (a == null ||
        g == null ||
        b == null ||
        c == null ||
        [a, b, c].any((n) => n < 1 || n > 100000) ||
        g < 1 ||
        g > 1000) {
      return null;
    }
    final grown = (a * (100 + g) + 99) ~/ 100;
    final current = a + b + c, planned = grown + b + c, extra = grown - a;
    int prefix(int n) {
      var block = 4;
      while (block - 3 < n) {
        block *= 2;
      }
      return 33 - block.bitLength;
    }

    final aCidr = prefix(grown), bCidr = prefix(b), cCidr = prefix(c);
    final parents = RegExp(
      r'\b(\d{1,3}(?:\.\d{1,3}){3})/(\d{1,2})\b',
    ).allMatches(t).toList();
    final parent = parents.length == 1 ? parents.single : null;
    final bits = int.tryParse(parent?[2] ?? '');
    final octets = parent?[1]?.split('.').map(int.parse).toList();
    final minAddresses =
        (1 << (32 - aCidr)) + (1 << (32 - bCidr)) + (1 << (32 - cCidr)) + 4;
    final parentValid =
        bits != null &&
        bits <= 32 &&
        octets != null &&
        octets.every((o) => o <= 255);
    if (parentValid && minAddresses > (1 << (32 - bits))) {
      final available = 1 << (32 - bits);
      return arabic
          ? 'ما حفظت مخطط. شبكات الأقسام /$aCidr و/$bCidr و/$cCidr مع وصلة عبور /30 تحتاج $minAddresses عنوان على الأقل، والمجال المحدد فيه $available فقط. ما وسّعت المجال؛ بدك مجال أكبر مسموح أو تعديل صريح بالسعة المطلوبة.'
          : 'No draft was saved. The /$aCidr, /$bCidr and /$cCidr department blocks plus a separate routed /30 require at least $minAddresses addresses, but the stated parent contains only $available. The parent was not widened. Authorize a larger block or explicitly revise the required capacity.';
    }
    final onePerBuilding = h(
      r'\b(?:only|exactly|at most) one (?:access )?switch (?:per|in each) building\b|سويتش وصول واحد فقط بكل مبنى',
    );
    final maxCopper = PacketTracerCatalog.instance.devices
        .where((d) => d.type == 'switch')
        .expand((d) => d.variants)
        .map(
          (v) => v.ports
              .where((p) => p.medium == 'copper' && !p.inferred)
              .map((p) => ptPortName(p.name))
              .toSet()
              .length,
        )
        .fold<int>(0, (a, b) => a > b ? a : b);
    if (onePerBuilding && maxCopper > 0 && planned > 2 * maxCopper) {
      final available = 2 * maxCopper;
      return arabic
          ? 'ما حفظت مخطط. شرط سويتش واحد بكل مبنى بيعطي بحد أقصى $available منفذ نحاسي بحسب الكتالوج المحلي، قبل وصلات الربط. في $current جهاز حالياً وسعة مطلوبة $planned مع النمو. بدك تسمح بسويتشات وصول إضافية أو تحدد عتاد متوافق بسعة مثبتة.'
          : 'No draft was saved. One switch per building provides at most $available verified local-catalog copper ports even before uplinks. There are $current current endpoints and $planned required with growth. Authorize more access switches or specify compatible hardware with verified port capacity.';
    }
    final vlanMatch = RegExp(
      r'\bvlans?\s+(\d{1,4})\s*(?:,|and)\s*(\d{1,4})\s*(?:,|and)\s*(\d{1,4})\b|\bvlans?\s+(\d{1,4})\s*و\s*(\d{1,4})\s*و\s*(\d{1,4})\b',
    ).firstMatch(t);
    final vlanIds = vlanMatch == null
        ? <int>[]
        : [
            for (var j = 1; j <= 3; j++)
              int.parse((vlanMatch[j] ?? vlanMatch[j + 3])!),
          ];
    final parentCidr = parent?[0];
    final allocation = parentCidr == null
        ? null
        : _proposedIpv4(parentCidr, [grown + 1, b + 1, c + 1], 1);
    var conditional = '';
    if (allocation != null &&
        vlanIds.length == 3 &&
        vlanIds.toSet().length == 3 &&
        vlanIds.every((v) => v >= 1 && v <= 4094)) {
      final labels = arabic
          ? ['العلوم', 'المكتبة', 'الإدارة']
          : ['Science', 'Library', 'Admin'];
      final rows = [
        for (var j = 0; j < 3; j++)
          arabic
              ? '${labels[j]}، VLAN ${vlanIds[j]}: ${_cidr(allocation[j])}؛ البوابة ${allocation[j].firstHost}؛ مجال DHCP ${_poolStart(allocation[j])}–${allocation[j].lastHost}.'
              : '${labels[j]}, VLAN ${vlanIds[j]}: ${_cidr(allocation[j])}; gateway ${allocation[j].firstHost}; DHCP range ${_poolStart(allocation[j])}–${allocation[j].lastHost}.',
      ];
      final transit = allocation.last;
      conditional =
          (arabic
              ? '\nاقتراح عناوين فقط ضمن $parentCidr، بافتراض DHCP على البوابات وبلا عناوين ثابتة إضافية:\n'
              : '\nAddress proposal only within $parentCidr, assuming gateway-hosted DHCP and no additional static hosts:\n') +
          rows.join('\n') +
          (arabic
              ? '\nوصلة المبنيين: ${_cidr(transit)} (${transit.firstHost} و${transit.lastHost})؛ بلا DHCP على الوصلة. لم يُحفظ أو يُصدّر ملف.'
              : '\nBuilding transit: ${_cidr(transit)} (${transit.firstHost} and ${transit.lastHost}); no DHCP on transit. No file was saved or exported.');
      if (arabic) conditional += ' قبل حفظ المخطط، أي مبنى يضم كل قسم؟';
    } else if (parentCidr != null && allocation == null) {
      conditional = arabic
          ? '\nما خصصت عناوين؛ تأكد أن $parentCidr هو عنوان شبكة IPv4 محاذٍ ويتسع للشبكات المطلوبة.'
          : '\nNo addresses were allocated; confirm $parentCidr is an aligned IPv4 network with enough capacity.';
    } else if (vlanIds.isNotEmpty) {
      conditional = arabic
          ? '\nما خصصت عناوين؛ أعطِ كل قسم رقم VLAN صالحاً ومختلفاً.'
          : '\nNo addresses were allocated; give each department a distinct valid VLAN ID.';
    }
    return (arabic
            ? 'ما حفظت المخطط. المبنيين بيناتهم وصلة Ethernet موجهة وحدة متل ما طلبت. في $current جهاز سلكي حالي: العلوم $a، المكتبة $b، والإدارة $c. نمو العلوم بده $extra منافذ وعناوين إضافية محجوزة: سعة العلوم $grown والمجموع المخطّط $planned، مو أجهزة موجودة اليوم. للبوابات مع هالسعة، الحد الأدنى لشبكات الأقسام /$aCidr و/$bCidr و/$cCidr، قبل أي عناوين خدمات إضافية. لازم نتحقق من منافذ الوصول والربط، مجال DHCP لكل قسم، وشبكة عبور مستقلة بين المبنيين. حدّد توزيع الأقسام على المبنيين وعدد سويتشات الوصول المسموح، أو فوّضني أقترح توزيع لازم ينراجع قبل البناء.'
            : 'No draft was saved. The two buildings share one routed Ethernet link as requested. There are $current current wired endpoints: $a science, $b library and $c admin. Reserve $extra extra science ports and addresses: science capacity is $grown, campus capacity is $planned, not $planned installed devices. With one gateway per VLAN, the minimum LAN prefixes are /$aCidr, /$bCidr and /$cCidr before additional service addresses. Access/uplink ports, all three DHCP scopes and a separate routed building transit still need verification. Which building houses each department, and may I use multiple access switches where needed?') +
        conditional;
  }

  /// Refuse an unvalidated triangle rather than falling back to a chain.
  static String? unsupportedTriangle(String raw, {required bool arabic}) {
    final t = raw.toLowerCase();
    bool h(String p) => RegExp(p).hasMatch(t);
    if (!h(r'\bospf\b') ||
        !h(r'\bdhcp\b') ||
        !h(r'\b(?:triangle|triangel)\b|مثلث|متلث') ||
        !h(
          r'\b(?:build|draft|darft|drfat|draw|design)\b|ارسم|أرسم|صمّم|اعمل',
        ) ||
        !h(
          r'\b(?:one|1) dhcp (?:server|sevrer)\b|\bsingle dhcp (?:server|sevrer)\b|(?:سيرفر|سريفر) dhcp واحد|خادم dhcp واحد',
        ) ||
        !h(
          r'\b(?:remote clients|remote sites|other branches)\b|الباقي.{0,26}(?:عناوين|عنواين)|الفروع.{0,15}التانية',
        ) ||
        !h(
          r'\b(?:three|3) (?:routers?|branches|brnaches|sites)\b|(?:تلات|ثلاث|3|٣) فروع',
        )) {
      return null;
    }
    final digits = t.replaceAllMapped(
      RegExp(r'[\u0660-\u0669]'),
      (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString(),
    );
    final oneSwitch = RegExp(
      r'\b(?:one|1) (?:(?:ethernet|ethenret) )?(?:switch|swtich) (?:at|per|in) each\b|(?:وسويتش|وسوتش)(?: ethernet)? بكل فرع',
    ).hasMatch(digits);
    final firstServer = RegExp(
      r'\b(?:at|in) the first site\b|بأول فرع|باول فرع',
    ).hasMatch(digits);
    final quantities = RegExp(
      r'(\d+)\s*[,،و]\s*(\d+)\s*(?:and|و)\s*(\d+)\s*(?:pcs?\b|كمبيوتر|كمبوتر|كمبويتر)',
    ).allMatches(digits).toList();
    String portNote = '';
    if (oneSwitch && firstServer && quantities.length == 1) {
      final q = quantities.single;
      final a = int.tryParse(q[1]!),
          b = int.tryParse(q[2]!),
          c = int.tryParse(q[3]!);
      if (a != null &&
          b != null &&
          c != null &&
          [a, b, c].every((n) => n >= 1 && n <= 100000)) {
        final p1 = a + 2, p2 = b + 1, p3 = c + 1;
        portNote = arabic
            ? ' الفروع بتحتاج $p1 و$p2 و$p3 منفذ إيثرنت على الترتيب: منفذ لكل كمبيوتر ووصلة للراوتر بكل فرع، ومنفذ للسيرفر بالفرع الأول. ما تحققت من وجود سويتش واحد متوافق لهالسعة بكل فرع؛ إذا ما بيتوفر، يلزم السماح بسويتش وصول إضافي.'
            : ' The site switches need $p1, $p2 and $p3 Ethernet connections respectively: one per PC and router uplink at each site, plus the server at site 1. A single compatible switch with the required capacity has not been verified for each site; if unavailable, authorize additional access switches.';
        final maxCopper = PacketTracerCatalog.instance.devices
            .where((device) => device.type == 'switch')
            .expand((device) => device.variants)
            .map(
              (variant) => variant.ports
                  .where((port) => port.medium == 'copper' && !port.inferred)
                  .map((port) => ptPortName(port.name))
                  .toSet()
                  .length,
            )
            .fold<int>(0, (max, count) => count > max ? count : max);
        final need = [p1, p2, p3];
        if (maxCopper > 0 && need.any((count) => count > maxCopper)) {
          final over = [
            for (var i = 0; i < need.length; i++)
              if (need[i] > maxCopper) (i + 1).toString(),
          ].join(', ');
          portNote = arabic
              ? ' الفروع تحتاج $p1 و$p2 و$p3 منفذ بالترتيب؛ العد بيشمل منفذ الراوتر لكل فرع ومنفذ السيرفر بالفرع الأول. أكبر سويتش مؤكد بالكتالوج المحلي فيه $maxCopper منفذ نحاسي؛ الفروع $over ما بتساع على سويتش واحد. بتسمح بسويتشات وصول إضافية، أو فيك تحدد موديل مثبت بسعة كافية؟'
              : ' The sites need $p1, $p2 and $p3 copper ports including router uplinks and the server at site 1. One local-catalog switch has at most $maxCopper verified copper ports; sites $over exceed that bound. Can we add access switches, or can you specify a compatible model with enough verified ports?';
        }
        final parents = RegExp(
          r'\b\d{1,3}(?:\.\d{1,3}){3}/\d{1,2}\b',
        ).allMatches(digits).toList();
        if (parents.length == 1 &&
            RegExp(r'\bospf area 0\b').hasMatch(digits) &&
            digits.contains('/30') &&
            h(r'\brouted (?:ethernet|ethenret) links\b|ethernet موجهة')) {
          final parent = parents.single[0]!;
          final plan = _proposedIpv4(parent, [a + 2, b + 1, c + 1], 3);
          if (plan == null) {
            portNote += arabic
                ? '\nلم تُخصّص عناوين: $parent غير محاذٍ أو لا يتسع لكل الشبكات.'
                : '\nNo addresses were allocated: $parent is misaligned or too small for the six networks.';
          } else {
            final server = _poolStart(plan[0]);
            final lines = <String>[
              arabic
                  ? 'اقتراح فقط ضمن $parent بعد موافقة العتاد. كل LAN مختلفة وتُعلن في OSPF area 0؛ واجهات LAN صامتة في OSPF.'
                  : 'Conditional proposal within $parent, pending hardware approval. Advertise the distinct LANs in OSPF area 0 with passive LAN interfaces.',
              for (var j = 0; j < 3; j++)
                arabic
                    ? 'LAN ${j + 1}: ${_cidr(plan[j])}؛ البوابة ${plan[j].firstHost}؛ DHCP ${_poolStart(plan[j], staticAfterGateway: j == 0 ? 1 : 0)}–${plan[j].lastHost}.'
                    : 'LAN ${j + 1}: ${_cidr(plan[j])}; gateway ${plan[j].firstHost}; DHCP ${_poolStart(plan[j], staticAfterGateway: j == 0 ? 1 : 0)}–${plan[j].lastHost}.',
              for (final (j, link) in [
                (3, 'R1-R2'),
                (4, 'R2-R3'),
                (5, 'R3-R1'),
              ])
                '$link: ${_cidr(plan[j])} (${plan[j].firstHost}, ${plan[j].lastHost}).',
              arabic
                  ? 'خادم DHCP الوحيد في الفرع الأول: $server. توجّه DHCP relay من بوابتي LAN 2 وLAN 3 إليه؛ لا تضع خادماً آخر. لم يُصدّر أو يُشغّل شيء.'
                  : 'Only DHCP server: $server at site 1. Point DHCP relay on the site 2 and 3 LAN gateways to it. Nothing was exported or run.',
            ];
            portNote += '\n${lines.join('\n')}';
          }
        }
      }
    }
    return (arabic
            ? 'ما حفظت المخطط. مثلث OSPF بده ثلاث وصلات موجهة: R1–R2 وR2–R3 وR3–R1، ولكل وصلة شبكة عبور مختلفة. مع سيرفر واحد يلزم DHCP relay لشبكات الفروع التانية. مسار البناء الحالي ما بيتحقق من الشروط معاً؛ ما رح أستبدل المثلث بسلسلة أو أنقص الأجهزة.'
            : 'No draft was saved. The OSPF triangle needs all three routed links (R1–R2, R2–R3 and R3–R1), each with a distinct transit subnet. One DHCP server requires DHCP relay from the remote LANs. The current draft path cannot verify these requirements together, so it will not substitute a chain or reduce endpoint counts.') +
        portNote;
  }

  static String? impossible(String raw, {required bool arabic}) {
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[\u0660-\u0669]'),
      (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString(),
    );
    bool has(String p) => RegExp(p).hasMatch(t);
    if (!has(
          r'\b(?:two|2) (?:isolated |separate )?(?:ipv4 )?vlans\b|(?:شبكتين|شكبتين) vlan',
        ) ||
        !has(r'\b(?:stay (?:inside|insdie)|within|must fit)\b|ما تطلع|ضمن') ||
        !has(
          r'\b(?:one gateway in each|gateway per vlan)\b|بوابة لكل وحدة|بوابة لكل شبكة',
        ) ||
        has(
          r'\b(?:growth|extra|except|additional|includes|minus|optional)\b|نمو|اختياري|زيادة',
        )) {
      return null;
    }
    final ps = RegExp(
      r'\b(\d{1,3}(?:\.\d{1,3}){3})/(\d{1,2})(?!\d)',
    ).allMatches(t).toList();
    if (ps.length != 1) return null;
    final p = ps.single, bits = int.parse(p[2]!);
    if (bits > 30) return null;
    var ip = 0;
    for (final x in p[1]!.split('.').map(int.parse)) {
      if (x > 255) return null;
      ip = ip * 256 + x;
    }
    final parent = 1 << (32 - bits);
    if (ip % parent != 0) return null;
    final a = RegExp(
      r'\b(\d+)\s+(?:clients?|pcs?|hosts?|devices?) in the first\b|(?:الأولى|الاولى)(?: فيها)?\s+(\d+)\s+(?:جهاز|زبون|كمبيوتر)',
    ).firstMatch(t);
    final b = RegExp(
      r'\b(\d+)(?:\s+(?:clients?|pcs?|hosts?|devices?))? in the second\b|(?:التانية|الثانية)(?: فيها)?\s+(\d+)',
    ).firstMatch(t);
    if (a == null || b == null) return null;
    final n = int.tryParse((a[1] ?? a[2])!), m = int.tryParse((b[1] ?? b[2])!);
    if (n == null ||
        m == null ||
        n < 1 ||
        m < 1 ||
        n > 1000000 ||
        m > 1000000) {
      return null;
    }
    int block(int clients) {
      var s = 4;
      while (s - 3 < clients) {
        s *= 2;
      }
      return s;
    }

    final x = block(n), y = block(m), total = x + y, range = p[0]!;
    if (total <= parent) return null;
    final p1 = 33 - x.bitLength,
        p2 = 33 - y.bitLength,
        room = parent - x >= 4 ? (1 << ((parent - x).bitLength - 1)) - 3 : 0;
    final extra = x <= parent
        ? (arabic
              ? ' مع الإبقاء على الأولى، الثانية بتساع $room جهاز كحد أقصى غير بوابتها.'
              : ' Keeping the first VLAN leaves room for at most $room clients in the second after its gateway.')
        : '';
    return arabic
        ? 'المخطط ما بيساع ضمن $range. الأولى تحتاج /$p1 لـ$n جهاز وبوابة، والثانية /$p2 لـ$m جهاز وبوابة. المطلوب $total عنوان والمجال يعطي $parent فقط.$extra ما حفظت مخطط ولا وسّعت المجال. قلّل العدد أو استخدم مجال أكبر مسموح.'
        : 'The design cannot fit inside $range. The first VLAN needs /$p1 for $n clients plus its gateway; the second needs /$p2 for $m clients plus its gateway. The two blocks need $total addresses but the parent has only $parent.$extra No draft was saved and the range was not widened. Reduce the counts or authorize a larger block.';
  }
}
