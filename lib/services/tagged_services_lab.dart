import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';

/// Typed isolated lab. One real router trunk; fan-out links are single-VLAN
/// access links, leaving a separate port for each physical endpoint.
class TaggedServicesLab {
  /// Project the isolated typed draft into a readable proposal (or saved-plan recap).
  /// This is only called with the result of draft(), never with imported plans.
  static String describe(
    NetworkIntent plan, {
    required bool arabic,
    required bool saved,
  }) {
    final server = plan.nodes.singleWhere((n) => n.type == 'server');
    final address = plan.addressing
        .singleWhere((a) => a.node == server.name)
        .ipCidr
        .split('/')
        .first;
    final pools = (server.serviceRules['dhcp']['pools'] as List).cast<Map>();
    final roles = arabic
        ? ['الموظفون', 'الضيوف', 'الخادم']
        : ['Staff', 'Guests', 'Server'];
    final lines = <String>[
      if (arabic)
        saved ? 'حُفظ المخطط محلياً.' : 'هذا اقتراح فقط؛ لم يُحفظ مخطط.'
      else
        saved ? 'Draft saved locally.' : 'Proposed only; not saved.',
      arabic
          ? 'وصلة 802.1Q واحدة بين R1 وSW-Core؛ لكل VLAN واجهة فرعية وبوابة مستقلة:'
          : 'One 802.1Q trunk connects R1 to SW-Core; each VLAN has its own router subinterface and gateway:',
    ];
    for (var i = 0; i < plan.vlans.length; i++) {
      final tag = plan.vlans[i];
      final a = plan.addressing.singleWhere(
        (a) => a.node == 'R1' && a.iface.endsWith('.$tag'),
      );
      final prefix = '${roles[i]} · VLAN $tag · R1 ${a.iface} · ${a.ipCidr}';
      if (i < 2) {
        final pool = pools[i];
        final prefixName = i == 0 ? 'PC-Staff' : 'PC-Guest';
        final count = plan.nodes
            .where((n) => n.type == 'pc' && n.name.startsWith(prefixName))
            .length;
        lines.add(
          '$prefix · $count PC · DHCP ${pool['startIp']}–${pool['endIp']}',
        );
      } else {
        lines.add('$prefix · DHCP/DNS/HTTP: $address');
      }
    }
    lines.add(
      arabic
          ? 'يُرحَّل DHCP من شبكتي الموظفين والضيوف إلى $address. يستطيع الموظفون الوصول إلى DNS وHTTP على الخادم. يُسمح للضيوف بـDHCP وDNS ويُمنع HTTP إلى الخادم. لم يُصدّر ملف ولم يُختبر مرور الحزم فعلياً.'
          : 'Relay DHCP from the staff and guest VLANs to $address. Staff may use server DNS and HTTP; for guests, allow DHCP and DNS but deny HTTP to the server. No file was exported or traffic tested.',
    );
    return lines.join('\n');
  }

