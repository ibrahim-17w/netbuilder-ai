import '../../models/network_intent.dart';
import 'lab_grading.dart';

part 'field_labs.dart';
part 'field_recovery_lab.dart';
part 'blind_booth_labs.dart';

/// A graded assignment: a brief, a starter file where one is supplied, and a
/// deterministic rubric.
///
/// Device names, port numbers and models are deliberately absent from every
/// requirement. The brief says which outcomes are fixed and which parts are
/// the learner's choice, and the grader reads effective configuration rather
/// than a memorised answer.
class GradedLab {
  final String id;
  final String title;
  final String titleAr;
  final String level;
  final String levelAr;
  final String estimate;
  final String summary;
  final String summaryAr;
  final String briefEn;
  final String briefAr;
  final List<String> outcomesEn;
  final List<String> outcomesAr;
  final List<String> flexibleEn;
  final List<String> flexibleAr;
  final List<String> notGradedEn;
  final List<String> notGradedAr;

  /// Local, author-entered teaching prompts. Never passed to the grader.
  final List<String> practiceCheckpoints;
  final List<LabObjective> objectives;
  final int rubricVersion;

  /// Bundled starter, e.g. `assets/labs/starter-trunk-repair.pkt`.
  final String? starterAsset;
  final String? starterName;
  final String examTopics;

  /// True for a learner/instructor-authored rubric. Custom labs are stored
  /// locally by [id] and never share a rubric with the catalog.
  final bool custom;

  const GradedLab({
    required this.id,
    required this.title,
    required this.titleAr,
    required this.level,
    required this.levelAr,
    required this.estimate,
    required this.summary,
    required this.summaryAr,
    required this.briefEn,
    required this.briefAr,
    required this.outcomesEn,
    required this.outcomesAr,
    required this.flexibleEn,
    required this.flexibleAr,
    required this.objectives,
    required this.rubricVersion,
    this.starterAsset,
    this.starterName,
    this.examTopics = '',
    this.notGradedEn = const [],
    this.notGradedAr = const [],
    this.custom = false,
    this.practiceCheckpoints = const [],
  });

  int get points => objectives.fold(0, (sum, row) => sum + row.points);

  bool get isBlindIncident => id.startsWith('labs-blind-booth-');

  bool get hasStarter => starterAsset != null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'titleAr': titleAr,
    'level': level,
    'levelAr': levelAr,
    'estimate': estimate,
    'summary': summary,
    'summaryAr': summaryAr,
    'briefEn': briefEn,
    'briefAr': briefAr,
    'outcomesEn': outcomesEn,
    'outcomesAr': outcomesAr,
    'flexibleEn': flexibleEn,
    'flexibleAr': flexibleAr,
    'notGradedEn': notGradedEn,
    'notGradedAr': notGradedAr,
    'objectives': [for (final objective in objectives) objective.toJson()],
    'rubricVersion': rubricVersion,
    'starterAsset': starterAsset,
    'starterName': starterName,
    'examTopics': examTopics,
    'custom': custom,
    if (custom && practiceCheckpoints.isNotEmpty)
      'practiceCheckpoints': practiceCheckpoints,
  };

  factory GradedLab.fromJson(Map<String, dynamic> json) => GradedLab(
    id: '${json['id'] ?? ''}',
    title: '${json['title'] ?? ''}',
    titleAr: '${json['titleAr'] ?? ''}',
    level: '${json['level'] ?? ''}',
    levelAr: '${json['levelAr'] ?? ''}',
    estimate: '${json['estimate'] ?? ''}',
    summary: '${json['summary'] ?? ''}',
    summaryAr: '${json['summaryAr'] ?? ''}',
    briefEn: '${json['briefEn'] ?? ''}',
    briefAr: '${json['briefAr'] ?? ''}',
    outcomesEn: _strings(json['outcomesEn']),
    outcomesAr: _strings(json['outcomesAr']),
    flexibleEn: _strings(json['flexibleEn']),
    flexibleAr: _strings(json['flexibleAr']),
    notGradedEn: _strings(json['notGradedEn']),
    notGradedAr: _strings(json['notGradedAr']),
    objectives: [
      for (final row in (json['objectives'] as List? ?? const <dynamic>[]))
        if (row is Map) LabObjective.fromJson(Map<String, dynamic>.from(row)),
    ],
    rubricVersion: (json['rubricVersion'] as num?)?.toInt() ?? 1,
    starterAsset: json['starterAsset'] == null
        ? null
        : '${json['starterAsset']}',
    starterName: json['starterName'] == null ? null : '${json['starterName']}',
    examTopics: '${json['examTopics'] ?? ''}',
    custom: json['custom'] == true,
    practiceCheckpoints: json['custom'] == true
        ? validatedPracticeCheckpoints(json['practiceCheckpoints']) ?? const []
        : const [],
  );

  static const int maxPracticeCheckpoints = 8;
  static const int maxPracticeCheckpointLength = 160;

  /// Null means reject the complete invalid list rather than quietly dropping
  /// an author's teaching prompt. Missing legacy values are an empty list.
  static List<String>? validatedPracticeCheckpoints(Object? input) {
    if (input == null) return const [];
    if (input is! List || input.length > maxPracticeCheckpoints) return null;
    final rows = <String>[];
    for (final value in input) {
      if (value is! String ||
          value.length > maxPracticeCheckpointLength ||
          value.contains('\n') ||
          value.contains('\r')) {
        return null;
      }
      final row = value.trim();
      if (row.isNotEmpty) rows.add(row);
    }
    return List<String>.unmodifiable(rows);
  }

  static List<String> _strings(Object? value) => [
    if (value is List)
      for (final entry in value)
        if ('$entry'.trim().isNotEmpty) '$entry',
  ];
}

enum LabMode { practice, exam }

