part of 'build_recipe_catalog.dart';

abstract final class _MoreBuildRecipes {
  static const _r3 = NetNode(
    name: 'R3',
    type: 'router',
    model: '2911',
    exactModel: true,
  );

  static const _tagged = NetworkIntent(
    projectName: 'recipe-router-on-stick',
    routing: 'none',
    security: SecurityIntent(interVlanRouting: true),
    vlans: [10, 20],
    nodes: [
      BuildRecipeCatalog._r1,
      BuildRecipeCatalog._sw1,
      BuildRecipeCatalog._pc1,
      BuildRecipeCatalog._pc2,
    ],
    links: [
      BuildRecipeCatalog._one,
      BuildRecipeCatalog._left,
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC2', bIf: 'f0', exactPorts: true),
    ],
    addressing: [
      InterfaceAddr(node: 'R1', iface: 'g0/0.10', ipCidr: '192.168.10.1/24'),
      InterfaceAddr(node: 'R1', iface: 'g0/0.20', ipCidr: '192.168.20.1/24'),
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.10.10/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.20.10/24'),
    ],
    interfaces: [
      InterfaceConfig(
        device: 'SW1',
        iface: 'f0/24',
        mode: 'trunk',
        trunkAllowedVlans: [10, 20],
      ),
      InterfaceConfig(
        device: 'SW1',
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
    ],
  );

  static final _ipv4Return = BuildRecipeCatalog._branches(serial: false)
      .copyWith(
        projectName: 'recipe-static-return',
        routing: 'static',
        routingInstances: const [
          RoutingInstanceConfig(
            device: 'R1',
            staticRoutes: [
              StaticRouteConfig(
                prefix: '192.168.82.0',
                prefixLength: 24,
                nextHop: '10.255.0.2',
              ),
            ],
          ),
          RoutingInstanceConfig(
            device: 'R2',
            staticRoutes: [
              StaticRouteConfig(
                prefix: '192.168.81.0',
                prefixLength: 24,
                nextHop: '10.255.0.1',
              ),
              StaticRouteConfig(
                prefix: '192.168.81.11',
                prefixLength: 32,
                nextHop: '10.255.0.1',
              ),
            ],
          ),
        ],
      );

  static const _webServices = NetworkIntent(
    projectName: 'recipe-dns-and-http',
    routing: 'none',
    nodes: [
      BuildRecipeCatalog._sw1,
      BuildRecipeCatalog._pc1,
      NetNode(
        name: 'DNS1',
        type: 'server',
        model: 'Server-PT',
        exactModel: true,
        services: ['dns'],
        serviceRules: {
          'dns': {
            'records': [
              {'name': 'intranet.example', 'address': '192.168.93.20'},
            ],
          },
        },
      ),
      NetNode(
        name: 'WEB1',
        type: 'server',
        model: 'Server-PT',
        exactModel: true,
        services: ['http'],
      ),
    ],
    links: [
      BuildRecipeCatalog._one,
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'DNS1', bIf: 'f0', exactPorts: true),
      NetLink(a: 'SW1', aIf: 'f0/3', b: 'WEB1', bIf: 'f0', exactPorts: true),
    ],
    addressing: [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.93.10/24'),
      InterfaceAddr(node: 'DNS1', iface: 'f0', ipCidr: '192.168.93.53/24'),
      InterfaceAddr(node: 'WEB1', iface: 'f0', ipCidr: '192.168.93.20/24'),
    ],
  );

