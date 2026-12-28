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
            Text(
              '${d.sampled ? "Sampled lower bounds: " : ""}${d.cramped} close pairs · ${d.labels} possible label overlaps · ${d.crossings} cable crossings',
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
      appBar: AppBar(title: const Text('Engineering review')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ListTile(
            title: const Text('Plan resource worksheet'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PlanResourceScreen(widget.plan),
              ),
            ),
          ),
          ListTile(
            title: const Text('Preview device configurations'),
            subtitle: const Text('Read-only · copy one device at a time'),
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
                  title: const Text('Staged device configurations'),
                  scrollable: true,
                  content: SizedBox(
                    width: 540,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Target: $target. Commands are modeled in adapter order, not verified on a device. Copy does not apply them. Review sensitive local configuration before sharing.',
                        ),
                        if (target != 'packet-tracer')
                          const Text(
                            'No verified configuration preview for this target.',
                          ),
                        if (limitations.isNotEmpty)
                          const Text(
                            'Unsupported or uncertain items (copy withheld to avoid presenting a complete configuration):',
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
                          const Text(
                            'No per-device IOS configuration was generated.',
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
                                child: const Text('Copy device configuration'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              );
            },
          ),
          ExpansionTile(
            title: const Text('Compare placements'),
            children: [
              Text(
                'Read-only comparison. All ${widget.plan.links.length} links keep their endpoints and ports; the alternatives ignore saved pins for preview only.',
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
            title: const Text('Troubleshoot DHCP → DNS → web'),
            children: [
              const Text(
                'Pick each role separately; they can use different servers. Ping does not prove a lease, DNS reply, or web response. No packets are sent.',
              ),
              for (final role in roles) picker(role),
              TextField(
                controller: hostname,
                decoration: const InputDecoration(
                  labelText: 'Website hostname',
                ),
                onChanged: (_) {
                  if (checked) setState(() => checked = false);
                },
              ),
              FilledButton(
                onPressed: roles.every(selection.containsKey)
                    ? () => setState(() => checked = true)
                    : null,
                child: const Text('Check service chain'),
              ),
              if (nextObservation != null)
                ListTile(
                  title: const Text('Check this first (read-only)'),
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
            title: const Text('Requirement receipt'),
            children: [
              const Text(
                'From this build’s original brief; modeled facts are not native runtime evidence.',
              ),
              if (rows.isEmpty)
                const Text('No attributable requirements were recovered.'),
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
