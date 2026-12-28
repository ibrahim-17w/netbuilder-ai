import 'network_study_entry.dart';

const List<NetworkStudyEntry> networkStudyDiagnosticsFollowthrough = [
  NetworkStudyEntry(
    id: 'campus-single-trunk-return-path',
    title: 'Inter-VLAN routing sends a packet back over the same trunk',
    titleAr: 'عودة الحزمة عبر الوصلة الجذعية نفسها بين شبكتين افتراضيتين',
    aliases: [
      'router on a stick need the frame to go back through the same trunk between two endpoints in different VLANs',
      'router on a stick same uplink return path between two access ports',
      'لماذا تعود الحزمة عبر الوصلة الجذعية نفسها بين جهازين على شبكتي VLAN',
    ],
    english:
        'Two clients on one switch but in different VLANs cannot use ordinary layer-2 forwarding to reach each other. The source sends the packet to its router gateway. With router-on-a-stick, the router receives it through the source-VLAN subinterface and sends a new frame across the same physical trunk from the destination-VLAN subinterface. A shortest cable path that skips the router is not proof of reachability.',
    arabic:
        'وجود الجهازين على المبدّل نفسه لا يكفي إذا كانا على شبكتي VLAN مختلفتين. يرسل المصدر الحزمة إلى البوابة، فيستقبلها الموجّه على واجهة الشبكة المصدر الفرعية ويعيد تغليفها على واجهة الشبكة الوجهة الفرعية. يمر الإطار الجديد على الكابل الجذعي نفسه. أقصر مسار مرسوم يتخطى الموجّه ليس دليلاً على إمكانية الاتصال.',
    sourceLabel:
        'Cisco Support 14976 — Configure Inter VLAN Routing with the Use of an External Router',
  ),
  NetworkStudyEntry(
    id: 'sim-saved-path-vs-runtime-icmp',
    title: 'Saved Packet Tracer path evidence versus an actual simulator ping',
    titleAr: 'الفرق بين مسار الملف المحفوظ واختبار الاتصال في المحاكي',
    aliases: [
      'distinguish saved configuration path analysis from actual Packet Tracer ping',
      'offline predicted reachability vs running ICMP in Packet Tracer',
      'أميّز بين نتيجة محاكاة مسار الحزمة وبين اختبار ping حقيقي داخل Packet Tracer',
      'مسار الملف المحفوظ مقارنة باختبار ping داخل Packet Tracer',
    ],
    english:
        'A saved-file path check reasons from the recorded topology and configuration; it never sends an ICMP echo. In Packet Tracer, run a ping or inspect the echo and reply events in Simulation Mode. Model inference, observed simulator runtime traffic and a live physical-network result are three separate levels of evidence. Do not use one as proof of another.',
    arabic:
        'يفحص تحليل الملف المحفوظ التوصيلات والإعدادات المسجلة، ولا يرسل أي طلب ICMP. في Packet Tracer نفّذ ping أو راقب أحداث الطلب والرد في وضع المحاكاة. الاستنتاج من الملف وحركة المحاكي وحركة شبكة حقيقية ثلاثة أنواع مختلفة من الأدلة، ولا يُثبت أحدها الآخر.',
    sourceLabel:
        'Cisco Networking Academy — Packet Tracer TCP and UDP Communications and Simulation Panel',
  ),
];