  static const _dualReturn = NetworkIntent(
    projectName: 'recipe-dual-stack-return',
    routing: 'static',
    nodes: [BuildRecipeCatalog._r1, BuildRecipeCatalog._r2, _r3],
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
      InterfaceAddr(
        node: 'R1',
        iface: 'g0/0',
        ipCidr: '10.2.0.1/30',
        ip6Cidr: '2001:db8:a::1/64',
      ),
      InterfaceAddr(
        node: 'R2',
        iface: 'g0/0',
        ipCidr: '10.2.0.2/30',
        ip6Cidr: '2001:db8:a::2/64',
      ),
      InterfaceAddr(
        node: 'R2',
        iface: 'g0/1',
        ipCidr: '10.2.0.5/30',
        ip6Cidr: '2001:db8:b::1/64',
      ),
      InterfaceAddr(
        node: 'R3',
        iface: 'g0/0',
        ipCidr: '10.2.0.6/30',
        ip6Cidr: '2001:db8:b::2/64',
      ),
    ],
    routingInstances: [
      RoutingInstanceConfig(
        device: 'R1',
        staticRoutes: [
          StaticRouteConfig(
            prefix: '10.2.0.4',
            prefixLength: 30,
            nextHop: '10.2.0.2',
          ),
        ],
        ipv6StaticRoutes: [
          StaticRouteConfig(
            prefix: '2001:db8:b::',
            prefixLength: 64,
            nextHop: '2001:db8:a::2',
          ),
        ],
      ),
      RoutingInstanceConfig(
        device: 'R3',
        staticRoutes: [
          StaticRouteConfig(
            prefix: '10.2.0.0',
            prefixLength: 30,
            nextHop: '10.2.0.5',
          ),
        ],
        ipv6StaticRoutes: [
          StaticRouteConfig(
            prefix: '2001:db8:a::',
            prefixLength: 64,
            nextHop: '2001:db8:b::1',
          ),
        ],
      ),
    ],
  );

  static final all = <BuildRecipe>[
    BuildRecipe(
      id: 'ipv4-static-return',
      title: 'Static IPv4 needs a return route',
      titleAr: 'التوجيه الثابت في IPv4 يحتاج إلى مسار عودة',
      goal:
          'Trace the request from PC1 to PC2 and the reply back. R2 needs a route covering PC1, not just a route to another host in the same LAN.',
      goalAr:
          'تتبّع الطلب من PC1 إلى PC2 ثم الرد. يحتاج R2 إلى مسار يشمل عنوان PC1، لا مساراً إلى جهاز آخر فقط في الشبكة نفسها.',
      commands: const {
        'R1 / R2': ['show ip route static'],
        'PC1': ['ping 192.168.82.10', 'tracert 192.168.82.10'],
      },
      plan: _ipv4Return,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'The modeled ping depends on both routes. The extra /32 for another IP does not fix a missing return route.',
      limitAr:
          'يعتمد اختبار الاتصال في المحاكاة على المسارين. لا يعوّض مسار ‎/32 إلى عنوان آخر غياب مسار العودة.',
    ),
    const BuildRecipe(
      id: 'router-on-a-stick',
      title: 'Route between VLANs on one cable',
      titleAr: 'التوجيه بين شبكات VLAN عبر كابل واحد',
      goal:
          'Use one tagged uplink and two router subinterfaces. Compare this with the two-switch lab, where VLANs stay isolated.',
      goalAr:
          'استخدم وصلة trunk واحدة وواجهتين فرعيتين على الموجّه. قارن ذلك بتمرين المبدّلين، حيث تبقى شبكات VLAN معزولة.',
      commands: {
        'SW1': ['show interfaces trunk'],
        'R1': ['show ip interface brief', 'show running-config'],
        'PC1 / PC2': ['ipconfig /all'],
      },
      plan: _tagged,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'NetBuilder checks the generated tags and gateways, but does not trace a packet back through the same switch. Verify PC1 to PC2 with ping 192.168.20.10 in Packet Tracer.',
      limitAr:
          'يتحقق NetBuilder من وسوم VLAN والبوابات في الإعداد المولّد، لكنه لا يتتبّع الحزمة العائدة عبر المبدّل نفسه. في Packet Tracer نفّذ ping 192.168.20.10 من PC1 لاختبار عبور الحزمة.',
    ),
    const BuildRecipe(
      id: 'dns-http',
      title: 'DNS points to a separate web server',
      titleAr: 'ربط اسم DNS بخادم ويب منفصل',
      goal:
          'PC1 uses DNS1 at 192.168.93.53. Point intranet.example at WEB1 (192.168.93.20). Check the IP path before checking the website name.',
      goalAr:
          'يستخدم PC1 خادم DNS1 على 192.168.93.53. اربط intranet.example بخادم WEB1 على 192.168.93.20. اختبر الوصول إلى عنوان الخادم قبل التحقق من اسم الموقع.',
      commands: {
        'PC1': ['ipconfig /all', 'ping 192.168.93.53', 'ping 192.168.93.20'],
      },
      plan: _webServices,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'NetBuilder verifies the exported DNS record and HTTP setting, not DNS queries or page loads. In a corresponding Packet Tracer lab, check http://intranet.example in the PC browser.',
      limitAr:
          'يتحقق NetBuilder من سجل DNS وإعداد HTTP في خطة التصدير، لا من تنفيذ الاستعلام أو تحميل الصفحة. في مختبر مماثل في Packet Tracer، افحص http://intranet.example في متصفح الجهاز.',
    ),
    const BuildRecipe(
      id: 'dual-stack-static-return',
      title: 'Keep the IPv6 return path working',
      titleAr: 'الحفاظ على مسار العودة في IPv6',
      goal:
          'Route across two links in both address families. The IPv4 and IPv6 return routes are separate; a working IPv4 path cannot repair missing IPv6 routing.',
      goalAr:
          'مرّر الحزم عبر وصلتين بالبروتوكولين. مسارا العودة في IPv4 وIPv6 مستقلان؛ نجاح IPv4 لا يعوّض غياب توجيه IPv6.',
      commands: {
        'R1': [
          'show ip route static',
          'show ipv6 route',
          'ping 10.2.0.6',
          'ping ipv6 2001:db8:b::2',
        ],
        'R3': ['show ipv6 route'],
      },
      plan: _dualReturn,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'IPv6 checks cover explicit next hops and both directions in NetBuilder only. No verified dual-stack .pkt is offered.',
      limitAr:
          'تتحقق المحاكاة من القفزات التالية المحددة والمسار في الاتجاهين داخل NetBuilder فقط. لا يتوفر ملف .pkt ثنائي المكدس تم التحقق منه.',
    ),
  ];
}
