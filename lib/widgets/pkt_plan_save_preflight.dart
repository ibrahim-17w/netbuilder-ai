import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/request_understanding/target_capability_service.dart';
import '../services/validator_service.dart';

/// Local, plan-level preflight only. No exporter, live device or file is run.
List<String> pktPlanSaveMismatches(NetworkIntent plan, String? target) {
  if (target == null ||
      TargetCapabilityService.canonicalTarget(target) != 'packet-tracer') {
    return const [];
  }
  final common = ValidatorService.validate(
    plan,
    target: 'gns3',
  ).where((issue) => issue.blocks).map((issue) => issue.message).toSet();
  return {
    for (final issue in ValidatorService.validate(
      plan,
      target: 'packet-tracer',
      offlineBuild: true,
    ))
      if (issue.blocks && !common.contains(issue.message)) issue.message,
    for (final capability in TargetCapabilityService.forPlan(
      plan,
      target: 'packet-tracer',
    ))
      for (final phase in [capability.model, capability.generate])
        if (phase.status == TargetSupportStatus.unsupported) phase.reason,
  }.toList(growable: false);
}

class PktPlanSaveMismatchNotice extends StatelessWidget {
  const PktPlanSaveMismatchNotice({super.key, required this.reasons});

  final List<String> reasons;

  @override
  Widget build(BuildContext context) {
    if (reasons.isEmpty) return const SizedBox.shrink();
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            rtl
                ? 'يمكن حفظ المخطط محليًا، لكن هذه الأسباب تمنع إنشاء ملف .pkt مطابق. لن يتغير أي ملف محفوظ.'
                : 'You can save this local plan, but these issues prevent a matching .pkt. Saving does not change any existing file.',
          ),
          for (final reason in reasons)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(reason, textDirection: TextDirection.ltr),
            ),
        ],
      ),
    );
  }
}
