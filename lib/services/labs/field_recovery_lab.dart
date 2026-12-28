part of 'graded_lab_catalog.dart';

/// Original timed troubleshooting assignment. All traffic stays within the
/// supplied training topology. Address blocks are for documentation (RFC 5737).
const _fieldRecoverySwitches = ['OPS-WEST', 'OPS-EAST'];

const _fieldRecoveryTopology = NetworkIntent(
  projectName: 'relay-station-recovery',
  routing: 'none',
  vlans: [110, 120],
  nodes: [
    NetNode(name: 'BORDER', type: 'router', model: '2911'),
    NetNode(name: 'OPS-WEST', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'OPS-EAST', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'STAFF-W', type: 'pc'),
    NetNode(name: 'STAFF-E', type: 'pc'),
    NetNode(name: 'VISITOR-W', type: 'pc'),
    NetNode(name: 'VISITOR-E', type: 'pc'),
    NetNode(name: 'ARCHIVE', type: 'server'),
  ],
  links: [
    NetLink(
      a: 'BORDER',
      aIf: 'g0/0',
      b: 'OPS-WEST',
      bIf: 'g0/1',
      exactPorts: true,
    ),
    NetLink(
      a: 'OPS-WEST',
      aIf: 'f0/24',
      b: 'OPS-EAST',
      bIf: 'f0/24',
      exactPorts: true,
    ),
    NetLink(
      a: 'OPS-WEST',
      aIf: 'f0/1',
      b: 'STAFF-W',
      bIf: 'f0',
      exactPorts: true,
    ),
    NetLink(
      a: 'OPS-EAST',
      aIf: 'f0/1',
      b: 'STAFF-E',
      bIf: 'f0',
      exactPorts: true,
    ),
    NetLink(
      a: 'OPS-WEST',
      aIf: 'f0/2',
      b: 'VISITOR-W',
      bIf: 'f0',
      exactPorts: true,
    ),
    NetLink(
      a: 'OPS-EAST',
      aIf: 'f0/2',
      b: 'VISITOR-E',
      bIf: 'f0',
      exactPorts: true,
    ),
    NetLink(
      a: 'BORDER',
      aIf: 'g0/1',
      b: 'ARCHIVE',
      bIf: 'f0',
      exactPorts: true,
    ),
  ],
  addressing: [
    InterfaceAddr(node: 'BORDER', iface: 'g0/0.110', ipCidr: '192.0.2.1/26'),
    InterfaceAddr(node: 'BORDER', iface: 'g0/0.120', ipCidr: '198.51.100.1/27'),
    InterfaceAddr(node: 'BORDER', iface: 'g0/1', ipCidr: '203.0.113.1/28'),
    InterfaceAddr(node: 'STAFF-W', iface: 'f0', ipCidr: '192.0.2.10/26'),
    InterfaceAddr(node: 'STAFF-E', iface: 'f0', ipCidr: '192.0.2.11/26'),
    InterfaceAddr(node: 'VISITOR-W', iface: 'f0', ipCidr: '198.51.100.10/27'),
    InterfaceAddr(node: 'VISITOR-E', iface: 'f0', ipCidr: '198.51.100.11/27'),
    InterfaceAddr(node: 'ARCHIVE', iface: 'f0', ipCidr: '203.0.113.10/28'),
  ],
);

const _denyStaff =
    'access-list 174 deny ip 198.51.100.0 0.0.0.31 192.0.2.0 0.0.0.63';
const _denyArchive =
    'access-list 174 deny ip 198.51.100.0 0.0.0.31 host 203.0.113.10';
const _permitOther = 'access-list 174 permit ip any any';
const _policy = '$_denyStaff\n$_denyArchive\n$_permitOther';
const _policyStarter = '$_permitOther\n$_denyStaff\n$_denyArchive';

