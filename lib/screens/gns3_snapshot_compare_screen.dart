import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/file_dialogs.dart';
import '../services/gns3_snapshot_compare.dart';

bool _usesArabic(BuildContext context) =>
    Localizations.maybeLocaleOf(context)?.languageCode == 'ar' ||
    Directionality.of(context) == TextDirection.rtl;

const _titleAr = 'مقارنة لقطة GNS3';

class Gns3SnapshotCompareButton extends StatelessWidget {
  const Gns3SnapshotCompareButton({super.key, required this.plan});
  final NetworkIntent plan;

  @override
  Widget build(BuildContext context) {
    final arabic = _usesArabic(context);
    return OutlinedButton.icon(
      icon: const Icon(Icons.compare_arrows_outlined),
      label: Text(arabic ? _titleAr : 'Compare GNS3 snapshot'),
      onPressed: () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => Gns3SnapshotCompareScreen(plan: plan, arabic: arabic),
        ),
      ),
    );
  }
}

class Gns3SnapshotCompareScreen extends StatefulWidget {
  const Gns3SnapshotCompareScreen({super.key, required this.plan, this.arabic});
  final bool? arabic;
  final NetworkIntent plan;

  @override
  State<Gns3SnapshotCompareScreen> createState() =>
      _Gns3SnapshotCompareScreenState();
}

class _Gns3SnapshotCompareScreenState extends State<Gns3SnapshotCompareScreen> {
  final _paste = TextEditingController();
  Map<String, List<String>>? _report;
  String? _source, _error;
  bool _loading = false;
  bool get _arabic => widget.arabic ?? _usesArabic(context);
  String _t(String en, String ar) => _arabic ? ar : en;
  // Isolate user-supplied names in otherwise RTL prose.
  String _raw(String text) => _arabic ? '\u2066$text\u2069' : text;
  static const _sectionsAr = {
    'Devices missing from snapshot': 'أجهزة غير موجودة في اللقطة',
    'Devices only in snapshot': 'أجهزة موجودة في اللقطة فقط',
    'Device types differ': 'أنواع الأجهزة غير متطابقة',
    'Cables missing from snapshot': 'كابلات غير موجودة في اللقطة',
    'Cables only in snapshot': 'كابلات موجودة في اللقطة فقط',
    'Needs manual review': 'تحتاج إلى مراجعة يدوية',
  };
  static const _errorsAr = {
    'Snapshot must be smaller than 2 MiB.':
        'يجب أن يكون حجم اللقطة أقل من ٢ ميبيبايت.',
    'Could not read snapshot JSON.': 'تعذّرت قراءة بيانات JSON في اللقطة.',
    'Expected a GNS3 project with both nodes and links.':
        'يجب أن يحتوي مشروع GNS3 على الأجهزة والوصلات.',
    'Too many nodes or cables in the snapshot.':
        'تحتوي اللقطة على عدد كبير جداً من الأجهزة أو الكابلات.',
    'A snapshot node is missing its GNS3 ID or name.':
        'يفتقد أحد الأجهزة اسمه أو معرّفه في GNS3.',
    'A snapshot node name or ID is invalid or ambiguous.':
        'اسم أحد الأجهزة أو معرّفه غير صالح أو ملتبس.',
    'A snapshot cable has a missing device or invalid port.':
        'يرتبط أحد الكابلات بجهاز مفقود أو بمنفذ غير صالح.',
    'Each snapshot cable must have exactly two endpoints.':
        'يجب أن يكون لكل كابل طرفان بالضبط.',
    'Snapshot cables reuse the same device port.':
        'تستخدم عدة كابلات منفذ الجهاز نفسه.',
    'This is not a UTF-8 GNS3 project file.':
        'هذا ليس ملف مشروع GNS3 بترميز UTF-8.',
    'Could not open the selected snapshot file.':
        'تعذّر فتح ملف اللقطة المحدّد.',
  };

  @override
  void dispose() {
    _paste.dispose();
    super.dispose();
  }

  void _compare(String json, String source) {
    try {
      final report = Gns3SnapshotCompare.compare(widget.plan, json);
      setState(() {
        _source = source;
        _report = report;
        _error = null;
      });
    } on FormatException catch (e) {
      _showError(e.message);
    }
  }