extension LabModeLabel on LabMode {
  String label({bool arabic = false}) => switch (this) {
    LabMode.practice => arabic ? 'دراسة' : 'Study',
    LabMode.exam => arabic ? 'اختبار' : 'Exam',
  };
}

/// The original graded assignments. Boson is a product reference only: every
/// brief, rubric, starter and explanation here is written for NetBuilder.
class GradedLabCatalog {
  const GradedLabCatalog._();

  /// Match an English or Arabic copy of the official build brief, optionally
  /// with the title and outcomes. Edited requirements go through the planner.
  static ({NetworkIntent plan, bool arabic})? readCampusBuildBrief(
    String text,
  ) {
    String normalize(String value) => value
        .toLowerCase()
        .replaceAll('file, an submit', 'file, and submit')
        .replaceAll(RegExp(r'^[ \t]*[-*] ', multiLine: true), '')
        .replaceAll(RegExp(r'[\s·•]+'), ' ')
        .trim();

    final input = normalize(text);
    final lab = campusVlanBuild;
    for (final (title, brief, headings, outcomes, arabic) in [
      (lab.title, lab.briefEn, ['Required outcomes'], lab.outcomesEn, false),
      (
        lab.titleAr,
        lab.briefAr,
        ['النتائج المطلوبة', 'المخرجات المطلوبة'],
        lab.outcomesAr,
        true,
      ),
    ]) {
      for (final body in [
        brief,
        for (final heading in headings) '$brief $heading ${outcomes.join(' ')}',
      ]) {
        if (input == normalize(body) || input == normalize('$title $body')) {
          return (plan: campusVlanReferencePlan, arabic: arabic);
        }
      }
    }
    return null;
  }

  static NetworkIntent get campusVlanReferencePlan {
    const floors = [1, 2];
    const endpointVlans = [
      (role: 'STAFF', vlan: 10),
      (role: 'GUEST', vlan: 20),
    ];
    return NetworkIntent(
      projectName: 'campus-vlans',
      routing: 'none',
      vlans: const [10, 20],
      confidence: 1,
      nodes: [
        for (final floor in floors) ...[
          NetNode(name: 'SW$floor', type: 'switch', model: '2960-24TT'),
          for (final endpoint in endpointVlans)
            NetNode(name: 'PC-${endpoint.role}-$floor', type: 'pc'),
        ],
      ],
      links: [
        const NetLink(
          a: 'SW1',
          aIf: 'f0/24',
          b: 'SW2',
          bIf: 'f0/24',
          cable: 'copper-cross',
          exactPorts: true,
        ),
        for (final floor in floors)
          for (final (index, endpoint) in endpointVlans.indexed)
            NetLink(
              a: 'SW$floor',
              aIf: 'f0/${index + 1}',
              b: 'PC-${endpoint.role}-$floor',
              bIf: 'f0',
              exactPorts: true,
            ),
      ],
      addressing: [
        for (final floor in floors)
          for (final endpoint in endpointVlans)
            InterfaceAddr(
              node: 'PC-${endpoint.role}-$floor',
              iface: 'f0',
              ipCidr: '192.168.${endpoint.vlan}.${10 + floor}/24',
            ),
      ],
    );
  }

  static const trunkRepairStarter = 'assets/labs/starter-trunk-repair.pkt';
  static const ospfRepairStarter = 'assets/labs/starter-ospf-area.pkt';

  static const _accessExpectedEn =
      'At least one access port in this VLAN is assigned on each of the two '
      'switches.';
  static const _accessExpectedAr =
      'يوجد منفذ Access واحد على الأقل في هذا الـ VLAN على كل من السويتشين.';

  static const _trunkExpectedEn =
      'The inter-switch trunk carries VLAN 10 and VLAN 20. An explicit '
      'allow-list containing both VLANs and an implicit all-VLAN trunk both '
      'satisfy this.';
  static const _trunkExpectedAr =
      'الـ Trunk بين السويتشين يحمل VLAN 10 و VLAN 20. قائمة allow صريحة '
      'تحتوي الاثنين أو Trunk ضمني يحمل كل الـ VLANs كلاهما مقبول.';

  static const _trunkLookEn =
      'On each switch: `show interfaces trunk`, or `show running-config '
      'interface <the port cabled to the other switch>`. The trunk must be '
      '`switchport mode trunk` and the VLAN must be in '
      '`switchport trunk allowed vlan`.';
  static const _trunkLookAr =
      'على كل سويتش: `show interfaces trunk` أو `show running-config '
      'interface <المنفذ الموصول بالسويتش الآخر>`. يجب أن يكون '
      '`switchport mode trunk` والـ VLAN داخل '
      '`switchport trunk allowed vlan`.';

  static const _vlanLookEn =
      'On each switch: `show vlan brief` shows the VLAN database, and '
      '`show running-config` shows the access VLAN on each port.';
  static const _vlanLookAr =
      'على كل سويتش: يعرض `show vlan brief` قاعدة الـ VLAN، ويعرض '
      '`show running-config` قيمة access VLAN على كل منفذ.';

  static const _accessLookEn =
      'On each switch: `show vlan brief` lists the ports in each VLAN; '
      '`show running-config interface <port>` shows `switchport access vlan`.';
  static const _accessLookAr =
      'على كل سويتش: يسرد `show vlan brief` المنافذ في كل VLAN، ويعرض '
      '`show running-config interface <المنفذ>` السطر '
      '`switchport access vlan`.';