const _borderConfig =
    '''
hostname BORDER
!
interface GigabitEthernet0/0
 no shutdown
 exit
!
interface GigabitEthernet0/0.110
 encapsulation dot1Q 110
 ip address 192.0.2.1 255.255.255.192
 exit
!
interface GigabitEthernet0/0.120
 encapsulation dot1Q 120
 ip address 198.51.100.1 255.255.255.224
 ip access-group 174 in
 exit
!
interface GigabitEthernet0/1
 ip address 203.0.113.1 255.255.255.240
 no shutdown
 exit
!
$_policy
end
''';

String _stationSwitch(String name, {required bool routerUplink}) =>
    '''
hostname $name
!
vlan 110
 name STAFF
 exit
vlan 120
 name VISITOR
 exit
!
interface FastEthernet0/1
 switchport mode access
 switchport access vlan 110
 no shutdown
 exit
!
interface FastEthernet0/2
 switchport mode access
 switchport access vlan 120
 no shutdown
 exit
!
interface FastEthernet0/24
 switchport mode trunk
 switchport trunk allowed vlan 110,120
 no shutdown
 exit
${routerUplink ? '''
!
interface GigabitEthernet0/1
 switchport mode trunk
 switchport trunk allowed vlan 110,120
 no shutdown
 exit
''' : ''}end
''';

final _fieldRecoveryScenario = FieldLabScenario(
  lab: _fieldRecoveryLab,
  topology: _fieldRecoveryTopology,
  correctedConfigs: {
    'BORDER': _borderConfig,
    for (final name in _fieldRecoverySwitches)
      name: _stationSwitch(name, routerUplink: name == 'OPS-WEST'),
  },
  expectedStarterFailures: const {
    'recovery-trunk',
    'recovery-east-visitor',
    'recovery-acl-direction',
    'recovery-acl-order',
  },
  faultyDevice: 'OPS-EAST',
  faultyLine: ' switchport trunk allowed vlan 110,120',
  replacement: ' switchport trunk allowed vlan 110',
  additionalFaults: const [
    (
      device: 'OPS-EAST',
      line: ' switchport access vlan 120',
      replacement: ' switchport access vlan 110',
    ),
    (
      device: 'BORDER',
      line: ' ip access-group 174 in',
      replacement: ' ip access-group 174 out',
    ),
    (device: 'BORDER', line: _policy, replacement: _policyStarter),
  ],
);