  void _showError(String message) {
    setState(() {
      _error = message;
      _report = null;
      _source = null;
    });
  }

  Future<void> _open() async {
    setState(() => _loading = true);
    try {
      final file = await FileDialogs.instance.pickFile(
        dialogTitle: _t('Open saved GNS3 project', 'افتح مشروع GNS3 محفوظاً'),
        type: FileType.custom,
        allowedExtensions: const ['gns3', 'json'],
      );
      if (!mounted || file == null) return;
      final length = await file.length();
      if (!mounted) return;
      if (length != null && length > Gns3SnapshotCompare.maxBytes) {
        _showError('Snapshot must be smaller than 2 MiB.');
        return;
      }
      final content = await file.readBytes();
      if (!mounted) return;
      if (content.length > Gns3SnapshotCompare.maxBytes) {
        _showError('Snapshot must be smaller than 2 MiB.');
        return;
      }
      _compare(utf8.decode(content), file.name);
    } on FormatException {
      if (mounted) _showError('This is not a UTF-8 GNS3 project file.');
    } catch (_) {
      if (mounted) _showError('Could not open the selected snapshot file.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return Directionality(
      textDirection: _arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(_t('Compare GNS3 snapshot', _titleAr))),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _t(
                'NetBuilder plan: ${widget.plan.projectName}',
                'خطة NetBuilder: ${_raw(widget.plan.projectName)}',
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              _t(
                'Choose the saved .gns3 project file or paste its JSON. NetBuilder compares exact device names and cable ports, not device configuration or reachability. It does not connect to GNS3 or apply changes.',
                'اختر ملف مشروع GNS3 محفوظاً أو الصق بيانات JSON. يقارن NetBuilder أسماء الأجهزة ومنافذ الكابلات بدقّة، ولا يقارن إعدادات الأجهزة أو إمكانية الاتصال. لا يتصل التطبيق بـ GNS3 ولا يطبّق أي تغييرات.',
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: _loading ? null : _open,
                icon: const Icon(Icons.folder_open_outlined),
                label: Text(_t('Open .gns3 or JSON', 'افتح ملف GNS3 أو JSON')),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('gns3SnapshotPaste'),
              controller: _paste,
              minLines: 2,
              maxLines: 4,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: _t(
                  'Or paste snapshot JSON',
                  'أو الصق بيانات JSON للقطة',
                ),
                border: const OutlineInputBorder(),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _loading
                    ? null
                    : () => _compare(_paste.text, 'Pasted snapshot'),
                child: Text(
                  _t('Compare pasted snapshot', 'قارن اللقطة الملصقة'),
                ),
              ),
            ),
            if (_error != null)
              Text(
                _t(
                  _error!,
                  _errorsAr[_error] ?? 'تعذّرت المقارنة: ${_raw(_error!)}',
                ),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (report != null) ...[
              const Divider(),
              Text(
                _t(
                  'Compared with: $_source',
                  'المقارنة مع: ${_source == 'Pasted snapshot' ? 'اللقطة الملصقة' : _raw(_source!)}',
                ),
              ),
              if (report.values.every((entries) => entries.isEmpty))
                Text(
                  _t(
                    'Device names and cable endpoints match this snapshot.',
                    'تطابق أسماء الأجهزة وأطراف الكابلات هذه اللقطة.',
                  ),
                )
              else
                for (final section in report.entries)
                  if (section.value.isNotEmpty)
                    ExpansionTile(
                      title: Text(
                        '${_t(section.key, _sectionsAr[section.key] ?? section.key)} (${section.value.length})',
                      ),
                      initiallyExpanded:
                          report.values.fold(
                            0,
                            (total, entries) => total + entries.length,
                          ) <=
                          20,
                      children: [
                        for (final row in section.value.take(100))
                          ListTile(
                            dense: true,
                            title: SelectableText(
                              row,
                              textDirection: TextDirection.ltr,
                            ),
                          ),
                        if (section.value.length > 100)
                          ListTile(
                            title: Text(
                              _t(
                                'Showing the first 100 entries.',
                                'يُعرض أول ١٠٠ عنصر.',
                              ),
                            ),
                          ),
                      ],
                    ),
            ],
          ],
        ),
      ),
    );
  }
}
