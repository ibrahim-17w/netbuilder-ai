import 'package:flutter/material.dart';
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

  Future<void> _create() async {
    final reviewed = proposal;
    if (reviewed == null || busy) return;
    setState(() => busy = true);
    try {
      final branch = await PlanVersionService.saveEditedPlan(
        memory: widget.memory,
        intent: reviewed.detachedPlan(),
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
          Text('Original saved revision ${widget.plan.revision}'),
          if (widget.expansion) ...[
            const Text(
              'Plan a fourth or later department in a detached copy. The current model cannot safely extend logical department wiring, VLAN membership, subnet masks or DHCP relay by guessing.',
            ),
            TextField(
              enabled: !busy,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'New department name',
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
              decoration: const InputDecoration(labelText: 'Requested clients'),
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
              child: const Text('Preview detached expansion'),
            ),
            if (proposal case final p?) ...[
              Text(
                '${p.department}: ${p.clients} requested clients; no new nodes, addresses or cables. Existing topology is copied unchanged as background.',
              ),
              Text(
                'Wired IPv4 planning delta: +${p.clients} endpoint devices, +${p.clients} client IPv4 addresses, +${p.clients} access ports. Actual allocations: none. Switch count is not inferred.',
              ),
              const Text(
                'Next decisions: logical ownership, ports and cable paths, VLAN and subnet allocation, routing and DHCP relay.',
              ),
              FilledButton(
                onPressed: busy ? null : _create,
                child: const Text('Save separate planned project'),
              ),
            ],
            if (message.isNotEmpty) Text(message),
          ] else ...[
            const Text(
              'Read-only check of the saved topology. A modeled switch port is not proof that a wall jack is mapped or usable.',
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
                labelText: 'Target switch port from jack documentation',
              ),
              onChanged: (v) => setState(() => jack = v),
            ),
            if (review != null) ...[
              Text(
                'Address ownership: ${review.addresses.isEmpty ? 'none recorded' : review.addresses.join('; ')}',
              ),
              Text(
                'Current modeled cables: ${review.currentCables.isEmpty ? 'none recorded' : review.currentCables.join('; ')}',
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
              const Text(
                'Before changing anything, verify the physical jack and patch path, intended VLAN, IP or DHCP ownership and policy, then retest after an authorized move.',
              ),
            ],
          ],
        ],
      ),
    );
  }
}
