import '../../models/network_intent.dart';
import '../../models/typed_plan_config.dart';
import '../export_support.dart';
import '../request_understanding/target_capability_service.dart';
import '../validator_service.dart';

part 'build_recipe_catalog_next.dart';
part 'build_recipe_catalog_recovery.dart';
part 'build_recipe_catalog_diagnostic.dart';
part 'build_recipe_catalog_fundamentals.dart';
part 'build_recipe_catalog_boundaries.dart';

enum RecipeFileSupport { workedExample, designOnly, simulatorOnly }

/// An exact local topology and a small lesson, not an AI-generated prompt.
class BuildRecipe {
  const BuildRecipe({
    required this.id,
    required this.title,
    required this.titleAr,
    required this.goal,
    required this.goalAr,
    required this.commands,
    required this.plan,
    required this.fileSupport,
    required this.limit,
    required this.limitAr,
    this.fileLabId,
    this.allowIsolatedPktDraft = false,
  });

  final String id, title, titleAr, goal, goalAr, limit, limitAr;
  final Map<String, List<String>> commands;
  final NetworkIntent plan;
  final RecipeFileSupport fileSupport;
  final String? fileLabId;
  final bool allowIsolatedPktDraft;

  /// A handoff is opt-in per recipe; adapter support alone is not evidence.
  bool get canOpenPktDraft =>
      allowIsolatedPktDraft &&
      fileSupport == RecipeFileSupport.workedExample &&
      findings.every((issue) => !issue.blocks) &&
      targetCapabilities.every((feature) => feature.generate.isSupported);

  String label({required bool arabic}) => switch (fileSupport) {
    RecipeFileSupport.workedExample =>
      arabic ? 'مثال .pkt في المختبر المرتبط' : '.pkt example in linked lab',
    RecipeFileSupport.designOnly =>
      arabic
          ? 'تصميم فقط، لا ملف .pkt مؤكد'
          : 'Design only · .pkt not verified',
    RecipeFileSupport.simulatorOnly =>
      arabic ? 'محاكاة NetBuilder فقط' : 'NetBuilder simulator only',
  };

  static const _target = 'packet-tracer';

  /// An adapter capability is not evidence a particular file was produced,
  /// opened or tested in Packet Tracer.
  List<TargetFeatureCapability> get targetCapabilities =>
      TargetCapabilityService.forPlan(plan, target: _target);
  List<ValidationIssue> get findings =>
      ValidatorService.validate(plan, target: _target);
  List<String> get exportNotes => ExportSupport.notesFor(plan, _target);
}

abstract final class BuildRecipeCatalog {
  static const _r1 = NetNode(
    name: 'R1',
    type: 'router',
    model: '2911',
    exactModel: true,
  );
  static const _r2 = NetNode(
    name: 'R2',
    type: 'router',
    model: '2911',
    exactModel: true,
  );
  static const _sw1 = NetNode(
    name: 'SW1',
    type: 'switch',
    model: '2960-24TT',
    exactModel: true,
  );
  static const _sw2 = NetNode(
    name: 'SW2',
    type: 'switch',
    model: '2960-24TT',
    exactModel: true,
  );
  static const _pc1 = NetNode(
    name: 'PC1',
    type: 'pc',
    model: 'PC-PT',
    exactModel: true,
  );
  static const _pc2 = NetNode(
    name: 'PC2',
    type: 'pc',
    model: 'PC-PT',
    exactModel: true,
  );
  static const _pc3 = NetNode(
    name: 'PC3',
    type: 'pc',
    model: 'PC-PT',
    exactModel: true,
  );
  static const _pc4 = NetNode(
    name: 'PC4',
    type: 'pc',
    model: 'PC-PT',
    exactModel: true,
  );
  static const _serialR1 = NetNode(
    name: 'R1',
    type: 'router',
    model: '2911',
    exactModel: true,
    variantKey: '2911+HWIC-2T',
  );
  static const _serialR2 = NetNode(
    name: 'R2',
    type: 'router',
    model: '2911',
    exactModel: true,
    variantKey: '2911+HWIC-2T',
  );

  static const _one = NetLink(
    a: 'SW1',
    aIf: 'f0/1',
    b: 'PC1',
    bIf: 'f0',
    exactPorts: true,
  );
  static const _two = NetLink(
    a: 'SW2',
    aIf: 'f0/1',
    b: 'PC2',
    bIf: 'f0',
    exactPorts: true,
  );
  static const _left = NetLink(
    a: 'R1',
    aIf: 'g0/0',
    b: 'SW1',
    bIf: 'f0/24',
    exactPorts: true,
  );
  static const _right = NetLink(
    a: 'R2',
    aIf: 'g0/0',
    b: 'SW2',
    bIf: 'f0/24',
    exactPorts: true,
  );

