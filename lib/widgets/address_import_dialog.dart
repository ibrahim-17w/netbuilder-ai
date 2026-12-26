import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/address_csv_import.dart';
import '../services/file_dialogs.dart';

class AddressImportDialog extends StatefulWidget {
  const AddressImportDialog({super.key, required this.plan});
  final NetworkIntent plan;

  @override
  State<AddressImportDialog> createState() => _AddressImportDialogState();
}

class _AddressImportDialogState extends State<AddressImportDialog> {
  final _input = TextEditingController();
  AddressImportPreview? _preview;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _chooseFile() async {
    try {
      final picked = await FileDialogs.instance.pickFile(
        dialogTitle: 'Open an address CSV',
      );
      if (picked == null || !mounted) return;
      if (!picked.name.toLowerCase().endsWith('.csv') ||
          ((await picked.length()) ?? 65537) > 65536) {
        throw const FormatException();
      }
      final bytes = await picked.readBytes();
      if (bytes.length > 65536) throw const FormatException();
      final content = utf8.decode(bytes);
      if (!mounted) return;
      setState(() {
        _input.text = content;
        _preview = null;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Choose a UTF-8 .csv file under 64 KiB.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Import IP addresses'),
    content: SizedBox(
      width: 525,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Use columns device,port,ip,prefix. IPv4 and IPv6 on existing devices only. No changes apply until you approve the preview.',
          ),
          TextButton.icon(
            onPressed: _chooseFile,
            icon: const Icon(Icons.file_open),
            label: const Text('Open CSV file'),
          ),
          TextField(
            controller: _input,
            maxLines: 5,
            decoration: const InputDecoration(labelText: 'Paste CSV'),
            onChanged: (_) => setState(() {
              _preview = null;
              _error = null;
            }),
          ),
          if (_error != null) Text(_error!),
          if (_preview case final result?) ...[
            if (result.errors.isEmpty && result.changes.isEmpty)
              const Text('No address changes.'),
            for (final error in result.errors.take(25)) Text(error),
            if (result.errors.isNotEmpty)
              const Text(
                'Nothing will be imported until every error is fixed.',
              ),
            if (result.errors.isEmpty)
              for (final change in result.changes.take(25)) Text(change),
            if (result.errors.isEmpty && result.changes.length > 25)
              Text(
                'Plus ${result.changes.length - 25} additional address changes.',
              ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: () => setState(
          () => _preview = AddressImportPreview.parse(widget.plan, _input.text),
        ),
        child: const Text('Preview changes'),
      ),
      FilledButton(
        onPressed: _preview?.plan == null
            ? null
            : () => Navigator.pop(context, _preview!.plan),
        child: const Text('Apply address changes'),
      ),
    ],
  );
}
