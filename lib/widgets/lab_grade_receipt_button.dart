import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/file_dialogs.dart';
import '../services/labs/lab_grade_receipt.dart';

class LabGradeReceiptButton extends StatefulWidget {
  final LabGradeReceipt receipt;
  final bool arabic;
  const LabGradeReceiptButton({
    super.key,
    required this.receipt,
    required this.arabic,
  });

  @override
  State<LabGradeReceiptButton> createState() => _LabGradeReceiptButtonState();
}

class _LabGradeReceiptButtonState extends State<LabGradeReceiptButton> {
  bool _saving = false;
  String _t(String en, String ar) => widget.arabic ? ar : en;
  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final saved = await FileDialogs.instance.saveFile(
        fileName: 'netbuilder-grade-receipt.html',
        mimeType: 'text/html',
        bytes: utf8.encode(
          widget.receipt.toPrintableHtml(arabic: widget.arabic),
        ),
        dialogTitle: _t(
          'Save printable grade receipt',
          'احفظ إيصال التقييم القابل للطباعة',
        ),
      );
      if (mounted && saved != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _t(
                'Receipt saved. Open the HTML file to print it.',
                'تم حفظ الإيصال. افتح ملف HTML لطباعته.',
              ),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _t('Could not save the receipt.', 'تعذّر حفظ الإيصال.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: _saving ? null : _save,
    icon: const Icon(Icons.receipt_long_outlined),
    label: Text(
      _t('Save printable grade receipt', 'احفظ إيصال التقييم القابل للطباعة'),
    ),
  );
}
