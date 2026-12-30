import '../l10n/localized_label.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../services/semantic/semantic_encoder_service.dart';
import '../services/semantic/semantic_vector_index.dart';
import '../services/settings_service.dart';
import '../services/unified_knowledge_store.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';

/// Optional downloadable multilingual sentence encoder (`multilingual-e5-small`
/// INT8 ONNX) settings panel.
class SemanticEncoderSection extends StatefulWidget {
  final SettingsService settings;
  final void Function(String message)? onNote;

  const SemanticEncoderSection({
    super.key,
    required this.settings,
    this.onNote,
  });

  @override
  State<SemanticEncoderSection> createState() => _SemanticEncoderSectionState();
}

class _SemanticEncoderSectionState extends State<SemanticEncoderSection> {
  final SemanticEncoderService _encoder = SemanticEncoderService.instance;
  final SemanticVectorIndex _index = SemanticVectorIndex.instance;
  String _indexNote = '';

  @override
  void initState() {
    super.initState();
    _encoder.addListener(_onChanged);
    unawaited(_init());
  }

  Future<void> _init() async {
    await _encoder.refreshStatus();
    if (_encoder.isInstalled) {
      await _index.load();
      if (mounted) {
        setState(() {
          _indexNote = _index.length > 0
              ? '${_index.length} knowledge vectors cached.'
              : 'Vector cache will populate when enabled.';
        });
      }
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _encoder.removeListener(_onChanged);
    super.dispose();
  }

  Future<void> _downloadAndBuild() async {
    if (!widget.settings.allowsCloud) {
      widget.onNote?.call(
        'Switch Privacy mode to Cloud temporarily to download the model once.',
      );
      return;
    }
    final ok = await _encoder.downloadModel();
    if (!mounted) return;
    if (!ok) {
      widget.onNote?.call('Model download cancelled or failed.');
      return;
    }
    await widget.settings.setSemanticEncoderEnabled(true);
    final gotPrecomputed = await _index.downloadPrecomputedStatic(
      expectedCorpusHash: UnifiedKnowledgeIndex.staticCorpusHash,
    );
    if (!gotPrecomputed) {
      await _rebuildIndex();
    } else if (mounted) {
      setState(() {
        _indexNote =
            '${_index.length} precomputed knowledge vectors ready offline.';
      });
    }
    widget.onNote?.call(
      'Multilingual semantic encoder ready and running offline.',
    );
  }

  Future<void> _rebuildIndex() async {
    if (!_encoder.isInstalled || _index.isBuilding) return;
    final docs = UnifiedKnowledgeIndex.allDocs();
    setState(() => _indexNote = 'Indexing 0/${docs.length} entries...');
    await _index.buildOrUpdate(
      docs: docs,
      corpusHash: UnifiedKnowledgeIndex.staticCorpusHash,
      encoder: _encoder,
      onProgress: (done, total) {
        if (!mounted) return;
        setState(() => _indexNote = 'Indexed $done/$total entries...');
      },
    );
    if (!mounted) return;
    setState(() {
      _indexNote = '${_index.length} knowledge vectors ready offline.';
    });
  }

  Future<void> _deleteModel() async {
    await widget.settings.setSemanticEncoderEnabled(false);
    await _index.clear(deleteFile: true);
    await _encoder.deleteModel();
    if (!mounted) return;
    setState(() => _indexNote = '');
    widget.onNote?.call('Semantic encoder removed from device.');
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final status = _encoder.status;
    final theme = Theme.of(context);
    final stage = status.stage;
    final downloading = stage == SemanticModelStage.downloading;

    final tagLabel = switch (stage) {
      SemanticModelStage.notDownloaded => 'not installed',
      SemanticModelStage.downloading => '${(status.progress * 100).round()}%',
      SemanticModelStage.ready => 'ready offline',
      SemanticModelStage.active => 'loaded in RAM',
      SemanticModelStage.error => 'error',
    };

    final tagTone = switch (stage) {
      SemanticModelStage.ready || SemanticModelStage.active => AppTone.success,
      SemanticModelStage.downloading => AppTone.info,
      SemanticModelStage.error => AppTone.warning,
      SemanticModelStage.notDownloaded => AppTone.neutral,
    };

    return AppPanel(
      icon: Icons.hub_outlined,
      title: 'Semantic search encoder (optional)',
      subtitle:
          'Xenova/multilingual-e5-small INT8 ONNX (~118 MB one-time download). '
          'Improves Arabic & English paraphrase matching completely offline '
          'and auto-unloads after 3 minutes idle.',
      trailing: AppTag(label: tagLabel, tone: tagTone),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const LocalizedLabel(
            'Enable semantic paraphrase retrieval',
            'تفعيل البحث عن الصياغات المتقاربة في المعنى',
          ),
          subtitle: Text(
            _indexNote.isNotEmpty ? _indexNote : status.detail,
            style: TextStyle(
              fontSize: 12,
              color: AppPalette.mutedText(theme.colorScheme),
            ),
          ),
          value: s.semanticEncoderEnabled && _encoder.isInstalled,
          onChanged: _encoder.isInstalled
              ? (v) => s.setSemanticEncoderEnabled(v)
              : null,
        ),
        if (downloading) ...[
          const SizedBox(height: AppTheme.s6),
          LinearProgressIndicator(value: status.progress),
          const SizedBox(height: AppTheme.s6),
        ],
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s6,
          children: [
            if (!downloading && !_encoder.isInstalled)
              FilledButton.tonalIcon(
                onPressed: _downloadAndBuild,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const LocalizedLabel(
                  'Download (~118 MB)',
                  'تنزيل نحو 118 ميغابايت',
                ),
              ),
            if (downloading)
              OutlinedButton.icon(
                onPressed: _encoder.cancelDownload,
                icon: const Icon(Icons.stop_circle_outlined, size: 18),
                label: const LocalizedLabel('Cancel download', 'إلغاء التنزيل'),
              ),
            if (!downloading && _encoder.isInstalled) ...[
              OutlinedButton.icon(
                onPressed: _index.isBuilding ? null : _rebuildIndex,
                icon: const Icon(Icons.sync, size: 18),
                label: const LocalizedLabel(
                  'Rebuild index',
                  'إعادة بناء الفهرس',
                ),
              ),
              TextButton.icon(
                onPressed: _deleteModel,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const LocalizedLabel('Remove model', 'إزالة النموذج'),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
