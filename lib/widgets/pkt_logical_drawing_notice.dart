import 'package:flutter/material.dart';

/// This describes the logical diagram, not Packet Tracer's Physical workspace.
class PktLogicalDrawingNotice extends StatelessWidget {
  const PktLogicalDrawingNotice({super.key, this.savedCoordinates = false});
  final bool savedCoordinates;

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.maybeLocaleOf(context)?.languageCode == 'ar';
    final colors = Theme.of(context).colorScheme;
    final label = savedCoordinates
        ? (ar
              ? 'مواقع الأجهزة من الملف المحفوظ. انحناءات الكابلات هنا للمعاينة فقط؛ يرسمها باكيت تريسر بخطوط مستقيمة في العرض المنطقي.'
              : 'Device positions are from the saved file. Cable bends are preview-only; Packet Tracer Logical draws straight cables.')
        : (ar
              ? 'يمكن حفظ مواقع الأجهزة في ملف باكيت تريسر. انحناءات الكابلات للمعاينة فقط؛ يرسمها باكيت تريسر بخطوط مستقيمة في العرض المنطقي.'
              : 'Device positions can carry into the .pkt. Cable bends are preview-only; Packet Tracer Logical draws straight cables.');
    return Padding(
      key: const Key('pkt-logical-drawing-notice'),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 12, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.alt_route,
              size: 16,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
