import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/file_dialogs.dart';
import '../services/pkt_analysis_chat.dart';
import '../services/labs/lab_submission_service.dart';
import '../services/labs/lab_review_kit.dart';
import '../services/labs/saved_lab_case.dart';

class LabReviewScreen extends StatefulWidget {
  const LabReviewScreen({
    super.key,
    required this.original,
    this.revised,
    this.arabic = false,
  });
  final LabFileInspection original;
  final LabFileInspection? revised;
  final bool arabic;
  @override
  State<LabReviewScreen> createState() => _LabReviewScreenState();
}

class _LabReviewScreenState extends State<LabReviewScreen> {
  String? from, to;
  bool allow = true, busy = true;
  String? message;
  List<LabPairIntent> pairs = [];
  Map<String, dynamic> pingEvidence(LabFileInspection file) =>
      PktAnalysisChat.snapshot(
        file.audit,
        path: '',
        name: file.name,
        forPing: true,
      );
  late final left = pingEvidence(widget.original);
  late final right = widget.revised == null
      ? null
      : pingEvidence(widget.revised!);
  late final names =
      widget.original.evidence.devices.map((d) => d.name).toSet().toList()
        ..sort();
  late final revision = widget.revised ?? widget.original;
  String t(String en, String ar) => widget.arabic ? ar : en;
  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final saved = await LabReviewKit.load(widget.original.hash);
      if (mounted) setState(() => pairs = saved);
    } catch (_) {
      if (mounted) {
        setState(
          () => message = t(
            'Could not read saved checks.',
            'تعذرت قراءة الفحوص المحفوظة.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save(List<LabPairIntent> items) async {
    setState(() => busy = true);
    try {
      if (!await LabReviewKit.save(widget.original.hash, items)) {
        throw StateError('not saved');
      }
      if (mounted) {
        setState(() {
          pairs = items;
          message = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => message = t('Could not save changes.', 'تعذر حفظ التغييرات.'),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String verdict(LabPairOutcome v) => switch (v) {
    LabPairOutcome.matches => t('matches intent', 'يطابق المتوقع'),
    LabPairOutcome.differs => t('differs from intent', 'يخالف المتوقع'),
    LabPairOutcome.unknown => t('not established', 'غير مثبت'),
  };
  final cache =
      <LabFileInspection, Map<(String, String, bool), LabPairOutcome>>{};
  LabPairOutcome check(LabFileInspection file, LabPairIntent pair) {
    final rows = cache.putIfAbsent(file, () => {});
    return rows.putIfAbsent(
      (pair.from, pair.to, pair.allow),
      () =>
          LabReviewKit.evaluate(file == widget.original ? left : right!, pair),
    );
  }

  Future<void> _export() async {
    final report = LabReviewKit.handoff(
      hash: revision.hash,
      devices: revision.evidence.devices.length,
      links: revision.evidence.links.length,
      pairs: pairs,
      outcomes: [for (final pair in pairs) check(revision, pair)],
      arabic: widget.arabic,
    );
    try {
      final uri = await FileDialogs.instance.saveFile(
        fileName: 'netbuilder-redacted-review.md',
        bytes: Uint8List.fromList(utf8.encode(report)),
        mimeType: 'text/markdown',
      );
      if (mounted && uri != null) {
        setState(() => message = t('Report saved.', 'تم حفظ التقرير.'));
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => message = t('Could not save the report.', 'تعذّر حفظ التقرير.'),
        );
      }
    }
  }

  Widget picker(String label, String? selected, ValueChanged<String?> set) =>
      DropdownButtonFormField<String>(
        key: ValueKey(label),
        initialValue: selected,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final n in names)
            DropdownMenuItem(
              value: n,
              child: Text(n, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: busy ? null : (val) => setState(() => set(val)),
      );
  @override
  Widget build(BuildContext context) {
    final other = widget.revised;
    final prior = widget.original;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Lab acceptance review', 'مراجعة اختبارات المختبر')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            t(
              'Offline estimates from saved files. No packets are sent; a match is not runtime proof.',
              'تقديرات محلية من ملفات محفوظة. لا تُرسل حزم، والتطابق لا يثبت التشغيل.',
            ),
          ),
          if (other != null) ...[
            Text(
              t('Revision comparison', 'مقارنة النسخ'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              '${prior.evidence.devices.length} → ${other.evidence.devices.length} ${t("devices", "أجهزة")} · ${prior.evidence.links.length} → ${other.evidence.links.length} ${t("cables", "كابلات")}',
            ),
            ExpansionTile(
              title: Text(t('Named changes', 'التغييرات بالأسماء')),
              children: [
                for (final row in LabCaseComparison.between(
                  prior,
                  other,
                ).changes)
                  ListTile(dense: true, title: Text(row.description)),
              ],
            ),
          ],
          picker(t('From device', 'من الجهاز'), from, (v) => from = v),
          picker(t('To device', 'إلى الجهاز'), to, (v) => to = v),
          SwitchListTile(
            title: Text(
              allow
                  ? t('Expected: allowed', 'المتوقع: مسموح')
                  : t('Expected: isolated', 'المتوقع: معزول'),
            ),
            value: allow,
            onChanged: busy ? null : (v) => setState(() => allow = v),
          ),
          FilledButton.tonal(
            onPressed: busy || from == null || to == null || from == to
                ? null
                : () => _save([
                    ...pairs.where((p) => p.from != from || p.to != to),
                    LabPairIntent(from!, to!, allow: allow),
                  ]),
            child: Text(t('Save endpoint check', 'حفظ فحص الطرفين')),
          ),
          for (final pair in pairs)
            ListTile(
              title: Text(
                '${pair.from} → ${pair.to} · ${pair.allow ? t("allow", "سماح") : t("isolate", "عزل")}',
              ),
              subtitle: Text(
                '${t("Original", "الأصل")}: ${verdict(check(prior, pair))}${other == null ? "" : "\n${t("Revision", "النسخة")}: ${verdict(check(other, pair))}"}',
              ),
              trailing: IconButton(
                tooltip: t('Remove check', 'حذف الفحص'),
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: busy ? null : () => _save([...pairs]..remove(pair)),
              ),
            ),
          OutlinedButton.icon(
            icon: const Icon(Icons.description_outlined),
            onPressed: busy ? null : _export,
            label: Text(
              t('Save redacted handoff', 'حفظ تقرير منزوع البيانات الخاصة'),
            ),
          ),
          Text(
            t(
              'The report uses endpoint aliases. It omits filenames, paths, addresses, configuration and pasted output.',
              'يستخدم التقرير أسماء مستعارة ويحذف أسماء الملفات والمسارات والعناوين والإعدادات والمخرجات الملصقة.',
            ),
          ),
          if (message != null) Text(message!),
        ],
      ),
    );
  }
}
