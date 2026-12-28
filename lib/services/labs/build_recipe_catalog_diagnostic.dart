part of 'build_recipe_catalog.dart';

abstract final class _DiagnosticBuildRecipes {
  static const _access = NetworkIntent(
    projectName: 'recipe-access-port-recovery',
    routing: 'none',
    nodes: [
      BuildRecipeCatalog._sw1,
      BuildRecipeCatalog._pc1,
      BuildRecipeCatalog._pc2,
    ],
    links: [
      BuildRecipeCatalog._one,
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC2', bIf: 'f0', exactPorts: true),
    ],
    addressing: [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.94.10/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.94.20/24'),
    ],
  );

  static final _allowed = BuildRecipeCatalog._trunk.copyWith(
    projectName: 'recipe-trunk-allowed-intersection',
    interfaces: [
      for (final port in BuildRecipeCatalog._trunk.interfaces)
        if (port.device == 'SW2' && port.mode == 'trunk')
          port.copyWith(trunkAllowedVlans: [10])
        else
          port,
    ],
  );

  static final _native = BuildRecipeCatalog._trunk.copyWith(
    projectName: 'recipe-native-vlan-mismatch',
    vlans: [10, 20, 99, 100],
    interfaces: [
      for (final port in BuildRecipeCatalog._trunk.interfaces)
        if (port.mode == 'trunk')
          port.copyWith(nativeVlan: port.device == 'SW1' ? 99 : 100)
        else
          port,
    ],
  );

  static final _passive = _RecoveryBuildRecipes._areas.copyWith(
    projectName: 'recipe-ospf-passive-transit',
    routingInstances: [
      for (final process in _RecoveryBuildRecipes._areas.routingInstances)
        if (process.device == 'R2')
          process.copyWith(ospfPassive: {'g0/1': true})
        else
          process,
    ],
  );

