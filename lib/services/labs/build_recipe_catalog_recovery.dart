part of 'build_recipe_catalog.dart';

abstract final class _RecoveryBuildRecipes {
  static const _r1 = BuildRecipeCatalog._r1;
  static const _r2 = BuildRecipeCatalog._r2;
  static const _r3 = _MoreBuildRecipes._r3;
  static const _sw1 = BuildRecipeCatalog._sw1;

  static const _areas = NetworkIntent(
    projectName: 'recipe-ospf-area-border',
    routing: 'ospf',
    nodes: [_r1, _r2, _r3],
    links: [
      NetLink(
        a: 'R1',
        aIf: 'g0/0',
        b: 'R2',
        bIf: 'g0/0',
        cable: 'copper-cross',
        exactPorts: true,
      ),
      NetLink(
        a: 'R2',
        aIf: 'g0/1',
        b: 'R3',
        bIf: 'g0/0',
        cable: 'copper-cross',
        exactPorts: true,
      ),
    ],
    addressing: [
      InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '10.0.12.1/30'),
      InterfaceAddr(node: 'R2', iface: 'g0/0', ipCidr: '10.0.12.2/30'),
      InterfaceAddr(node: 'R2', iface: 'g0/1', ipCidr: '10.0.23.1/30'),
      InterfaceAddr(node: 'R3', iface: 'g0/0', ipCidr: '10.0.23.2/30'),
    ],
    routingInstances: [
      RoutingInstanceConfig(
        device: 'R1',
        protocol: 'ospf',
        processId: 1,
        ospfAreas: [0],
        ospfInterfaceAreas: {'g0/0': 0},
      ),
      RoutingInstanceConfig(
        device: 'R2',
        protocol: 'ospf',
        processId: 1,
        ospfAreas: [0, 10],
        ospfInterfaceAreas: {'g0/0': 0, 'g0/1': 10},
      ),
      RoutingInstanceConfig(
        device: 'R3',
        protocol: 'ospf',
        processId: 1,
        ospfAreas: [10],
        ospfInterfaceAreas: {'g0/0': 10},
      ),
    ],
  );

  static const _tinyDhcp = NetworkIntent(
    projectName: 'recipe-dhcp-exhaustion',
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
      NetNode(
        name: 'PC3',
        type: 'pc',
        model: 'PC-PT',
        exactModel: true,
        serviceRules: {
          'addressing': {'mode': 'dhcp'},
        },
      ),
      BuildRecipeCatalog._pc4,
    ],
    links: [
      BuildRecipeCatalog._left,
      BuildRecipeCatalog._one,
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC2', bIf: 'f0', exactPorts: true),
      NetLink(a: 'SW1', aIf: 'f0/3', b: 'PC3', bIf: 'f0', exactPorts: true),
      NetLink(a: 'SW1', aIf: 'f0/4', b: 'PC4', bIf: 'f0', exactPorts: true),
    ],
    addressing: [
      InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.97.1/29'),
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.97.5/29'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.97.6/29'),
      InterfaceAddr(node: 'PC3', iface: 'f0', ipCidr: '192.168.97.3/29'),
      InterfaceAddr(node: 'PC4', iface: 'f0', ipCidr: '192.168.97.4/29'),
    ],
  );

  static const _floating = NetworkIntent(
    projectName: 'recipe-floating-backup',
    routing: 'ospf',
    nodes: [_r1, _r2, BuildRecipeCatalog._sw2, BuildRecipeCatalog._pc2],
    links: [
      NetLink(
        a: 'R1',
        aIf: 'g0/0',
        b: 'R2',
        bIf: 'g0/0',
        cable: 'copper-cross',
        exactPorts: true,
      ),
      NetLink(
        a: 'R1',
        aIf: 'g0/1',
        b: 'R2',
        bIf: 'g0/1',
        cable: 'copper-cross',
        exactPorts: true,
      ),
      NetLink(a: 'R2', aIf: 'g0/2', b: 'SW2', bIf: 'f0/24', exactPorts: true),
      BuildRecipeCatalog._two,
    ],
    addressing: [
      InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '10.0.0.1/30'),
      InterfaceAddr(node: 'R2', iface: 'g0/0', ipCidr: '10.0.0.2/30'),
      InterfaceAddr(node: 'R1', iface: 'g0/1', ipCidr: '10.0.0.5/30'),
      InterfaceAddr(node: 'R2', iface: 'g0/1', ipCidr: '10.0.0.6/30'),
      InterfaceAddr(node: 'R2', iface: 'g0/2', ipCidr: '192.0.2.1/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.0.2.10/24'),
    ],
    routingInstances: [
      RoutingInstanceConfig(
        device: 'R1',
        protocol: 'ospf',
        processId: 1,
        ospfInterfaceAreas: {'g0/0': 0},
        staticRoutes: [
          StaticRouteConfig(
            prefix: '192.0.2.0',
            prefixLength: 24,
            nextHop: '10.0.0.6',
            administrativeDistance: 200,
          ),
        ],
      ),
      RoutingInstanceConfig(
        device: 'R2',
        protocol: 'ospf',
        processId: 1,
        ospfInterfaceAreas: {'g0/0': 0, 'g0/2': 0},
        ospfPassive: {'g0/2': true},
      ),
    ],
  );

  static const all = <BuildRecipe>[
    BuildRecipe(
      id: 'ospf-area-border',
      title: 'OSPF area border and a mismatched adjacency',
      titleAr: 'حدود مناطق OSPF وفشل التجاور عند اختلاف المنطقة',
      goal:
          'R2 connects area 0 and area 10. The area must match on each cable, but the two cables do not need to use the same area.',
      goalAr:
          'يربط R2 المنطقة 0 بالمنطقة 10. يجب تطابق المنطقة على طرفي كل وصلة، ولا يلزم أن تكون الوصلتان في المنطقة نفسها.',
      commands: {
        'R2': ['show ip ospf neighbor', 'show running-config'],
        'R3': ['show ip ospf neighbor', 'show running-config'],
      },
      plan: _areas,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'Both adjacencies are modeled. This does not verify inter-area route convergence or a native Packet Tracer file.',
      limitAr:
          'تم التحقق من التجاور على الوصلتين في المحاكاة، لا من تقارب المسارات بين المناطق أو من ملف Packet Tracer.',
    ),
    BuildRecipe(
      id: 'dhcp-exhaustion',
      title: 'Find the last free DHCP lease',
      titleAr: 'تحديد آخر عنوان متاح في DHCP',
      goal:
          'R1 reserves .1–.4 in a /29. Renew PC1, PC2 and PC3 in order: only two can get leases. Release PC1 to let PC3 try again.',
      goalAr:
          'يحجز R1 العناوين من ‎.1 إلى ‎.4 ضمن شبكة ‎/29. جدّد العناوين على PC1 ثم PC2 ثم PC3: عنوانان متاحان فقط. حرّر عنوان PC1 ليحاول PC3 من جديد.',
      commands: {
        'PC1, PC2, then PC3': ['ipconfig /renew', 'ipconfig /all'],
        'R1': ['show ip dhcp binding'],
        'PC1': ['ipconfig /release'],
        'PC3': ['ipconfig /renew'],
      },
      plan: _tinyDhcp,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'NetBuilder checks exclusions, exhaustion and reuse in one lab session. This is not a native DHCP exchange.',
      limitAr:
          'تتحقق المحاكاة من العناوين المستثناة ونفادها وإعادة استخدامها في جلسة واحدة، لا من تبادل رسائل DHCP فعلي.',
    ),
    BuildRecipe(
      id: 'floating-backup',
      title: 'Let a backup route take over',
      titleAr: 'انتقال التوجيه إلى المسار الاحتياطي',
      goal:
          'R1 prefers OSPF via G0/0. The static route on G0/1 (distance 200) takes over only when the primary cannot carry the route.',
      goalAr:
          'يفضّل R1 مسار OSPF عبر G0/0. يتولّى المسار الثابت عبر G0/1، ببُعد إداري 200، التوجيه فقط عند فقدان المسار الأساسي.',
      commands: {
        'R1 — verify': ['show ip route'],
        'R1 — disable primary': [
          'configure terminal',
          'interface g0/0',
          'shutdown',
          'end',
          'show ip route',
        ],
        'R1 — restore primary': [
          'configure terminal',
          'interface g0/0',
          'no shutdown',
          'end',
          'show ip route',
        ],
      },
      plan: _floating,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'Watch the selected route change from OSPF to static and back in NetBuilder. This does not measure real failover timing.',
      limitAr:
          'راقب تبدّل المسار المختار من OSPF إلى المسار الثابت ثم عودته في NetBuilder. هذا لا يقيس مدة التحوّل فعلياً.',
    ),
  ];
}
