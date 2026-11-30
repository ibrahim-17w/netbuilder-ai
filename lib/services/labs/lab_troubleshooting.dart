import 'graded_lab_catalog.dart';

/// Practice scenarios whose saved objectives and runtime checks are known.
class LabTroubleshootingGuide {
  final String labId;
  final String title;
  final String titleAr;
  final String symptom;
  final String symptomAr;
  final List<String> checks;
  final List<String> checksAr;

  const LabTroubleshootingGuide({
    required this.labId,
    required this.title,
    required this.titleAr,
    required this.symptom,
    required this.symptomAr,
    required this.checks,
    required this.checksAr,
  });

  GradedLab get lab => GradedLabCatalog.byId(labId)!;

  static const all = [
    LabTroubleshootingGuide(
      labId: 'labs-trunk-repair',
      title: 'Restore guest VLAN connectivity',
      titleAr: 'استعد اتصال شبكة الضيوف',
      symptom:
          'The two guest PCs cannot reach each other across the trunk. Staff connectivity should stay up.',
      symptomAr:
          'لا يمكن لجهازي الضيوف الاتصال عبر الوصلة. يجب أن يبقى اتصال الموظفين فعالاً.',
      checks: [
        'Run show interfaces trunk on both switches. Check VLANs 10 and 20 in the allowed and forwarding sections.',
        'From PC-GUEST-2, ping PC-GUEST-1 at 192.168.20.11 before and after the change. From PC-STAFF-2, ping 192.168.10.11 to check staff connectivity.',
      ],
      checksAr: [
        'نفّذ show interfaces trunk على السويتشين وتحقق من VLAN 10 و20 في قسمي السماح والتمرير.',
        'اختبر الوصول من PC-GUEST-2 إلى 192.168.20.11 قبل الإصلاح وبعده. اختبر أيضاً الوصول من PC-STAFF-2 إلى 192.168.10.11.',
      ],
    ),
    LabTroubleshootingGuide(
      labId: 'labs-dhcp-relay-build',
      title: 'Restore a branch DHCP lease',
      titleAr: 'استعد إيجار DHCP في الفرع',
      symptom:
          'The branch PC is set to DHCP, but it cannot obtain an address from the central server.',
      symptomAr:
          'جهاز الفرع مضبوط على DHCP لكنه لا يحصل على عنوان من الخادم المركزي.',
      checks: [
        'Check the client-facing interface on R1 for the helper address. Check the server pool for 192.168.60.0/24.',
        'Renew the client lease in Packet Tracer. Confirm it receives a 192.168.60.x address and gateway 192.168.60.1, then ping the gateway.',
      ],
      checksAr: [
        'تحقق من عنوان الترحيل على واجهة R1 المواجهة للعميل، ثم من نطاق 192.168.60.0/24 في الخادم.',
        'جدّد الإيجار داخل Packet Tracer وتحقق من العنوان والبوابة 192.168.60.1، ثم اختبر الوصول إليها.',
      ],
    ),
    LabTroubleshootingGuide(
      labId: 'labs-ospf-repair',
      title: 'Restore an OSPF adjacency',
      titleAr: 'استعد تجاور OSPF',
      symptom: 'The routers are cabled, but the branch LAN routes are missing.',
      symptomAr: 'الراوترات موصولة لكن مسارات شبكات الفروع غير موجودة.',
      checks: [
        'Check show ip ospf interface on both ends of the transit link for a matching area.',
        'After repair, look for a FULL neighbor and the remote LAN route. Ping between LAN hosts in Packet Tracer.',
      ],
      checksAr: [
        'نفّذ show ip ospf interface عند طرفي وصلة العبور للتأكد من تطابق المنطقة.',
        'بعد الإصلاح تحقق من حالة FULL ومسار الشبكة البعيدة، ثم اختبر الاتصال بين أجهزة الشبكتين.',
      ],
    ),
  ];

  static LabTroubleshootingGuide? forLab(String id) =>
      all.where((guide) => guide.labId == id).firstOrNull;
}