  static List<LabObjective> _switchingObjectives({
    required int vlanPoints,
    required int accessPoints,
    required int trunkPoints,
  }) => [
    LabObjective(
      id: 'vlan-10',
      points: vlanPoints,
      type: LabRequirementType.vlanDefined,
      params: const {'vlan': 10, 'minimum': 2},
      title: 'VLAN 10 (staff) is configured on both switches',
      titleAr: 'VLAN 10 (الموظفون) مُهيأ على كلا السويتشين',
      expected:
          'VLAN 10 exists on both switches: an entry in the VLAN database or '
          'an explicit `vlan 10` block in the saved configuration. A trunk '
          'allow-list entry or an access port does not create it.',
      expectedAr:
          'الـ VLAN 10 موجود على كلا السويتشين: إمّا مدخل في قاعدة الـ VLAN '
          'أو بلوك `vlan 10` صريح في الإعداد المحفوظ. وجوده في قائمة allow '
          'على الـ Trunk أو على منفذ Access لا ينشئه.',
      lookHere: _vlanLookEn,
      lookHereAr: _vlanLookAr,
    ),
    LabObjective(
      id: 'vlan-20',
      points: vlanPoints,
      type: LabRequirementType.vlanDefined,
      params: const {'vlan': 20, 'minimum': 2},
      title: 'VLAN 20 (guest) is configured on both switches',
      titleAr: 'VLAN 20 (الضيوف) مُهيأ على كلا السويتشين',
      expected:
          'VLAN 20 exists on both switches: an entry in the VLAN database or '
          'an explicit `vlan 20` block in the saved configuration. A trunk '
          'allow-list entry or an access port does not create it.',
      expectedAr:
          'الـ VLAN 20 موجود على كلا السويتشين: إمّا مدخل في قاعدة الـ VLAN '
          'أو بلوك `vlan 20` صريح في الإعداد المحفوظ. وجوده في قائمة allow '
          'على الـ Trunk أو على منفذ Access لا ينشئه.',
      lookHere: _vlanLookEn,
      lookHereAr: _vlanLookAr,
    ),
    LabObjective(
      id: 'staff-access',
      points: accessPoints,
      type: LabRequirementType.accessVlan,
      params: const {'vlan': 10, 'minimum': 2},
      title: 'Staff access ports use VLAN 10 on both switches',
      titleAr: 'منافذ وصول الموظفين تستخدم VLAN 10 على كلا السويتشين',
      expected: _accessExpectedEn,
      expectedAr: _accessExpectedAr,
      lookHere: _accessLookEn,
      lookHereAr: _accessLookAr,
    ),
    LabObjective(
      id: 'guest-access',
      points: accessPoints,
      type: LabRequirementType.accessVlan,
      params: const {'vlan': 20, 'minimum': 2},
      title: 'Guest access ports use VLAN 20 on both switches',
      titleAr: 'منافذ وصول الضيوف تستخدم VLAN 20 على كلا السويتشين',
      expected: _accessExpectedEn,
      expectedAr: _accessExpectedAr,
      lookHere: _accessLookEn,
      lookHereAr: _accessLookAr,
    ),
    LabObjective(
      id: 'trunk',
      points: trunkPoints,
      type: LabRequirementType.trunkCarries,
      params: const {
        'vlans': [10, 20],
      },
      title: 'The inter-switch trunk carries VLAN 10 and VLAN 20',
      titleAr: 'الـ Trunk بين السويتشين يحمل VLAN 10 و VLAN 20',
      expected: _trunkExpectedEn,
      expectedAr: _trunkExpectedAr,
      lookHere: _trunkLookEn,
      lookHereAr: _trunkLookAr,
    ),
  ];

  static GradedLab get campusVlanBuild => GradedLab(
    id: 'labs-campus-vlan-build',
    title: 'Campus VLAN build',
    titleAr: 'بناء VLAN للحرم',
    level: 'CCNA',
    levelAr: 'CCNA',
    estimate: '35–50 min',
    summary:
        'Two access switches, staff VLAN 10 and guest VLAN 20, one trunk '
        'carrying both.',
    summaryAr:
        'سويتشان للوصول، VLAN 10 للموظفين و VLAN 20 للضيوف، و Trunk واحد '
        'يحمل الاثنين.',
    briefEn:
        'You are the network engineer for a two-floor office. Each floor has '
        'one access switch. Staff devices must sit in VLAN 10 and guest '
        'devices in VLAN 20, and both VLANs must cross the cable between the '
        'two switches. Build it in Cisco Packet Tracer, save the file, and '
        'submit the .pkt.',
    briefAr:
        'أنت مهندس الشبكة لمكتب من طابقين. لكل طابق سويتش وصول واحد. يجب أن '
        'تكون أجهزة الموظفين في VLAN 10 وأجهزة الضيوف في VLAN 20، ويجب أن '
        'تعبر الـ VLANان الكبل بين السويتشين. ابنِ الشبكة في Cisco Packet '
        'Tracer، احفظ الملف، ثم سلّم ملف .pkt.',
    outcomesEn: [
      'At least two switches exist and are cabled to each other.',
      'VLAN 10 and VLAN 20 are configured on both switches.',
      'At least one access port in VLAN 10 exists on each switch.',
      'At least one access port in VLAN 20 exists on each switch.',
      'The inter-switch trunk carries VLAN 10 and VLAN 20.',
    ],
    outcomesAr: [
      'يوجد سويتشان على الأقل وموصولان ببعضهما.',
      'VLAN 10 و VLAN 20 مُهيآن على كلا السويتشين.',
      'يوجد منفذ Access واحد على الأقل في VLAN 10 على كل سويتش.',
      'يوجد منفذ Access واحد على الأقل في VLAN 20 على كل سويتش.',
      'الـ Trunk بين السويتشين يحمل VLAN 10 و VLAN 20.',
    ],
    flexibleEn: [
      'Device names, switch models, port numbers and cable choice.',
      'The number of access ports and which floor uses which port.',
      'Whether a router or firewall is also present - it is not graded here.',
      'An explicit trunk allow-list or an implicit all-VLAN trunk.',
    ],
    flexibleAr: [
      'أسماء الأجهزة وطرازات السويتشات وأرقام المنافذ ونوع الكبل.',
      'عدد منافذ Access والطابق الذي يستخدم كل منفذ.',
      'وجود راوتر أو جدار حماية إضافي - لا يُقيَّم في هذا التمرين.',
      'قائمة allow صريحة على الـ Trunk أو Trunk ضمني يحمل كل الـ VLANs.',
    ],
    notGradedEn: [
      'Host IP addresses, routing between VLANs, SSH and spanning tree.',
    ],
    notGradedAr: [
      'عناوين IP للأجهزة، والتوجيه بين الـ VLANs، وSSH، وشجرة الامتداد.',
    ],
    examTopics:
        'CCNA 200-301 v1.1 · 2.1–2.2 Network Access · VLANs and trunking',
    rubricVersion: 1,
    objectives: _switchingObjectives(
      vlanPoints: 10,
      accessPoints: 15,
      trunkPoints: 50,
    ),
  );

