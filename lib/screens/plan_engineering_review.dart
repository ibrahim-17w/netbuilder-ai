import '../l10n/localized_label.dart';
import 'plan_resource_screen.dart';
import 'package:flutter/material.dart';
import '../services/adapters/packet_tracer_adapter.dart';
import '../services/request_understanding/target_capability_service.dart';
import '../widgets/app_dialogs.dart';
import '../models/network_intent.dart';
import '../services/plan_drawing_audit.dart';
import '../services/offline_service_checks.dart';
import '../services/brief_evidence_review.dart';
import '../widgets/topology_thumbnail.dart';

class PlanEngineeringReview extends StatefulWidget {
  final NetworkIntent plan;
  final String brief, style;
  final String target;
  const PlanEngineeringReview({
    super.key,
    required this.plan,
    required this.brief,
    required this.style,
    this.target = 'packet-tracer',
  });
  @override
  State<PlanEngineeringReview> createState() => _Review();
}

class _Review extends State<PlanEngineeringReview> {
  late final original = PlanDrawingAudit.of(widget.plan, widget.style);
  late final campus = PlanDrawingAudit.of(
    widget.plan,
    'campus',
    keepPins: false,
  );
  late final blocks = PlanDrawingAudit.of(
    widget.plan,
    'site-blocks',
    keepPins: false,
  );
  late final rows = BriefEvidenceReview.check(widget.plan, widget.brief);
  final hostname = TextEditingController();
  final selection = <String, String>{};
  bool checked = false;
  @override
  void dispose() {
    hostname.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final names = widget.plan.nodes.map((n) => n.name).toSet().toList();
    Widget drawing(String title, PlanDrawingAudit d) => Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            SizedBox(
              height: 148,
              child: TopologyThumbnail(
                intent: widget.plan,
                snapshot: d.snapshot,
                showLabels: true,
              ),
            ),
            LocalizedLabel.message(
              '{0}{1} close pairs · {2} possible label overlaps · {3} cable crossings',
              '{0}{1} أزواج متقاربة · {2} تداخلات محتملة للتسميات · {3} تقاطعات للكابلات',
              [
                '${d.sampled ? "Sampled lower bounds: " : ""}',
                '${d.cramped}',
                '${d.labels}',
                '${d.crossings}',
              ],
            ),
          ],
        ),
      ),
    );
    Widget picker(String role) => DropdownButtonFormField<String>(
      key: ValueKey(role),
      isExpanded: true,
      decoration: InputDecoration(labelText: role),
      items: [
        for (final n in names) DropdownMenuItem(value: n, child: Text(n)),
      ],
      onChanged: (v) => setState(() {
        if (v != null) selection[role] = v;
        checked = false;
      }),
    );
    const roles = ['Client', 'DHCP server', 'DNS server', 'Web server'];
    final String? nextObservation = !checked
        ? null
        : (() {
            for (final (service, role, observation) in const [
              (
                OfflineService.dhcp,
                'DHCP server',
                'On the selected simulator client, inspect its IPv4 settings and record whether it uses DHCP or a static address. If it uses DHCP, record its lease and gateway.',
              ),
              (
                OfflineService.dns,
                'DNS server',
                'From the selected simulator client, look up the exact hostname and record the DNS answer.',
              ),
              (
                OfflineService.http,
                'Web server',
                'Open the exact URL in the selected simulator client and record the HTTP result.',
              ),
            ]) {
              final result = checkOfflineService(
                plan: widget.plan,
                source: selection['Client']!,
                target: selection[role]!,
                service: service,
                record: hostname.text,
              );
              if (result.evidence != OfflineEvidence.modeled) {
                return observation;
              }
            }
            return null;
          })();
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedLabel('Engineering review', 'مراجعة هندسية'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ListTile(
            title: const LocalizedLabel(
              'Plan resource worksheet',
              'ورقة موارد المخطط',
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PlanResourceScreen(widget.plan),
              ),
            ),
          ),
          ListTile(
            title: const LocalizedLabel(
              'Preview device configurations',
              'معاينة إعدادات الأجهزة',
            ),
            subtitle: const LocalizedLabel(
              'Read-only · copy one device at a time',
              'للقراءة فقط · انسخ جهازًا واحدًا في كل مرة',
            ),
            onTap: () {
              final target = TargetCapabilityService.canonicalTarget(
                widget.target,
              );
              final limitations =
                  TargetCapabilityService.forPlan(
                        widget.plan,
                        target: widget.target,
                      )
                      .where(
                        (c) => !c.model.isSupported || !c.generate.isSupported,
                      )
                      .toList();
              final configs = target == 'packet-tracer' && limitations.isEmpty
                  ? PacketTracerAdapter.deviceConfigs(widget.plan)
                  : <String, String>{};
              showDialog<void>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const LocalizedLabel(
                    'Staged device configurations',
                    'إعدادات الأجهزة المرحلية',
                  ),
                  scrollable: true,
                  content: SizedBox(
                    width: 540,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LocalizedLabel.message(
                          'Target: {0}. Commands are modeled in adapter order, not verified on a device. Copy does not apply them. Review sensitive local configuration before sharing.',
                          'الهدف {0}. تظهر الأوامر وفق ترتيب المحوّل دون التحقق منها على جهاز. لا يطبق النسخ الأوامر. راجع الإعدادات الحساسة قبل المشاركة.',
                          ['$target'],
                        ),
                        if (target != 'packet-tracer')
                          const LocalizedLabel(
                            'No verified configuration preview for this target.',
                            'لا توجد معاينة إعدادات متحقق منها لهذا الهدف.',
                          ),
                        if (limitations.isNotEmpty)
                          const LocalizedLabel(
                            'Unsupported or uncertain items (copy withheld to avoid presenting a complete configuration):',
                            'عناصر غير مدعومة أو غير مؤكدة. عُطّل النسخ لتجنّب عرض الإعدادات كأنها مكتملة.',
                          ),
                        for (final gap in limitations)
                          ListTile(
                            title: Text(gap.feature),
                            subtitle: Text(
                              [
                                if (!gap.model.isSupported) gap.model.reason,
                                if (!gap.generate.isSupported)
                                  gap.generate.reason,
                              ].join(' '),
                            ),
                          ),
                        if (configs.isEmpty &&
                            limitations.isEmpty &&
                            target == 'packet-tracer')
                          const LocalizedLabel(
                            'No per-device IOS configuration was generated.',
                            'لم تُولّد إعدادات IOS لكل جهاز.',
                          ),
                        for (final row in configs.entries)
                          ExpansionTile(
                            title: Text(row.key),
                            children: [
                              SelectableText(
                                row.value,
                                textDirection: TextDirection.ltr,
                              ),
                              TextButton(
                                onPressed: () => copyText(
                                  c,
                                  row.value,
                                  message: 'Device configuration copied',
                                ),
                                child: const LocalizedLabel(
                                  'Copy device configuration',
                                  'نسخ إعدادات الجهاز',
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const LocalizedLabel('Close', 'إغلاق'),
                    ),
                  ],
                ),
              );
            },
          ),
          ExpansionTile(
            title: const LocalizedLabel('Compare placements', 'مقارنة المواضع'),
            children: [
              LocalizedLabel.message(
                'Read-only comparison. All {0} links keep their endpoints and ports; the alternatives ignore saved pins for preview only.',
                'مقارنة للقراءة فقط. تحتفظ الوصلات البالغ عددها {0} بأطرافها ومنافذها. تتجاهل البدائل المواضع المثبتة لأغراض المعاينة فقط.',
                ['${widget.plan.links.length}'],
              ),
              drawing(
                'Current style + saved positions · ${original.pins} saved positions',
                original,
              ),
              drawing('Campus alternative', campus),
              drawing('Site blocks alternative', blocks),
            ],
          ),
          ExpansionTile(
            title: const LocalizedLabel(
              'Troubleshoot DHCP → DNS → web',
              'تشخيص DHCP ثم DNS ثم الويب',
            ),
            children: [
              const LocalizedLabel(
                'Pick each role separately; they can use different servers. Ping does not prove a lease, DNS reply, or web response. No packets are sent.',
                'اختر كل دور بشكل مستقل. يمكن توزيع الأدوار على خوادم مختلفة. لا يثبت اختبار الاتصال تأجير عنوان أو رد DNS أو استجابة الويب. لن تُرسل حزم.',
              ),
              for (final role in roles) picker(role),
              TextField(
                controller: hostname,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Website hostname', 'اسم مضيف الموقع'),
                ),
                onChanged: (_) {
                  if (checked) setState(() => checked = false);
                },
              ),
              FilledButton(
                onPressed: roles.every(selection.containsKey)
                    ? () => setState(() => checked = true)
                    : null,
                child: const LocalizedLabel(
                  'Check service chain',
                  'فحص سلسلة الخدمات',
                ),
              ),
              if (nextObservation != null)
                ListTile(
                  title: const LocalizedLabel(
                    'Check this first (read-only)',
                    'افحص هذا أولًا للقراءة فقط',
                  ),
                  subtitle: Text(nextObservation),
                ),
              if (checked)
                for (final (s, role, next) in const [
                  (
                    OfflineService.dhcp,
                    'DHCP server',
                    'Confirm the client lease, gateway and DNS server in Packet Tracer. Static clients do not need DHCP.',
                  ),
                  (
                    OfflineService.dns,
                    'DNS server',
                    'Look up this hostname from the selected client; check whether the answer matches the intended web host.',
                  ),
                  (
                    OfflineService.http,
                    'Web server',
                    'Open the site by IP, then by hostname in the simulated client browser.',
                  ),
                ])
                  Builder(
                    builder: (_) {
                      final r = checkOfflineService(
                        plan: widget.plan,
                        source: selection['Client']!,
                        target: selection[role]!,
                        service: s,
                        record: hostname.text,
                      );
                      return ListTile(
                        title: Text(
                          '${s.name.toUpperCase()} · ${r.evidence.name}',
                        ),
                        subtitle: Text('${r.detail}\n$next'),
                      );
                    },
                  ),
            ],
          ),
          ExpansionTile(
            title: const LocalizedLabel('Requirement receipt', 'سجل المتطلبات'),
            children: [
              const LocalizedLabel(
                'From this build’s original brief; modeled facts are not native runtime evidence.',
                'من الوصف الأصلي لهذا البناء. لا تثبت بيانات النموذج نتائج التشغيل الفعلي.',
              ),
              if (rows.isEmpty)
                const LocalizedLabel(
                  'No attributable requirements were recovered.',
                  'لم يُعثر على متطلبات يمكن تحديد مصدرها.',
                ),
              for (final r in rows)
                ListTile(
                  title: Text(r.requirement),
                  subtitle: Text(
                    [
                      switch (r.state) {
                        BriefEvidenceState.modeled => 'Modeled',
                        BriefEvidenceState.mismatch => 'Unmet',
                        _ => 'Unverified',
                      },
                      ...r.objects.take(20),
                      if (r.objects.length > 20)
                        '+${r.objects.length - 20} further matching objects',
                    ].join(' · '),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
