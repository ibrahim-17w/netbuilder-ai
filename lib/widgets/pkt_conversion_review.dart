import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../services/pkt_plan_import_service.dart';
import '../services/pkt/pkt_export_service.dart';

Future<bool> pktReviewBytesStillMatch(File file, List<int> reviewed) async {
  try {
    return await file.length() == reviewed.length &&
        listEquals(await file.readAsBytes(), reviewed);
  } on FileSystemException {
    return false;
  }
}

Future<String> saveExactPktReviewCopy(File file, List<int> reviewed) async {
  if (!await pktReviewBytesStillMatch(file, reviewed)) {
    return 'The source changed or is missing. Review it again before saving an exact copy.';
  }
  final name = file.uri.pathSegments.last.replaceFirst(
    RegExp(r'\.pkt$', caseSensitive: false),
    '',
  );
  final result = await PktExportService.saveToChosenFolder(
    file,
    suggestedName: '$name-original-copy.pkt',
    protectedPath: file.path,
    exactSnapshot: Uint8List.fromList(reviewed),
  );
  return result.message;
}

Future<bool?> showPktConversionReview(
  BuildContext context, {
  required ImportedPktPlan imported,
  required String sourceName,
  required bool replacesStandingPlan,
  Future<String> Function()? saveExactCopy,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _PktConversionReview(
    imported: imported,
    sourceName: sourceName,
    replacesStandingPlan: replacesStandingPlan,
    saveExactCopy: saveExactCopy,
  ),
);

class _PktConversionReview extends StatefulWidget {
  const _PktConversionReview({
    required this.imported,
    required this.sourceName,
    required this.replacesStandingPlan,
    this.saveExactCopy,
  });

  final ImportedPktPlan imported;
  final String sourceName;
  final bool replacesStandingPlan;
  final Future<String> Function()? saveExactCopy;

  @override
  State<_PktConversionReview> createState() => _PktConversionReviewState();
}

class _PktConversionReviewState extends State<_PktConversionReview> {
  bool _copying = false;
  String? _status;

  String _t(String en, String ar) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

  Future<void> _copy() async {
    final write = widget.saveExactCopy;
    if (write == null || _copying) return;
    setState(() {
      _copying = true;
      _status = null;
    });
    String result;
    try {
      result = await write();
    } catch (_) {
      if (!mounted) return;
      result = _t(
        'The exact copy could not be saved.',
        'تعذّر حفظ النسخة المطابقة.',
      );
    }
    if (!mounted) return;
    setState(() {
      _copying = false;
      _status = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final imported = widget.imported;
    final file = imported.intent;
    final heading = Theme.of(context).textTheme.titleSmall;
    return PopScope(
      canPop: !_copying,
      child: AlertDialog(
        scrollable: true,
        title: Text(
          _t(
            'Review editable conversion',
            'راجع التحويل إلى خطة قابلة للتعديل',
          ),
        ),
        content: SizedBox(
          width: 490,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.sourceName, textDirection: TextDirection.ltr),
              Text(
                _t(
                  'The original file stays untouched. An editable plan is not a byte-for-byte copy.',
                  'يبقى الملف الأصلي دون تعديل. الخطة القابلة للتعديل ليست نسخة مطابقة للملف.',
                ),
              ),
              if (widget.replacesStandingPlan)
                Text(
                  _t(
                    'Approving replaces this conversation’s current plan, not its source file.',
                    'الموافقة تستبدل الخطة الحالية في المحادثة، لا الملف الأصلي.',
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                _t('Retained in the editable plan', 'المحتفَظ به في الخطة'),
                style: heading,
              ),
              Text(
                _t(
                  '${file.nodes.length} recognized devices · ${file.links.length} recognized links · ${file.addressing.length} address rows.',
                  '${file.nodes.length} جهازًا معروفًا · ${file.links.length} وصلة معروفة · ${file.addressing.length} سجل عناوين.',
                ),
              ),
              for (final detail in imported.preservedDetails.take(8))
                Text(detail),
              const SizedBox(height: 12),
              Text(
                _t(
                  'Unsupported or not verified',
                  'غير مدعوم أو غير متحقَّق منه',
                ),
                style: heading,
              ),
              Text(
                _t(
                  'Simulation events and unrecognized metadata are not editable. GUI settings and service details without matching plan fields may be omitted. Live traffic and lossless rebuilding are not verified.',
                  'أحداث المحاكاة والبيانات غير المعروفة غير قابلة للتعديل. قد تُحذف إعدادات وبيانات خدمات لا يقابلها حقل في الخطة. لم يُتحقَّق من حركة الشبكة أو إمكانية إعادة بناء نسخة مطابقة.',
                ),
              ),
              for (final detail in imported.limitations.take(4)) Text(detail),
              if (widget.saveExactCopy != null) ...[
                const SizedBox(height: 12),
                Text(
                  _t(
                    'An exact copy keeps all original bytes, including any credentials saved in the file. It does not create a plan.',
                    'النسخة المطابقة تحتفظ بكل بيانات الملف، بما فيها بيانات الاعتماد المحفوظة إن وجدت، ولا تنشئ خطة.',
                  ),
                ),
                OutlinedButton(
                  onPressed: _copying ? null : _copy,
                  child: Text(
                    _copying
                        ? _t('Saving copy…', 'جارٍ حفظ النسخة…')
                        : _t(
                            'Save separate exact copy',
                            'احفظ نسخة مطابقة منفصلة',
                          ),
                  ),
                ),
                if (_status case final copyStatus?) Text(copyStatus),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _copying ? null : () => Navigator.of(context).pop(false),
            child: Text(_t('Keep original only', 'احتفظ بالأصل فقط')),
          ),
          FilledButton(
            onPressed: _copying ? null : () => Navigator.of(context).pop(true),
            child: Text(_t('Open editable plan', 'افتح خطة قابلة للتعديل')),
          ),
        ],
      ),
    );
  }
}
