import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_palette.dart';
import '../theme/app_theme.dart';

/// "The assistant is working": a chat bubble with three bouncing dots and,
/// when there is one, the step it is on - so the wait reads as a turn in the
/// conversation rather than a status strip.
class TypingBubble extends StatefulWidget {
  /// What the assistant is doing right now ("Reading the interfaces"). Empty
  /// when nothing more specific than "working" is known.
  final String label;

  const TypingBubble({super.key, this.label = ''});

  @override
  State<TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// One dot's 0..1 bounce, offset per dot so the three read as a wave.
  double _wave(int index) =>
      ((math.sin(_controller.value * 2 * math.pi - index * 0.8) + 1) / 2).clamp(
        0.0,
        1.0,
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The dots say "working" only to the eye; a screen reader gets the same
    // sentence, including the step when there is one.
    return Semantics(
      container: true,
      label: widget.label.isEmpty
          ? 'The assistant is working'
          : 'The assistant is working: ${widget.label}',
      liveRegion: true,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppTheme.s14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: AppTheme.s18),
                child: CircleAvatar(
                  radius: 14,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  child: Icon(
                    Icons.smart_toy_outlined,
                    size: 15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: AppTheme.s8),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(top: AppTheme.s16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.s12,
                      vertical: AppTheme.s10,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.neutralFill(theme.colorScheme),
                      borderRadius: BorderRadius.circular(AppTheme.rLg),
                      border: Border.all(
                        color: AppPalette.hairline(theme.colorScheme),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedBuilder(
                          animation: _controller,
                          builder: (context, _) => Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < 3; i++) ...[
                                if (i > 0) const SizedBox(width: AppTheme.s4),
                                Transform.translate(
                                  offset: Offset(0, -3 * _wave(i)),
                                  child: Opacity(
                                    opacity: 0.35 + 0.65 * _wave(i),
                                    child: Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (widget.label.trim().isNotEmpty) ...[
                          const SizedBox(height: 5),
                          AnimatedSwitcher(
                            duration: AppTheme.motionFast,
                            child: Text(
                              widget.label,
                              key: ValueKey(widget.label),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The pill that appears when the transcript is scrolled away from the
/// newest message. It says how much is waiting, because "jump to latest"
/// does not tell you whether it is worth tapping.
class JumpToLatest extends StatelessWidget {
  final int unseen;
  final VoidCallback onTap;

  const JumpToLatest({super.key, required this.unseen, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 2,
      color: theme.colorScheme.inverseSurface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.s14,
            vertical: AppTheme.s8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (unseen > 0) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.s6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.inversePrimary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$unseen',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onInverseSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.s6),
              ],
              Text(
                unseen > 0 ? 'new' : 'Latest',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onInverseSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: AppTheme.s4),
              Icon(
                Icons.arrow_downward,
                size: 14,
                color: theme.colorScheme.onInverseSurface,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