  /// The built catalog. Declared as a getter so the shared objective builder
  /// can be used without repeating the rubric text.
  static List<GradedLab> get all => [
    campusVlanBuild,
    _relayBuild,
    _multiAreaRepair,
    for (final scenario in FieldLabScenario.all) scenario.lab,
    GradedLab(
      id: 'labs-trunk-repair',
      title: 'Repair the guest VLAN trunk',
      titleAr: 'إصلاح Trunk شبكة الضيوف',
      level: 'CCNA',
      levelAr: 'CCNA',
      estimate: '20–30 min',
      summary:
          'A working two-switch lab has one fault: guest traffic does not '
          'cross the trunk. Find it, fix it, resubmit.',
      summaryAr:
          'مختبر يعمل بسويتشين فيه عطل واحد: حركة الضيوف لا تعبر الـ Trunk. '
          'اعثر عليه، أصلحه، ثم أعد التسليم.',
      briefEn:
          'Open the supplied starter in Cisco Packet Tracer. Staff and guest '
          'access ports are already assigned, and both switches know both '
          'VLANs. Guest VLAN traffic cannot cross the inter-switch trunk. '
          'Find the fault, fix it, save the file under '
          'a new name, and submit that copy.',
      briefAr:
          'افتح الملف الابتدائي المرفق في Cisco Packet Tracer. منافذ وصول '
          'الموظفين والضيوف مُخصَّصة مسبقاً، وكلا السويتشين يعرفان الـ VLANين. '
          'لا تستطيع حركة VLAN الضيوف عبور الـ Trunk بين السويتشين. '
          'اعثر على العطل، أصلحه، احفظ الملف باسم جديد، وسلّم تلك '
          'النسخة.',
      outcomesEn: [
        'The repaired file keeps both VLANs and all access assignments.',
        'The inter-switch trunk carries VLAN 10 and VLAN 20 in both '
            'directions.',
        'The saved file is a .pkt that opens in Packet Tracer.',
      ],
      outcomesAr: [
        'يحافظ الملف المُصلَح على الـ VLANين وجميع تخصيصات منافذ الوصول.',
        'يحمل الـ Trunk بين السويتشين VLAN 10 و VLAN 20 في الاتجاهين.',
        'الملف المحفوظ هو .pkt يفتح في Packet Tracer.',
      ],
      flexibleEn: [
        'How you fix it: an allow-list on each end, or removing the allow-list '
            'so the trunk carries all VLANs.',
        'Device names and port numbers as supplied.',
      ],
      flexibleAr: [
        'طريقة الإصلاح: قائمة allow على كل طرف، أو إزالة قائمة allow ليحمل '
            'الـ Trunk كل الـ VLANs.',
        'أسماء الأجهزة وأرقام المنافذ كما هي في الملف.',
      ],
      notGradedEn: [
        'Host addressing and routing: the starter has none, and the fault is '
            'on the trunk.',
      ],
      notGradedAr: [
        'عنونة الأجهزة والتوجيه: لا يوجدان في الملف الابتدائي، والعطل في '
            'الـ Trunk.',
      ],
      examTopics:
          'CCNA 200-301 v1.1 · 2.2 Network Access · VLAN trunk '
          'troubleshooting',
      rubricVersion: 1,
      starterAsset: trunkRepairStarter,
      starterName: 'trunk-repair.pkt',
      objectives: _switchingObjectives(
        vlanPoints: 10,
        accessPoints: 10,
        trunkPoints: 60,
      ),
    ),
    GradedLab(
      id: 'labs-branch-dhcp',
      title: 'Branch DHCP build',
      titleAr: 'بناء DHCP لفرع',
      level: 'CCNA',
      levelAr: 'CCNA',
      estimate: '30–45 min',
      summary:
          'One branch subnet, a router gateway and a DHCP pool that both PCs '
          'actually use.',
      summaryAr:
          'شبكة فرع واحدة، بوابة راوتر، و DHCP pool يستخدمه الحاسوبان فعلاً.',
      briefEn:
          'A small branch uses 192.168.50.0/24. The router must hold the '
          'gateway address 192.168.50.1. Two PCs must obtain their addresses '
          'automatically from a DHCP pool for that subnet, with 192.168.50.1 '
          'as their default gateway. Build it in Packet Tracer and submit the '
          'saved .pkt.',
      briefAr:
          'يستخدم فرع صغير الشبكة 192.168.50.0/24. يجب أن يحمل الراوتر عنوان '
          'البوابة 192.168.50.1. ويجب أن يحصل حاسوبان على عنوانيهما تلقائياً '
          'من DHCP pool لتلك الشبكة، مع 192.168.50.1 كبوابة افتراضية. ابنِ '
          'الشبكة في Packet Tracer وسلّم ملف .pkt المحفوظ.',
      outcomesEn: [
        'A router interface is configured with 192.168.50.1/24.',
        'A DHCP pool serves 192.168.50.0/24 with default router '
            '192.168.50.1.',
        'Both PCs are set to obtain an address automatically.',
        'Both PCs are cabled through a switch to the router.',
      ],
      outcomesAr: [
        'واجهة الراوتر مُهيأة بالعنوان 192.168.50.1/24.',
        'يخدم DHCP pool الشبكة 192.168.50.0/24 ببوابة افتراضية '
            '192.168.50.1.',
        'الحاسوبان مُهيآن للحصول على العنوان تلقائياً.',
        'الحاسوبان موصولان عبر سويتش إلى الراوتر.',
      ],
      flexibleEn: [
        'Router and switch model, and which interface carries the LAN.',
        'The pool name, and the address range inside 192.168.50.0/24.',
        'Whether DHCP runs on the router or on a server in the same subnet.',
        'Excluded addresses and lease length.',
      ],
      flexibleAr: [
        'طراز الراوتر والسويتش، والواجهة التي تحمل شبكة الـ LAN.',
        'اسم الـ pool ونطاق العناوين داخل 192.168.50.0/24.',
        'تشغيل DHCP على الراوتر أو على سيرفر في نفس الشبكة.',
        'العناوين المستثناة ومدة الـ lease.',
      ],
      notGradedEn: [
        'A live DHCP lease is not observed: the saved pool and the PCs\' '
            'automatic setting are graded, not a running lease.',
        'DNS, NAT, internet access and VLANs.',
      ],
      notGradedAr: [
        'لا يُراقَب lease حي من DHCP: يُقيَّم الـ pool المحفوظ وإعداد '
            'الحاسوبين التلقائي، لا lease قيد التشغيل.',
        'DNS وNAT والوصول إلى الإنترنت والـ VLANs.',
      ],
      examTopics:
          'CCNA 200-301 v1.1 · 1.0 Network Fundamentals · IPv4 '
          'addressing and DHCP',
      rubricVersion: 1,
      objectives: [
        LabObjective(
          id: 'router-gateway',
          points: 25,
          type: LabRequirementType.interfaceAddress,
          params: const {'address': '192.168.50.1/24'},
          title: 'A router interface holds 192.168.50.1/24',
          titleAr: 'واجهة راوتر تحمل 192.168.50.1/24',
          expected:
              'The LAN gateway 192.168.50.1 is configured with a /24 mask on '
              'a router interface.',
          expectedAr:
              'بوابة الـ LAN ‏192.168.50.1 مُهيأة بقناع /24 على واجهة راوتر.',
          lookHere:
              'On the router: `show ip interface brief`, then '
              '`show running-config interface <the LAN port>`.',
          lookHereAr:
              'على الراوتر: `show ip interface brief` ثم '
              '`show running-config interface <منفذ الـ LAN>`.',
        ),
        LabObjective(
          id: 'dhcp-pool',
          points: 35,
          type: LabRequirementType.dhcpPool,
          params: const {
            'subnet': '192.168.50.0/24',
            'gateway': '192.168.50.1',
          },
          title: 'A DHCP pool serves the branch subnet',
          titleAr: 'DHCP pool يخدم شبكة الفرع',
          expected:
              'A DHCP pool exists for 192.168.50.0/24, is enabled, and its '
              'default router is 192.168.50.1.',
          expectedAr:
              'يوجد DHCP pool للشبكة 192.168.50.0/24، وهو مفعّل، وبوابته '
              'الافتراضية 192.168.50.1.',
          lookHere:
              'On the DHCP provider: `show ip dhcp pool` and '
              '`show ip dhcp binding`, or the server\'s Services > DHCP tab.',
          lookHereAr:
              'على مزوّد DHCP: `show ip dhcp pool` و`show ip dhcp binding`، '
              'أو تبويب Services > DHCP على السيرفر.',
        ),
        LabObjective(
          id: 'hosts-dhcp',
          points: 20,
          type: LabRequirementType.hostsDhcp,
          title: 'Both PCs obtain an address automatically',
          titleAr: 'الحاسوبان يحصلان على العنوان تلقائياً',
          expected:
              'At least two PCs in the file have their IPv4 configuration set '
              'to DHCP. An additional PC left static does not undo them.',
          expectedAr:
              'حاسوبان على الأقل في الملف مُهيآن على DHCP في إعدادات IPv4. '
              'وجود حاسوب إضافي بعنوان ثابت لا يُبطل ذلك.',
          lookHere:
              'On each PC: Desktop > IP Configuration - "DHCP" must be '
              'selected, not "Static".',
          lookHereAr:
              'على كل حاسوب: Desktop > IP Configuration - يجب اختيار "DHCP" '
              'وليس "Static".',
        ),
        LabObjective(
          id: 'hosts-path',
          points: 20,
          type: LabRequirementType.hostPathToRouter,
          params: const {'minimum': 2},
          title: 'Both PCs are cabled to the router through a switch',
          titleAr: 'الحاسوبان موصولان بالراوتر عبر سويتش',
          expected:
              'A cable path runs from each PC through at least one switch to '
              'a router.',
          expectedAr:
              'يوجد مسار كبلات من كل حاسوب عبر سويتش واحد على الأقل إلى '
              'راوتر.',
          lookHere:
              'In the Packet Tracer workspace: check the cables, or run '
              '`show cdp neighbors` on the switch.',
          lookHereAr:
              'في مساحة عمل Packet Tracer: افحص الكبلات، أو نفّذ '
              '`show cdp neighbors` على السويتش.',
        ),
      ],
    ),
    GradedLab(
      id: 'labs-ospf-repair',
      title: 'Repair single-area OSPF',
      titleAr: 'إصلاح OSPF أحادي المنطقة',
      level: 'CCNA',
      levelAr: 'CCNA',
      estimate: '25–35 min',
      summary:
          'The adjacency is up, but one LAN is advertised in the wrong area. '
          'Make the whole transit single-area OSPF.',
      summaryAr:
          'الجيرة قائمة، لكن شبكة LAN مُعلَنة في منطقة خاطئة. اجعل الشبكة '
          'بالكامل OSPF أحادي المنطقة.',
      briefEn:
          'Open the supplied starter in Cisco Packet Tracer. Two routers share '
          'a /30 transit link and each router serves one LAN. OSPF is running '
          'and the transit interfaces share area 0, but one LAN is advertised '
          'in a different area. The design is single-area OSPF: every '
          'addressed router interface belongs in area 0. Fix the file, save a '
          'copy, and submit it.',
      briefAr:
          'افتح الملف الابتدائي في Cisco Packet Tracer. يتشارك راوْتران رابط '
          'عبور /30 ويخدم كل راوتر شبكة LAN واحدة. تعمل واجهتا العبور في '
          'المنطقة 0، لكن إحدى شبكات LAN مُعلنة في منطقة مختلفة. '
          'التصميم OSPF أحادي المنطقة: كل واجهة راوتر معنونة تنتمي إلى '
          'المنطقة 0. أصلح الملف، احفظ نسخة، وسلّمها.',
      outcomesEn: [
        'Both routers run an OSPF process.',
        'Every addressed router interface is advertised in area 0.',
        'The transit link is addressed in one subnet on both ends.',
        'Each router has a LAN interface with an IPv4 address.',
      ],
      outcomesAr: [
        'كلا الراوْترين يشغّلان عملية OSPF.',
        'كل واجهة راوتر معنونة مُعلَن عنها في المنطقة 0.',
        'رابط العبور معنون في شبكة واحدة على الطرفين.',
        'لكل راوتر واجهة LAN تحمل عنوان IPv4.',
      ],
      flexibleEn: [
        'OSPF process id, router id and the order of network statements.',
        'Interface names and addresses as supplied in the starter.',
        'Whether you correct the area on the statement or replace the '
            'statement with a broader one that still covers the LAN.',
      ],
      flexibleAr: [
        'معرّف عملية OSPF وrouter id وترتيب جمل network.',
        'أسماء الواجهات وعناوينها كما في الملف الابتدائي.',
        'تصحيح المنطقة في الجملة أو استبدالها بجملة أوسع تغطي الـ LAN.',
      ],
      notGradedEn: [
        'Live adjacency formation and route exchange are not observed: the '
            'saved OSPF configuration is graded.',
        'Adjacency timers, authentication and route summarisation.',
      ],
      notGradedAr: [
        'لا يُراقَب تشكّل الجيرة وتبادل المسارات حياً: يُقيَّم إعداد OSPF '
            'المحفوظ.',
        'مؤقتات الجيرة والمصادقة وتلخيص المسارات.',
      ],
      examTopics: 'CCNA 200-301 v1.1 · 3.0 IP Connectivity · single-area OSPF',
      rubricVersion: 1,
      starterAsset: ospfRepairStarter,
      starterName: 'ospf-repair.pkt',
      objectives: [
        LabObjective(
          id: 'ospf-process',
          points: 20,
          type: LabRequirementType.ospfProcesses,
          title: 'Both routers run OSPF',
          titleAr: 'كلا الراوْترين يشغّلان OSPF',
          expected:
              'Every router in the file has a `router ospf <process>` block.',
          expectedAr: 'كل راوتر في الملف لديه بلوك `router ospf <process>`.',
          lookHere:
              'On each router: `show running-config | section ospf` and '
              '`show ip ospf`.',
          lookHereAr:
              'على كل راوتر: `show running-config | section ospf` و`show ip ospf`.',
        ),
        LabObjective(
          id: 'ospf-area-0',
          points: 45,
          type: LabRequirementType.ospfAllInArea,
          params: const {'area': 0},
          title: 'Every router interface is advertised in area 0',
          titleAr: 'كل واجهة راوتر مُعلَن عنها في المنطقة 0',
          expected:
              'Each addressed, non-loopback router interface is covered by a '
              '`network` statement whose area is 0. A wrong-area statement '
              'fails even when the adjacency is up.',
          expectedAr:
              'كل واجهة راوتر معنونة (غير loopback) مغطاة بجملة `network` '
              'منطقتها 0. الجملة في منطقة خاطئة تفشل حتى لو كانت الجيرة '
              'قائمة.',
          lookHere:
              'On each router: `show ip ospf interface brief` (one row per '
              'advertised interface, with its area), `show ip ospf database` '
              'and `show ip route ospf`.',
          lookHereAr:
              'على كل راوتر: `show ip ospf interface brief` (سطر لكل واجهة '
              'مُعلَن عنها مع منطقتها)، و`show ip ospf database`، و'
              '`show ip route ospf`.',
        ),
        LabObjective(
          id: 'transit',
          points: 20,
          type: LabRequirementType.transitAddressed,
          title: 'The transit link shares one subnet',
          titleAr: 'رابط العبور في شبكة واحدة',
          expected:
              'Both ends of the router-to-router cable have addresses in the '
              'same IPv4 subnet.',
          expectedAr:
              'طرفا الكبل بين الراوْترين لهما عنوانان في نفس شبكة IPv4.',
          lookHere:
              'On both routers: `show ip interface brief` and `show ip ospf '
              'neighbor` shows the neighbor state on that link.',
          lookHereAr:
              'على الراوْترين: `show ip interface brief` ويعرض '
              '`show ip ospf neighbor` حالة الجار على ذلك الرابط.',
        ),
        LabObjective(
          id: 'lan-address',
          points: 15,
          type: LabRequirementType.lanAddressed,
          title: 'Each router has a LAN address',
          titleAr: 'لكل راوتر عنوان LAN',
          expected:
              'Each router has at least one interface with an IPv4 address '
              'besides the transit link.',
          expectedAr:
              'لكل راوتر واجهة واحدة على الأقل تحمل عنوان IPv4 غير رابط '
              'العبور.',
          lookHere:
              'On each router: `show ip interface brief`, then ping the LAN '
              'gateway from a host.',
          lookHereAr:
              'على كل راوتر: `show ip interface brief`، ثم اعمل ping لبوابة '
              'الـ LAN من جهاز.',
        ),
      ],
    ),
  ];

