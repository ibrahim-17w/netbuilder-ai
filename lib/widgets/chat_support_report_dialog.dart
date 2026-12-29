import 'package:flutter/material.dart';

import '../services/chat_support_report.dart';

class ChatSupportReportDialog extends StatefulWidget {
  const ChatSupportReportDialog({
    super.key,
    required this.initialText,
    required this.canSend,
    required this.arabic,
    this.submit = _defaultSubmit,
  });

  final String initialText;
  final bool Function() canSend;
  final bool arabic;
  final Future<String> Function(String transcript, String id) submit;

  static Future<String> _defaultSubmit(String transcript, String id) =>
      ChatSupportReport.send(transcript: transcript, id: id, consent: true);

  @override
  State<ChatSupportReportDialog> createState() =>
      _ChatSupportReportDialogState();
}

class _ChatSupportReportDialogState extends State<ChatSupportReportDialog> {
  late final _text = TextEditingController(text: widget.initialText);
  bool _consent = false;
  bool _sending = false;
  String? _error;
  String? _lastId;
  String? _lastTranscript;

  String _say(String en, String ar) => widget.arabic ? ar : en;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_consent || _sending) return;
    if (!widget.canSend()) {
      setState(
        () => _error = _say(
          'Your current privacy mode blocks website uploads.',
          'وضع الخصوصية الحالي يمنع رفع البيانات إلى الموقع.',
        ),
      );
      return;
    }
    final finalText = ChatSupportReport.redact(_text.text);
    if (finalText != _text.text) {
      setState(() {
        _text.text = finalText;
        _consent = false;
        _error = _say(
          'The preview changed after redaction. Review it and confirm again.',
          'تغيّرت المعاينة بعد الإخفاء. راجعها وأكّد مرة أخرى.',
        );
      });
      return;
    }
    if (finalText.length < 3 || !ChatSupportReport.withinLimit(finalText)) {
      return;
    }
    if (finalText != _lastTranscript) {
      _lastId = ChatSupportReport.newId();
      _lastTranscript = finalText;
    }
    final id = _lastId!;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final confirmed = await widget.submit(finalText, id);
      if (!mounted) return;
      if (confirmed != id) throw const FormatException('Invalid receipt');
      Navigator.of(context).pop(id);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        if (error == ChatSupportReportFailure.review ||
            error == ChatSupportReportFailure.tooLarge) {
          _consent = false;
        }
        _error = switch (error) {
          ChatSupportReportFailure.review => _say(
            'The website flagged possible sensitive text. Edit the preview to remove it, then confirm again.',
            'اكتشف الموقع نصاً قد يكون حساساً. احذفه من المعاينة ثم أكّد من جديد.',
          ),
          ChatSupportReportFailure.tooLarge => _say(
            'The website rejected this report as too long. Shorten the preview and try again.',
            'رفض الموقع البلاغ لأن النص طويل. اختصر المعاينة وحاول مجدداً.',
          ),
          ChatSupportReportFailure.rateLimited => _say(
            'Too many reports were sent recently. Wait a few minutes, then retry.',
            'تم إرسال بلاغات كثيرة مؤخراً. انتظر بضع دقائق ثم حاول مجدداً.',
          ),
          _ => _say(
            'The website did not confirm receipt. You can retry the same report or cancel. Reference: $id',
            'لم يؤكد الموقع استلام البلاغ. يمكنك إعادة محاولة إرسال النص نفسه أو الإلغاء. الرقم المرجعي: $id',
          ),
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final valid =
        _text.text.trim().length >= 3 &&
        ChatSupportReport.withinLimit(_text.text);
    return PopScope(
      canPop: !_sending,
      child: AlertDialog(
        title: Text(
          _say(
            'Send chat report to NetBuilder?',
            'إرسال بلاغ المحادثة إلى NetBuilder؟',
          ),
        ),
        scrollable: true,
        content: SizedBox(
          width: 510,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _say(
                  'Only the text below goes to NetBuilder administrators. Reports are available in the dashboard for up to 30 days and may be deleted sooner. To request deletion, use Support and include the report reference. No attachments, other chats, or device logs are included.',
                  'سيُرسل النص أدناه فقط إلى مسؤولي NetBuilder. يظهر التقرير في لوحة الإدارة لمدة تصل إلى 30 يومًا، وقد يُحذف قبل ذلك. يمكنك طلب الحذف من صفحة الدعم باستخدام رقم التقرير. لا تُرفق ملفات أو محادثات أخرى أو سجلات الجهاز.',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _say(
                  'Automatic redaction can miss sensitive text. Remove passwords, API keys, private network details, and anything you do not want stored.',
                  'قد لا يكتشف الإخفاء التلقائي كل البيانات الحساسة. احذف كلمات المرور ومفاتيح API وتفاصيل الشبكات الخاصة وأي معلومات لا تريد تخزينها.',
                ),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 8),
              PopupMenuButton<String>(
                key: const ValueKey('support-report-category-only'),
                enabled: !_sending,
                tooltip: _say(
                  'Start with an issue category only',
                  'ابدأ بتصنيف المشكلة فقط',
                ),
                onSelected: (category) => setState(() {
                  _text.text = 'Issue category: $category';
                  _consent = false;
                  _error = null;
                }),
                itemBuilder: (_) => [
                  for (final entry in [
                    ('Incorrect answer', 'نتيجة غير صحيحة'),
                    ('Creating or opening a file', 'إنشاء ملف أو فتحه'),
                    ('App interface', 'مشكلة في واجهة التطبيق'),
                    ('Other issue', 'مشكلة أخرى'),
                  ])
                    PopupMenuItem(
                      value: entry.$1,
                      child: Text(_say(entry.$1, entry.$2)),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    _say(
                      'Start with an issue category only',
                      'ابدأ بتصنيف المشكلة فقط',
                    ),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ),
              TextField(
                key: const ValueKey('support-report-preview'),
                controller: _text,
                enabled: !_sending,
                minLines: 4,
                maxLines: 9,
                decoration: InputDecoration(
                  labelText: _say(
                    'Preview (editable)',
                    'المعاينة (قابلة للتعديل)',
                  ),
                  border: const OutlineInputBorder(),
                  errorText: valid || _text.text.isEmpty
                      ? null
                      : _say(
                          'Shorten the report to fit the limit.',
                          'اختصر البلاغ ليطابق الحد المسموح.',
                        ),
                  helperText:
                      '${_text.text.length}/${ChatSupportReport.maxChars}',
                ),
                onChanged: (_) => setState(() {
                  _consent = false;
                  _error = null;
                }),
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (_sending) const LinearProgressIndicator(),
            ],
          ),
        ),
        actions: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CheckboxListTile(
                key: const ValueKey('support-report-consent'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  _say(
                    'I reviewed this text and agree to send it.',
                    'راجعت هذا النص وأوافق على إرساله.',
                  ),
                ),
                value: _consent,
                onChanged: _sending || !valid
                    ? null
                    : (v) => setState(() => _consent = v == true),
              ),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _sending
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(_say('Cancel', 'إلغاء')),
                  ),
                  FilledButton(
                    key: const ValueKey('support-report-send'),
                    onPressed: _consent && valid && !_sending ? _send : null,
                    child: Text(_say('Send report', 'إرسال البلاغ')),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