  static NetworkIntent? draft(String project, String raw) {
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[\u0660-\u0669]'),
      (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString(),
    );
    bool h(String p) => RegExp(p).hasMatch(t);
    if (!h(
          r'\b(?:draft|darft|design) a router-on-a-stick lab\b|(?:جهّز|جهز|ارسم) مسودة router-on-a-stick',
        ) ||
        !h(
          r'\bone trunk and one subinterface per vlan\b|trunk واحد وsubinterface لكل vlan',
        ) ||
        !h(r'\bstaff may reach dns and http\b|الموظفين بيوصلوا dns وhttp') ||
        !h(
          r'\bguests may use dhcp/dns but not server http\b|الضيوف dhcp وdns بس بلا http',
        ) ||
        !h(r'\b(?:distinct subnets|separate subnets)\b|بدون تداخل') ||
        h(r'\b(?:do not draft|no draft|replace|export now)\b|لا تحفظ|استبدل')) {
      return null;
    }
    final counts = RegExp(
      r'(\d+) wired staff pcs,\s*(\d+) guest pcs|(\d+) (?:كمبيوتر|كمبويتر) موظفين و(\d+) ضيوف',
    ).firstMatch(t);
    final tags = RegExp(
      r'\bvlans?\s+(\d+)\s*[,،]\s*(\d+)\s*[,،]\s*(\d+)|\bvlans?\s+(\d+)\s*و\s*(\d+)\s*و\s*(\d+)',
    ).firstMatch(t);
    final pool = RegExp(
      r'\b(192\.168\.\d{1,3})\.0/24\b',
    ).allMatches(t).toList();
    if (counts == null || tags == null || pool.length != 1) return null;
    final n = int.tryParse((counts[1] ?? counts[3])!),
        m = int.tryParse((counts[2] ?? counts[4])!);
    final v = [
      for (var i = 1; i <= 3; i++) int.parse((tags[i] ?? tags[i + 3])!),
    ];
    final base = pool.single[1]!;
    if (n == null ||
        m == null ||
        n < 1 ||
        m < 1 ||
        n > 125 ||
        m > 125 ||
        v.toSet().length != 3 ||
        v.any((x) => x < 2 || x > 4094) ||
        int.parse(base.split('.').last) > 255) {
      return null;
    }
    int block(int capacity) {
      var a = 4;
      while (a - 3 < capacity) {
        a *= 2;
      }
      return a;
    }

    final order = [(i: 0, count: n), (i: 1, count: m)]
      ..sort((a, b) => block(b.count).compareTo(block(a.count)));
    final sizes = [block(n), block(m), 4];
    if (sizes.fold<int>(0, (a, b) => a + b) > 256) return null;
    final starts = [0, 0, 0];
    starts[order[1].i] = sizes[order[0].i];
    starts[2] = sizes[0] + sizes[1];
    int bits(int i) => 33 - sizes[i].bitLength;
    String ip(int i, int offset) => '$base.${starts[i] + offset}';
    String mask(int i) => '255.255.255.${256 - sizes[i]}';
    final serviceIp = ip(2, 2);
    final links = <NetLink>[];
    final configs = <InterfaceConfig>[];
    final devices = <NetNode>[
      const NetNode(
        name: 'R1',
        type: 'router',
        model: '2911',
        exactModel: true,
      ),
      const NetNode(
        name: 'SW-Core',
        type: 'switch',
        model: '2960-24TT',
        exactModel: true,
      ),
    ];
    final addressing = <InterfaceAddr>[];
    void cable(
      String a,
      String aIf,
      String b,
      String bIf, {
      bool cross = false,
    }) {
      links.add(
        NetLink(
          a: a,
          aIf: aIf,
          b: b,
          bIf: bIf,
          cable: cross ? 'copper-cross' : 'copper',
          exactPorts: true,
        ),
      );
    }

    void access(String device, String iface, int vlan) => configs.add(
      InterfaceConfig(
        device: device,
        iface: iface,
        mode: 'access',
        accessVlan: vlan,
      ),
    );
    const gi = 'GigabitEthernet0/0';
    const core = 'SW-Core';
    cable('R1', gi, core, 'GigabitEthernet0/1');
    configs.add(
      InterfaceConfig(
        device: 'R1',
        iface: gi,
        mode: 'trunk',
        trunkAllowedVlans: v,
      ),
    );
    configs.add(
      InterfaceConfig(
        device: core,
        iface: 'GigabitEthernet0/1',
        mode: 'trunk',
        trunkAllowedVlans: v,
      ),
    );
    for (var i = 0; i < 3; i++) {
      final sub = '$gi.${v[i]}';
      addressing.add(
        InterfaceAddr(node: 'R1', iface: sub, ipCidr: '${ip(i, 1)}/${bits(i)}'),
      );
      if (i == 1) {
        configs.add(
          InterfaceConfig(device: 'R1', iface: sub, aclIn: 'GUEST_IN'),
        );
      }
    }
    devices.add(
      NetNode(
        name: 'DHCP1',
        type: 'server',
        model: 'Server-PT',
        exactModel: true,
        services: const ['dhcp', 'dns', 'http'],
        serviceRules: {
          'dhcp': {
            'pools': [
              for (var j = 0; j < 2; j++)
                {
                  'poolName': j == 0 ? 'Staff' : 'Guest',
                  'startIp': ip(j, 2),
                  'endIp': ip(j, sizes[j] - 2),
                  'gateway': ip(j, 1),
                  'mask': mask(j),
                  'dnsServer': serviceIp,
                  'maxUsers': sizes[j] - 3,
                },
            ],
          },
          'dns': {
            'records': [
              {'name': 'lab.example', 'type': 'A', 'address': serviceIp},
            ],
          },
          'http': {'on': true},
        },
      ),
    );
    addressing.add(
      InterfaceAddr(
        node: 'DHCP1',
        iface: 'FastEthernet0',
        ipCidr: '$serviceIp/${bits(2)}',
      ),
    );
    cable(core, 'FastEthernet0/1', 'DHCP1', 'FastEthernet0');
    access(core, 'FastEthernet0/1', v[2]);
    var port = 2;
    for (var j = 0; j < 2; j++) {
      final num = j == 0 ? n : m, role = j == 0 ? 'Staff' : 'Guest';
      for (var x = 0; x < num; x++) {
        final switchName = 'SW-$role${x ~/ 24 + 1}';
        if (x % 24 == 0) {
          devices.add(
            NetNode(
              name: switchName,
              type: 'switch',
              model: '2960-24TT',
              exactModel: true,
            ),
          );
          final corePort = 'FastEthernet0/${port++}';
          cable(core, corePort, switchName, 'GigabitEthernet0/1', cross: true);
          access(core, corePort, v[j]);
          access(switchName, 'GigabitEthernet0/1', v[j]);
        }
        final pc = 'PC-$role${x + 1}', p = 'FastEthernet0/${x % 24 + 1}';
        devices.add(
          NetNode(
            name: pc,
            type: 'pc',
            model: 'PC-PT',
            exactModel: true,
            serviceRules: const {
              'addressing': {'mode': 'dhcp'},
            },
          ),
        );
        cable(switchName, p, pc, 'FastEthernet0');
        access(switchName, p, v[j]);
      }
    }
    return NetworkIntent(
      projectName: project,
      nodes: devices,
      links: links,
      interfaces: configs,
      vlans: v,
      routing: 'none',
      addressing: addressing,
      security: const SecurityIntent(interVlanRouting: true),
      notes: const [
        'Isolated local lab draft; Packet Tracer runtime and file parity are unverified.',
      ],
      accessLists: [
        AccessListConfig(
          device: 'R1',
          name: 'GUEST_IN',
          extended: true,
          rules: [
            const AclRule(
              action: 'permit',
              protocol: 'udp',
              source: 'any',
              destination: 'any',
              eqPort: '67',
            ),
            for (final protocol in ['udp', 'tcp'])
              AclRule(
                action: 'permit',
                protocol: protocol,
                source: 'any',
                destination: 'host $serviceIp',
                eqPort: '53',
              ),
            AclRule(
              action: 'deny',
              protocol: 'tcp',
              source: 'any',
              destination: 'host $serviceIp',
              eqPort: '80',
            ),
            const AclRule(
              action: 'deny',
              protocol: 'ip',
              source: 'any',
              destination: 'any',
            ),
          ],
        ),
      ],
    );
  }
}
