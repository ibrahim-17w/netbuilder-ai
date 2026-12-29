import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum DiagnosticTemplate {
  interfaceCounters,
  dhcpIncident,
  junosOptics,
  dnsAliases,
  ospfPair,
  plannedLink,
  scopedReview,
  bgpExport,
  qosCounters,
  natReturn,
  ipv6RaDhcp,
  wifiRoam,
  timeline;

  String label(bool ar) => switch (this) {
    interfaceCounters => ar ? 'عدادات واجهة Cisco' : 'Cisco interface counters',
    dhcpIncident => ar ? 'متابعة حادثة DHCP' : 'DHCP incident follow-up',
    junosOptics => ar ? 'قراءات بصريات Junos' : 'Junos optics readings',
    dnsAliases => ar ? 'سلسلة أسماء DNS' : 'DNS alias chain',
    ospfPair => ar ? 'مقارنة طرفي OSPF' : 'Compare OSPF neighbors',
    plannedLink => ar ? 'مقارنة وصلة مخططة' : 'Compare a planned link',
    scopedReview => ar ? 'راجع الأدلة المرتبطة' : 'Review related evidence',
    bgpExport => ar ? 'راجع تصدير مسار BGP' : 'Review BGP route export',
    qosCounters => ar ? 'قارن عدادات QoS' : 'Compare QoS counters',
    natReturn => ar ? 'راجع رد NAT' : 'Review NAT return evidence',
    ipv6RaDhcp =>
      ar ? 'راجع إعلانات IPv6 وDHCPv6' : 'Review IPv6 RA and DHCPv6',
    wifiRoam =>
      ar ? 'راجع انتقال اتصال Wi-Fi' : 'Review Wi-Fi roaming evidence',
    timeline => ar ? 'الخط الزمني للحادثة' : 'Incident timeline',
  };

  String detail(bool ar) => switch (this) {
    interfaceCounters =>
      ar
          ? 'ألصق لقطتين للمنفذ نفسه مع الفاصل الزمني.'
          : 'Paste two show interfaces captures for the same port.',
    dhcpIncident =>
      ar
          ? 'طابق العميل والمعاملة والمسار قبل جمع الأدلة.'
          : 'Carry evidence forward only for the same transaction and path.',
    junosOptics =>
      ar
          ? 'ألصق نتيجة واحدة متضمنة القنوات والعتبات.'
          : 'Paste one optics output with lane readings and module thresholds.',
    dnsAliases =>
      ar
          ? 'ألصق نتيجتي dig من المحلّل والسياق نفسيهما.'
          : 'Paste two dig captures from the same resolver and view.',
    ospfPair =>
      ar
          ? 'أدخل بيانات الواجهة والجار من الموجّهين.'
          : 'Enter each router’s interface and matching neighbor evidence.',
    plannedLink =>
      ar
          ? 'افتح المخطط واحصل على نتيجة من كل طرف.'
          : 'Open the saved plan and paste one CDP/LLDP capture per endpoint.',
    scopedReview =>
      ar
          ? 'استخدم نفس معاملة DHCP وVLAN وVRF. ألصق اللقطات المتزامنة واحذف مقاطع الأدلة التي لا تملكها.'
          : 'Use one DHCP exchange, VLAN and VRF. Add captures from the same two-minute window; omit blocks you do not have.',
    bgpExport =>
      ar
          ? 'ألصق ربط القائمة الصادرة بالجار وقواعدها المرقمة. لا يتحقق هذا الفحص من الإعلان الفعلي.'
          : 'Paste the peer outbound prefix-list binding and all numbered rules. This does not verify actual advertisements.',
    qosCounters =>
      ar
          ? 'ألصق قراءتين من المنفذ والفئة نفسيهما. لا تؤكد استمرارية العدادات إن لم تتحقق منها.'
          : 'Paste two snapshots of the same port and class. Confirm counter continuity only when independently verified.',
    natReturn =>
      ar
          ? 'استخدم تدفقًا واحدًا وجدول ترجمة كاملًا من الجهاز والسياق نفسيهما.'
          : 'Use one flow and a complete NAT table from the same router and routing context.',
    ipv6RaDhcp =>
      ar
          ? 'استخدم نافذة التقاط واحدة وواجهة مضيف واحدة. لا تؤكد صحة الإعلان إن لم تتحقق منها.'
          : 'Use one host interface and one observation window. Confirm RA validation only if checked.',
    wifiRoam =>
      ar
          ? 'استخدم أحداث اتصال العميل من الجلسة والواجهة نفسيهما. لا يثبت هذا الفحص مدة انقطاع البيانات.'
          : 'Paste client connection events from the same interface and session. This does not measure traffic downtime.',
    timeline =>
      ar
          ? 'اذكر الانحراف وعدم اليقين، أو اكتب unknown.'
          : 'Include clock offset and uncertainty, or mark them unknown.',
  };

  String get draft => switch (this) {
    interfaceCounters =>
      '''
Raw interface counters:
Elapsed seconds: <seconds>
Before epoch: unknown
After epoch: unknown
<paste first named IOS show interfaces output>
<paste second named IOS show interfaces output>''',
    dhcpIncident =>
      '''
DHCP incident: <incident-id> transaction=<client-and-exchange-id> path=<device/interface/VLAN> at=<YYYY-MM-DDTHH:MM:SSZ>
Trunk: unknown
Selected pool: unknown
Server view: unknown''',
    junosOptics =>
      '''
Read Junos optics:
<paste one show interfaces diagnostics optics output>''',
    dnsAliases =>
      '''
DNS alias trace:
View: <resolver-view>
At: <YYYY-MM-DDTHH:MM:SSZ>
<paste first dig output>
View: <same-resolver-view>
At: <YYYY-MM-DDTHH:MM:SSZ>
<paste second dig output>''',
    ospfPair =>
      '''
OSPF adjacency pair
Link: <device> <port> <-> <device> <port>
Window: <same capture only if verified>
<device-a> <port-a> interface: vrf=<vrf> pid=<pid> rid=<id-a> ip=<ip-a> area=<area> net=<type> role=<role> hello=<sec> dead=<sec>
<device-b> <port-b> interface: vrf=<vrf> pid=<pid> rid=<id-b> ip=<ip-b> area=<area> net=<type> role=<role> hello=<sec> dead=<sec>
<device-a> <port-a> neighbor: vrf=<vrf> pid=<pid> rid=<id-b> ip=<ip-b> state=<state>
<device-b> <port-b> neighbor: vrf=<vrf> pid=<pid> rid=<id-a> ip=<ip-a> state=<state>''',
    plannedLink =>
      '''
Compare planned link:
<paste device-labeled show cdp or lldp neighbors output from first side>
<paste device-labeled show cdp or lldp neighbors output from second side>''',
    scopedReview =>
      '''Evidence review: xid=<hex-xid> chaddr=<client-mac> relay=<relay-device> giaddr=<relay-ip> server=<DHCP-server-name> server-ip=<server-ip> return=<server-gateway> vlan=<vlan> vrf=<VRF> link=<switch-a>:<port-a>,<switch-b>:<port-b> at=<YYYY-MM-DDTHH:MM:SSZ>
Evidence relay-a: relay device=<relay-device> vlan=<vlan> vrf=<VRF> at=<UTC> platform=other version=unknown
<paste DHCPv4 client-link and server-link sections with DISCOVER/OFFER rows>
Evidence pool-a: pool device=<DHCP-server-name> vlan=<vlan> vrf=<VRF> at=<UTC> platform=other version=unknown
<paste DHCP capacity sections; include selection, relay address, and same-time inventory>
Evidence trunk-a: trunk device=<switch-a> vlan=<vlan> vrf=<VRF> at=<UTC> platform=ios version=<version>
<paste VLAN, Link, and named show interfaces trunk output from both switches>
Evidence return-a: return device=<server-gateway> vlan=<vlan> vrf=<VRF> at=<UTC> platform=ios version=<version>
<paste Flow VRF declaration then both address-specific show ip route vrf lookups>''',
    bgpExport =>
      '''
BGP export review: peer=<IPv4-peer> prefix=<IPv4-route-prefix>
neighbor <IPv4-peer> prefix-list <name> out
<paste all numbered ip prefix-list rules from the same IPv4 unicast configuration>''',
    qosCounters =>
      '''
QoS counter evidence:
Class: <class-name>
Continuity: unknown
Capture A: <DEVICE> <YYYY-MM-DDTHH:MM:SSZ>
<paste IOS XE show policy-map interface output>
Capture B: <same-DEVICE> <YYYY-MM-DDTHH:MM:SSZ>
<paste the same interface and policy again>''',
    natReturn =>
      '''
NAT return review: <router> network=<scope> vrf=<VRF-or-global> at=<UTC>
Inside flow: <tcp-or-udp> <inside-local-IP:port> -> <outside-local-IP:port> at=<UTC>
NAT table: network=<same-scope> at=<UTC>
<paste complete named router#show ip nat translations table and use vrf clause if needed>''',
    ipv6RaDhcp =>
      '''
IPv6 RA DHCP evidence:
Observer: <host> <interface>
Window: <seconds>s
RA t=<seconds>s source=<IPv6> hop=<limit> code=<code> validation=unknown lifetime=<seconds>s m=<0-or-1> o=<0-or-1>
DHCPv6 Reply: unknown
Default route: unknown''',
    wifiRoam =>
      '''
Wi-Fi roam review: client=<name> interface=<wlan> session=<daemon-run-id> profile=<numeric-id> at=<UTC>
<UTC> <name>/<wlan> session=<same-daemon-run-id> <original CTRL-EVENT-CONNECTED>
<UTC> <name>/<wlan> session=<same-daemon-run-id> <original next CTRL-EVENT-CONNECTED>''',
    timeline =>
      '''
Incident timeline:
event A <device> <YYYY-MM-DDTHH:MM:SSZ> <event-kind> offset=unknown uncertainty=unknown
event B <device> <YYYY-MM-DDTHH:MM:SSZ> <event-kind> offset=unknown uncertainty=unknown''',
  };
}