  static const _overlap = NetworkIntent(
    projectName: 'recipe-routed-overlap',
    routing: 'none',
    nodes: [
      BuildRecipeCatalog._r1,
      BuildRecipeCatalog._sw1,
      BuildRecipeCatalog._sw2,
      BuildRecipeCatalog._pc1,
      BuildRecipeCatalog._pc2,
    ],
    links: [
      BuildRecipeCatalog._left,
      BuildRecipeCatalog._one,
      BuildRecipeCatalog._two,
      NetLink(a: 'R1', aIf: 'g0/1', b: 'SW2', bIf: 'f0/24', exactPorts: true),
    ],
    addressing: [
      InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.98.1/25'),
      InterfaceAddr(node: 'R1', iface: 'g0/1', ipCidr: '192.168.98.129/25'),
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.98.10/25'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.98.150/25'),
    ],
  );

  static final all = <BuildRecipe>[
    const BuildRecipe(
      id: 'switch-port-recovery',
      title: 'Find an administratively down access port',
      titleAr: 'تشخيص منفذ وصول معطّل إدارياً',
      goal:
          'Both hosts share a subnet. Shut down SW1 F0/2, not F0/1. The cable remains drawn, but PC2 stops responding. Restore the same port.',
      goalAr:
          'الجهازان ضمن الشبكة الفرعية نفسها. عطّل منفذ SW1 F0/2، لا F0/1. يبقى الكابل مرسوماً لكن PC2 يتوقف عن الرد. أعد تشغيل المنفذ نفسه.',
      commands: {
        'PC1': ['ping 192.168.94.20'],
        'SW1': [
          'configure terminal',
          'interface f0/2',
          'shutdown',
          'end',
          'show interfaces status',
        ],
      },
      plan: _access,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'Use no shutdown under the same interface to restore it. This checks admin state, not a physical cable.',
      limitAr:
          'استخدم no shutdown ضمن الواجهة نفسها لإعادتها إلى العمل. يتحقق التمرين من الحالة الإدارية، لا من كابل فعلي.',
    ),
    BuildRecipe(
      id: 'trunk-allow-intersection',
      title: 'One trunk allowed list blocks only one VLAN',
      titleAr: 'قائمة السماح على وصلة trunk تحجب شبكة VLAN واحدة',
      goal:
          'SW1 allows VLANs 10 and 20, but SW2 allows only 10. PC1 can reach PC2; PC3 cannot reach PC4. Compare both trunk ends.',
      goalAr:
          'يسمح SW1 بشبكتي VLAN 10 و20، لكن SW2 يسمح بالرقم 10 فقط. يستطيع PC1 الوصول إلى PC2 ولا يستطيع PC3 الوصول إلى PC4. قارن طرفي الوصلة.',
      commands: const {
        'SW1 / SW2': ['show interfaces trunk'],
        'PC1': ['ping 192.168.10.12'],
        'PC3': ['ping 192.168.20.12'],
        'SW2': [
          'configure terminal',
          'interface g0/1',
          'switchport trunk allowed vlan 10,20',
          'end',
        ],
      },
      plan: _allowed,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'The existing physical link is healthy; restoring VLAN 20 on just the restrictive end restores the modeled path.',
      limitAr:
          'الوصلة الفيزيائية موجودة في النموذج؛ إعادة السماح للرقم 20 على الطرف المقيّد وحده تعيد مسار الاتصال المحاكى.',
    ),
    BuildRecipe(
      id: 'native-vlan-note',
      title: 'Native VLAN mismatch versus a blocked trunk',
      titleAr: 'تمييز اختلاف VLAN الأصلية عن انسداد الوصلة',
      goal:
          'SW1 uses native VLAN 99 and SW2 uses 100. Compare the two configurations; traffic tagged as VLAN 10 can still reach the peer.',
      goalAr:
          'الرقم الأصلي في SW1 هو 99 وفي SW2 هو 100. قارن الإعدادين؛ يمكن لحزم VLAN 10 الموسومة الاستمرار في الوصول إلى النظير.',
      commands: const {
        'SW1 / SW2': ['show interfaces trunk'],
        'PC1': ['ping 192.168.10.12'],
        'SW2': [
          'configure terminal',
          'interface g0/1',
          'switchport trunk native vlan 99',
          'end',
        ],
      },
      plan: _native,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'NetBuilder reports the mismatch without blocking the tagged VLAN 10 path. It does not emulate every untagged frame.',
      limitAr:
          'يبلغ NetBuilder عن الاختلاف دون حجب مسار VLAN 10 الموسوم، ولا يحاكي كل حزمة غير موسومة.',
    ),
    BuildRecipe(
      id: 'ospf-passive-recovery',
      title: 'Restore OSPF on a passive transit port',
      titleAr: 'إعادة تجاور OSPF على منفذ عبور صامت',
      goal:
          'The R2–R3 cable and area are both correct, but G0/1 on R2 is passive. Restore only that interface’s neighbor traffic.',
      goalAr:
          'وصلة R2–R3 والمنطقة صحيحتان، لكن G0/1 على R2 صامت. استعد رسائل التجاور على هذه الواجهة فقط.',
      commands: const {
        'R2': [
          'show ip ospf neighbor',
          'configure terminal',
          'router ospf 1',
          'no passive-interface g0/1',
          'end',
          'show ip ospf neighbor',
        ],
      },
      plan: _passive,
      fileSupport: RecipeFileSupport.simulatorOnly,
      limit:
          'The simulator removes and restores the affected adjacency without changing the area or cable.',
      limitAr:
          'تختفي علاقة التجاور المتأثرة وتعود في المحاكاة دون تغيير المنطقة أو الكابل.',
    ),
    const BuildRecipe(
      id: 'overlapping-routed-masks',
      title: 'Catch overlapping masks on routed ports',
      titleAr: 'اكتشاف تداخل أقنعة الشبكات على منافذ التوجيه',
      goal:
          'R1 uses two adjacent /25 networks. Changing G0/0 to /24 would overlap G0/1 even though the two router IP addresses are different.',
      goalAr:
          'يستخدم R1 شبكتين متجاورتين بقناع ‎/25. تغيير قناع G0/0 إلى ‎/24 يجعله يتداخل مع G0/1 رغم اختلاف عنواني الموجّه.',
      commands: {
        'R1': ['show ip interface brief', 'show running-config'],
      },
      plan: _overlap,
      fileSupport: RecipeFileSupport.designOnly,
      limit:
          'The plan checker detects the overlapping subnet ranges. The prepared plan keeps both /25s so their host addresses do not overlap.',
      limitAr:
          'تكتشف أداة فحص التصميم تداخل نطاقات الشبكات الفرعية. يحتفظ المخطط الجاهز بشبكتين ‎/25 لتجنّب تداخل عناوين الأجهزة.',
    ),
  ];
}
