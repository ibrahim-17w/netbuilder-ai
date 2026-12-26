import 'package:flutter/material.dart';

import '../services/topology_draft_store.dart';
import 'topology_preview_screen.dart';

class LabRecoveryCenterScreen extends StatefulWidget {
  const LabRecoveryCenterScreen({super.key, this.arabic = false});
  final bool arabic;

  @override
  State<LabRecoveryCenterScreen> createState() =>
      _LabRecoveryCenterScreenState();
}

class _LabRecoveryCenterScreenState extends State<LabRecoveryCenterScreen> {
  final _store = TopologyDraftStore();
  late Future<List<TopologyRecoveryEntry>> _entries;
  bool _restoring = false;

  String _t(String en, String ar) => widget.arabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _entries = _store.listRecovery();
  }

  void _refresh() => setState(() => _entries = _store.listRecovery());

  String _scope(RecoveryScope scope) => switch (scope) {
    RecoveryScope.scratch => _t('Scratch canvas', 'لوحة مؤقتة'),
    RecoveryScope.project => _t('Project canvas', 'لوحة مشروع'),
    RecoveryScope.conversation => _t('Conversation canvas', 'لوحة محادثة'),
    RecoveryScope.legacyProject => _t(
      'Older project canvas',
      'لوحة مشروع أقدم',
    ),
    RecoveryScope.copy => _t('Isolated recovered copy', 'نسخة مستعادة مستقلة'),
  };

  Future<void> _open(TopologyRecoveryEntry entry) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TopologyPreviewScreen(
          intent: entry.plan,
          projectStorageId: entry.scope,
          projectDraftBase: entry.base,
          startInEditMode: true,
        ),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _copy(TopologyRecoveryEntry source) async {
    if (_restoring) return;
    final suffix = _t(' (recovered)', ' (مستعادة)');
    final stem = source.plan.projectName;
    final available = 80 - suffix.length;
    var typedName =
        (stem.length > available ? stem.substring(0, available) : stem) +
        suffix;
    final name = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(_t('Name the recovered copy', 'سمِّ النسخة المستعادة')),
        content: TextFormField(
          key: const Key('recovery-copy-name'),
          initialValue: typedName,
          onChanged: (value) => typedName = value,
          maxLength: 80,
          decoration: InputDecoration(
            labelText: _t('Copy name', 'اسم النسخة'),
            helperText: _t(
              'The original stays unchanged.',
              'يبقى الأصل دون تغيير.',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(_t('Cancel', 'إلغاء')),
          ),
          FilledButton(
            key: const Key('confirm-recovery-copy'),
            onPressed: () => Navigator.of(dialog).pop(typedName),
            child: Text(_t('Restore copy', 'استعادة النسخة')),
          ),
        ],
      ),
    );
    if (name == null || !mounted) return;
    setState(() => _restoring = true);
    try {
      final copy = await _store.restoreAsCopy(source, name);
      if (!mounted) return;
      if (copy != null) {
        await _open(copy);
        return;
      }
      _notice(
        _t(
          'The autosave changed or the name is unavailable. Refresh and try a different name.',
          'تغيّر الحفظ التلقائي أو الاسم غير متاح. حدّث القائمة وجرّب اسمًا مختلفًا.',
        ),
      );
      _refresh();
    } catch (_) {
      if (mounted) {
        _notice(
          _t('Local storage is not available.', 'التخزين المحلي غير متاح.'),
        );
      }
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  void _notice(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _stamp(BuildContext context, DateTime? savedAt) {
    if (savedAt == null) return _t('Time not recorded', 'لم يُسجَّل الوقت');
    final local = savedAt.toLocal();
    final fmt = MaterialLocalizations.of(context);
    return '${fmt.formatMediumDate(local)} · ${fmt.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
    child: Scaffold(
      appBar: AppBar(
        title: Text(_t('Lab recovery center', 'مركز استعادة المختبرات')),
        actions: [
          IconButton(
            onPressed: _refresh,
            tooltip: _t('Refresh autosaves', 'تحديث الحفظ التلقائي'),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<TopologyRecoveryEntry>>(
        future: _entries,
        builder: (context, result) {
          if (result.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (result.hasError) {
            return Center(
              child: Text(
                _t(
                  'Could not read local autosaves.',
                  'تعذّرت قراءة الحفظ التلقائي المحلي.',
                ),
              ),
            );
          }
          final entries = result.data ?? const [];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                _t(
                  'Recent local topology autosaves. Restore one as a new copy without changing the original. Credentials, chat history and .pkt files are not recovered here.',
                  'أحدث عمليات الحفظ التلقائي المحلية للمخططات. استعد نسخة جديدة دون تغيير الأصل. لا يستعيد هذا المركز بيانات الدخول أو المحادثات أو ملفات .pkt.',
                ),
              ),
              if (entries.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    _t(
                      'No recoverable autosaves yet.',
                      'لا يوجد حفظ تلقائي قابل للاستعادة بعد.',
                    ),
                  ),
                ),
              for (final entry in entries)
                Card(
                  child: ListTile(
                    key: ValueKey(
                      'recovery-row-${entry.scope}-${entry.isDraft}',
                    ),
                    leading: Icon(
                      entry.isCopy ? Icons.content_copy : Icons.history,
                    ),
                    title: Text(entry.plan.projectName),
                    subtitle: Text(
                      '${_scope(entry.kind)} · ${entry.isDraft ? _t('Latest autosave', 'آخر حفظ تلقائي') : _t('Saved copy', 'النسخة المحفوظة')}\n${_stamp(context, entry.savedAt)}',
                    ),
                    trailing: IconButton(
                      onPressed: _restoring
                          ? null
                          : () =>
                                entry.canOpenCopy ? _open(entry) : _copy(entry),
                      tooltip: entry.canOpenCopy
                          ? _t('Open isolated copy', 'فتح النسخة المستقلة')
                          : _t('Restore as a copy', 'استعادة كنسخة'),
                      icon: Icon(
                        entry.canOpenCopy ? Icons.open_in_new : Icons.restore,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
