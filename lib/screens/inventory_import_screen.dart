import '../l10n/localized_label.dart';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/file_dialogs.dart';
import '../services/spreadsheet_inventory.dart';

class InventoryImportScreen extends StatefulWidget {
  const InventoryImportScreen({super.key});
  @override
  State<InventoryImportScreen> createState() => _InventoryImportScreenState();
}

class _InventoryImportScreenState extends State<InventoryImportScreen> {
  final _input = TextEditingController();
  final _title = TextEditingController(text: 'Inventory draft');
  SpreadsheetInventory? _preview;
  String _error = '';
  bool _picking = false;

  @override
  void dispose() {
    _input.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (_picking) return;
    setState(() {
      _picking = true;
      _error = '';
    });
    try {
      final file = await FileDialogs.instance.pickFile(
        type: FileType.custom,
        allowedExtensions: ['csv', 'tsv'],
        dialogTitle: 'Choose an inventory spreadsheet export',
      );
      if (!mounted || file == null) return;
      final size = await file.length();
      if (size == null || size > SpreadsheetInventory.maxBytes) {
        throw const FormatException(
          'Choose a file with a known size up to 64 KiB, or paste its contents.',
        );
      }
      final bytes = await file.readBytes();
      if (bytes.length > SpreadsheetInventory.maxBytes) {
        throw const FormatException('File exceeds 64 KiB.');
      }
      final value = utf8.decode(bytes);
      if (!mounted) return;
      setState(() {
        _input.text = value;
        _preview = SpreadsheetInventory.parse(value);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _preview = null;
          _error = e is FormatException
              ? e.message.toString()
              : 'The file could not be read. Paste the inventory instead.';
        });
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedLabel(
          'Import device inventory',
          'استيراد جرد الأجهزة',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const LocalizedLabel(
              'Paste spreadsheet cells or select a UTF-8 CSV/TSV. Each row is one device. Nothing changes until you open a new draft.',
              'الصق خلايا الجدول أو اختر ملف CSV أو TSV بترميز UTF-8. يمثل كل صف جهازًا واحدًا. لن يتغير شيء حتى تفتح مسودة جديدة.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: const InputDecoration(
                label: LocalizedLabel('New project name', 'اسم المشروع الجديد'),
              ),
              maxLength: 80,
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              controller: _input,
              minLines: 4,
              maxLines: 8,
              maxLength: SpreadsheetInventory.maxBytes,
              decoration: const InputDecoration(
                label: LocalizedLabel('Device inventory', 'جرد الأجهزة'),
                hintText: SpreadsheetInventory.example,
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {
                _preview = null;
                _error = '';
              }),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: _picking ? null : _pick,
                  icon: const Icon(Icons.folder_open),
                  label: const LocalizedLabel(
                    'Choose CSV / TSV',
                    'اختيار CSV أو TSV',
                  ),
                ),
                OutlinedButton(
                  onPressed: _input.text.isNotEmpty
                      ? null
                      : () {
                          setState(() {
                            _input.text = SpreadsheetInventory.example;
                            _preview = null;
                          });
                        },
                  child: const LocalizedLabel('Use example', 'استخدام المثال'),
                ),
                FilledButton(
                  onPressed: _picking
                      ? null
                      : () => setState(() {
                          _preview = SpreadsheetInventory.parse(_input.text);
                          _error = '';
                        }),
                  child: const LocalizedLabel(
                    'Review inventory',
                    'مراجعة الجرد',
                  ),
                ),
              ],
            ),
            if (_error.isNotEmpty) Text(_error),
            if (p != null) ...[
              const Divider(),
              LocalizedLabel.message(
                '{0} devices recognized · 0 cables created',
                'تم التعرف على {0} من الأجهزة ولم تُنشأ كابلات',
                ['${p.devices.length}'],
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final message in p.errors.take(20)) Text(message),
              if (p.errors.length > 20)
                LocalizedLabel.message(
                  '{0} more issues. Correct these rows and review again.',
                  'توجد {0} مشكلات إضافية. صحح هذه الصفوف وأعد المراجعة.',
                  ['${p.errors.length - 20}'],
                ),
              if (p.unconfirmedLinks.isNotEmpty) ...[
                const LocalizedLabel(
                  'Unconfirmed connections (not added as cables):',
                  'وصلات غير مؤكدة لم تُضف ككابلات',
                ),
                for (final h in p.unconfirmedLinks.take(20)) Text(h),
                if (p.unconfirmedLinks.length > 20)
                  LocalizedLabel.message('…and {0} more', '… و{0} إضافية', [
                    '${p.unconfirmedLinks.length - 20}',
                  ]),
              ],
              for (final dev in p.devices.take(12))
                Text(
                  '${dev.name} · ${dev.type} · ${dev.siteId}${dev.model == null ? '' : ' · ${dev.model}'}',
                ),
              if (p.devices.length > 12)
                LocalizedLabel.message(
                  '…and {0} more devices',
                  '… و{0} أجهزة إضافية',
                  ['${p.devices.length - 12}'],
                ),
              if (p.canOpen)
                FilledButton(
                  onPressed: _title.text.trim().isEmpty
                      ? null
                      : () => Navigator.pop<NetworkIntent>(
                          context,
                          p.draft(_title.text),
                        ),
                  child: const LocalizedLabel(
                    'Open as new draft',
                    'فتح كمسودة جديدة',
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
