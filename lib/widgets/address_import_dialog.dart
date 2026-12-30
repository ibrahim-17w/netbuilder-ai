import '../l10n/localized_label.dart';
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
    title: const LocalizedLabel('Import IP addresses', 'استيراد عناوين IP'),
    content: SizedBox(
      width: 525,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LocalizedLabel(
            'Use columns device,port,ip,prefix. IPv4 and IPv6 on existing devices only. No changes apply until you approve the preview.',
            'استخدم الأعمدة device,port,ip,prefix لعناوين IPv4 وIPv6 على الأجهزة الموجودة فقط. لن تُطبق التغييرات قبل موافقتك على المعاينة.',
          ),
          TextButton.icon(
            onPressed: _chooseFile,
            icon: const Icon(Icons.file_open),
            label: const LocalizedLabel('Open CSV file', 'فتح ملف CSV'),
          ),
          TextField(
            controller: _input,
            maxLines: 5,
            decoration: const InputDecoration(
              label: LocalizedLabel('Paste CSV', 'لصق CSV'),
            ),
            onChanged: (_) => setState(() {
              _preview = null;
              _error = null;
            }),
          ),
          if (_error != null) Text(_error!),
          if (_preview case final result?) ...[
            if (result.errors.isEmpty && result.changes.isEmpty)
              const LocalizedLabel(
                'No address changes.',
                'لا توجد تغييرات في العناوين.',
              ),
            for (final error in result.errors.take(25)) Text(error),
            if (result.errors.isNotEmpty)
              const LocalizedLabel(
                'Nothing will be imported until every error is fixed.',
                'لن تُستورد بيانات حتى تصحيح جميع الأخطاء.',
              ),
            if (result.errors.isEmpty)
              for (final change in result.changes.take(25)) Text(change),
            if (result.errors.isEmpty && result.changes.length > 25)
              LocalizedLabel.message(
                'Plus {0} additional address changes.',
                'بالإضافة إلى {0} تغييرات أخرى في العناوين.',
                ['${result.changes.length - 25}'],
              ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const LocalizedLabel('Cancel', 'إلغاء'),
      ),
      TextButton(
        onPressed: () => setState(
          () => _preview = AddressImportPreview.parse(widget.plan, _input.text),
        ),
        child: const LocalizedLabel('Preview changes', 'معاينة التغييرات'),
      ),
      FilledButton(
        onPressed: _preview?.plan == null
            ? null
            : () => Navigator.pop(context, _preview!.plan),
        child: const LocalizedLabel(
          'Apply address changes',
          'تطبيق تغييرات العناوين',
        ),
      ),
    ],
  );
}
