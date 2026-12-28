import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';

/// Explicit, bounded two-building teaching-lab brief; no implicit exports.
class TwoBuildingCampusLab {
  static final _brief = RegExp(
    r'^(?:draft a two-building campus lab|make a draft for a campus with two buildings): north has (\d{1,2}) wired (?:pcs|computers) on vlan (\d{1,4}), south has (\d{1,2}) wired (?:pcs|computers) on vlan (\d{1,4}), reserve (\d{1,2}) extra north seats, use one 2960-24tt and one 2911 per building, use (192\.168\.\d{1,3})\.0/24, one routed /30 ethernet link, static ipv4 and static routes, (?:no export|do not export)[.!]?$',
    caseSensitive: false,
  );
  static final _arabicBrief = RegExp(
    r'^(?:اعمل|جهّز|جهز) مسودة مختبر لمبنيين: بالشمال (\d{1,2}) (?:كمبيوتر|كمبويتر) سلكي على vlan (\d{1,4})، وبالجنوب (\d{1,2}) (?:كمبيوتر|كمبويتر) سلكي على vlan (\d{1,4})، واحجز (\d{1,2}) مقاعد زيادة بالشمال، بكل مبنى سويتش 2960-24tt وراوتر 2911، استخدم (192\.168\.\d{1,3})\.0/24، ووصلة ethernet موجهة وحدة /30، عناوين ipv4 ومسارات ثابتة، (?:بلا تصدير|ولا تصدّر)[.!]?$',
    caseSensitive: false,
  );
  static String _fold(String raw) {
    final parts = raw.trim().split('"');
    for (var i = 0; i < parts.length; i += 2) {
      parts[i] = parts[i]
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceAllMapped(
            RegExp(r'[\u0660-\u0669]'),
            (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString(),
          );
    }
    return parts.join('"');
  }

  // Only a quoted label can take the place of a site token. Device names remain
  // fixed safe CLI identifiers for named-site drafts, with exact site labels.
  static const _label = r'"([\p{L}\p{M}\p{N}][\p{L}\p{M}\p{N} _-]{0,30})"';
  static final _namedEn = RegExp(
    r'^(?<intro>(?:draft a two-building campus lab|make a draft for a campus with two buildings):) building ' +
        _label +
        r' has (?<first>\d{1,2} wired (?:pcs|computers) on vlan \d{1,4}), building ' +
        _label +
        r' has (?<second>\d{1,2} wired (?:pcs|computers) on vlan \d{1,4}), reserve (?<reserve>\d{1,2}) extra seats for building ' +
        _label +
        r'(?<tail>, .+)$',
    caseSensitive: false,
    unicode: true,
  );
  static final _namedAr = RegExp(
    r'^(?<intro>(?:اعمل|جهّز|جهز) مسودة مختبر لمبنيين:) بمبنى ' +
        _label +
        r' (?<first>\d{1,2} (?:كمبيوتر|كمبويتر) سلكي على vlan \d{1,4})، وبمبنى ' +
        _label +
        r' (?<second>\d{1,2} (?:كمبيوتر|كمبويتر) سلكي على vlan \d{1,4})، واحجز (?<reserve>\d{1,2}) مقاعد زيادة بمبنى ' +
        _label +
        r'(?<tail>، .+)$',
    caseSensitive: false,
    unicode: true,
  );
  static final _separateVlanReuse = RegExp(
    r', reuse the vlan locally without bridging(?=, (?:no export|do not export)[.!]?$)|، نفس vlan محلية بكل مبنى بلا ربط طبقة ثانية(?=، (?:بلا تصدير|ولا تصدّر)[.!]?$)',
    caseSensitive: false,
  );
  static bool siteLocalVlanReuse(String raw) =>
      _separateVlanReuse.hasMatch(_fold(raw));

  static ({Match match, List<String> labels, bool named, bool valid})? _parse(
    String raw,
  ) {
    final text = _fold(raw).replaceFirst(_separateVlanReuse, '');
    final basic = _brief.firstMatch(text) ?? _arabicBrief.firstMatch(text);
    if (basic != null) {
      return (
        match: basic,
        labels: ['North', 'South'],
        named: false,
        valid: true,
      );
    }
    final en = _namedEn.firstMatch(text);
    final m = en ?? _namedAr.firstMatch(text);
    if (m == null) return null;
    final labels = [m[2]!.trim(), m[4]!.trim()];
    final target = m[7]!.trim().toLowerCase();
    final keys = labels.map((v) => v.toLowerCase()).toList();
    final grow = keys.indexOf(target);
    final swap = grow == 1;
    final first = m.namedGroup(swap ? 'second' : 'first')!;
    final second = m.namedGroup(swap ? 'first' : 'second')!;
    final intro = m.namedGroup('intro')!;
    final tail = m.namedGroup('tail')!;
    final reserve = m.namedGroup('reserve')!;
    final rewritten = en != null
        ? '$intro north has $first, south has $second, reserve $reserve extra north seats$tail'
        : '$intro بالشمال $first، وبالجنوب $second، واحجز $reserve مقاعد زيادة بالشمال$tail';
    final parsed = (en != null ? _brief : _arabicBrief).firstMatch(rewritten);
    if (parsed == null) return null;
    return (
      match: parsed,
      labels: swap ? labels.reversed.toList() : labels,
      named: true,
      valid: grow >= 0 && keys.toSet().length == 2,
    );
  }

  static bool recognizes(String raw) => _parse(raw) != null;
  static bool ambiguousNames(String raw) => _parse(raw)?.valid == false;

  /// Clarify only a supported-template near neighbor, never infer a missing
  /// building or substitute static addressing for requested DHCP.
  static String? clarification(String raw, {required bool arabic}) {
    final text = _fold(raw);
    final dhcp = RegExp(
      r'[.!،]?\s+(?:please )?(?:use|install|add|enable) dhcp(?: too)?[.!]?$|[.!،]?\s+(?:وضيف|ضيف|أضف|فعّل|فعل) dhcp(?: كمان)?[.!]?$',
      caseSensitive: false,
    ).firstMatch(text);
    if (dhcp != null && recognizes(text.substring(0, dhcp.start).trim())) {
      return arabic
          ? 'ما حفظت أو صدّرت شي. مسودة المبنيين هيدي بتدعم عناوين ثابتة، مو DHCP؛ ما رح استبدله من دون موافقتك. هل بدك نسخة بعناوين ثابتة بدل DHCP؟'
          : 'No draft was saved or exported. This two-building template does not support DHCP, and will not substitute static addressing without approval. Do you want a static-address version instead?';
    }
    final parsed = _parse(text);
    if (parsed != null &&
        parsed.valid &&
        !siteLocalVlanReuse(raw) &&
        int.parse(parsed.match[2]!) == int.parse(parsed.match[4]!)) {
      return arabic
          ? 'ما حفظت أو صدّرت شي. هالمسودة بدها رقم VLAN مختلف لكل مبنى. شو رقم VLAN المطلوب للمبنى الثاني؟'
          : 'No draft was saved or exported. This template needs a distinct VLAN for each building. What VLAN ID should the second building use?';
    }
    if (parsed != null) return null;
    final missing = RegExp(
      r'(reserve \d{1,2} extra seats)(?=, use one)|(?:واحجز \d{1,2} مقاعد زيادة)(?=، بكل مبنى)',
      caseSensitive: false,
    ).firstMatch(text);
    if (missing == null) return null;
    final label = RegExp(_label, unicode: true).firstMatch(text);
    if (label == null) return null;
    final addition = arabic ? ' بمبنى ' : ' for building ';
    final probe = text.replaceRange(
      missing.end,
      missing.end,
      addition + label[0]!,
    );
    if (!recognizes(probe)) return null;
    return arabic
        ? 'ما حفظت أو صدّرت شي. لأي مبنى بدك احجز المقاعد الإضافية؟'
        : 'No draft was saved or exported. Which named building should get the extra seats?';
  }

  static NetworkIntent? draft(String project, String raw) {
    final input = _parse(raw);
    if (input == null || !input.valid) return null;
    final m = input.match;
    final n = [int.parse(m[1]!), int.parse(m[3]!)];
    final tags = [int.parse(m[2]!), int.parse(m[4]!)];
    final reserve = int.parse(m[5]!);
    final base = m[6]!;
    if (n.any((c) => c < 1 || c > 24) ||
        n.first + reserve > 24 ||
        (tags[0] == tags[1]) != siteLocalVlanReuse(raw) ||
        tags.any((v) => v < 2 || v > 4094) ||
        int.parse(base.split('.').last) > 255) {
      return null;
    }
    final count = [n[0] + reserve, n[1]];
    final blocks = count
        .map(
          (x) => x <= 5
              ? 8
              : x <= 13
              ? 16
              : 32,
        )
        .toList();
    final offsets = blocks[0] >= blocks[1] ? [0, blocks[0]] : [blocks[1], 0];
    final transit = blocks[0] + blocks[1];
    final nodes = <NetNode>[],
        links = <NetLink>[],
        ips = <InterfaceAddr>[],
        cfg = <InterfaceConfig>[];
    final routing = <RoutingInstanceConfig>[];
    String ip(int x) => '$base.$x';
    int bits(int j) => 33 - blocks[j].bitLength;
    void link(String a, String ai, String b, String bi, {bool cross = false}) =>
        links.add(
          NetLink(
            a: a,
            aIf: ai,
            b: b,
            bIf: bi,
            cable: cross ? 'copper-cross' : 'copper',
            exactPorts: true,
          ),
        );
    void addr(String device, String port, int i, int prefix) => ips.add(
      InterfaceAddr(node: device, iface: port, ipCidr: '${ip(i)}/$prefix'),
    );
    void access(String device, String port, int v) => cfg.add(
      InterfaceConfig(
        device: device,
        iface: port,
        mode: 'access',
        accessVlan: v,
      ),
    );
    const lan = 'GigabitEthernet0/0', wan = 'GigabitEthernet0/1';
    for (var j = 0; j < 2; j++) {
      final name = input.named ? (j == 0 ? 'A' : 'B') : input.labels[j],
          router = 'R-$name',
          sw = 'SW-$name',
          other = 1 - j;
      nodes.addAll([
        NetNode(
          name: router,
          type: 'router',
          model: '2911',
          siteId: input.labels[j],
          exactModel: true,
        ),
        NetNode(
          name: sw,
          type: 'switch',
          model: '2960-24TT',
          siteId: input.labels[j],
          exactModel: true,
        ),
      ]);
      link(router, lan, sw, wan);
      access(sw, wan, tags[j]);
      addr(router, lan, offsets[j] + 1, bits(j));
      addr(router, wan, transit + j + 1, 30);
      for (var k = 0; k < n[j]; k++) {
        final pc = 'PC-$name-${k + 1}', p = 'FastEthernet0/${k + 1}';
        nodes.add(
          NetNode(
            name: pc,
            type: 'pc',
            model: 'PC-PT',
            siteId: input.labels[j],
            exactModel: true,
          ),
        );
        link(sw, p, pc, 'FastEthernet0');
        access(sw, p, tags[j]);
        addr(pc, 'FastEthernet0', offsets[j] + 2 + k, bits(j));
      }
      routing.add(
        RoutingInstanceConfig(
          device: router,
          staticRoutes: [
            StaticRouteConfig(
              prefix: ip(offsets[other]),
              prefixLength: bits(other),
              nextHop: ip(transit + other + 1),
            ),
          ],
        ),
      );
    }
    link(
      input.named ? 'R-A' : 'R-North',
      wan,
      input.named ? 'R-B' : 'R-South',
      wan,
      cross: true,
    );
    return NetworkIntent(
      projectName: project,
      nodes: nodes,
      links: links,
      addressing: ips,
      interfaces: cfg,
      vlans: tags.toSet().toList(),
      routing: 'static',
      routingInstances: routing,
      notes: [
        if (siteLocalVlanReuse(raw))
          'VLAN tag reused locally on isolated switches; the sites are joined only by the routed link.',
        '${input.labels[0]} reserved seats: $reserve; no placeholder PCs were created.',
        'Local draft only. No Packet Tracer file export or simulator execution.',
      ],
    );
  }
}