  static const _relayBuild = GradedLab(
    id: 'labs-dhcp-relay-build',
    title: 'Build DHCP relay to a branch',
    titleAr: 'أنشئ ترحيل DHCP إلى فرع',
    level: 'CCNA',
    levelAr: 'CCNA',
    estimate: '25–35 min',
    summary:
        'One router separates a client LAN from a centralized DHCP server.',
    summaryAr: 'يفصل راوتر واحد شبكة العملاء عن خادم DHCP مركزي.',
    briefEn:
        'Connect a client LAN and a server LAN through one router. Use 192.168.60.1/24 as the client gateway and 192.168.70.1/24 for the server LAN. Place the DHCP server at 192.168.70.2 and relay the client requests from the client-facing interface.',
    briefAr:
        'صِل شبكة العملاء وشبكة الخادم عبر راوتر واحد. استخدم 192.168.60.1/24 كبوابة للعملاء و192.168.70.1/24 لشبكة الخادم. ضع خادم DHCP عند 192.168.70.2 ورحّل طلبات العملاء من الواجهة المواجهة لهم.',
    outcomesEn: [
      'The router has both gateway addresses.',
      'The client-facing interface relays to 192.168.70.2.',
      'The server offers a pool for 192.168.60.0/24 with gateway 192.168.60.1.',
    ],
    outcomesAr: [
      'يحمل الراوتر عنوانَي البوابتين.',
      'ترحّل واجهة العملاء إلى 192.168.70.2.',
      'يقدّم الخادم نطاقاً لـ 192.168.60.0/24 مع بوابة 192.168.60.1.',
    ],
    flexibleEn: ['Device names, router ports, pool name and lease range.'],
    flexibleAr: ['أسماء الأجهزة ومنافذ الراوتر واسم النطاق ومدى العناوين.'],
    notGradedEn: [
      'The file can establish saved configuration. Confirm DHCP leases in Packet Tracer.',
    ],
    notGradedAr: [
      'يثبت الملف الإعداد المحفوظ. تحقّق من إيجار DHCP داخل Packet Tracer.',
    ],
    examTopics: 'CCNA 200-301 v2.0 · 1.7 · DHCPv4 client, server and relay',
    rubricVersion: 1,
    objectives: [
      LabObjective(
        id: 'relay-client-gateway',
        points: 15,
        type: LabRequirementType.interfaceAddress,
        params: {'address': '192.168.60.1/24', 'deviceType': 'router'},
        title: 'The client LAN gateway is addressed',
        titleAr: 'لبوابة العملاء عنوان',
        expected: 'A router interface holds 192.168.60.1/24.',
        expectedAr: 'إحدى واجهات الراوتر تحمل 192.168.60.1/24.',
        lookHere:
            'Run `show ip interface brief` and check the port facing the client LAN.',
        lookHereAr:
            'استعمل `show ip interface brief` وافحص الواجهة المواجهة للعملاء.',
      ),
      LabObjective(
        id: 'relay-server-gateway',
        points: 15,
        type: LabRequirementType.interfaceAddress,
        params: {'address': '192.168.70.1/24', 'deviceType': 'router'},
        title: 'The server LAN gateway is addressed',
        titleAr: 'لبوابة شبكة الخادم عنوان',
        expected: 'A router interface holds 192.168.70.1/24.',
        expectedAr: 'إحدى واجهات الراوتر تحمل 192.168.70.1/24.',
        lookHere:
            'Check the server LAN interface and the server’s default gateway.',
        lookHereAr: 'افحص واجهة شبكة الخادم وبوابته الافتراضية.',
      ),
      LabObjective(
        id: 'relay-helper',
        points: 40,
        type: LabRequirementType.dhcpRelay,
        params: {'gateway': '192.168.60.1/24', 'server': '192.168.70.2'},
        title: 'DHCP relay is on the client interface',
        titleAr: 'ترحيل DHCP على واجهة العملاء',
        expected:
            'The interface at 192.168.60.1/24 has `ip helper-address 192.168.70.2`.',
        expectedAr:
            'تحمل واجهة 192.168.60.1/24 الأمر `ip helper-address 192.168.70.2`.',
        lookHere:
            'Check the saved interface configuration. Renew a client lease and confirm the server has a return path.',
        lookHereAr:
            'افحص إعداد الواجهة المحفوظ. جدّد عقد العميل وتحقق من مسار عودة لدى الخادم.',
      ),
      LabObjective(
        id: 'relay-pool',
        points: 30,
        type: LabRequirementType.dhcpPool,
        params: {
          'subnet': '192.168.60.0/24',
          'gateway': '192.168.60.1',
          'serverAddress': '192.168.70.2',
        },
        title: 'The client subnet has a DHCP pool',
        titleAr: 'لشبكة العملاء نطاق DHCP',
        expected:
            'The DHCP configuration has a pool for 192.168.60.0/24 and gateway 192.168.60.1.',
        expectedAr:
            'يضم إعداد DHCP نطاقاً لـ 192.168.60.0/24 وبوابة 192.168.60.1.',
        lookHere:
            'Inspect the server DHCP panel and compare the network and default gateway.',
        lookHereAr:
            'افحص لوحة DHCP في الخادم وقارن الشبكة والبوابة الافتراضية.',
      ),
    ],
  );

