import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

import '../services/image_topology_service.dart';
import '../theme/app_theme.dart';

/// The image-to-plan draft: what was read from the picture, before the user
/// sends it to the planner. Nothing is built until "Build this plan" is tapped.
class ImagePlanCardWidget extends StatelessWidget {
  final Map<String, dynamic> payload;
  final bool done;
  final VoidCallback? onBuild;
  final ValueChanged<String>? onInventoryConfirmed;

  const ImagePlanCardWidget({
    super.key,
    required this.payload,
    this.done = false,
    this.onBuild,
    this.onInventoryConfirmed,
  });

  String get _title {
    final title = '${payload['title'] ?? ''}'.trim();
    return title.isEmpty ? 'Network read from image' : title;
  }

  bool get _fromVision => '${payload['source'] ?? ''}' == 'vision';

  List<Map<String, dynamic>> get _devices => [
    for (final item in (payload['devices'] as List? ?? const []))
      if (item is Map) Map<String, dynamic>.from(item),
  ];

  List<Map<String, dynamic>> get _links => [
    for (final item in (payload['links'] as List? ?? const []))
      if (item is Map) Map<String, dynamic>.from(item),
  ];

  String get _brief => '${payload['brief'] ?? ''}'.trim();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final devices = _devices;
    if (devices.isEmpty) return const SizedBox.shrink();
    final draft = TopologyDraft(
      title: _title,
      devices: [
        for (final d in devices)
          TopologyDeviceDraft(
            name: '${d['name'] ?? ''}',
            type: '${d['type'] ?? 'unknown'}',
            model: '${d['model'] ?? ''}',
          ),
      ],
      links: [
        for (final l in _links)
          TopologyLinkDraft(
            a: '${l['a'] ?? ''}',
            aPort: '${l['aPort'] ?? ''}',
            b: '${l['b'] ?? ''}',
            bPort: '${l['bPort'] ?? ''}',
            kind: '${l['kind'] ?? ''}',
          ),
      ],
      fromVision: _fromVision,
    );
    final counts = ImageTopologyService.countsByType(draft);
    final typeOrder = <String>[
      ...counts.keys.where((k) => k != 'unknown'),
      if (counts.containsKey('unknown')) 'unknown',
    ];
    final links = _links;
    final shownLinks = links.take(10).toList();
    final hiddenLinks = links.length - shownLinks.length;
    final ar = Directionality.of(context) == TextDirection.rtl;
    final canBuild =
        !done &&
        (onInventoryConfirmed != null ||
            (_brief.isNotEmpty && onBuild != null));