  static const _trunk = NetworkIntent(
    projectName: 'recipe-two-switch-vlan',
    routing: 'none',
    nodes: [_sw1, _sw2, _pc1, _pc2, _pc3, _pc4],
    links: [
      _one,
      _two,
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC3', bIf: 'f0', exactPorts: true),
      NetLink(a: 'SW2', aIf: 'f0/2', b: 'PC4', bIf: 'f0', exactPorts: true),
      NetLink(a: 'SW1', aIf: 'g0/1', b: 'SW2', bIf: 'g0/1', exactPorts: true),
    ],
    vlans: [10, 20],
    interfaces: [
      InterfaceConfig(
        device: 'SW1',
        iface: 'f0/1',
        mode: 'access',
        accessVlan: 10,
      ),
      InterfaceConfig(
        device: 'SW2',
        iface: 'f0/1',
        mode: 'access',
        accessVlan: 10,
      ),
      InterfaceConfig(
        device: 'SW1',
        iface: 'f0/2',
        mode: 'access',
        accessVlan: 20,
      ),
      InterfaceConfig(
        device: 'SW2',
        iface: 'f0/2',
        mode: 'access',
        accessVlan: 20,
      ),
      InterfaceConfig(
        device: 'SW1',
        iface: 'g0/1',
        mode: 'trunk',
        trunkAllowedVlans: [10, 20],
      ),
      InterfaceConfig(
        device: 'SW2',
        iface: 'g0/1',
        mode: 'trunk',
        trunkAllowedVlans: [10, 20],
      ),
    ],
    addressing: [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.10.11/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.10.12/24'),
      InterfaceAddr(node: 'PC3', iface: 'f0', ipCidr: '192.168.20.11/24'),
      InterfaceAddr(node: 'PC4', iface: 'f0', ipCidr: '192.168.20.12/24'),
    ],
  );

  static const _localDhcp = NetworkIntent(
    projectName: 'recipe-local-dhcp',
    routing: 'none',
    nodes: [
      NetNode(
        name: 'R1',
        type: 'router',
        model: '2911',
        exactModel: true,
        services: ['dhcp'],
        serviceRules: {
          'dhcp': {'mode': 'server'},
        },
      ),
      _sw1,
      NetNode(
        name: 'PC1',
        type: 'pc',
        model: 'PC-PT',
        exactModel: true,
        serviceRules: {
          'addressing': {'mode': 'dhcp'},
        },
      ),
      NetNode(
        name: 'PC2',
        type: 'pc',
        model: 'PC-PT',
        exactModel: true,
        serviceRules: {
          'addressing': {'mode': 'dhcp'},
        },
      ),
    ],
    links: [
      _left,
      _one,
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC2', bIf: 'f0', exactPorts: true),
    ],
    addressing: [
      InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.50.1/24'),
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.50.50/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.50.51/24'),
    ],
  );

  static const _relay = NetworkIntent(
    projectName: 'recipe-dhcp-relay',
    routing: 'none',
    nodes: [
      _r1,
      _sw1,
      _sw2,
      NetNode(
        name: 'PC1',
        type: 'pc',
        model: 'PC-PT',
        exactModel: true,
        serviceRules: {
          'addressing': {'mode': 'dhcp'},
        },
      ),
      NetNode(
        name: 'DHCP-SRV',
        type: 'server',
        model: 'Server-PT',
        exactModel: true,
        services: ['dhcp'],
        serviceRules: {
          'dhcp': {
            'pools': [
              {
                'poolName': 'BRANCH',
                'startIp': '192.168.60.50',
                'mask': '255.255.255.0',
                'gateway': '192.168.60.1',
                'maxUsers': 50,
              },
            ],
          },
        },
      ),
    ],
    links: [
      _left,
      _one,
      NetLink(a: 'R1', aIf: 'g0/1', b: 'SW2', bIf: 'f0/24', exactPorts: true),
      NetLink(
        a: 'SW2',
        aIf: 'f0/1',
        b: 'DHCP-SRV',
        bIf: 'f0',
        exactPorts: true,
      ),
    ],
    addressing: [
      InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.60.1/24'),
      InterfaceAddr(node: 'R1', iface: 'g0/1', ipCidr: '192.168.70.1/24'),
      InterfaceAddr(node: 'DHCP-SRV', iface: 'f0', ipCidr: '192.168.70.2/24'),
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.60.50/24'),
    ],
  );

