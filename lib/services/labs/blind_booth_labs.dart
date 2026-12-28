part of 'graded_lab_catalog.dart';

/// Two independent, synthetic work orders. Neither reveals the failing layer.
/// The four endpoints deliberately share a /24: a forbidden local ping cannot
/// fail just because it needs a router. The rooms must be separated at layer 2.
FieldLabScenario _blindBooth({required bool retake}) {
  final id = retake ? 'riverside' : 'hilltop';
  final a = retake ? 'HALL' : 'NORTH';
  final b = retake ? 'KIOSK' : 'SOUTH';
  final base = retake ? '198.51.100' : '192.0.2';
  final team = retake ? 63 : 34;
  final guest = retake ? 86 : 52;
  final trunk = retake ? 23 : 24;
  final tp = retake ? 4 : 1;
  final gp = retake ? 2 : 3;
  final room = retake ? 'Riverside' : 'Hilltop';
  final roomAr = retake ? 'ضفة النهر' : 'التلة';
  final hosts = [
    (name: 'DESK-A', sw: a, port: tp, vlan: team, octet: 12),
    (name: 'DESK-B', sw: b, port: tp, vlan: team, octet: 25),
    (name: 'PASS-A', sw: a, port: gp, vlan: guest, octet: 51),
    (name: 'PASS-B', sw: b, port: gp, vlan: guest, octet: 64),
  ];
  final topology = NetworkIntent(
    projectName: 'booth-$id',
    routing: 'none',
    vlans: [team, guest],
    nodes: [
      for (final sw in [a, b])
        NetNode(name: sw, type: 'switch', model: '2960-24TT'),
      for (final h in hosts) NetNode(name: h.name, type: 'pc'),
    ],
    links: [
      NetLink(a: a, aIf: 'f0/$trunk', b: b, bIf: 'f0/$trunk', exactPorts: true),
      for (final h in hosts)
        NetLink(
          a: h.sw,
          aIf: 'f0/${h.port}',
          b: h.name,
          bIf: 'f0',
          exactPorts: true,
        ),
    ],
    addressing: [
      for (final h in hosts)
        InterfaceAddr(node: h.name, iface: 'f0', ipCidr: '$base.${h.octet}/24'),
    ],
  );
  String port(int number, int vlan) =>
      'interface FastEthernet0/$number\n switchport mode access\n switchport access vlan $vlan\n no shutdown\n exit';
  String config(String sw) =>
      'hostname $sw\n!\nvlan $team\n name DESK\n exit\nvlan $guest\n name ADMISSION\n exit\n!\n'
      '${port(tp, team)}\n!\n${port(gp, guest)}\n!\ninterface FastEthernet0/$trunk\n switchport mode trunk\n switchport trunk allowed vlan $team,$guest\n no shutdown\n exit\nend';
  final lab = GradedLab(
    id: 'labs-blind-booth-$id',
    title: 'Blind incident: $room check-in',
    titleAr: 'بلاغ تشخيص دون تلميحات: استقبال $roomAr',
    level: 'Advanced',
    levelAr: 'متقدم',
    estimate: '15–25 min',
    summary:
        'Two ticket booths no longer meet the event’s access policy. You get the service ticket and saved network, not a list of broken commands.',
    summaryAr:
        'لم تعد محطتا التسجيل تحققان سياسة الاتصال. تحصل على بلاغ الخدمة والشبكة المحفوظة من دون قائمة بالأعطال.',
    briefEn:
        'At $room, registration staff use DESK-A and DESK-B; admission scanners are represented by PASS-A and PASS-B. '
        'The two desks must communicate with each other, as must the two scanners. No desk may communicate with a scanner. '
        'The site register reserves VLAN $team for registration and VLAN $guest for admission. All four addresses intentionally share $base.0/24 on separate broadcast domains. '
        'Do not add a router or change addresses, names or cabling. Find what is wrong, save a repaired copy, then submit it.',
    briefAr:
        'يستخدم موظفو التسجيل في موقع $roomAr الجهازين DESK-A وDESK-B، وتمثل PASS-A وPASS-B جهازي فحص التذاكر. '
        'يجب أن يتصل جهازا التسجيل ببعضهما وأن يتصل جهازا الفحص ببعضهما، من دون اتصال بين المجموعتين. '
        'يخصص سجل الموقع VLAN $team للتسجيل وVLAN $guest للفحص. تشترك العناوين الأربعة عمداً في $base.0/24 ضمن نطاقات بث منفصلة. '
        'لا تضف موجّهاً ولا تغيّر العناوين أو الأسماء أو الكابلات. شخّص الخلل واحفظ نسخة مصححة ثم سلّمها.',
    outcomesEn: const [
      'Restore both permitted pairs, not just one.',
      'Keep registration and admission isolated while retaining the installed cabling.',
    ],
    outcomesAr: const [
      'أَعِد الاتصال للمجموعتين، لا لمجموعة واحدة فقط.',
      'حافظ على العزل بين التسجيل والفحص وعلى الكابلات المركبة.',
    ],
    flexibleEn: const [
      'Use any diagnostic approach. No points are given for command history or object positions.',
    ],
    flexibleAr: const [
      'استخدم طريقة التشخيص التي تفضلها. لا تُحتسب الأوامر التي كتبتها أو أماكن الرموز على الرسم.',
    ],
    notGradedEn: const [
      'The score checks saved configuration, not observed traffic. In a local simulator, separately try both permitted pairs and a desk-to-scanner ping.',
    ],
    notGradedAr: const [
      'تقيّم النقاط الإعدادات المحفوظة ولا تثبت مرور حزم فعلية. في محاكٍ محلي اختبر كل زوج مسموح ثم حاول الاتصال بين جهاز تسجيل وجهاز فحص.',
    ],
    rubricVersion: 1,
    objectives: [
      LabObjective(
        id: 'path',
        points: 20,
        type: LabRequirementType.trunkCarries,
        params: {
          'vlans': [team, guest],
          'fixedCables': [
            for (final l in topology.links) [l.a, l.aIf, l.b, l.bIf],
          ],
        },
        title: 'Intended path through the installed network',
        titleAr: 'المسار المطلوب عبر الشبكة المركبة',
        expected:
            'Both assigned networks cross the original inter-booth link; all four endpoints retain their original cables.',
        expectedAr:
            'تمرّ الشبكتان المعينتان عبر وصلة المحطتين الأصلية وتبقى كابلات الأجهزة الأربعة في منافذها.',
        lookHere:
            'Trace the actual cables before interpreting interface configuration.',
        lookHereAr: 'تتبّع الكابلات المركبة قبل تفسير إعدادات المنافذ.',
      ),
      for (final h in hosts)
        LabObjective(
          id: 'seat-${h.name}',
          points: 10,
          type: LabRequirementType.savedCommands,
          params: {
            'device': h.sw,
            'interface': 'FastEthernet0/${h.port}',
            'enabledAccessVlan': h.vlan,
            'commands': [
              'switchport mode access',
              'switchport access vlan ${h.vlan}',
            ],
          },
          title: 'Service membership: ${h.name}',
          titleAr: 'عضوية الخدمة: ${h.name}',
          expected: '${h.name} stays with its assigned group.',
          expectedAr: 'يبقى ${h.name} ضمن مجموعته المحددة.',
          lookHere:
              'Match the cable to the switch port, then inspect its saved service membership.',
          lookHereAr: 'طابق الكبل بمنفذ المبدل وافحص انتماءه المحفوظ.',
        ),
      for (final h in hosts)
        LabObjective(
          id: 'address-${h.name}',
          points: 5,
          type: LabRequirementType.interfaceAddress,
          params: {
            'node': h.name,
            'iface': 'f0',
            'address': '$base.${h.octet}/24',
          },
          title: 'Keep the assigned address: ${h.name}',
          titleAr: 'الاحتفاظ بالعنوان المعين: ${h.name}',
          expected: 'The assigned interface address and prefix are unchanged.',
          expectedAr: 'عنوان المنفذ والبادئة لم يتغيرا.',
          lookHere: 'Read the address from the saved interface.',
          lookHereAr: 'اقرأ عنوان المنفذ المحفوظ.',
        ),
      for (final v in [team, guest])
        LabObjective(
          id: 'domain-$v',
          points: 10,
          type: LabRequirementType.vlanDefined,
          params: {'vlan': v, 'minimum': 2},
          title: 'Both booths retain service $v',
          titleAr: 'الخدمة $v باقية في المحطتين',
          expected: 'Both switches define VLAN $v.',
          expectedAr: 'يُعرّف المبدلان VLAN $v.',
          lookHere: 'Distinguish definition from a port referencing an ID.',
          lookHereAr:
              'ميّز بين تعريف الشبكة وبين الإشارة إلى رقمها على المنفذ.',
        ),
    ],
  );
  return FieldLabScenario(
    lab: lab,
    topology: topology,
    correctedConfigs: {a: config(a), b: config(b)},
    expectedStarterFailures: retake
        ? {'seat-DESK-A', 'seat-PASS-B'}
        : {'path', 'seat-PASS-B'},
    faultyDevice: retake ? a : b,
    faultyLine: retake
        ? port(tp, team)
        : 'switchport trunk allowed vlan $team,$guest',
    replacement: retake
        ? port(tp, guest)
        : 'switchport trunk allowed vlan $team',
    additionalFaults: [
      (device: b, line: port(gp, guest), replacement: port(gp, team)),
    ],
  );
}