    return Container(
      key: const ValueKey('image-plan-card'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.rMd),
        border: Border(left: BorderSide(color: scheme.primary, width: 3)),
        boxShadow: [
          BoxShadow(
            color: scheme.outlineVariant.withValues(alpha: 0.55),
            blurRadius: 0,
            spreadRadius: 0.8,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.image_search_outlined,
                size: 18,
                color: scheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _title,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _fromVision ? 'Vision model' : 'OCR text only',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final type in typeOrder) ...[
            Builder(
              builder: (context) {
                final names = [
                  for (final d in devices)
                    if ((d['type'] == type) ||
                        (type == 'unknown' &&
                            !const [
                              'router',
                              'switch',
                              'pc',
                              'server',
                              'laptop',
                              'printer',
                              'firewall',
                              'ap',
                              'cloud',
                              'modem',
                              'phone',
                              'tablet',
                            ].contains(d['type'])))
                      '${d['name'] ?? ''}',
                ];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${names.length} '
                    '${ImageTopologyService.labelFor(type, names.length)}: '
                    '${names.join(', ')}',
                    style: theme.textTheme.bodySmall,
                  ),
                );
              },
            ),
          ],
          if (_fromVision && links.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              ar
                  ? 'وصلات رصدها النموذج (غير مؤكدة)'
                  : 'Connections seen (unverified)',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            for (final link in shownLinks)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '${link['a'] ?? ''}'
                  '${'${link['aPort'] ?? ''}'.isEmpty ? '' : ' ${link['aPort']}'}'
                  ' — '
                  '${link['b'] ?? ''}'
                  '${'${link['bPort'] ?? ''}'.isEmpty ? '' : ' ${link['bPort']}'}'
                  '${'${link['kind'] ?? ''}'.isEmpty ? '' : ' (${link['kind']})'}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            if (hiddenLinks > 0)
              LocalizedLabel.message(
                '+ {0} more',
                'و{0} إضافية',
                ['$hiddenLinks'],
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
          const SizedBox(height: 8),
          Text(
            _fromVision
                ? 'A model read the picture, so a missed or wrong link is '
                      'possible. The planner designs addressing and cabling '
                      'from these counts; check the plan preview before a build.'
                : 'OCR reads text, not cables. The planner designs the '
                      'connections from these device counts; check the plan '
                      'preview before a build.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              FilledButton.icon(
                key: const ValueKey('image-plan-build'),
                onPressed: !canBuild
                    ? null
                    : onInventoryConfirmed == null
                    ? onBuild
                    : () async {
                        final brief = await showDialog<String>(
                          context: context,
                          builder: (_) =>
                              _InventoryReview(draft: draft, ar: ar),
                        );
                        if (context.mounted && brief != null) {
                          onInventoryConfirmed!(brief);
                        }
                      },
                icon: Icon(
                  done ? Icons.check : Icons.auto_awesome_motion_outlined,
                  size: 16,
                ),
                label: Text(
                  done
                      ? 'Sent to planner'
                      : onInventoryConfirmed == null
                      ? 'Build this plan'
                      : ar
                      ? 'راجع الأجهزة'
                      : 'Review device inventory',
                ),
              ),
              if (_brief.isNotEmpty) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _brief,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _InventoryReview extends StatefulWidget {
  const _InventoryReview({required this.draft, required this.ar});
  final TopologyDraft draft;
  final bool ar;

  @override
  State<_InventoryReview> createState() => _InventoryReviewState();
}

class _InventoryReviewState extends State<_InventoryReview> {
  static const types = <String, String>{
    'router': 'موجّه',
    'switch': 'مبدّل',
    'pc': 'حاسوب',
    'server': 'خادم',
    'laptop': 'حاسوب محمول',
    'printer': 'طابعة',
    'firewall': 'جدار حماية',
    'ap': 'نقطة وصول',
    'cloud': 'سحابة',
    'modem': 'مودم',
    'phone': 'هاتف',
    'tablet': 'جهاز لوحي',
  };
  late final selected = [
    for (final d in widget.draft.devices)
      types.containsKey(d.type) ? d.type : '?',
  ];

  @override
  Widget build(BuildContext context) {
    final ar = widget.ar;
    final valid = !selected.contains('?') && selected.any(types.containsKey);
    return AlertDialog(
      title: Text(ar ? 'تأكيد قائمة الأجهزة' : 'Confirm device inventory'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ar
                    ? 'اختر نوع كل جهاز غير واضح أو استبعده. المخطّط سيولّد التوصيلات والعناوين والإعدادات؛ لن ينسخها من الصورة.'
                    : 'Choose a type for each unclear device or exclude it. The planner will generate cables, addresses and settings, not copy them from the image.',
              ),
              for (var i = 0; i < selected.length; i++) ...[
                const SizedBox(height: 12),
                Text(widget.draft.devices[i].name),
                DropdownButton<String>(
                  key: ValueKey('image-inventory-type-$i'),
                  value: selected[i],
                  isExpanded: true,
                  onChanged: (value) => setState(() => selected[i] = value!),
                  items: [
                    DropdownMenuItem(
                      value: '?',
                      child: Text(ar ? 'غير واضح' : 'Unclear type'),
                    ),
                    DropdownMenuItem(
                      value: '-',
                      child: Text(ar ? 'استبعاد' : 'Exclude device'),
                    ),
                    for (final t in types.entries)
                      DropdownMenuItem(
                        value: t.key,
                        child: Text(
                          ar
                              ? t.value
                              : ImageTopologyService.labelFor(t.key, 1),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(ar ? 'إلغاء' : 'Cancel'),
        ),
        FilledButton(
          key: const ValueKey('confirm-image-inventory'),
          onPressed: !valid
              ? null
              : () {
                  final devices = [
                    for (var i = 0; i < selected.length; i++)
                      if (types.containsKey(selected[i]))
                        TopologyDeviceDraft(
                          name: widget.draft.devices[i].name,
                          type: selected[i],
                        ),
                  ];
                  Navigator.pop(
                    context,
                    ImageTopologyService.briefForPlanner(
                      TopologyDraft(devices: devices),
                    ),
                  );
                },
          child: Text(
            ar ? 'استخدم القائمة في المسودة' : 'Use inventory in draft',
          ),
        ),
      ],
    );
  }
}
