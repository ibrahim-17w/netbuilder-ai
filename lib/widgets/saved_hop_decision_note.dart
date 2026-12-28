import 'package:flutter/material.dart';
import '../services/labs/lab_evidence.dart';
import '../services/pkt/saved_hop_decision.dart';

/// Add beneath the controls for the selected candidate cable.
class SavedHopDecisionNote extends StatelessWidget {
  const SavedHopDecisionNote({
    super.key,
    required this.evidence,
    required this.from,
    required this.to,
  });
  final LabEvidence evidence;
  final String from, to;

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 12, 6),
      child: Text(
        SavedHopDecision.explain(evidence, from, to, arabic: ar).join('\n'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}
