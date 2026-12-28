import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../services/labs/lab_submission_service.dart';
import '../services/pkt/pkt_trunk_repair.dart';
import '../services/pkt_analysis_chat.dart';

/// A file-bound, explicit workflow for an expected IPv4 ping on a saved lab.
/// Merely opening this panel, reviewing a candidate, or closing approval cannot
/// create a file. The simulator observation belongs to the original hash only.
class PktSavedTrunkRepairPanel extends StatefulWidget {
  const PktSavedTrunkRepairPanel({
    super.key,
    required this.file,
    required this.source,
    required this.destination,
    this.sourceIp,
    this.destinationIp,
    required this.reopenOriginal,
    this.openCopy,
  });

  final LabFileInspection file;
  final String source, destination;
  final String? sourceIp, destinationIp;
  final Future<LabFileInspection> Function() reopenOriginal;
  final ValueChanged<File>? openCopy;

  @override
  State<PktSavedTrunkRepairPanel> createState() =>
      _PktSavedTrunkRepairPanelState();
}

class _PktSavedTrunkRepairPanelState extends State<PktSavedTrunkRepairPanel> {
  PktTrunkRepairReview? _review;
  PktTrunkTrial? _saved;
  bool _busy = false;
  bool _confirming = false;
  String? _error;

  bool get _ar => Localizations.localeOf(context).languageCode == 'ar';
  String _t(String en, String ar) => _ar ? ar : en;

  void _diagnose() {
    if (_busy) return;
    final result = PktTrunkRepair.review(
      widget.file,
      source: widget.source,
      destination: widget.destination,
      sourceIp: widget.sourceIp,
      destinationIp: widget.destinationIp,
    );
    setState(() {
      _review = result;
      _error = null;
    });
  }

  String _status(PktPingStatus result) => switch (result) {
    PktPingStatus.blocked => _t('Blocked', 'محجوب'),
    PktPingStatus.likelyReachable => _t(
      'Likely reachable',
      'يمكن الوصول على الأرجح',
    ),
    PktPingStatus.inconclusive => _t('Inconclusive', 'غير حاسم'),
  };

  Future<void> _approve(PktTrunkProposal proposal) async {
    if (_busy || _confirming || _saved != null) return;
    _confirming = true;
    try {
      final approved = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: Text(_t('Confirm one VLAN change', 'تأكيد تعديل VLAN واحد')),
          content: Text(
            _t(
              'Only ${proposal.device} ${proposal.port} will add VLAN ${proposal.vlan} to its existing trunk allow-list. The original will not be overwritten. NetBuilder will reopen the copy and rerun the same offline IPv4 check.',
              'سيُضاف VLAN ${proposal.vlan} إلى القائمة الحالية للمنفذ ${proposal.device} ${proposal.port} فقط. لن يُستبدل الملف الأصلي. سيُعاد فتح النسخة وتشغيل فحص IPv4 المحلي نفسه.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(_t('Cancel', 'إلغاء')),
            ),
            FilledButton(
              key: const ValueKey('confirm-saved-trunk-copy'),
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(_t('Save repair copy', 'حفظ نسخة الإصلاح')),
            ),
          ],
        ),
      );
      if (!mounted || approved != true) return;
      setState(() {
        _busy = true;
        _error = null;
      });
      final current = await widget.reopenOriginal();
      if (!mounted) return;
      if (current.hash != widget.file.hash) {
        setState(() {
          _review = null;
          _error = _t(
            'The saved file changed. Reopen it and review its current evidence before repairing.',
            'تغيّر الملف المحفوظ. أعد فتحه وراجع أدلته الحالية قبل الإصلاح.',
          );
        });
        return;
      }
      final docs = await getApplicationDocumentsDirectory();
      if (!mounted) return;
      final dir = await Directory(
        '${docs.path}/NetBuilder trials',
      ).create(recursive: true);
      if (!mounted) return;
      final trial = await PktTrunkRepair.createTrial(current, proposal, dir);
      if (mounted) setState(() => _saved = trial);
    } on Object {
      if (mounted) {
        setState(() {
          _error = _t(
            'A verified repair copy could not be produced. The original was not overwritten. Reopen the file or check the indicated port in Packet Tracer.',
            'تعذّر إنتاج نسخة إصلاح مُتحقق منها. لم يُستبدل الملف الأصلي. أعد فتحه أو افحص المنفذ المشار إليه في Packet Tracer.',
          );
        });
      }
    } finally {
      _confirming = false;
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final review = _review;
    final ready = review?.proposal;
    final saved = _saved;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _t('VLAN repair', 'إصلاح VLAN'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              _t(
                'Use only if these endpoints should communicate. Keep deliberate isolation unchanged.',
                'استخدمه فقط إذا كان ينبغي للطرفين التواصل. أبقِ العزل المقصود دون تغيير.',
              ),
            ),
            if (review == null && _error == null)
              OutlinedButton(
                key: const ValueKey('diagnose-saved-trunk'),
                onPressed: _busy ? null : _diagnose,
                child: Text(
                  _t(
                    'Ping should work: diagnose',
                    'يجب أن يعمل الاتصال: تشخيص',
                  ),
                ),
              ),
            if (review != null && ready == null) ...[
              const SizedBox(height: 8),
              Text(
                _t(
                  'No safe single change was proven.',
                  'لم يثبت وجود تعديل واحد آمن.',
                ),
              ),
              if (!_ar) Text(review.reason),
              if (review.checkCommand case final command?)
                SelectableText(
                  review.checkDevice == null
                      ? command
                      : '${review.checkDevice}: $command',
                ),
            ],
            if (ready != null) ...[
              const SizedBox(height: 8),
              Text(
                '${ready.device} ${ready.port} · VLAN ${ready.vlan}',
                key: const ValueKey('saved-trunk-port-preview'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(
                _t(
                  'Current allow-list: ${(ready.beforeVlans.toList()..sort()).join(', ')}',
                  'القائمة الحالية: ${(ready.beforeVlans.toList()..sort()).join(', ')}',
                ),
              ),
              Text(
                _t(
                  'Proposed allow-list: ${(ready.afterVlans.toList()..sort()).join(', ')}',
                  'القائمة المقترحة: ${(ready.afterVlans.toList()..sort()).join(', ')}',
                ),
              ),
              SelectableText(ready.cli),
              if (saved == null)
                FilledButton(
                  key: const ValueKey('review-saved-trunk-copy'),
                  onPressed: _busy ? null : () => _approve(ready),
                  child: Text(
                    _t(
                      'Review and save a separate copy',
                      'مراجعة وحفظ نسخة منفصلة',
                    ),
                  ),
                ),
            ],
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (saved != null) ...[
              const SizedBox(height: 8),
              Text(
                '${widget.source} → ${widget.destination}: ${_status(saved.before.pingStatus)} → ${_status(saved.after.pingStatus)}',
                key: const ValueKey('saved-trunk-retest'),
              ),
              Text(
                _t(
                  'Read back from the saved copy. Packet Tracer ping is still unverified, including after reload.',
                  'أُعيدت قراءة النسخة المحفوظة. لم يُتحقق من الاتصال داخل Packet Tracer أو بعد إعادة التشغيل.',
                ),
              ),
              if (widget.openCopy != null)
                OutlinedButton.icon(
                  key: const ValueKey('open-saved-trunk-copy'),
                  icon: const Icon(Icons.folder_open),
                  onPressed: () => widget.openCopy!(saved.file),
                  label: Text(
                    _t('Open the verified copy', 'فتح النسخة المُراجعة'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
