import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/network_evidence_review.dart';
import '../theme/app_kit.dart';
import '../widgets/chat_markdown.dart';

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
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['txt', 'cfg', 'conf', 'log'],
      );
      final path = result?.files.single.path;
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

  void _runReview() {
    final raw = _vlans.text.trim();
    final required = raw.isEmpty
        ? <int?>[]
        : raw.split(RegExp(r'[,\s]+')).map(int.tryParse).toList();
    if (required.any((id) => id == null || id < 1 || id > 4094)) {
      setState(() {
        _error = 'Enter VLAN IDs from 1 to 4094 separated by commas.';
        _review = null;
      });
      return;
    }
    setState(() {
      _error = null;
      _review = NetworkEvidenceReview.review(
        config: _config.text,
        output: _output.text,
        requiredVlans: required.whereType<int>(),
      );
    });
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
        label: const Text('Open text file'),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Review network evidence')),
    body: AppPage(
      maxWidth: 900,
      children: [
        const AppPageHeader(
          title: 'Review a configuration or command output',
          description:
              'Remove credentials before pasting. NetBuilder reviews this text locally using the evidence you supply.',
        ),
        _input('IOS configuration', _config),
        _input('Command output', _output),
        TextField(
          controller: _vlans,
          onChanged: (_) {
            if (_review != null) setState(() => _review = null);
          },
          decoration: const InputDecoration(
            labelText: 'Required trunk VLANs (optional)',
            hintText: '10, 20',
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton(
            onPressed: _reading ? null : _runReview,
            child: const Text('Review evidence'),
          ),
        ),
        if (_error case final error?) Text(error),
        if (_review case final review?)
          AppPanel(
            title: 'Findings from supplied evidence',
            child: ChatMarkdownView(source: review),
          ),
      ],
    ),
  );
}