/// Produces draft text only. No sending, lookup, network requests, or plan edits.
Future<String?> showDiagnosticTemplates(
  BuildContext context, {
  required bool allowInsert,
  required bool arabic,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) =>
      _DiagnosticTemplatesSheet(allowInsert: allowInsert, arabic: arabic),
);

class _DiagnosticTemplatesSheet extends StatefulWidget {
  const _DiagnosticTemplatesSheet({
    required this.allowInsert,
    required this.arabic,
  });
  final bool allowInsert, arabic;

  @override
  State<_DiagnosticTemplatesSheet> createState() =>
      _DiagnosticTemplatesSheetState();
}

class _DiagnosticTemplatesSheetState extends State<_DiagnosticTemplatesSheet> {
  DiagnosticTemplate? _selected;
  bool _copied = false;

  String _say(String en, String ar) => widget.arabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final choice = _selected;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .78,
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
          shrinkWrap: true,
          children: [
            Text(
              _say('Diagnostic templates', 'قوالب التشخيص'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              _say(
                'Replace the placeholders with your observations. Templates never send a message by themselves.',
                'استبدل الحقول المؤقتة بمشاهداتك. لا ترسل القوالب أي رسالة تلقائياً.',
              ),
            ),
            if (choice == null)
              for (final template in DiagnosticTemplate.values)
                ListTile(
                  key: ValueKey('diagnostic-template-${template.name}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(template.label(widget.arabic)),
                  subtitle: Text(template.detail(widget.arabic)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => setState(() {
                    _selected = template;
                    _copied = false;
                  }),
                )
            else ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.arrow_back),
                title: Text(choice.label(widget.arabic)),
                onTap: () => setState(() => _selected = null),
              ),
              SelectableText(
                choice.draft,
                key: const ValueKey('diagnostic-template-preview'),
              ),
              if (!widget.allowInsert)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _say(
                      'Copy this template to keep your existing draft unchanged.',
                      'انسخ القالب للإبقاء على مسودتك الحالية دون تغيير.',
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () async {
                      try {
                        await Clipboard.setData(
                          ClipboardData(text: choice.draft),
                        );
                        if (mounted && _selected == choice) {
                          setState(() => _copied = true);
                        }
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                            SnackBar(
                              content: Text(
                                _say(
                                  'Clipboard unavailable. Select the text to copy it.',
                                  'الحافظة غير متاحة. حدد النص لنسخه.',
                                ),
                              ),
                            ),
                          );
                        }
                      }
                    },
                    child: Text(
                      _copied
                          ? _say('Copied', 'تم النسخ')
                          : _say('Copy template', 'نسخ القالب'),
                    ),
                  ),
                  if (widget.allowInsert)
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(choice.draft),
                      child: Text(
                        _say('Insert into draft', 'إدراج في المسودة'),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
