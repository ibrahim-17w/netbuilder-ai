import 'lab_grading.dart';

/// Study scaffolding for the training simulator. These examples are a fixed
/// set of read-only console commands; nothing executes or uses saved secrets.
class LabStudyHint {
  final String concept, conceptAr, inspect, inspectAr;
  final String? command;
  const LabStudyHint(
    this.concept,
    this.conceptAr,
    this.inspect,
    this.inspectAr, [
    this.command,
  ]);

  static LabStudyHint forObjective(
    LabObjective objective,
  ) => switch (objective.type) {
    LabRequirementType.vlanDefined ||
    LabRequirementType.accessVlan => const LabStudyHint(
      'A VLAN groups devices into a separate broadcast domain.',
      'تجمع شبكة VLAN الأجهزة في نطاق بث مستقل.',
      'Inspect the switch VLAN table and distinguish a declared VLAN from an access port assignment.',
      'راجع جدول VLAN في المبدّل وميّز بين تعريف الشبكة وتعيين منفذ وصول لها.',
      'show vlan brief',
    ),
    LabRequirementType.trunkCarries => const LabStudyHint(
      'Traffic crosses a trunk only if both ends carry the same required VLAN.',
      'تعبر حركة المرور وصلة Trunk فقط إذا سمح الطرفان بمرور شبكة VLAN المطلوبة.',
      'Inspect the mode and allowed list at both ends of the inter-switch link.',
      'راجع النمط وقائمة الشبكات المسموحة على طرفي الوصلة بين المبدّلين.',
      'show interfaces trunk',
    ),
    LabRequirementType.ospfAllInArea ||
    LabRequirementType.ospfProcesses ||
    LabRequirementType.ospfNetworkArea => const LabStudyHint(
      'OSPF needs an active routing process and consistent area membership on the relevant links.',
      'يحتاج OSPF إلى عملية توجيه نشطة وعضوية متّسقة في المناطق على الوصلات المعنية.',
      'Inspect the interfaces and area shown at each end of the transit link.',
      'راجع الواجهات والمنطقة على كل طرف من الوصلة العابرة.',
      'show ip ospf interface brief',
    ),
    LabRequirementType.dhcpPool ||
    LabRequirementType.dhcpRelay ||
    LabRequirementType.hostsDhcp => const LabStudyHint(
      'Automatic addressing needs a matching pool and a way for client requests to reach it.',
      'تحتاج العنونة التلقائية إلى نطاق مطابق وطريق لوصول طلبات العملاء.',
      'Inspect the provider pool and, when there is a router in between, the relay and client settings.',
      'راجع نطاق المزوّد وإعدادات الترحيل والعميل إذا وُجد موجّه وسيط.',
      'show ip dhcp pool',
    ),
    LabRequirementType.transitAddressed ||
    LabRequirementType.lanAddressed ||
    LabRequirementType.interfaceAddress => const LabStudyHint(
      'An address belongs to a particular interface; both IP and prefix determine the subnet.',
      'ينتمي العنوان إلى واجهة محدّدة، ويحدّد العنوان والبادئة الشبكة الفرعية.',
      'Inspect the intended endpoint and its IPv4 address and mask. A matching address on another device or port is not proof.',
      'راجع الطرف المقصود وعنوان IPv4 والقناع. تطابق العنوان على جهاز أو منفذ آخر ليس دليلاً.',
      'show ip interface brief',
    ),
    LabRequirementType.devicesOfType ||
    LabRequirementType.hostPathToRouter => const LabStudyHint(
      'A routed path begins with physical links and the right device roles.',
      'يبدأ مسار التوجيه بوصلات فعلية وأدوار صحيحة للأجهزة.',
      'Trace the saved links from the endpoints in the diagram. A missing neighbor entry alone does not rule out a cable.',
      'تتبّع الوصلات المحفوظة من الأطراف في المخطّط. غياب أحد الجيران من الجدول لا ينفي وجود كابل.',
      'show cdp neighbors',
    ),
    LabRequirementType.sshConfigured => const LabStudyHint(
      'A saved management setting is separate from a successful login.',
      'إعداد الإدارة المحفوظ يختلف عن نجاح تسجيل الدخول.',
      'Inspect management protocol state in the lab simulator; do not enter real credentials.',
      'راجع حالة بروتوكول الإدارة في محاكي المختبر، دون إدخال بيانات اعتماد حقيقية.',
      'show ip ssh',
    ),
    LabRequirementType.portSecurity => const LabStudyHint(
      'Port security applies to a particular switch port, not the whole network.',
      'يُطبّق أمان المنافذ على منفذ مبدّل محدّد، لا على الشبكة كلها.',
      'Inspect which switch ports report the feature enabled.',
      'راجع منافذ المبدّل التي تظهر الميزة مفعّلة عليها.',
      'show port-security',
    ),
    LabRequirementType.savedCommands => const LabStudyHint(
      'A command in the wrong device or interface context does not meet the objective.',
      'لا يحقق الأمر الهدف إذا ظهر في سياق جهاز أو واجهة خاطئة.',
      'Inspect the named scope without assuming a command on another device applies here.',
      'راجع النطاق المحدّد ولا تفترض أن أمراً على جهاز آخر ينطبق هنا.',
    ),
  };
}