  static NetworkIntent _branches({required bool serial}) {
    final transit = serial ? 'serial0/0/0' : 'g0/1';
    return NetworkIntent(
      projectName: serial ? 'recipe-serial-ospf' : 'recipe-ethernet-ospf',
      routing: 'ospf',
      nodes: [
        serial ? _serialR1 : _r1,
        serial ? _serialR2 : _r2,
        _sw1,
        _sw2,
        _pc1,
        _pc2,
      ],
      links: [
        _left,
        _right,
        _one,
        _two,
        NetLink(
          a: 'R1',
          aIf: transit,
          b: 'R2',
          bIf: transit,
          exactPorts: true,
          cable: serial ? 'serial' : 'copper-cross',
          dce: serial ? 'R1' : null,
        ),
      ],
      addressing: [
        const InterfaceAddr(
          node: 'R1',
          iface: 'g0/0',
          ipCidr: '192.168.81.1/24',
        ),
        const InterfaceAddr(
          node: 'R2',
          iface: 'g0/0',
          ipCidr: '192.168.82.1/24',
        ),
        const InterfaceAddr(
          node: 'PC1',
          iface: 'f0',
          ipCidr: '192.168.81.10/24',
        ),
        const InterfaceAddr(
          node: 'PC2',
          iface: 'f0',
          ipCidr: '192.168.82.10/24',
        ),
        InterfaceAddr(node: 'R1', iface: transit, ipCidr: '10.255.0.1/30'),
        InterfaceAddr(node: 'R2', iface: transit, ipCidr: '10.255.0.2/30'),
      ],
      routingInstances: [
        for (final r in ['R1', 'R2'])
          RoutingInstanceConfig(
            device: r,
            protocol: 'ospf',
            processId: 1,
            ospfAreas: const [0],
            ospfInterfaceAreas: {'g0/0': 0, transit: 0},
            ospfPassive: const {'g0/0': true},
          ),
      ],
    );
  }

  static const _dualStack = NetworkIntent(
    projectName: 'recipe-dual-stack',
    routing: 'none',
    nodes: [_r1, _r2],
    links: [
      NetLink(
        a: 'R1',
        aIf: 'g0/0',
        b: 'R2',
        bIf: 'g0/0',
        cable: 'copper-cross',
        exactPorts: true,
      ),
    ],
    addressing: [
      InterfaceAddr(
        node: 'R1',
        iface: 'g0/0',
        ipCidr: '10.1.0.1/30',
        ip6Cidr: '2001:db8:10::1/64',
      ),
      InterfaceAddr(
        node: 'R2',
        iface: 'g0/0',
        ipCidr: '10.1.0.2/30',
        ip6Cidr: '2001:db8:10::2/64',
      ),
    ],
  );