const _fieldRecoveryLab = GradedLab(
  id: 'labs-netbuilder-field-recovery',
  title: 'Relay station: restore access without losing isolation',
  titleAr: 'محطة الترحيل: استعادة الاتصال مع الحفاظ على العزل',
  level: 'Advanced',
  levelAr: 'متقدم',
  estimate: '30–40 min',
  summary:
      'Recover a two-wing campus after multiple configuration mistakes. '
      'Restoring one ping is not enough: preserve the visitor isolation policy.',
  summaryAr:
      'أصلح أخطاء متعددة في شبكة مبنيين. لا يكفي نجاح اختبار ping واحد؛ حافظ على سياسة عزل الزوار.',
  briefEn:
      'A maintenance change broke connectivity at a fictional relay station. '
      'Use the supplied offline Packet Tracer starter. Keep its devices, cables and '
      'static addresses. Staff VLAN 110 uses 192.0.2.0/26 (gateway 192.0.2.1); '
      'visitor VLAN 120 uses 198.51.100.0/27 (gateway 198.51.100.1). '
      'ARCHIVE is 203.0.113.10/28 behind BORDER, gateway 203.0.113.1. '
      'Visitors in either wing must retain same-VLAN connectivity. '
      'Visitors must not send IPv4 traffic to the staff subnet or ARCHIVE. '
      'Permit other IPv4 traffic. Use numbered extended ACL 174 inbound on '
      'BORDER Gi0/0.120. In ACL 174 put the staff-subnet denial first, '
      'the ARCHIVE host denial second, then permit remaining IPv4 traffic. '
      'Do not move the visitor to the staff VLAN to get a successful ping. '
      'Save and submit the repaired .pkt. This is an original NetBuilder assignment, not an official certification exam.',
  briefAr:
      'بعد تعديل إعدادات محطة ترحيل افتراضية، تعطّل الاتصال في جزء من الشبكة. '
      'استخدم ملف Packet Tracer التدريبي المرفق دون اتصال، وأبقِ الأجهزة والكابلات والعناوين الثابتة كما هي. '
      'تستخدم شبكة الموظفين VLAN 110 الشبكة ‎192.0.2.0/26‎ والبوابة ‎192.0.2.1‎؛ '
      'وتستخدم شبكة الزوار VLAN 120 الشبكة ‎198.51.100.0/27‎ والبوابة ‎198.51.100.1‎. '
      'خادم ARCHIVE عنوانه ‎203.0.113.10/28‎ خلف BORDER وبوابته ‎203.0.113.1‎. '
      'يجب أن يستطيع الزوار في المبنيين التواصل ضمن شبكتهم، دون إرسال حركة IPv4 إلى شبكة الموظفين أو خادم ARCHIVE، '
      'مع السماح ببقية حركة IPv4. طبّق قائمة التحكم الممتدة المرقمة 174 باتجاه الدخول على المنفذ Gi0/0.120 في BORDER. '
      'ضع قاعدة منع الوصول إلى شبكة الموظفين أولاً، ثم منع الوصول إلى المضيف ARCHIVE، ثم السماح ببقية حركة IPv4. '
      'لا تنقل جهاز الزوار إلى شبكة الموظفين لتحصل على اختبار ping ناجح. احفظ ملف .pkt بعد إصلاحه ثم سلّمه. '
      'هذا تمرين أصلي من NetBuilder، وليس اختبار شهادة رسميًا.',
  outcomesEn: [
    'Both VLANs exist on both switches and cross the saved inter-switch trunk.',
    'The eastern visitor stays on its designated access VLAN.',
    'The visitor gateway keeps its VLAN tag and /27 address; ARCHIVE retains its /28 router interface.',
    'The saved visitor policy uses the required direction and ordered ACL entries.',
  ],
  outcomesAr: [
    'توجد الشبكتان الافتراضيتان على كلا المبدّلين وتعبران الوصلة الجذعية المحفوظة بينهما.',
    'يبقى جهاز الزوار الشرقي على شبكة الوصول المخصصة له.',
    'تحتفظ بوابة الزوار بوسم VLAN وعنوان ‎/27‎، ويحتفظ منفذ الموجّه المتصل بخادم ARCHIVE بعنوان ‎/28‎.',
    'تُحفظ سياسة الزوار في الاتجاه المطلوب وبترتيب القواعد المحدد.',
  ],
  flexibleEn: [
    'An explicit trunk allow-list or a trunk that allows both VLANs by default is accepted.',
    'VLAN names, interface descriptions and the drawing position are not scored.',
  ],
  flexibleAr: [
    'يُقبل تحديد الشبكتين في قائمة السماح على الوصلة الجذعية أو السماح بهما بالإعداد الافتراضي.',
    'لا تدخل أسماء الشبكات الافتراضية أو أوصاف المنافذ أو مواضع الرسم ضمن الدرجات.',
  ],
  notGradedEn: [
    'The rubric scores saved configuration and the observed trunk cable, not live packet delivery or native Packet Tracer opening.',
    'For a separate local simulator check: test VISITOR-W → VISITOR-E and STAFF-W → ARCHIVE as positive controls; then VISITOR-E → STAFF-W and VISITOR-E → ARCHIVE as negative controls.',
    'Network bases use RFC 5737 documentation address blocks; scope is the fictional starter only.',
  ],
  notGradedAr: [
    'تقيّم الدرجات الإعدادات المحفوظة ووصلة الربط التي أمكن قراءتها فقط، وليس وصول الحزم فعليًا أو فتح الملف في Packet Tracer.',
    'للتحقق المنفصل في المحاكي المحلي: اختبر الاتصال من VISITOR-W إلى VISITOR-E ومن STAFF-W إلى ARCHIVE كحالتَي نجاح، ثم من VISITOR-E إلى STAFF-W ومن VISITOR-E إلى ARCHIVE كحالتَي منع.',
    'العناوين من نطاقات التوثيق وفق RFC 5737؛ يقتصر التدريب على الشبكة الافتراضية المرفقة.',
  ],
  examTopics:
      '802.1Q, subnet masks, first-match ACLs, and troubleshooting evidence',
  practiceCheckpoints: [
    'Trace the failed path by physical link, endpoint VLAN, router subinterface and policy.',
    'Keep one allowed and one denied traffic test separate from saved-file inspection.',
  ],
  rubricVersion: 1,
  objectives: [
    LabObjective(
      id: 'recovery-trunk',
      points: 20,
      type: LabRequirementType.trunkCarries,
      params: {
        'vlans': [110, 120],
      },
      title: 'Both VLANs cross the inter-switch trunk',
      titleAr: 'عبور الشبكتين الافتراضيتين للوصلة الجذعية',
      expected:
          'The observed OPS-WEST ↔ OPS-EAST link carries VLANs 110 and 120 at both ends.',
      expectedAr:
          'تحمل الوصلة بين OPS-WEST وOPS-EAST الشبكتين VLAN 110 وVLAN 120 عند كلا الطرفين.',
      lookHere:
          'Check the connected interfaces with show interfaces trunk on both switches.',
      lookHereAr:
          'افحص المنفذين المتصلين عبر show interfaces trunk على كلا المبدّلين.',
    ),
    LabObjective(
      id: 'recovery-east-visitor',
      points: 15,
      type: LabRequirementType.savedCommands,
      params: {
        'device': 'OPS-EAST',
        'interface': 'FastEthernet0/2',
        'commands': ['switchport mode access', 'switchport access vlan 120'],
      },
      title: 'East visitor port maps to VLAN 120',
      titleAr: 'ربط منفذ الزائر الشرقي بشبكة VLAN 120',
      expected: 'The saved access port connected to VISITOR-E uses VLAN 120.',
      expectedAr: 'يستخدم منفذ الوصول المتصل بجهاز VISITOR-E شبكة VLAN 120.',
      lookHere: 'Inspect the saved settings on OPS-EAST Fa0/2.',
      lookHereAr: 'افحص إعدادات المنفذ Fa0/2 المحفوظة على OPS-EAST.',
    ),
    LabObjective(
      id: 'recovery-staff-vlan',
      points: 8,
      type: LabRequirementType.vlanDefined,
      params: {'vlan': 110, 'minimum': 2},
      title: 'Staff VLAN exists on both switches',
      titleAr: 'تعريف شبكة الموظفين على المبدّلين',
      expected:
          'VLAN 110 is declared on both switches, not only referenced by a port.',
      expectedAr:
          'تُعرَّف VLAN 110 على كلا المبدّلين ولا يكفي ذكرها ضمن إعدادات أحد المنافذ.',
      lookHere: 'Check the saved VLAN database on both switches.',
      lookHereAr: 'افحص قاعدة بيانات VLAN المحفوظة على كلا المبدّلين.',
    ),
    LabObjective(
      id: 'recovery-visitor-vlan',
      points: 7,
      type: LabRequirementType.vlanDefined,
      params: {'vlan': 120, 'minimum': 2},
      title: 'Visitor VLAN exists on both switches',
      titleAr: 'تعريف شبكة الزوار على المبدّلين',
      expected:
          'VLAN 120 is declared on both switches, not only referenced by a port.',
      expectedAr:
          'تُعرَّف VLAN 120 على كلا المبدّلين ولا يكفي ذكرها ضمن إعدادات أحد المنافذ.',
      lookHere: 'Check the saved VLAN database on both switches.',
      lookHereAr: 'افحص قاعدة بيانات VLAN المحفوظة على كلا المبدّلين.',
    ),
    LabObjective(
      id: 'recovery-gateway',
      points: 15,
      type: LabRequirementType.savedCommands,
      params: {
        'device': 'BORDER',
        'interface': 'GigabitEthernet0/0.120',
        'commands': [
          'encapsulation dot1q 120',
          'ip address 198.51.100.1 255.255.255.224',
        ],
      },
      title: 'Tagged visitor gateway keeps its /27',
      titleAr: 'الحفاظ على وسم بوابة الزوار وقناع ‎/27‎',
      expected:
          'The visitor subinterface is tagged 120 and keeps 198.51.100.1/27.',
      expectedAr:
          'يحمل المنفذ الفرعي للزوار الوسم 120 ويحتفظ بالعنوان ‎198.51.100.1/27‎.',
      lookHere:
          'Check the saved subinterface stanza, not only the router name or the topology.',
      lookHereAr:
          'افحص مقطع إعدادات المنفذ الفرعي المحفوظ، وليس اسم الموجّه أو الرسم فقط.',
    ),
    LabObjective(
      id: 'recovery-acl-direction',
      points: 10,
      type: LabRequirementType.savedCommands,
      params: {
        'device': 'BORDER',
        'interface': 'GigabitEthernet0/0.120',
        'prefix': 'ip access-group ',
        'commands': ['ip access-group 174 in'],
      },
      title: 'Visitor ACL binds inbound on the visitor gateway',
      titleAr: 'تطبيق قائمة الزوار باتجاه الدخول على بوابتهم',
      expected:
          'The saved visitor gateway binds ACL 174 inbound, not outbound.',
      expectedAr: 'تطبّق بوابة الزوار القائمة 174 باتجاه الدخول لا الخروج.',
      lookHere: 'Read the applied ACL direction on BORDER Gi0/0.120.',
      lookHereAr: 'اقرأ اتجاه تطبيق القائمة على المنفذ Gi0/0.120 في BORDER.',
    ),
    LabObjective(
      id: 'recovery-acl-order',
      points: 20,
      type: LabRequirementType.savedCommands,
      params: {
        'device': 'BORDER',
        'prefix': 'access-list 174 ',
        'commands': [_denyStaff, _denyArchive, _permitOther],
      },
      title: 'Explicit denials come before the broad permit',
      titleAr: 'ترتيب قاعدتَي المنع قبل قاعدة السماح العامة',
      expected:
          'ACL 174 denies visitor-sourced IPv4 to staff first, then ARCHIVE, then permits remaining traffic. No earlier broad permission masks those denials.',
      expectedAr:
          'تمنع القائمة 174 حركة IPv4 الصادرة من الزوار إلى الموظفين أولاً، ثم إلى ARCHIVE، وتسمح بالباقي. لا تتقدم قاعدة سماح عامة على قاعدتَي المنع.',
      lookHere: 'Inspect the complete numbered ACL 174 in saved order.',
      lookHereAr: 'راجع قائمة التحكم المرقمة 174 بالكامل وفق ترتيبها المحفوظ.',
    ),
    LabObjective(
      id: 'recovery-archive-gateway',
      points: 5,
      type: LabRequirementType.interfaceAddress,
      params: {
        'node': 'BORDER',
        'iface': 'GigabitEthernet0/1',
        'address': '203.0.113.1/28',
        'deviceType': 'router',
      },
      title: 'Archive gateway retains its /28',
      titleAr: 'الحفاظ على بوابة الأرشيف وقناع ‎/28‎',
      expected:
          'The separate router interface connected to ARCHIVE keeps 203.0.113.1/28.',
      expectedAr:
          'يحتفظ منفذ الموجّه المنفصل المتصل بـARCHIVE بالعنوان ‎203.0.113.1/28‎.',
      lookHere: 'Check the saved address and prefix on BORDER Gi0/1.',
      lookHereAr:
          'تحقق من العنوان والقناع المحفوظين على المنفذ Gi0/1 في BORDER.',
    ),
  ],
);
