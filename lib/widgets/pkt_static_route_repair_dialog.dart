import 'package:flutter/material.dart';

import '../services/labs/lab_submission_service.dart';
import '../services/pkt/pkt_static_route_repair.dart';

Future<PktRouteRepairReview?> showPktStaticRouteReview(
  BuildContext context,
  LabFileInspection source, {
  required bool arabic,
}) => showDialog<PktRouteRepairReview>(
  context: context,
  builder: (_) => _StaticRouteDialog(source, arabic),
);

class _StaticRouteDialog extends StatefulWidget {
  final LabFileInspection source;
  final bool arabic;
  const _StaticRouteDialog(this.source, this.arabic);

  @override
  State<_StaticRouteDialog> createState() => _StaticRouteDialogState();
}

class _StaticRouteDialogState extends State<_StaticRouteDialog> {
  final controllers = List.generate(4, (_) => TextEditingController());
  PktRouteRepairReview? review;
  bool attempted = false;
  String t(String en, String ar) => widget.arabic ? ar : en;

  @override
  void dispose() {
    for (final c in controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final checked = review;
    final labels = [
      t('Router name', 'اسم الموجّه'),
      t('Destination prefix', 'بادئة الوجهة'),
      t('Current next hop', 'القفزة التالية الحالية'),
      t('New next hop', 'القفزة التالية الجديدة'),
    ];
    const hints = ['R1', '192.0.2.0/24', '198.51.100.1', '198.51.100.2'];
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: AlertDialog(
        scrollable: true,
        title: Text(t('Review a static route change', 'راجع تعديل مسار ثابت')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t(
                'Replace one saved IPv4 next hop with a directly connected router. No traffic test is implied.',
                'استبدل قفزة IPv4 تالية محفوظة بموجّه متصل مباشرة. هذا ليس اختباراً لحركة الشبكة.',
              ),
            ),
            for (var i = 0; i < controllers.length; i++)
              TextField(
                key: ValueKey('pkt-route-field-$i'),
                controller: controllers[i],
                decoration: InputDecoration(
                  labelText: labels[i],
                  hintText: hints[i],
                ),
                maxLength: i == 0 ? 64 : 22,
                textDirection: TextDirection.ltr,
                onChanged: (_) {
                  if (attempted) {
                    setState(() {
                      review = null;
                      attempted = false;
                    });
                  }
                },
              ),
            if (checked != null) ...[
              SelectableText(
                '- ${checked.before}\n+ ${checked.after}',
                key: const ValueKey('pkt-route-exact-diff'),
                textDirection: TextDirection.ltr,
              ),
              Text(
                t(
                  'Saved neighbor: ${checked.neighbor}, via ${checked.port}. Saving creates a separate copy only.',
                  'الجار المحفوظ: ${checked.neighbor} عبر ${checked.port}. سيُحفظ التعديل في نسخة مستقلة فقط.',
                ),
              ),
            ] else if (attempted)
              Text(
                t(
                  'No change staged. Verify the exact saved route and one directly connected next-hop router.',
                  'لم يُجهّز أي تعديل. تحقّق من المسار المحفوظ ومن وجود موجّه واحد متصل مباشرة كقفزة تالية.',
                ),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('Cancel', 'إلغاء')),
          ),
          if (checked == null)
            FilledButton(
              onPressed: () => setState(() {
                attempted = true;
                review = PktStaticRouteRepair.review(
                  widget.source,
                  router: controllers[0].text,
                  prefix: controllers[1].text,
                  currentHop: controllers[2].text,
                  newHop: controllers[3].text,
                );
              }),
              child: Text(t('Review exact change', 'راجع التعديل المحدد')),
            )
          else
            FilledButton(
              key: const ValueKey('pkt-route-save-reviewed-copy'),
              onPressed: () => Navigator.pop(context, checked),
              child: Text(t('Choose folder for copy', 'اختر مجلد النسخة')),
            ),
        ],
      ),
    );
  }
}
