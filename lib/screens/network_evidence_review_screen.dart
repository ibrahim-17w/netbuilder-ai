import '../l10n/localized_label.dart';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../services/file_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../services/labs/lab_file_tools.dart';
import '../services/labs/lab_grading.dart';
import '../services/labs/lab_submission_service.dart';
import '../services/network_evidence_review.dart';
import '../theme/app_kit.dart';
import '../widgets/chat_markdown.dart';

enum _LabCheck { trunk, dhcp, ospf }

class NetworkEvidenceReviewScreen extends StatefulWidget {
  const NetworkEvidenceReviewScreen({super.key});

  @override
  State<NetworkEvidenceReviewScreen> createState() =>
      _NetworkEvidenceReviewScreenState();
}

class _NetworkEvidenceReviewScreenState
    extends State<NetworkEvidenceReviewScreen> {
  static const _maxLength = 64000;
  final _config = TextEditingController();
  final _output = TextEditingController();
  final _vlans = TextEditingController();
  String? _review;
  String? _error;
  bool _reading = false;
  LabFileInspection? _lab;
  _LabCheck _labCheck = _LabCheck.trunk;
  String? _labReview;
  ({LabObservation observation, List<String> changes})? _trunkReview;
  LabFileInspection? _repaired;
  String? _repairPath;

  @override
  void dispose() {
    _config.dispose();
    _output.dispose();
    _vlans.dispose();
    super.dispose();
  }

  Future<void> _openText(TextEditingController target) async {
    if (_reading) return;
    setState(() {
      _reading = true;
      _error = null;
    });
    try {
      final picked = await FileDialogs.instance.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['txt', 'cfg', 'conf', 'log'],
      );
      final path = picked?.path;
      if (path == null || !mounted) return;
      final file = File(path);
      if (await file.length() > _maxLength) {
        throw const FormatException('Choose a text file of 64 KB or less.');
      }
      final text = await file.readAsString();
      if (!mounted) return;
      setState(() {
        target.text = text;
        _review = null;
      });
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) setState(() => _error = 'The text file could not be read.');
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _openLab() async {
    setState(() {
      _reading = true;
      _error = null;
    });
    try {
      final picked = await FileDialogs.instance.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pkt'],
      );
      if (picked == null) return;
      final path = picked.path;
      if (path == null) {
        throw const LabSubmitError('The selected file could not be read.');
      }
      final file = await LabSubmissionService.inspectFile(
        path: path,
        name: picked.name,
        project: 'trunk-review',
      );
      if (!mounted) return;
      setState(() {
        _lab = file;
        _clearTrunkResult();
      });
    } on LabSubmitError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) {
        setState(() => _error = 'The selected file could not be read.');
      }
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _clearTrunkResult() {
    _trunkReview = null;
    _labReview = null;
    _repaired = null;
    _repairPath = null;
  }

  Set<int>? _requiredVlans() {
    final raw = _vlans.text.trim();
    final required = raw.isEmpty
        ? <int?>[]
        : raw.split(RegExp(r'[,\s]+')).map(int.tryParse).toList();
    if (required.any((id) => id == null || id < 1 || id > 4094)) return null;
    return required.whereType<int>().toSet();
  }

  void _runReview() {
    final required = _requiredVlans();
    if (required == null) {
      setState(() {
        _error = 'Enter VLAN IDs from 1 to 4094 separated by commas.';
        _review = null;
        _clearTrunkResult();
      });
      return;
    }
    if (_lab != null && _labCheck == _LabCheck.dhcp && required.length > 1) {
      setState(() {
        _error = 'Choose one affected VLAN for the DHCP review.';
        _clearTrunkResult();
      });
      return;
    }
    setState(() {
      _error = null;
      _clearTrunkResult();
      final lab = _lab;
      if (lab != null) {
        switch (_labCheck) {
          case _LabCheck.trunk:
            _trunkReview = LabFileTools.reviewTrunk(lab, required);
          case _LabCheck.dhcp:
            _labReview = NetworkEvidenceReview.reviewDhcpLab(
              lab,
              required.firstOrNull,
            );
          case _LabCheck.ospf:
            _labReview = NetworkEvidenceReview.reviewOspfLab(lab.evidence);
        }
      }
      _review =
          lab != null &&
              _config.text.trim().isEmpty &&
              _output.text.trim().isEmpty
          ? null
          : NetworkEvidenceReview.review(
              config: _config.text,
              output: _output.text,
              requiredVlans: required,
            );
    });
  }

  Future<void> _repairTrunk(LabFileInspection lab) async {
    final required = _requiredVlans();
    if (required == null || _trunkReview?.changes.isNotEmpty != true) return;
    setState(() {
      _reading = true;
      _error = null;
    });
    try {
      final repair = await LabFileTools.repairTrunk(lab, required);
      final saved = await LabFileArchive.keep(repair);
      if (!mounted) return;
      setState(() {
        _repaired = repair;
        _repairPath = saved.path;
      });
    } on LabSubmitError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) {
        setState(() => _error = 'The repaired copy could not be saved.');
      }
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Widget _input(String label, TextEditingController controller) => AppPanel(
    title: label,
    children: [
      TextField(
        controller: controller,
        onChanged: (_) {
          if (_review != null) setState(() => _review = null);
        },
        minLines: 3,
        maxLines: 8,
        maxLength: _maxLength,
        decoration: InputDecoration(hintText: 'Paste $label'),
      ),
      OutlinedButton.icon(
        onPressed: _reading ? null : () => _openText(controller),
        icon: const Icon(Icons.upload_file_outlined),
        label: const LocalizedLabel('Open text file', 'فتح ملف نصي'),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const LocalizedLabel(
        'Review network evidence',
        'مراجعة أدلة الشبكة',
      ),
    ),
    body: AppPage(
      maxWidth: 900,
      children: [
        const AppPageHeader(
          title: 'Review a lab, configuration or command output',
          description:
              'Remove credentials before pasting. NetBuilder reviews this text locally using the evidence you supply.',
        ),
        AppPanel(
          title: 'Packet Tracer lab',
          children: [
            if (_lab case final lab?) Text(lab.name),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _reading ? null : _openLab,
                  icon: const Icon(Icons.folder_open_outlined),
                  label: const LocalizedLabel(
                    'Open .pkt file',
                    'فتح ملف ‎.pkt',
                  ),
                ),
                if (_lab != null)
                  TextButton(
                    onPressed: _reading
                        ? null
                        : () => setState(() {
                            _lab = null;
                            _clearTrunkResult();
                          }),
                    child: const LocalizedLabel('Remove file', 'إزالة الملف'),
                  ),
              ],
            ),
            if (_lab != null)
              DropdownButton<_LabCheck>(
                value: _labCheck,
                onChanged: _reading
                    ? null
                    : (check) {
                        if (check == null) return;
                        setState(() {
                          _labCheck = check;
                          _clearTrunkResult();
                        });
                      },
                items: const [
                  DropdownMenuItem(
                    value: _LabCheck.trunk,
                    child: LocalizedLabel('VLAN trunk', 'وصلة VLAN جذعية'),
                  ),
                  DropdownMenuItem(
                    value: _LabCheck.dhcp,
                    child: LocalizedLabel(
                      'DHCP on a VLAN',
                      'خدمة DHCP على VLAN',
                    ),
                  ),
                  DropdownMenuItem(
                    value: _LabCheck.ospf,
                    child: LocalizedLabel('OSPF area', 'منطقة OSPF'),
                  ),
                ],
              ),
          ],
        ),
        _input('IOS configuration', _config),
        _input('Command output', _output),
        TextField(
          controller: _vlans,
          readOnly: _reading,
          onChanged: (_) => setState(() {
            _review = null;
            _clearTrunkResult();
          }),
          decoration: InputDecoration(
            labelText: _lab != null && _labCheck == _LabCheck.dhcp
                ? 'Affected DHCP VLAN (optional)'
                : 'Required trunk VLANs',
            hintText: _labCheck == _LabCheck.dhcp ? '20' : '10, 20',
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton(
            onPressed: _reading ? null : _runReview,
            child: const LocalizedLabel('Review evidence', 'مراجعة الأدلة'),
          ),
        ),
        if (_error case final error?) Text(error),
        if (_labReview case final review?)
          AppPanel(
            title: 'Findings from saved configuration',
            child: ChatMarkdownView(source: review),
          ),
        if (_trunkReview case final result?)
          AppPanel(
            title: 'Saved trunk configuration',
            children: [
              Text(result.observation.observed),
              const LocalizedLabel(
                'Traffic in Packet Tracer is unverified. Run show interfaces trunk on both switches and test between endpoints in the VLAN.',
                'لم يُتحقق من حركة البيانات في Packet Tracer. نفّذ show interfaces trunk على المبدّلين واختبر الاتصال بين طرفي VLAN.',
              ),
              for (final change in result.changes) SelectableText(change),
              if (result.changes.isNotEmpty && _repaired == null)
                FilledButton(
                  onPressed: _reading ? null : () => _repairTrunk(_lab!),
                  child: const LocalizedLabel(
                    'Save verified repair copy',
                    'حفظ نسخة الإصلاح المتحقق منها',
                  ),
                ),
              if (_repaired case final repair?) ...[
                LocalizedLabel.message(
                  'Saved configuration check passed for {0}.',
                  'اجتاز {0} فحص الإعدادات المحفوظة.',
                  ['${repair.name}'],
                ),
                OutlinedButton(
                  onPressed: _reading
                      ? null
                      : () => SharePlus.instance.share(
                          ShareParams(
                            files: [XFile(_repairPath!)],
                            fileNameOverrides: [repair.name],
                          ),
                        ),
                  child: const LocalizedLabel(
                    'Share repaired .pkt',
                    'مشاركة ملف ‎.pkt المُصلح',
                  ),
                ),
              ],
              if (_repairPath case final path?) SelectableText(path),
            ],
          ),
        if (_review case final review?)
          AppPanel(
            title: 'Findings from supplied evidence',
            child: ChatMarkdownView(source: review),
          ),
      ],
    ),
  );
}
