part of 'build_recipe_catalog.dart';

abstract final class _FundamentalBuildRecipes {
  static final _acl = _MoreBuildRecipes._ipv4Return.copyWith(
    projectName: 'recipe-acl-first-match',
    interfaces: const [
      InterfaceConfig(device: 'R2', iface: 'g0/1', aclIn: 'LAB-ICMP'),
    ],
    accessLists: const [
      AccessListConfig(
        device: 'R2',
        name: 'LAB-ICMP',
        extended: true,
        rules: [
          AclRule(
            action: 'deny',
            protocol: 'icmp',
            source: 'host 192.168.81.10',
            destination: 'host 192.168.82.10',
          ),
          AclRule(
            action: 'permit',
            protocol: 'ip',
            source: 'any',
            destination: 'any',
          ),
        ],
      ),
    ],
  );

  static const _triangle = NetworkIntent(
    projectName: 'recipe-stp-redundant-triangle',
    routing: 'none',
    nodes: [
      BuildRecipeCatalog._sw1,
      BuildRecipeCatalog._sw2,
      NetNode(
        name: 'SW3',
        type: 'switch',
        model: '2960-24TT',
        exactModel: true,
      ),
      BuildRecipeCatalog._pc1,
      BuildRecipeCatalog._pc2,
    ],
    links: [
      BuildRecipeCatalog._one,
      BuildRecipeCatalog._two,
      NetLink(a: 'SW1', aIf: 'g0/1', b: 'SW2', bIf: 'g0/1', exactPorts: true),
      NetLink(a: 'SW1', aIf: 'g0/2', b: 'SW3', bIf: 'g0/1', exactPorts: true),
      NetLink(a: 'SW2', aIf: 'g0/2', b: 'SW3', bIf: 'g0/2', exactPorts: true),
    ],
    addressing: [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.99.10/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.99.20/24'),
    ],
  );

  static const _fiber = NetworkIntent(
    projectName: 'recipe-cable-medium',
    routing: 'none',
    nodes: [BuildRecipeCatalog._sw1, BuildRecipeCatalog._pc1],
    links: [BuildRecipeCatalog._one],
    addressing: [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.94.10/24'),
    ],
  );

  static final _serialModule = BuildRecipeCatalog._branches(serial: true)
      .copyWith(
        projectName: 'recipe-serial-module-check',
        routing: 'none',
        routingInstances: const [],
      );

  static final _lpm = _RecoveryBuildRecipes._areas.copyWith(
    projectName: 'recipe-prefix-before-distance',
    routing: 'static',
    routingInstances: const [
      RoutingInstanceConfig(
        device: 'R2',
        staticRoutes: [
          StaticRouteConfig(
            prefix: '0.0.0.0',
            prefixLength: 0,
            nextHop: '10.0.23.2',
            administrativeDistance: 1,
          ),
          StaticRouteConfig(
            prefix: '192.0.2.0',
            prefixLength: 24,
            nextHop: '10.0.12.1',
            administrativeDistance: 20,
          ),
        ],
      ),
    ],
  );