  static const _multiAreaRepair = GradedLab(
    id: 'labs-ospf-multi-area',
    title: 'Repair a multi-area OSPF backbone',
    titleAr: 'أصلح عمود OSPF متعدد المناطق',
    level: 'CCNP pilot',
    levelAr: 'تجربة CCNP',
    estimate: '30–45 min',
    summary:
        'Restore one mismatched OSPF area while keeping the remote area intact.',
    summaryAr: 'أصلح عدم تطابق منطقة OSPF مع الحفاظ على المنطقة البعيدة.',
    briefEn:
        'Generate the faulty .pkt with R1–R2–R3. The 10.0.12.0/30 link belongs to area 0 on both routers. R2 and R3 share 10.0.23.0/30 in area 10. Correct the mismatch while keeping R2 as the area border router.',
    briefAr:
        'أنشئ ملف .pkt المعطّل الذي يضم R1–R2–R3. يجب أن يكون 10.0.12.0/30 في المنطقة 0 عند الطرفين. يستخدم R2 وR3 الشبكة 10.0.23.0/30 في المنطقة 10. أصلح الخلل وأبقِ R2 راوتر حدود مناطق.',
    outcomesEn: [
      'R1 and R2 put 10.0.12.0/30 in area 0.',
      'R2 and R3 keep 10.0.23.0/30 in area 10.',
      'Connected transit links keep their addressing.',
    ],
    outcomesAr: [
      'يضبط R1 وR2 الشبكة 10.0.12.0/30 في المنطقة 0.',
      'يبقي R2 وR3 الشبكة 10.0.23.0/30 في المنطقة 10.',
      'تحافظ روابط العبور على العناوين.',
    ],
    flexibleEn: [
      'Use an OSPF network statement with wildcard 0.0.0.3. Process IDs may differ between routers.',
    ],
    flexibleAr: [
      'استخدم تصريح network بقناع عكسي 0.0.0.3. يمكن أن تختلف معرّفات العملية بين الراوترات.',
    ],
    notGradedEn: [
      'Check live adjacency and OSPF routes in Packet Tracer after the repair.',
    ],
    notGradedAr: [
      'تحقّق من الجيرة الحية ومسارات OSPF في Packet Tracer بعد الإصلاح.',
    ],
    examTopics: 'CCNP ENCOR 350-401 v1.2 · 3.2.b · Multi-area OSPF',
    rubricVersion: 1,
    objectives: [
      _backboneR1,
      _backboneR2,
      _area10R2,
      _area10R3,
      LabObjective(
        id: 'multi-transit',
        points: 20,
        type: LabRequirementType.transitAddressed,
        title: 'Transit links share the right subnets',
        titleAr: 'لروابط العبور شبكات متطابقة',
        expected: 'The two ends of each transit link share an IPv4 subnet.',
        expectedAr: 'يشترك طرفا كل رابط عبور في شبكة IPv4 فرعية.',
        lookHere:
            'Run `show ip interface brief` and inspect the address and mask on each transit port.',
        lookHereAr:
            'شغّل `show ip interface brief` وافحص عناوين وأقنعة الواجهات.',
      ),
    ],
  );

