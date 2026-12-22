import 'package:flutter/material.dart';
import 'plan_reference_review_screen.dart';
import '../models/network_intent.dart';
import '../services/validator_service.dart';
import '../services/topology_reasoner.dart';
import '../widgets/topology_canvas.dart';

typedef ReviewTarget = ({String device, String? port});

/// A read-only preflight. Review an issue before making a change back in Edit.
class PlanHealthReview extends StatefulWidget {
  const PlanHealthReview({
    super.key,
    required this.plan,
    this.packetTracerHardware = true,
  });
  final bool packetTracerHardware;
  final NetworkIntent plan;
  @override
  State<PlanHealthReview> createState() => _ReviewState();
}

class _ReviewState extends State<PlanHealthReview> {
  late final issues = ValidatorService.validate(
    widget.plan,
    target: 'packet-tracer',
    offlineBuild: true,
  ).where((issue) => issue.devices.isNotEmpty).toList();
  int selected = 0;
  late final devices = widget.plan.nodes
      .map((node) => node.name)
      .toSet()
      .toList();
  late String? from = devices.firstOrNull;
  late String? to = devices.length < 2 ? null : devices.last;
  ReachabilityVerdict? explanation;

  Widget _pairCheck(bool ar) {
    String label(String en, String arabic) => ar ? arabic : en;
    Widget choose(
      String key,
      String title,
      String? current,
      ValueChanged<String?> onChanged,
    ) => DropdownButtonFormField<String>(
      key: ValueKey(key),
      initialValue: current,
      isExpanded: true,
      decoration: InputDecoration(labelText: title),
      items: [
        for (final device in devices)
          DropdownMenuItem(value: device, child: Text(device)),
      ],
      onChanged: onChanged,
    );
    final result = explanation;
    final stop = result?.ladder.lastOrNull;
    final command = result?.reachable == true
        ? result?.verifyCommand?.split(' from ').first
        : (stop?.atDevice != null ? stop?.command : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label('Explain a connection', 'شرح الاتصال'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (devices.length < 2)
          Text(label('Add two devices to compare.', 'أضف جهازين للمقارنة.'))
        else ...[
          choose('explain-source', label('Source', 'المصدر'), from, (value) {
            setState(() {
              from = value;
              explanation = null;
            });
          }),
          choose('explain-destination', label('Destination', 'الوجهة'), to, (
            value,
          ) {
            setState(() {
              to = value;
              explanation = null;
            });
          }),
          FilledButton(
            onPressed: from == null || to == null || from == to
                ? null
                : () {
                    setState(
                      () => explanation = TopologyReasoner.explain(
                        plan: widget.plan,
                        from: from!,
                        to: to!,
                        target: 'IPv4 ping',
                      ),
                    );
                  },
            child: Text(label('Explain IPv4 ping', 'شرح اختبار الاتصال IPv4')),
          ),
        ],
        if (result != null && stop != null) ...[
          Text(
            '${result.from} → ${result.to}',
            textDirection: TextDirection.ltr,
          ),
          Text(switch (result.reachable) {
            true => label('Model checks passed', 'نجحت فحوص النموذج'),
            false => label(
              'First failed check: ${stop.check}',
              'أول فحص فاشل: ${stop.check}',
            ),
            null => label(
              'Not enough information in the plan',
              'المعلومات في المخطط غير كافية',
            ),
          }),
          if (result.reachable != true && stop.atDevice != null)
            Text(label('Device: ${stop.atDevice}', 'الجهاز: ${stop.atDevice}')),
          Text(stop.detail),
          if (result.reachable != true && devices.contains(stop.atDevice))
            TextButton.icon(
              onPressed: () => Navigator.pop<ReviewTarget>(context, (
                device: stop.atDevice!,
                port: stop.atPort,
              )),
              icon: const Icon(Icons.settings_ethernet),
              label: Text(
                stop.atPort == null
                    ? label('Inspect device', 'افحص الجهاز')
                    : label('Inspect ${stop.atPort}', 'افحص ${stop.atPort}'),
              ),
            ),
          if (command != null) ...[
            Text(label('Verify in your simulator', 'تحقق داخل المحاكي')),
            Text(
              label(
                'Run on ${result.reachable == true ? result.from : stop.atDevice ?? result.from}',
                'نفّذ على ${result.reachable == true ? result.from : stop.atDevice ?? result.from}',
              ),
            ),
            SelectableText(command, textDirection: TextDirection.ltr),
          ] else if (result.reachable != true)
            Text(
              label(
                'Review the finding in the simulator, then repeat the ping.',
                'راجع المشكلة داخل المحاكي، ثم أعد اختبار الاتصال.',
              ),
            ),
          if (result.ladder.length > 1)
            ExpansionTile(
              title: Text(label('Checks performed', 'الفحوص المنفذة')),
              children: [
                for (final step in result.ladder)
                  ListTile(
                    title: Text(step.check),
                    subtitle: Text(step.detail),
                  ),
              ],
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(
        title: Text(ar ? 'مراجعة الاتصال' : 'Connectivity review'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              ar
                  ? 'فحص محلي لخطة IPv4 السلكية، وليس اختبار اتصال حي.'
                  : 'Offline review of the wired IPv4 plan, not a live connectivity test.',
            ),
            SizedBox(
              height: 220,
              child: TopologyCanvas(
                intent: widget.plan,
                allowNodeDrag: false,
                selectedNodes: issues.isEmpty
                    ? const {}
                    : issues[selected].devices,
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: const Icon(Icons.link_off),
              onPressed: () async {
                final focus = await Navigator.of(context)
                    .push<ReferenceFocusTarget>(
                      MaterialPageRoute(
                        builder: (_) => PlanReferenceReviewScreen(
                          plan: widget.plan,
                          packetTracerHardware: widget.packetTracerHardware,
                        ),
                      ),
                    );
                if (focus != null && context.mounted) {
                  Navigator.pop<ReviewTarget>(context, focus);
                }
              },
              label: Text(
                ar ? 'مراجعة مراجع المخطط' : 'Review plan references',
              ),
            ),
            _pairCheck(ar),
            const Divider(),
            if (issues.isEmpty)
              Text(
                ar
                    ? 'لم تُكتشف مشكلة في فحوص الاتصال المدعومة.'
                    : 'No issue found by these connectivity checks.',
              ),
            for (var i = 0; i < issues.length; i++)
              ListTile(
                selected: i == selected,
                leading: Icon(
                  issues[i].severity == 'error'
                      ? Icons.error_outline
                      : Icons.info_outline,
                ),
                title: Text(issues[i].devices.join(' · ')),
                subtitle: Text(issues[i].message),
                onTap: () => setState(() => selected = i),
              ),
            if (issues.isNotEmpty)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  ar
                      ? 'العودة إلى المخطط للمراجعة'
                      : 'Return to diagram to edit',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
