part of 'build_recipe_catalog.dart';

abstract final class _BoundaryBuildRecipes {
  static const _pc1 = BuildRecipeCatalog._pc1;
  static const _pc2 = BuildRecipeCatalog._pc2;
  static const _pc3 = BuildRecipeCatalog._pc3;
  static const _pc4 = BuildRecipeCatalog._pc4;
  static const _sw1 = BuildRecipeCatalog._sw1;
  static const _r3 = _MoreBuildRecipes._r3;

  static const _competingDhcp = NetworkIntent(
    projectName: 'recipe-competing-dhcp',
    routing: 'none',
    nodes: [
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
        name: 'DHCP-A',
        type: 'server',
        model: 'Server-PT',
        exactModel: true,
        services: ['dhcp'],
        serviceRules: {
          'dhcp': {
            'pools': [
              {
                'poolName': 'A',
                'startIp': '192.168.95.50',
                'mask': '255.255.255.0',
                'maxUsers': 8,
              },
            ],
          },
        },
      ),
      NetNode(
        name: 'DHCP-B',
        type: 'server',
        model: 'Server-PT',
        exactModel: true,
        services: ['dhcp'],
        serviceRules: {
          'dhcp': {
            'pools': [
              {
                'poolName': 'B',
                'startIp': '192.168.95.60',
                'mask': '255.255.255.0',
                'maxUsers': 8,
              },
            ],
          },
        },
      ),
    ],
    links: [
      BuildRecipeCatalog._one,
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'DHCP-A', bIf: 'f0', exactPorts: true),
      NetLink(a: 'SW1', aIf: 'f0/3', b: 'DHCP-B', bIf: 'f0', exactPorts: true),
    ],
    addressing: [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.95.50/24'),
      InterfaceAddr(node: 'DHCP-A', iface: 'f0', ipCidr: '192.168.95.2/24'),
      InterfaceAddr(node: 'DHCP-B', iface: 'f0', ipCidr: '192.168.95.3/24'),
    ],
  );

  static final _badHop = _RecoveryBuildRecipes._areas.copyWith(
    projectName: 'recipe-unreachable-next-hop',
    routing: 'static',
    routingInstances: const [
      RoutingInstanceConfig(
        device: 'R2',
        staticRoutes: [
          StaticRouteConfig(
            prefix: '198.51.100.0',
            prefixLength: 24,
            nextHop: '10.1.99.1',
          ),
        ],
      ),
    ],
  );

  static final _gateway = _DiagnosticBuildRecipes._overlap.copyWith(
    projectName: 'recipe-missing-gateway',
    nodes: [..._DiagnosticBuildRecipes._overlap.nodes, _pc3],
    links: [
      ..._DiagnosticBuildRecipes._overlap.links,
      const NetLink(
        a: 'SW1',
        aIf: 'f0/2',
        b: 'PC3',
        bIf: 'f0',
        exactPorts: true,
      ),
    ],
    addressing: [
      for (final addr in _DiagnosticBuildRecipes._overlap.addressing)
        if (addr.node == 'R1' && addr.iface == 'g0/0')
          const InterfaceAddr(
            node: 'R1',
            iface: 'g0/0',
            ipCidr: '192.168.199.1/25',
          )
        else
          addr,
      const InterfaceAddr(node: 'PC3', iface: 'f0', ipCidr: '192.168.98.20/25'),
    ],
  );

  static const _ports = NetworkIntent(
    projectName: 'recipe-physical-port-occupancy',
    routing: 'none',
    nodes: [_sw1, _pc1, _pc2, _pc3],
    links: [
      BuildRecipeCatalog._one,
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC2', bIf: 'f0', exactPorts: true),
      NetLink(a: 'SW1', aIf: 'f0/3', b: 'PC3', bIf: 'f0', exactPorts: true),
    ],
    addressing: [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.96.10/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.96.20/24'),
      InterfaceAddr(node: 'PC3', iface: 'f0', ipCidr: '192.168.96.30/24'),
    ],
  );

  static final _virtualGateway = _MoreBuildRecipes._ipv4Return.copyWith(
    projectName: 'recipe-hsrp-virtual-address',
    nodes: [..._MoreBuildRecipes._ipv4Return.nodes, _r3],
    links: [
      ..._MoreBuildRecipes._ipv4Return.links,
      const NetLink(
        a: 'R3',
        aIf: 'g0/0',
        b: 'SW1',
        bIf: 'f0/23',
        exactPorts: true,
      ),
    ],
    addressing: [
      for (final addr in _MoreBuildRecipes._ipv4Return.addressing)
        if (addr.node == 'R1' && addr.iface == 'g0/0')
          const InterfaceAddr(
            node: 'R1',
            iface: 'g0/0',
            ipCidr: '192.168.81.2/24',
          )
        else
          addr,
      const InterfaceAddr(node: 'R3', iface: 'g0/0', ipCidr: '192.168.81.3/24'),
    ],
    interfaces: const [
      InterfaceConfig(
        device: 'R1',
        iface: 'g0/0',
        standbyGroup: 10,
        standbyVirtualIp: '192.168.81.1',
        standbyPriority: 110,
      ),
      InterfaceConfig(
        device: 'R3',
        iface: 'g0/0',
        standbyGroup: 10,
        standbyVirtualIp: '192.168.81.1',
        standbyPriority: 100,
      ),
    ],
  );

  static final _mac = _ports.copyWith(
    projectName: 'recipe-mac-vlan-lookup',
    nodes: [_sw1, _pc1, _pc2, _pc3, _pc4],
    links: [
      ..._ports.links,
      const NetLink(
        a: 'SW1',
        aIf: 'f0/4',
        b: 'PC4',
        bIf: 'f0',
        exactPorts: true,
      ),
    ],
    vlans: [10, 20],
    interfaces: const [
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
      InterfaceConfig(
        device: 'SW1',
        iface: 'f0/3',
        mode: 'access',
        accessVlan: 10,
      ),
      InterfaceConfig(
        device: 'SW1',
        iface: 'f0/4',
        mode: 'access',
        accessVlan: 20,
      ),
    ],
    addressing: const [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.10.11/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.20.11/24'),
      InterfaceAddr(node: 'PC3', iface: 'f0', ipCidr: '192.168.10.12/24'),
      InterfaceAddr(node: 'PC4', iface: 'f0', ipCidr: '192.168.20.12/24'),
    ],
  );

  static const _boot = NetworkIntent(
    projectName: 'recipe-startup-config',
    routing: 'none',
    nodes: [_sw1, _pc1],
    links: [BuildRecipeCatalog._one],
    vlans: [99],
    interfaces: [
      InterfaceConfig(
        device: 'SW1',
        iface: 'f0/1',
        mode: 'access',
        accessVlan: 99,
      ),
    ],
    addressing: [
      InterfaceAddr(node: 'SW1', iface: 'vlan99', ipCidr: '192.168.100.1/24'),
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.100.3/24'),
    ],
  );

  static final all = <BuildRecipe>[
    const BuildRecipe(
      id: 'dhcp-competing-scopes',
      title: 'Two DHCP servers answer for the same LAN',
      titleAr: 'خادما DHCP يقدّمان عناوين للشبكة نفسها',
      goal:
          'The two pools use different address ranges but both match this LAN. NetBuilder refuses to choose a server for the client.',
      goalAr:
          'تستخدم المجموعتان نطاقين مختلفين لكنهما تطابقان الشبكة نفسها. لا يختار NetBuilder خادماً للعميل عند التعارض.',
      commands: {
        'PC1': ['ipconfig /renew', 'ipconfig /all'],
      },
      plan: _competingDhcp,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'This is a simulator safety check. Real DHCP clients may accept the first valid offer; no packet race is modeled.',
      limitAr:
          'هذا تحقق وقائي في المحاكاة. قد يقبل عميل DHCP فعلي أول عرض صالح؛ لا يحاكي التمرين سباق العروض.',
    ),
    BuildRecipe(
      id: 'invalid-static-next-hop',
      title: 'Configured is not installed: an unreachable next hop',
      titleAr: 'مسار مضبوط لكنه غير مثبت بسبب قفزة غير قابلة للوصول',
      goal:
          'R2 has a static route to 198.51.100.0/24 via 10.1.99.1, an address outside its connected links. Compare running config with its route table.',
      goalAr:
          'لدى R2 مسار ثابت إلى ‎198.51.100.0/24 عبر 10.1.99.1، وهو خارج الوصلات المتصلة به. قارن الإعداد الجاري بجدول المسارات.',
      commands: const {
        'R2': ['show running-config', 'show ip route static'],
      },
      plan: _badHop,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'The simulated route requires a directly connected next hop; this does not model every IOS recursive route.',
      limitAr:
          'يتطلب المسار المحاكى قفزة تالية متصلة مباشرة. لا يشمل النموذج كل حالات التوجيه التكراري في IOS.',
    ),
    BuildRecipe(
      id: 'gateway-versus-same-lan',
      title: 'A local ping works even with no usable gateway',
      titleAr: 'ينجح الاتصال المحلي دون بوابة صالحة',
      goal:
          'PC1 can reach PC3 on its LAN. PC2 is remote, but the R1 address on the local cable is outside PC1’s subnet.',
      goalAr:
          'يصل PC1 إلى PC3 في الشبكة المحلية نفسها. أما PC2 فبعيد وعنوان R1 على الكابل المحلي يقع خارج شبكة PC1 الفرعية.',
      commands: const {
        'PC1': ['ipconfig /all', 'ping 192.168.98.20', 'ping 192.168.98.150'],
      },
      plan: _gateway,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'The plan distinguishes the missing usable gateway from a failed local switch link. It does not send real traffic.',
      limitAr:
          'يميّز المخطط بين غياب بوابة قابلة للاستخدام وتعطّل وصلة محلية. لا تُرسل أي حزم فعلية.',
    ),
    const BuildRecipe(
      id: 'port-occupancy',
      title: 'Count switch ports, not drawn endpoints',
      titleAr: 'عدّ منافذ المبدّل، لا أطراف الوصلات المرسومة',
      goal:
          'Three PCs need three physical access ports. Reassigning the third cable to SW1 F0/2 would reuse a port that already connects PC2.',
      goalAr:
          'تحتاج ثلاثة أجهزة إلى ثلاثة منافذ وصول فعلية. إعادة تعيين الكابل الثالث إلى SW1 F0/2 ستستخدم منفذاً متصلاً بالفعل بجهاز PC2.',
      commands: {
        'SW1': ['show interfaces status'],
      },
      plan: _ports,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'The exact-port catalog rejects duplicate endpoints. The prepared design uses three distinct ports.',
      limitAr:
          'يرفض كتالوج المنافذ تكرار منفذ الوصلة نفسه. يستخدم المخطط الجاهز ثلاثة منافذ مختلفة.',
    ),
    BuildRecipe(
      id: 'hsrp-address-vs-physical',
      title: 'Distinguish an HSRP virtual IP from real port IPs',
      titleAr: 'التمييز بين عنوان HSRP الافتراضي وعناوين المنافذ',
      goal:
          'R1 owns .2 and R3 owns .3; both list .1 for group 10. Locate the shared gateway in the modeled path without assuming an active router.',
      goalAr:
          'يحمل R1 العنوان ‎.2 ويحمل R3 العنوان ‎.3؛ ويستخدمان ‎.1 عنواناً مشتركاً للمجموعة 10. حدّد البوابة الافتراضية دون افتراض أيهما نشط.',
      commands: const {
        'R1 / R3': ['show standby', 'show ip interface brief'],
      },
      plan: _virtualGateway,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'Checks the saved virtual gateway and the configured priorities only. R3 is not a verified backup path and HSRP election/failover is not modeled here.',
      limitAr:
          'يتحقق من عنوان البوابة الافتراضية والأولويات المضبوطة فقط. لم يُتحقق من أن R3 مسار احتياطي، ولا يحاكي التمرين انتخاب HSRP أو التحويل.',
    ),
    BuildRecipe(
      id: 'mac-vlan-scope',
      title: 'Read only one VLAN’s MAC table rows',
      titleAr: 'عرض صفوف جدول MAC لشبكة VLAN واحدة',
      goal:
          'Use the VLAN 20 filter to separate ports F0/2 and F0/4 from the VLAN 10 endpoints.',
      goalAr: 'استخدم مرشح VLAN 20 لعزل المنفذين F0/2 وF0/4 عن منافذ VLAN 10.',
      commands: const {
        'SW1': ['show mac address-table', 'show mac address-table vlan 20'],
      },
      plan: _mac,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'Rows are derived from connected endpoints, not from live frame learning or real NIC MAC addresses.',
      limitAr:
          'تُشتق الصفوف من الأجهزة المتصلة في المخطط، لا من تعلّم عناوين الحزم الفعلية أو بطاقات الشبكة الحقيقية.',
    ),
    const BuildRecipe(
      id: 'startup-restore',
      title: 'Learn what survives a simulated reload',
      titleAr: 'ما الإعدادات التي تبقى بعد إعادة التشغيل المحاكية؟',
      goal:
          'Save a hostname, change it again without saving, then reload this simulated switch. Compare the restored hostname with the unsaved edit.',
      goalAr:
          'احفظ اسم الجهاز ثم غيّره مرة أخرى دون حفظ. أعد تشغيل المبدّل في المحاكاة وقارن الاسم المستعاد بالتعديل غير المحفوظ.',
      commands: {
        'SW1': [
          'configure terminal',
          'hostname LAB-SAVED',
          'end',
          'copy running-config startup-config',
          'configure terminal',
          'hostname LAB-TEMP',
          'end',
          'reload',
          'enable',
          'show running-config',
        ],
      },
      plan: _boot,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'Reload affects only this simulated device session. It does not restart hardware or write a Packet Tracer file.',
      limitAr:
          'تؤثر إعادة التشغيل في جلسة الجهاز المحاكى هذه فقط، ولا تعيد تشغيل عتاد أو تكتب ملف Packet Tracer.',
    ),
  ];
}
