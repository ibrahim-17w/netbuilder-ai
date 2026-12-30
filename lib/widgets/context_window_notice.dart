import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

/// The visible explanation when the inference runtime - not the app's context
/// setting - is what limits how much conversation the chat can hold.
///
/// The app's own ceiling is large (256k by default), so "the assistant
/// forgets" is almost always the runtime's allocated window: Ollama's default
/// is 4096 tokens and its OpenAI-compatible endpoint ignores a per-request
/// num_ctx. This strip says that in one sentence and offers the details.
class ContextWindowNotice extends StatelessWidget {
  final int tokens;
  final String source;
  final String hint;
  final VoidCallback? onDetails;
  final VoidCallback? onOpenSettings;

  const ContextWindowNotice({
    super.key,
    required this.tokens,
    this.source = '',
    this.hint = '',
    this.onDetails,
    this.onOpenSettings,
  });

  /// Below this, the window is small enough that turns are compacted early
  /// and the user deserves to know why.
  static const int showBelowTokens = 32768;

  bool get isVisible => tokens > 0 && tokens < showBelowTokens;

  bool get mentionsOllama => '$source $hint'.toLowerCase().contains('ollama');

  String get sizeLabel =>
      tokens >= 1024 ? '${(tokens / 1024).round()}k' : '$tokens';

  String get message =>
      'This runtime holds only $sizeLabel tokens, so older turns are '
      'summarized early. '
      '${mentionsOllama ? 'Raise it with OLLAMA_CONTEXT_LENGTH (or num_ctx),' : 'Raise it in Settings > Runtime context window,'} '
      'and the chat will use it automatically.';

  @override
  Widget build(BuildContext context) {
    if (!isVisible) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer.withValues(alpha: 0.40),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.tertiary.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.memory, size: 16, color: scheme.tertiary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ),
          if (onOpenSettings != null)
            TextButton(
              onPressed: onOpenSettings,
              child: const LocalizedLabel(
                'Settings',
                'الإعدادات',
                style: TextStyle(fontSize: 11),
              ),
            ),
          if (onDetails != null)
            TextButton(
              onPressed: onDetails,
              child: const LocalizedLabel(
                'Details',
                'التفاصيل',
                style: TextStyle(fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}