  static const _backboneR1 = LabObjective(
    id: 'r1-backbone',
    points: 20,
    type: LabRequirementType.ospfNetworkArea,
    params: {'device': 'R1', 'network': '10.0.12.0', 'area': 0},
    title: 'R1 advertises the backbone in area 0',
    titleAr: 'يعلن R1 العمود الفقري في المنطقة 0',
    expected: 'R1 maps 10.0.12.0/30 to area 0.',
    expectedAr: 'يضبط R1 شبكة 10.0.12.0/30 في المنطقة 0.',
    lookHere: 'On R1, compare `show ip ospf interface brief` with the R2 link.',
    lookHereAr: 'على R1، قارن `show ip ospf interface brief` مع رابط R2.',
  );
  static const _backboneR2 = LabObjective(
    id: 'r2-backbone',
    points: 25,
    type: LabRequirementType.ospfNetworkArea,
    params: {'device': 'R2', 'network': '10.0.12.0', 'area': 0},
    title: 'R2 puts the R1 link in area 0',
    titleAr: 'يضبط R2 رابط R1 في المنطقة 0',
    expected: 'R2 maps 10.0.12.0/30 to area 0.',
    expectedAr: 'يضبط R2 شبكة 10.0.12.0/30 في المنطقة 0.',
    lookHere:
        'Check the network statement for 10.0.12.0/30 on R2 and its neighbor table.',
    lookHereAr: 'افحص تصريح شبكة 10.0.12.0/30 وجدول الجيران على R2.',
  );
  static const _area10R2 = LabObjective(
    id: 'r2-remote',
    points: 20,
    type: LabRequirementType.ospfNetworkArea,
    params: {'device': 'R2', 'network': '10.0.23.0', 'area': 10},
    title: 'R2 keeps the R3 link in area 10',
    titleAr: 'يبقي R2 رابط R3 في المنطقة 10',
    expected: 'R2 maps 10.0.23.0/30 to area 10.',
    expectedAr: 'يضبط R2 شبكة 10.0.23.0/30 في المنطقة 10.',
    lookHere: 'Check R2’s area 10 link with `show ip ospf interface brief`.',
    lookHereAr:
        'افحص رابط المنطقة 10 على R2 باستخدام `show ip ospf interface brief`.',
  );
  static const _area10R3 = LabObjective(
    id: 'r3-remote',
    points: 15,
    type: LabRequirementType.ospfNetworkArea,
    params: {'device': 'R3', 'network': '10.0.23.0', 'area': 10},
    title: 'R3 keeps area 10 on the transit link',
    titleAr: 'يبقي R3 منطقة 10 على رابط العبور',
    expected: 'R3 maps 10.0.23.0/30 to area 10.',
    expectedAr: 'يضبط R3 شبكة 10.0.23.0/30 في المنطقة 10.',
    lookHere: 'Check the area 10 network statement on R3.',
    lookHereAr: 'افحص تصريح شبكة المنطقة 10 على R3.',
  );

  static GradedLab? byId(String id) {
    for (final lab in all) {
      if (lab.id == id) return lab;
    }
    return null;
  }
}
