part of '../chat_screen.dart';

extension _LocalChatPlanUndo on _ChatScreenState {
  bool _canReviewLocalEdit(ChatMessage turn) =>
      turn.isUser &&
      turn.id != null &&
      _lastIntent != null &&
      !_busy &&
      _editingMessage == null &&
      _reveal == null &&
      identical(_messages.where((m) => m.isUser).lastOrNull, turn) &&
      turn.createdAt == _state.requestOutcomeTurnCreatedAt &&
      _recordedOutcome?.candidatePlan?.buildRevision ==
          _lastIntent?.buildRevision;

  Future<void> _showLocalEditDiff(ChatMessage turn) async {
    if (!_canReviewLocalEdit(turn)) return;
    final mem = _memory;
    final id = turn.id!;
    final source = _conversation;
    if (mem == null || !mem.ready) return;
    LocalPlanDiff? diff;
    try {
      diff = await mem.latestLocalPlanDiff(source, id);
    } catch (_) {}
    if (!mounted || source != _conversation || !_canReviewLocalEdit(turn)) {
      return;
    }
    if (diff == null ||
        diff.afterPlan.buildRevision != _lastIntent?.buildRevision) {
      _setState(
        () => _status = 'No saved changed plan is available for local undo.',
      );
      return;
    }
    final reviewed = diff;
    final undo = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Local network changes'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in reviewed.lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(line),
                ),
              const SizedBox(height: 8),
              const Text(
                'Undo restores the plan before this message. Your chat stays intact. It does not undo simulator changes, external files, or credentials.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep changes'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Undo local edit'),
          ),
        ],
      ),
    );
    if (undo != true ||
        !mounted ||
        source != _conversation ||
        !_canReviewLocalEdit(turn)) {
      return;
    }
    final staged = List<ChatImage>.of(_pending);
    _setState(() {
      _busy = true;
      _chatPlanForkPending = true;
      _status = 'Restoring the earlier local plan.';
    });
    var restored = false;
    try {
      restored = await mem.undoLatestLocalChatPlan(source, id, reviewed);
      if (restored && mounted && source == _conversation) {
        _setState(_resetConversationState);
        await _load(localPlanFork: true);
      }
    } catch (_) {
      // Failed storage writes roll back the transaction; leave the chat open.
    } finally {
      if (mounted && source == _conversation) {
        _setState(() {
          _busy = false;
          _chatPlanForkPending = false;
          _pending = staged;
          _status = restored
              ? 'Local plan restored. Simulator and files unchanged.'
              : 'Could not undo this edit. The current plan is unchanged.';
        });
      }
    }
  }
}