  static final all = <BuildRecipe>[
    BuildRecipe(
      id: 'acl-first-match',
      title: 'First matching ACL rule decides the ping',
      titleAr: 'أول قاعدة ACL مطابقة تحدد نتيجة الاتصال',
      goal:
          'An explicit ICMP deny comes before permit ip any any. The general permit does not override the earlier match.',
      goalAr:
          'تسبق قاعدة منع ICMP قاعدة السماح العامة permit ip any any. لا تلغي قاعدة السماح المطابقة السابقة.',
      commands: const {
        'R2': ['show access-lists', 'show running-config'],
        'PC1': ['ping 192.168.82.10'],
      },
      plan: _acl,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'The model checks this ICMP path and rule order. It is not an enforcement test for arbitrary application traffic.',
      limitAr:
          'يتحقق النموذج من مسار ICMP وترتيب القواعد لهذا المثال، ولا يختبر فرض القواعد على حركة أي تطبيق آخر.',
    ),
    const BuildRecipe(
      id: 'stp-alternate',
      title: 'See why a switch triangle has an alternate link',
      titleAr: 'لماذا توجد وصلة بديلة في مثلث من ثلاثة مبدّلات؟',
      goal:
          'Three switches form a loop. Find the simulated root and the alternate link, while the two PCs still have a forwarding path.',
      goalAr:
          'تشكّل ثلاثة مبدّلات حلقة. حدّد الجذر والوصلة البديلة في المحاكاة، مع بقاء مسار صالح بين الجهازين.',
      commands: {
        'SW1': ['show spanning-tree'],
        'SW2 / SW3': [
          'show spanning-tree',
          'show spanning-tree interface g0/2',
        ],
        'PC1': ['ping 192.168.99.20'],
      },
      plan: _triangle,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'NetBuilder uses a simplified spanning-tree model, not per-VLAN elections, hardware timing or live BPDUs.',
      limitAr:
          'يستخدم NetBuilder نموذج STP مبسّطاً، لا انتخاباً منفصلاً لكل VLAN ولا توقيتاً فعلياً أو رسائل BPDU حقيقية.',
    ),
    BuildRecipe(
      id: 'copper-versus-fiber',
      title: 'Choose a cable that fits the actual ports',
      titleAr: 'اختيار كابل متوافق مع المنافذ الفعلية',
      goal:
          'This 2960-24TT access port and PC port use copper Ethernet. Replacing that cable choice with fiber is a media mismatch even if the IPs look right.',
      goalAr:
          'يستخدم منفذ الوصول في 2960-24TT ومنفذ الجهاز إيثرنت نحاسياً. اختيار الألياف بدلاً منه غير متوافق مع المنفذين حتى لو كانت عناوين IP صحيحة.',
      commands: const {
        'SW1': ['show interfaces status'],
      },
      plan: _fiber,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'This is a hardware catalog check, not an optical link or transceiver test.',
      limitAr:
          'هذا تحقق من كتالوج العتاد، لا اختبار لوصلة ألياف أو لوحدة إرسال واستقبال.',
    ),
    BuildRecipe(
      id: 'serial-module-required',
      title: 'Check that the serial module really supplies the port',
      titleAr: 'التحقق من أن الوحدة توفر المنفذ التسلسلي فعلاً',
      goal:
          'Compare a base 2911 with a 2911 plus HWIC-2T. The router name alone does not guarantee a Serial0/0/0 jack.',
      goalAr:
          'قارن 2911 الأساسي بطراز 2911 المزوّد بوحدة HWIC-2T. اسم الموجّه وحده لا يضمن وجود منفذ Serial0/0/0.',
      commands: const {
        'R1 / R2': ['show ip interface brief'],
      },
      plan: _serialModule,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'The hardware check rejects the requested serial port on the base variant. The prepared plan uses the matching variant; no native module test was run.',
      limitAr:
          'يرفض فحص العتاد المنفذ التسلسلي على الطراز الأساسي. يستخدم المخطط الطراز المزود بالوحدة المناسبة دون اختبارها فعلياً.',
    ),
    BuildRecipe(
      id: 'longest-prefix-default',
      title: 'A longer prefix beats a lower-distance default',
      titleAr: 'البادئة الأطول تتقدّم على المسار الافتراضي الأقل بُعداً',
      goal:
          'On R2, the /24 uses R1 with distance 20; the default uses R3 with distance 1. Select the next hop for 192.0.2.7 and then for 203.0.113.7.',
      goalAr:
          'على R2 تتجه شبكة ‎/24 إلى R1 ببُعد إداري 20، والمسار الافتراضي إلى R3 ببُعد 1. حدّد القفزة التالية للعنوانين 192.0.2.7 و203.0.113.7.',
      commands: const {
        'R2': ['show ip route static'],
      },
      plan: _lpm,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'This checks prefix selection and the directly connected next hop. The example destinations are not hosts that you can ping.',
      limitAr:
          'يتحقق هذا التمرين من اختيار البادئة والقفزة التالية المتصلة مباشرة. العناوين التجريبية ليست أجهزة متاحة لاختبار ping.',
    ),
  ];
}