  static final List<BuildRecipe> all = List.unmodifiable([
    const BuildRecipe(
      id: 'trunk',
      title: 'Two switches, two VLANs',
      titleAr: 'مبدّلان وشبكتا VLAN',
      goal:
          'Carry VLANs 10 and 20 across one trunk. PC1 can reach PC2, but not PC4 without routing.',
      goalAr:
          'مرّر شبكتي VLAN 10 و20 عبر وصلة trunk واحدة. يستطيع PC1 الوصول إلى PC2، لكن لا يصل إلى PC4 دون توجيه.',
      commands: {
        'SW1': ['show interfaces trunk', 'show vlan brief'],
        'PC1': ['ping 192.168.10.12', 'ping 192.168.20.12'],
      },
      plan: _trunk,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'The topology and same-VLAN reachability are checked in NetBuilder, not in a saved .pkt.',
      limitAr:
          'تم التحقق من المخطط والاتصال ضمن VLAN نفسها في NetBuilder، وليس في ملف .pkt محفوظ.',
    ),
    const BuildRecipe(
      id: 'local-dhcp',
      title: 'Router hands out addresses',
      titleAr: 'توزيع العناوين من الموجّه',
      goal:
          'Renew two PCs on the same LAN, then confirm they get different addresses and the same gateway.',
      goalAr:
          'جدّد العنوان على جهازين ضمن الشبكة نفسها، ثم تأكد من حصولهما على عنوانين مختلفين والبوابة نفسها.',
      commands: {
        'PC1 / PC2': ['ipconfig /renew', 'ipconfig /all'],
        'R1': ['show ip dhcp pool', 'show ip dhcp binding'],
      },
      plan: _localDhcp,
      fileSupport: RecipeFileSupport.workedExample,
      fileLabId: 'labs-branch-dhcp',
      allowIsolatedPktDraft: true,
      limit:
          'Leases are modeled in NetBuilder. The linked challenge has a separate .pkt example.',
      limitAr:
          'يحاكي NetBuilder تأجير العناوين. يحتوي التحدي المرتبط على مثال .pkt منفصل.',
    ),
    const BuildRecipe(
      id: 'relay',
      title: 'DHCP from another LAN',
      titleAr: 'خادم DHCP في شبكة أخرى',
      goal:
          'Put the DHCP server on the far LAN. In the linked file lab, configure ip helper-address 192.168.70.2 on R1 G0/0, which faces the client.',
      goalAr:
          'ضع خادم DHCP في الشبكة البعيدة. في مختبر الملف المرتبط، اضبط ip helper-address 192.168.70.2 على منفذ R1 G0/0 المواجه للعميل.',
      commands: {
        'R1': ['show running-config'],
        'PC1': ['ipconfig /renew', 'ipconfig /all'],
      },
      plan: _relay,
      fileSupport: RecipeFileSupport.workedExample,
      fileLabId: 'labs-dhcp-relay-build',
      limit:
          'This preview verifies the addressing plan, not relay forwarding. Use the related worked example to check the helper and renew the client in Packet Tracer.',
      limitAr:
          'تتحقق المعاينة من خطة العناوين فقط، لا من ترحيل الطلبات. استخدم المثال المرتبط للتحقق من عنوان المساعد وتجديد عنوان العميل في Packet Tracer.',
    ),
    BuildRecipe(
      id: 'ethernet-ospf',
      title: 'Two branches with OSPF area 0',
      titleAr: 'ربط فرعين عبر OSPF في المنطقة 0',
      goal:
          'Use an Ethernet /30 transit. The LAN interfaces remain passive; only the transit forms an adjacency.',
      goalAr:
          'استخدم وصلة Ethernet بشبكة ‎/30 للعبور. تبقى واجهات الشبكتين محلية وصامتة، ويتكوّن تجاور OSPF على وصلة العبور فقط.',
      commands: const {
        'R1': ['show ip ospf neighbor', 'show ip route ospf'],
        'PC1': ['ping 192.168.82.10'],
      },
      plan: _branches(serial: false),
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'OSPF adjacency and LAN reachability are modeled; this does not verify convergence in Packet Tracer.',
      limitAr:
          'يحاكي NetBuilder تجاور OSPF والاتصال بين الشبكتين، دون التحقق من التقارب في Packet Tracer.',
    ),
    BuildRecipe(
      id: 'serial-ospf',
      title: 'Serial WAN with one DCE end',
      titleAr: 'وصلة WAN تسلسلية بطرف DCE واحد',
      goal:
          'Use two 2911 routers with HWIC-2T. On Serial0/0/0, the generated IOS config sets clock rate 64000 on R1 only.',
      goalAr:
          'استخدم موجّهين من طراز 2911 مع وحدتي HWIC-2T. على وصلة Serial0/0/0 يضبط إعداد IOS المولّد الأمر clock rate 64000 على R1 فقط.',
      commands: const {
        'R1': ['show ip interface brief', 'show ip ospf neighbor'],
        'R2': ['show ip interface brief'],
        'PC1': ['ping 192.168.82.10'],
      },
      plan: _branches(serial: true),
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'Check the modeled IPv4 path here. Clocking is in the generated CLI configuration; the simulated console does not verify serial clock operation.',
      limitAr:
          'تم التحقق في التصميم من المنافذ واتجاه إشارة التوقيت ومسار IPv4. لم تُجرَّب وصلة تسلسلية فعلية.',
    ),
    const BuildRecipe(
      id: 'dual-stack',
      title: 'IPv4 and IPv6 on one link',
      titleAr: 'بروتوكولا IPv4 وIPv6 على وصلة واحدة',
      goal:
          'Give both router ports IPv4 and IPv6 addresses. Compare interface output and ping the peer using each family.',
      goalAr:
          'اضبط عنواني IPv4 وIPv6 على منفذي الموجّهين. قارن مخرجات الواجهات ثم اختبر الوصول إلى النظير بكل بروتوكول.',
      commands: {
        'R1': [
          'show ip interface brief',
          'show ipv6 interface brief',
          'ping 10.1.0.2',
          'ping ipv6 2001:db8:10::2',
        ],
      },
      plan: _dualStack,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'Both pings run only in the model. This recipe does not offer a verified dual-stack .pkt.',
      limitAr:
          'يعمل اختبارا الاتصال داخل المحاكاة فقط. لا توفّر هذه الوصفة ملف .pkt ثنائي المكدس تم التحقق منه.',
    ),
    ..._MoreBuildRecipes.all,
    ..._RecoveryBuildRecipes.all,
    ..._DiagnosticBuildRecipes.all,
    ..._FundamentalBuildRecipes.all,
    ..._BoundaryBuildRecipes.all,
  ]);
}
