import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import 'expand_department.dart';
import '../models/network_intent.dart';
import '../services/local_campus_extension.dart';
import '../services/memory_service.dart';
import '../services/plan_version_service.dart';

class LocalCampusExtensionScreen extends StatefulWidget {
  const LocalCampusExtensionScreen({
    super.key,
    required this.plan,
    required this.memory,
    required this.expansion,
  });
  final NetworkIntent plan;
  final MemoryService memory;
  final bool expansion;

  @override
  State<LocalCampusExtensionScreen> createState() => _CampusExtensionState();
}

class _CampusExtensionState extends State<LocalCampusExtensionScreen> {
  String label = '', count = '', jack = '', message = '';
  String? endpoint, target;
  ExpansionProposal? proposal;
  bool busy = false;

  Future<void> _create([NetworkIntent? built]) async {
    final reviewed = proposal;
    if ((reviewed == null && built == null) || busy) return;
    setState(() => busy = true);
    try {
      final branch = await PlanVersionService.saveEditedPlan(
        memory: widget.memory,
        intent:
            built?.copyWith(
              projectName: '${widget.plan.projectName} (expanded)',
            ) ??
            reviewed!.detachedPlan(),
        previous: null,
      );
      if (!mounted) return;
      setState(() {
        message =
            'Saved as a separate planned project: ${branch.projectName}. Open it in Projects. The original was not changed.';
        proposal = null;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => message =
              'Unable to save the separate project. The original was not changed.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _devicePicker(
    String name,
    String? value,
    ValueChanged<String?> change, {
    String? exclude,
  }) {
    final ids = widget.plan.nodes.map((n) => n.name).toList();
    final unique = ids.where(
      (id) => id != exclude && ids.where((n) => n == id).length == 1,
    );
    return DropdownButtonFormField<String>(
      key: ValueKey((name, exclude)),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: name),
      onChanged: change,
      items: [
        for (final id in unique) DropdownMenuItem(value: id, child: Text(id)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final review = endpoint == null || target == null || jack.trim().isEmpty
        ? null
        : reviewRoomMove(widget.plan, endpoint!, target!, jack);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.expansion ? 'Expansion branch' : 'Room-move checklist',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          LocalizedLabel.message(
            'Original saved revision {0}',
            'النسخة الأصلية المحفوظة {0}',
            ['${widget.plan.revision}'],
          ),
          if (widget.expansion) ...[
            if (widget.plan.nodes.any((n) => n.type == 'router'))
              FilledButton.icon(
                icon: const Icon(Icons.add_business),
                label: Text(
                  Localizations.localeOf(context).languageCode == 'ar'
                      ? 'بناء التوسعة كمشروع جديد'
                      : 'Build expansion as a new project',
                ),
                onPressed: busy
                    ? null
                    : () async {
                        final built = await expandDepartment(
                          context,
                          widget.plan,
                          name: label,
                          count: count,
                        );
                        if (mounted && built != null) await _create(built);
                      },
              ),
            const LocalizedLabel(
              'Estimate demand only in a separate copy below.',
              'قدّر الطلب في نسخة مستقلة أدناه فقط.',
            ),
            TextField(
              enabled: !busy,
              maxLength: 40,
              decoration: const InputDecoration(
                label: LocalizedLabel(
                  'New department name',
                  'اسم القسم الجديد',
                ),
              ),
              onChanged: (v) => setState(() {
                label = v;
                proposal = null;
              }),
            ),
            TextField(
              enabled: !busy,
              maxLength: 3,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                label: LocalizedLabel(
                  'Requested clients',
                  'العدد المطلوب للعملاء',
                ),
              ),
              onChanged: (v) => setState(() {
                count = v;
                proposal = null;
              }),
            ),
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      proposal = ExpansionProposal.prepare(
                        widget.plan,
                        label,
                        count,
                      );
                      message = proposal == null
                          ? 'Enter a new department name and 1–500 clients.'
                          : '';
                    }),
              child: const LocalizedLabel(
                'Preview detached expansion',
                'معاينة التوسعة المستقلة',
              ),
            ),
            if (proposal case final p?) ...[
              LocalizedLabel.message(
                '{0}: {1} requested clients; no new nodes, addresses or cables. Existing topology is copied unchanged as background.',
                '{0} — عدد العملاء المطلوب {1}. نُسخ المخطط الحالي كما هو خلفيةً دون إضافة أجهزة أو عناوين أو كابلات.',
                ['${p.department}', '${p.clients}'],
              ),
              LocalizedLabel.message(
                'Wired IPv4 planning delta: +{0} endpoint devices, +{1} client IPv4 addresses, +{2} access ports. Actual allocations: none. Switch count is not inferred.',
                'التوسع المخطط للشبكة السلكية يتطلب إضافة {0} أجهزة طرفية و{1} عناوين IPv4 و{2} منافذ وصول. لم تُخصّص موارد ولم يُقدّر عدد المبدّلات.',
                ['${p.clients}', '${p.clients}', '${p.clients}'],
              ),
              const LocalizedLabel(
                'Next decisions: logical ownership, ports and cable paths, VLAN and subnet allocation, routing and DHCP relay.',
                'حدّد تبعية الأجهزة والمنافذ ومسارات الكابلات وتوزيع شبكات VLAN والشبكات الفرعية والتوجيه وترحيل DHCP.',
              ),
              FilledButton(
                onPressed: busy ? null : _create,
                child: const LocalizedLabel(
                  'Save separate planned project',
                  'حفظ المشروع المخطط بشكل مستقل',
                ),
              ),
            ],
            if (message.isNotEmpty) Text(message),
          ] else ...[
            const LocalizedLabel(
              'Read-only check of the saved topology. A modeled switch port is not proof that a wall jack is mapped or usable.',
              'فحص للقراءة فقط للشبكة المحفوظة. وجود منفذ في النموذج لا يؤكد توصيل مقبس الحائط أو صلاحيته.',
            ),
            _devicePicker(
              'Endpoint to move',
              endpoint,
              (v) => setState(() {
                endpoint = v;
                if (target == v) target = null;
              }),
            ),
            _devicePicker(
              'Target switch or supporting device',
              target,
              (v) => setState(() => target = v),
              exclude: endpoint,
            ),
            TextField(
              maxLength: 80,
              decoration: const InputDecoration(
                label: LocalizedLabel(
                  'Target switch port from jack documentation',
                  'منفذ المبدّل حسب توثيق المقبس',
                ),
              ),
              onChanged: (v) => setState(() => jack = v),
            ),
            if (review != null) ...[
              LocalizedLabel.message(
                'Address ownership: {0}',
                'ملكية العناوين — {0}',
                [
                  '${review.addresses.isEmpty ? 'none recorded' : review.addresses.join('; ')}',
                ],
              ),
              LocalizedLabel.message(
                'Current modeled cables: {0}',
                'الكابلات الحالية في النموذج — {0}',
                [
                  '${review.currentCables.isEmpty ? 'none recorded' : review.currentCables.join('; ')}',
                ],
              ),
              if (review.targetCables.isNotEmpty)
                Text(
                  '${review.alreadyThere ? 'Existing connection' : 'Modeled port conflict'}: ${review.targetCables.join('; ')}',
                )
              else
                Text(
                  review.knownJack
                      ? 'No modeled cable on this port. Physical vacancy is unverified.'
                      : 'This port is not established by the plan. Confirm the jack map and port.',
                ),
              const LocalizedLabel(
                'Before changing anything, verify the physical jack and patch path, intended VLAN, IP or DHCP ownership and policy, then retest after an authorized move.',
                'قبل التعديل تحقّق من المقبس ومسار التوصيل وشبكة VLAN المقصودة ومسؤولية تخصيص IP أو DHCP والسياسة، ثم أعد الاختبار بعد النقل المصرّح به.',
              ),
            ],
          ],
        ],
      ),
    );
  }
}
