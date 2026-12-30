part of '../chat_screen.dart';

extension _ChatScreenUi on _ChatScreenState {
  Widget _conversationLayout() {
    // Conversation first: the transcript takes every pixel that the two side
    // panels are not using, the list is centred on a reading measure, and
    // neither panel is ever allowed to be the reason the chat is cramped.
    //
    //  * wide window  - the conversation list is a column, the inspector is a
    //    column, and both collapse to give the chat the width back;
    //  * narrow window - the list slides over the chat instead of squeezing
    //    it, and the inspector does the same from the other side.
    return LayoutBuilder(
      builder: (context, constraints) {
        final roomForSidebar =
            constraints.maxWidth >= _ChatScreenState.sidebarBreakpoint;
        final roomForInspector =
            constraints.maxWidth >= _ChatScreenState.inspectorBreakpoint;
        // The conversation list no longer auto-opens: on a wide window it
        // used to steal a third of the transcript before the user asked.
        // It starts closed (collapsed rail on wide windows) and opens from
        // the Chats button or the rail.
        final chat = _chatColumn(roomForSidebar, constraints.maxHeight);
        final sidebar = ConversationSidebar(
          conversations: _conversations,
          activeId: _conversation,
          query: _conversationQuery,
          busy: _busy,
          project: _project.text.trim(),
          onNewChat: _startNewChat,
          onOpen: _openConversation,
          onRename: (id, title) => _renameConversation(id, title),
          onDelete: _deleteConversation,
          onSearch: (query) {
            _conversationQuery = query;
            _refreshConversations();
          },
          onCollapse: () => _setState(() => _sidebarOpen = false),
        );

        final body = Row(
          children: [
            if (roomForSidebar && _sidebarOpen) sidebar,
            if (roomForSidebar && !_sidebarOpen)
              CollapsedConversationRail(
                onExpand: () => _setState(() => _sidebarOpen = true),
                onNewChat: _startNewChat,
              ),
            Expanded(child: chat),
            if (roomForInspector && _inspectorOpen)
              NetworkInspector(
                project: _project.text.trim(),
                intent: _lastIntent,
                state: _state,
                changes: _changes,
                onClose: () => _setState(() => _inspectorOpen = false),
              ),
          ],
        );

        // Narrow windows: the panels ride over the conversation and dismiss
        // with a tap, which keeps the chat the primary surface at any size.
        if (!roomForSidebar && _sidebarOpen) {
          return Stack(
            children: [
              body,
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => _setState(() => _sidebarOpen = false),
                  child: Container(color: Colors.black.withValues(alpha: 0.35)),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Material(child: sidebar),
              ),
            ],
          );
        }
        if (!roomForInspector && _inspectorOpen) {
          return Stack(
            children: [
              body,
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => _setState(() => _inspectorOpen = false),
                  child: Container(color: Colors.black.withValues(alpha: 0.35)),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: Material(
                  child: NetworkInspector(
                    project: _project.text.trim(),
                    intent: _lastIntent,
                    state: _state,
                    changes: _changes,
                    onClose: () => _setState(() => _inspectorOpen = false),
                  ),
                ),
              ),
            ],
          );
        }
        return body;
      },
    );
  }

  /// The conversation itself: header, transcript, status, composer.
  Widget _chatColumn(bool roomForSidebar, double height) {
    final compact = height < 340;
    final phoneTyping =
        SettingsService.isMobile &&
        (View.maybeOf(context)?.viewInsets.bottom ?? 0) > 0;
    final empty = _messages.isEmpty;
    final settings = _settings;
    final showReadiness =
        !SettingsService.isMobile &&
        settings != null &&
        settings.loaded &&
        !settings.readinessDismissed;
    // The activity receipt belongs in the conversation, after the turn it
    // describes - not as a strip pinned above the composer.
    final showActivity =
        !_activityDismissed && (_waiting || _activity.isNotEmpty);
    return Column(
      children: [
        if (height >= (phoneTyping ? 285 : 150))
          _conversationHeader(roomForSidebar),
        if (!compact) _reviewedFileBar(),
        if (showReadiness && !compact)
          ReadinessPanel(
            items: _readinessItems(settings),
            onDismiss: settings.dismissReadiness,
          ),
        if (!compact &&
            !SettingsService.isMobile &&
            _engineReachable == false &&
            !showReadiness)
          // One status bar at a time: while a build notice is on screen it
          // already says what the device can do, and the engine banner's
          // summary plus three buttons took enough height to leave the
          // conversation a sliver at a laptop-sized window.
          ListenableBuilder(
            listenable: PktBuildJobService.instance,
            builder: (context, _) =>
                PktBuildJobService.instance.status == PktBuildJobStatus.idle
                ? _engineBanner()
                : const SizedBox.shrink(),
          ),
        Expanded(
          child: empty
              ? (phoneTyping && compact
                    ? const SizedBox.shrink()
                    : _openingScreen(compact: compact))
              : Stack(
                  children: [
                    Semantics(
                      container: true,
                      label: 'Conversation with the NetBuilder assistant',
                      child: _transcriptList(
                        compact: compact,
                        showActivity: showActivity,
                      ),
                    ),
                    if (!_atBottom && _messages.isNotEmpty)
                      Positioned(
                        right: AppTheme.s16,
                        bottom: AppTheme.s12,
                        child: JumpToLatest(
                          unseen: _unseen,
                          onTap: () => _jumpToEnd(),
                        ),
                      ),
                  ],
                ),
        ),
        if (_status.isNotEmpty && height >= (phoneTyping ? 290 : 135))
          Container(
            width: double.infinity,
            color: AppPalette.panelAlt(Theme.of(context).colorScheme),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _status,
                    maxLines: compact ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                // RETRY: a failed turn keeps the typed message, so this
                // re-sends it without any retyping.
                if (_failedText != null)
                  TextButton(
                    onPressed: _busy ? null : _retry,
                    child: const LocalizedLabel('Retry', 'إعادة المحاولة'),
                  ),
              ],
            ),
          ),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        // The token counter used to live here. It is a debugging readout, and
        // a permanent strip of it between the transcript and the box made the
        // chat look like a developer console. Its full report is still one
        // tap away in the tools sheet.
        if (!phoneTyping || !compact) _contextWindowNotice(),
        _composer(compact: compact, height: height),
      ],
    );
  }

  Widget _openingScreen({required bool compact}) => Align(
    alignment: compact ? Alignment.bottomCenter : const Alignment(0, 0.28),
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: ChatWelcome(
        embedded: true,
        compact: compact,
        // A raw conversation ID is not a project name.
        hasProject:
            _project.text.trim().isNotEmpty &&
            _project.text.trim() != 'default' &&
            !ConversationTitles.isRawId(_project.text.trim()),
        project: ConversationTitles.display(_project.text.trim()),
        onSuggestion: _chooseChatStarter,
      ),
    ),
  );

  Future<void> _chooseChatStarter(String suggestion) async {
    if (_busy || _editingMessage != null) return;
    if (suggestion == 'Open a .pkt project') {
      await _pickPkt();
      return;
    }

    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final next = _suggestionPrompt(suggestion, arabic: arabic);
    final before = _input.text;
    final conversation = _conversation;
    if (before.trim().isNotEmpty && before != next) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            arabic ? 'هل تريد استبدال المسودة؟' : 'Replace your draft?',
          ),
          content: Text(
            arabic
                ? 'اختيار هذا المثال يستبدل ما كتبته. لن تُرسل أي رسالة الآن.'
                : 'This starter replaces what you typed. Nothing is sent.',
          ),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(arabic ? 'الاحتفاظ بالمسودة' : 'Keep draft'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(arabic ? 'استبدال المسودة' : 'Replace draft'),
            ),
          ],
        ),
      );
      if (!mounted ||
          replace != true ||
          _busy ||
          _editingMessage != null ||
          _conversation != conversation ||
          _input.text != before) {
        return;
      }
    }
    _input.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _composerFocus.requestFocus();
  }

  /// Everything in the transcript shares one centred reading measure, so a
  /// maximised window does not stretch a sentence across 2,000 pixels.
  Widget _centred(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 860),
      child: child,
    ),
  );

  /// The step the assistant is on right now, for the thinking bubble.
  String get _currentActivityLabel {
    for (final entry in _activity.reversed) {
      if (entry.status == ActivityStatus.running) return entry.label;
    }
    return '';
  }

  static String _suggestionPrompt(
    String suggestion, {
    required bool arabic,
  }) => switch (suggestion) {
    'Analyze a network' =>
      arabic
          ? 'راجع شبكتي وحدد المشكلة. هذه تفاصيل الشبكة:\n\n'
          : 'Analyze my network and tell me what is wrong. Here are the details:\n\n',
    'Troubleshoot connectivity' =>
      arabic
          ? 'هل يستطيع PC1 الوصول إلى Server0؟ وإن لم يستطع، فما السبب؟'
          : 'Can PC1 reach Server0? If not, why?',
    'Check a configuration' =>
      arabic
          ? 'راجع هذا الإعداد وابحث عن الأخطاء:\n\n'
          : 'Check this configuration for mistakes:\n\n',
    'Create a network' =>
      arabic
          ? 'صمّم شبكة مكتب صغير: موجّهان ومحوّلان وأربعة حواسيب.'
          : 'Build a small office network: 2 routers, 2 switches and 4 PCs.',
    _ => suggestion,
  };

  /// Switch to another conversation: its transcript, its summary and its
  /// structured state all come back with it.
  Future<void> _openConversation(
    String id, {
    bool localPlanFork = false,
  }) async {
    if (id == _conversation) return;
    if (_busy && !localPlanFork) {
      // Switching mid-answer would let the in-flight turn finish into the
      // conversation the user just opened, because the stream writes through
      // the live state. Stop first; the answer is kept.
      if (mounted) {
        _setState(() {
          _status = 'Stop the current answer before switching conversations.';
        });
      }
      return;
    }
    _setState(() {
      _conversationNavigationStarted = true;
      _project.text = id;
      _resetConversationState();
    });
    // Restore the text typed in THIS chat, not the one being left: the input
    // listener has already saved the old draft under the old conversation id.
    final draft = _drafts[id] ?? '';
    _input.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
    _settings?.setLastProject(id);
    await _load(localPlanFork: localPlanFork);
    if (!mounted) return;
    _setState(() => _conversationQuery = '');
  }

  Future<void> _renameConversation(String id, String title) async {
    if (_busy) return;
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    try {
      await mem.renameConversation(id, title);
    } catch (_) {}
    await _refreshConversations();
  }

  Future<void> _deleteConversation(String id) async {
    if (_busy) return;
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const LocalizedLabel(
          'Delete this conversation?',
          'حذف هذه المحادثة؟',
        ),
        content: const LocalizedLabel(
          'The transcript, its summary and its change log are removed. Saved rules and preferences are not touched.',
          'سيُحذف نص المحادثة وملخصها وسجل تغييراتها. تظل القواعد والتفضيلات المحفوظة كما هي.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const LocalizedLabel('Delete', 'حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await mem.clearChat(conversation: id);
    } catch (_) {}
    _drafts.remove(id);
    if (id == _conversation) {
      _setState(_resetConversationState);
      _input.clear();
    }
    await _refreshConversations();
  }

  /// The conversation's own bar: which chat this is, the network it is about,
  /// how much is in it, and the controls that belong to the conversation
  /// rather than to the settings.
  ///
  /// This is what makes the chat feel like a chat app rather than one long
  /// scroll: a name, the network it concerns (so the same .pkt never has to be
  String _activeConversationTitle() {
    for (final row in _conversations) {
      if ((row['id'] ?? '').toString() == _conversation) {
        final rawTitle = (row['title'] ?? '').toString().trim();
        if (rawTitle.isNotEmpty &&
            rawTitle.toLowerCase() != 'default' &&
            !ConversationTitles.isRawId(rawTitle)) {
          return rawTitle;
        }
        break;
      }
    }
    final firstUser = _messages.firstWhere(
      (m) => m.isUser && m.text.trim().isNotEmpty,
      orElse: () => const ChatMessage(role: 'user', text: ''),
    );
    if (firstUser.text.trim().isNotEmpty) {
      final derived = ConversationTitles.generate(firstUser.text);
      if (derived.trim().isNotEmpty && derived != 'New chat') {
        return derived;
      }
    }
    return ConversationTitles.display(_conversation);
  }

  /// selected twice), a size, and the panels.
  Widget _conversationHeader(bool roomForSidebar) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    String say(String en, String ar) => arabic ? ar : en;
    final buttonStyle = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.s8,
        vertical: AppTheme.s6,
      ),
      minimumSize: const Size(0, 34),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: scheme.onSurfaceVariant,
      textStyle: theme.textTheme.labelMedium,
    );
    Widget headerAction({
      required String tooltip,
      required Widget icon,
      required String label,
      required VoidCallback? onPressed,
      required bool showLabel,
      bool selected = false,
    }) {
      if (!showLabel) {
        return IconButton(
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          isSelected: selected,
          icon: icon,
          onPressed: onPressed,
        );
      }
      return Tooltip(
        message: tooltip,
        child: TextButton.icon(
          onPressed: onPressed,
          style: selected
              ? buttonStyle.copyWith(
                  foregroundColor: WidgetStatePropertyAll(scheme.primary),
                  backgroundColor: WidgetStatePropertyAll(
                    scheme.primary.withValues(alpha: 0.10),
                  ),
                )
              : buttonStyle,
          icon: icon,
          label: Text(label),
        ),
      );
    }

    // THE HEADER IS NOT A TOOLBAR. It exists to say which conversation this
    // is and to open a new one. Everything else that used to live here - the
    // model's status tag, the project chip, the message count, the clear
    // button - is state the user came here to talk, not to read. It is all
    // still reachable (the tools sheet, the sidebar, the inspector), and
    // what is left is the one bar a chat needs.
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final showLabels =
            constraints.maxWidth >= 780 * (scale < 1 ? 1 : scale);
        final showReport = constraints.maxWidth >= 290;
        final showExport = constraints.maxWidth >= 240;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Row(
            children: [
              // The conversation list. On a wide window it collapses to a rail
              // (and this button brings it back); on a narrow one it slides
              // over the chat, so this is the only way in.
              if (!roomForSidebar || !_sidebarOpen)
                headerAction(
                  tooltip: say(
                    'Show the conversation list',
                    'عرض قائمة المحادثات',
                  ),
                  icon: const Icon(Icons.view_sidebar_outlined, size: 18),
                  label: say('Chats', 'المحادثات'),
                  showLabel: showLabels,
                  onPressed: () => _setState(() => _sidebarOpen = true),
                )
              else
                Icon(
                  Icons.forum_outlined,
                  size: 15,
                  color: scheme.onSurfaceVariant,
                ),
              const SizedBox(width: AppTheme.s8),
              Expanded(
                child: Text(
                  _activeConversationTitle(),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              // The optional network panel: real topology, addressing and
              // validator findings for the plan on the table. A panel toggle is
              // the one non-essential control worth a permanent place - the
              // panel is the app's second surface, not a detail.
              headerAction(
                tooltip: _inspectorOpen
                    ? say('Hide the network inspector', 'إخفاء لوحة الشبكة')
                    : say('Show the network inspector', 'عرض لوحة الشبكة'),
                icon: Icon(
                  _inspectorOpen ? Icons.lan : Icons.lan_outlined,
                  size: 18,
                ),
                label: say('Inspector', 'لوحة الشبكة'),
                selected: _inspectorOpen,
                showLabel: showLabels,
                onPressed: () =>
                    _setState(() => _inspectorOpen = !_inspectorOpen),
              ),
              headerAction(
                tooltip: say(
                  'Search in this conversation',
                  'البحث في هذه المحادثة',
                ),
                icon: const Icon(Icons.search, size: 18),
                label: say('Find', 'بحث'),
                showLabel: showLabels,
                onPressed: _openSearch,
              ),
              if (showExport)
                headerAction(
                  tooltip: say(
                    'Export all chats for training',
                    'تصدير جميع المحادثات للتدريب',
                  ),
                  icon: _exportingChats
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_outlined, size: 18),
                  label: say('Export', 'تصدير'),
                  showLabel: showLabels,
                  onPressed: _exportingChats
                      ? null
                      : _exportAllChatsForTraining,
                ),
              if (showReport &&
                  _messages.any((m) => !m.isError && m.text.isNotEmpty))
                headerAction(
                  tooltip: say(
                    'Report this chat to NetBuilder',
                    'إبلاغ NetBuilder عن المحادثة',
                  ),
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: say('Report', 'إبلاغ'),
                  showLabel: showLabels,
                  onPressed: _reportCurrentChat,
                ),
              headerAction(
                tooltip: say('New chat', 'محادثة جديدة'),
                icon: const Icon(Icons.add_comment_outlined, size: 18),
                label: say('New chat', 'محادثة جديدة'),
                showLabel: showLabels,
                onPressed: _busy ? null : _startNewChat,
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _reportCurrentChat() async {
    final locale = Localizations.localeOf(context).languageCode;
    final arabic = locale == 'ar';
    String say(String en, String ar) => arabic ? ar : en;
    bool canSend() => mounted && _settings?.allowsCloud == true;
    final messenger = ScaffoldMessenger.of(context);
    if (!canSend()) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            say(
              'Website uploads are blocked in Local AI and Offline modes.',
              'رفع البيانات إلى الموقع غير متاح في وضعي الذكاء المحلي ودون اتصال.',
            ),
          ),
        ),
      );
      return;
    }
    final excerpt = ChatSupportReport.excerpt(_messages, arabic: arabic);
    if (excerpt.isEmpty) return;
    final id = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ChatSupportReportDialog(
        initialText: excerpt,
        canSend: canSend,
        arabic: arabic,
      ),
    );
    if (!mounted || id == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          say(
            'Report received. Reference: $id',
            'تم استلام البلاغ. الرقم المرجعي: $id',
          ),
        ),
        duration: const Duration(seconds: 18),
        action: SnackBarAction(
          label: say('Copy reference', 'نسخ الرقم'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: id));
            if (!messenger.mounted) return;
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  say('Reference copied.', 'تم نسخ الرقم المرجعي.'),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Export every conversation, the plans and builds behind them, generated
  /// files, open questions and a redacted app log as one local JSON document.
  ///
  /// This is deliberately a user action with a review dialog, not a background
  /// upload: the file is handed to the platform save dialog and nothing leaves
  /// the machine unless the user sends it. Generated .pkt files can contain
  /// lab credentials, so the dialog says to review the file before sharing it.
  Future<void> _exportAllChatsForTraining() async {
    if (_exportingChats) return;
    final memory = _memory;
    if (memory == null || !memory.ready) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: LocalizedLabel(
            'Memory is still opening. Try the export again in a moment.',
            'جارٍ فتح الذاكرة. أعد محاولة التصدير بعد قليل.',
          ),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const LocalizedLabel(
          'Export all chats for training?',
          'تصدير كل المحادثات للتدريب؟',
        ),
        content: const SingleChildScrollView(
          child: Text(
            'Creates one JSON file on this device. It includes every '
            'conversation, the plans and builds it produced, generated .pkt '
            'files, chat attachments, questions set aside for teaching, and a '
            'redacted app log. Nothing is uploaded by the '
            'app.\n\n'
            'Review the file before sending it: chats can contain network '
            'details, and generated .pkt files can contain lab credentials. '
            'API keys and secure-storage values are never included.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const LocalizedLabel('Export', 'تصدير'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _setState(() => _exportingChats = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await ChatExportService.export(
        memory: memory,
        buildJobs: PktBuildJobService.instance,
        diagnostics: () => AppDiagnostics.instance.exportText(),
      );
      if (!mounted) return;
      final uri = await FileDialogs.instance.saveFile(
        dialogTitle: 'Save NetBuilder chat export',
        fileName: result.fileName,
        bytes: result.bytes,
        mimeType: 'application/json',
      );
      final path = fileDialogPath(uri);
      if (path == null || path.trim().isEmpty) return;
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(
            'Exported ${result.messages} messages, ${result.conversations} '
            'conversations and ${result.files} files to $path. Nothing was '
            'uploaded.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Chat export failed: {0}',
            'تعذّر تصدير المحادثة — {0}',
            ['$e'],
          ),
        ),
      );
    } finally {
      if (mounted) _setState(() => _exportingChats = false);
    }
  }

  /// Open a fresh conversation. The old one keeps its own transcript in
  /// memory and stays in the sidebar, so nothing is lost by starting over.
  Future<void> _startNewChat() async {
    final name = ConversationTitles.newId();
    _setState(() {
      _conversationNavigationStarted = true;
      _project.text = name;
      _resetConversationState();
      _unseen = 0;
    });
    // A new conversation starts with an empty box; the old chat's draft was
    // already saved by the input listener and returns when it is reopened.
    _input.clear();
    await _load();
  }

  /// Search the conversation that is open, and nothing else. The sidebar's
  /// search answers "which chat was that in?"; this one answers "where in
  /// THIS chat was it said" and takes the reader there. Keeping the two
  /// apart is what stops a mixed hit list from being one more place to lose
  /// one's place.
  void _openSearch() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => ConversationSearch(
        messages: _messages,
        conversationId: _conversation,
        onOpen: (message) {
          Navigator.of(sheetContext).pop();
          _scrollToMessage(message);
        },
        stamp: ChatScreen._stamp,
      ),
    );
  }

  // A centered two-sided viewport starts layout at the selected turn, not
  // at an estimated pixel offset. Older rows grow upward, newer rows down.
  // Both lists remain lazy even for long, unevenly sized transcripts.
  Widget _transcriptList({required bool compact, required bool showActivity}) {
    const center = ValueKey('chat-transcript-center');
    final header = compact ? 1 : 0;
    final anchorIndex = _transcriptAnchor == null
        ? -1
        : _messages.indexOf(_transcriptAnchor!);
    final start = anchorIndex < 0 ? 0 : anchorIndex + header;
    final waiting = _waiting;
    final count =
        _messages.length + (waiting ? 1 : 0) + (showActivity ? 1 : 0) + header;
    Widget? buildTurn(BuildContext context, int row) {
      if (compact && row == 0) return _reviewedFileBar();
      final index = row - header;
      if (index == _messages.length && waiting) {
        return _centred(TypingBubble(label: _currentActivityLabel));
      }
      if (index >= _messages.length) {
        return _centred(
          ActivityPanel(
            entries: _activity,
            expanded: _activityOpen,
            onToggle: () => _setState(() => _activityOpen = !_activityOpen),
            working: _busy,
            onDismiss: () => _setState(() => _activityDismissed = true),
          ),
        );
      }
      return _centred(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_startsNewDay(index)) _daySeparator(_messages[index].createdAt),
            _bubble(index),
          ],
        ),
      );
    }

    return CustomScrollView(
      key: ValueKey(_transcriptSeek),
      controller: _scroll,
      center: center,
      semanticChildCount: count,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (start > 0)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, row) => buildTurn(context, start - 1 - row),
                childCount: start,
                semanticIndexCallback: (_, row) => start - 1 - row,
              ),
            ),
          ),
        SliverPadding(
          key: center,
          padding: EdgeInsets.fromLTRB(12, start == 0 ? 16 : 0, 12, 16),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, row) => buildTurn(context, start + row),
              childCount: count - start,
              semanticIndexOffset: start,
            ),
          ),
        ),
      ],
    );
  }

  void _scrollToMessage(ChatMessage message) {
    if (!_messages.contains(message)) return;
    final request = ++_transcriptSeek;
    final conversation = _conversation;
    _setState(() => _transcriptAnchor = message);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _conversation != conversation ||
          _transcriptSeek != request ||
          !_scroll.hasClients) {
        return;
      }
      // Offset zero is the first row of the centered, forward sliver.
      _scroll.jumpTo(0);
    });
  }

  /// The four things a first-run tester needs to know, in one place. The
  /// engine and Packet Tracer rows are live; the key and permission rows
  /// explain what is optional and what the app will never ask for.
  List<ReadinessItem> _readinessItems(SettingsService settings) {
    final engine = EngineStatus.instance;
    final engineState = _engineStarting || _engineReachable == null
        ? ReadinessState.checking
        : _engineReachable!
        ? ReadinessState.ready
        : ReadinessState.blocked;
    final ocrState = _engineReachable == true
        ? engine.hasOcr
              ? ReadinessState.ready
              : ReadinessState.optional
        : ReadinessState.checking;
    final provider = settings.providerName == 'openai'
        ? 'OpenAI-compatible'
        : 'Google Gemini';
    return [
      ReadinessItem(
        label: 'Local engine',
        detail: switch (engineState) {
          ReadinessState.ready =>
            'Running at ${settings.engineBase}. Live Packet Tracer control '
                'and generated .pkt files are available.',
          ReadinessState.blocked =>
            'No engine at ${settings.engineBase}. Planning, tools and .pkt '
                'files still work offline.',
          _ => 'Checking ${settings.engineBase}...',
        },
        state: engineState,
        actionLabel:
            engineState == ReadinessState.blocked && engine.canStartLocally
            ? 'Start'
            : null,
        onAction:
            engineState == ReadinessState.blocked && engine.canStartLocally
            ? _startEngine
            : null,
      ),
      ReadinessItem(
        label: 'Online model key',
        detail: settings.privateMode
            ? 'Private mode is on, so the model is never called. The offline '
                  'planner is active.'
            : settings.privacyMode == PrivacyMode.localOnly
            ? (settings.usesOpenAi &&
                      LocalModelProber.isLocal(settings.openAiBaseUrl)
                  ? 'Local AI mode active (${settings.openAiBaseUrl}). Cloud '
                        'calls are blocked.'
                  : 'Local AI mode pauses cloud keys; select Ollama or LM Studio '
                        'in Settings or use offline planning.')
            : settings.aiKeyPresent
            ? 'Configured for $provider. The key stays in this machine\'s '
                  'secure storage.'
            : (settings.usesOpenAi &&
                      LocalModelProber.isLocal(settings.openAiBaseUrl)
                  ? 'Localhost server selected ($provider).'
                  : 'No key set; the built-in planner answers offline. Add one only '
                        'if you want online model answers.'),
        state: !settings.canUseCurrentModel
            ? ReadinessState.optional
            : ReadinessState.ready,
        actionLabel: 'Settings',
        onAction: _openSettings,
      ),
      ReadinessItem(
        label: 'Packet Tracer',
        detail: switch (_ptInstalled) {
          true =>
            'Detected. Keep Packet Tracer open, maximized and focused during '
                'a live autopilot run.',
          false =>
            'Not detected. Offline .pkt building still works; install it for '
                'live autopilot control.',
          null => 'Looking for Packet Tracer on this PC...',
        },
        state: _ptInstalled == true
            ? ReadinessState.ready
            : _ptInstalled == false
            ? ReadinessState.optional
            : ReadinessState.checking,
        actionLabel: _ptInstalled == false ? 'Recheck' : null,
        onAction: _ptInstalled == false ? _recheckPacketTracer : null,
      ),
      ReadinessItem(
        label: 'OCR and permissions',
        detail: ocrState == ReadinessState.ready
            ? 'OCR is available for reading Packet Tracer CLI output. No '
                  'administrator rights are required; diagnostics stay local '
                  'and are redacted before export.'
            : ocrState == ReadinessState.optional
            ? 'OCR is not available. Live CLI checks may need manual review; '
                  'offline planning is unaffected.'
            : 'OCR and permissions are checked when the local engine starts.',
        state: ocrState,
      ),
    ];
  }

  /// Says plainly that the local `.pkt` engine cannot be reached, and offers
  /// the one thing that fixes it.
  ///
  /// Desktop-only: [SettingsService.isMobile] builds `.pkt` files on-device,
  /// so the chat column does not show an engine alarm there at all. The strip
  /// is compact and capped with its own scroll: on a short window with large
  /// text it must not take rows away from the transcript.
  Widget _engineBanner() {
    final address = _settings?.engineBase ?? '';
    final status = EngineStatus.instance;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 132),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.s10,
            AppTheme.s8,
            AppTheme.s10,
            AppTheme.s4,
          ),
          child: AppBanner(
            dense: true,
            tone: AppTone.danger,
            icon: Icons.cloud_off_outlined,
            message:
                'No .pkt engine at $address. Planning, tools and .pkt '
                'files all work without it.',
            actions: [
              if (_engineStarting)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (status.canStartLocally)
                TextButton(
                  onPressed: _startEngine,
                  child: const LocalizedLabel('Start engine', 'تشغيل المحرك'),
                ),
              TextButton(
                onPressed: _openSettings,
                child: const LocalizedLabel('Set address', 'تعيين العنوان'),
              ),
              TextButton.icon(
                onPressed: status.isBusy ? null : _checkEngine,
                icon: const Icon(Icons.refresh, size: 16),
                label: const LocalizedLabel('Check again', 'إعادة الفحص'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ask the engine whether anything answers there. Never assumed - and
  /// answered from [EngineStatus]'s cache, so a missing engine cannot make
  /// the chat feel slow.
  Future<void> _checkEngine() async {
    // Desktop engine status is not a phone capability. Do not turn the
    // default PC address into an alarm above the local chat.
    if (SettingsService.isMobile) return;
    final ok = await EngineStatus.instance.probe();
    if (!mounted) return;
    _setState(() => _engineReachable = ok);
  }

  /// The banner's own "make it work" button: start the engine from here
  /// instead of sending the user to a terminal.
  Future<void> _startEngine() async {
    if (!EngineStatus.instance.canStartLocally) {
      _appendSystem(
        'This phone builds .pkt files on-device with its bundled templates. '
        'Live Packet Tracer control needs the desktop app; connecting to a PC '
        'engine is not supported.',
      );
      return;
    }
    _setState(() => _engineStarting = true);
    final ok = await EngineStatus.instance.ensure(force: true);
    if (!mounted) return;
    _setState(() {
      _engineStarting = false;
      _engineReachable = ok;
    });
    if (!ok) {
      _appendSystem(
        'I could not start the local engine.\n${EngineStatus.instance.summary}\n'
        'Everything except driving Packet Tracer still works. Open '
        '"Local engine status" from the feature hub for the full report.',
      );
    } else {
      _appendSystem('Local engine is running. Packet Tracer builds are ready.');
    }
  }

  Future<void> _openDiagnosticTemplates() async {
    final conversation = _conversation;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    bool available() =>
        _input.text.isEmpty && !_busy && _editingMessage == null;
    final draft = await showDiagnosticTemplates(
      context,
      allowInsert: available(),
      arabic: arabic,
    );
    if (!mounted ||
        draft == null ||
        _conversation != conversation ||
        !available()) {
      return;
    }
    _input.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
  }

  /// Work actions come first; setup and technical details stay available.
  void _openTools() {
    final theme = Theme.of(context);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    String say(String en, String ar) => arabic ? ar : en;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        Widget action(
          IconData icon,
          String title,
          String subtitle,
          VoidCallback run, {
          Key? key,
          bool enabled = true,
        }) => ListTile(
          key: key,
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          onTap: enabled
              ? () {
                  Navigator.of(sheetContext).pop();
                  run();
                }
              : null,
          enabled: enabled,
        );

        final aiStatusText = _aiStatus.short;
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              key: const ValueKey('chat-tools-sheet'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          say('Chat tools', 'أدوات المحادثة'),
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      Text(
                        say(
                          'Open a lab, start a diagnosis, or manage this chat.',
                          'افتح مختبرًا أو ابدأ تشخيصًا أو أدِر هذه المحادثة.',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                _sheetHeader(
                  theme,
                  say('Plan and troubleshoot', 'التخطيط واستكشاف المشكلات'),
                ),
                action(
                  Icons.assignment_outlined,
                  say('Diagnostic templates', 'قوالب التشخيص'),
                  say(
                    'Start a formatted evidence draft without sending it',
                    'ابدأ مسودة منظّمة للأدلة دون إرسالها',
                  ),
                  _openDiagnosticTemplates,
                  key: const ValueKey('open-diagnostic-templates'),
                ),
                if (_lastIntent != null)
                  action(
                    Icons.edit_note,
                    say(
                      'Edit current design brief',
                      'تعديل وصف التصميم الحالي',
                    ),
                    say(
                      'Review site, device count, routing and segmentation before applying.',
                      'راجع المواقع وعدد الأجهزة والتوجيه والتقسيم قبل تطبيق التغييرات.',
                    ),
                    _editCurrentBrief,
                    enabled: !_busy,
                  ),
                action(
                  Icons.compare_arrows,
                  say('Compare designs', 'مقارنة التصاميم'),
                  say(
                    'Compare two saved local plan snapshots',
                    'قارن نسختين محليتين محفوظتين من تصميم شبكة',
                  ),
                  () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DesignComparisonScreen(
                        currentPlan: _lastIntent,
                        projectScope: 'chat:$_conversation',
                      ),
                    ),
                  ),
                  key: const ValueKey('open-design-comparison'),
                ),
                const Divider(height: 1),
                _sheetHeader(
                  theme,
                  say('Packet Tracer files', 'ملفات Packet Tracer'),
                ),
                action(
                  Icons.folder_open_outlined,
                  say('Analyze a .pkt', 'تحليل ملف ‎.pkt'),
                  say(
                    'Open a saved lab and review its findings',
                    'افتح مختبرًا محفوظًا وراجع نتائج الفحص',
                  ),
                  _pickPkt,
                ),
                action(
                  Icons.build_circle_outlined,
                  say(
                    'Build a .pkt from the current plan',
                    'إنشاء ملف ‎.pkt من الخطة الحالية',
                  ),
                  say(
                    'Create a file offline without opening Packet Tracer',
                    'أنشئ ملفًا دون اتصال أو تشغيل Packet Tracer',
                  ),
                  _buildCurrentPlan,
                ),
                action(
                  Icons.download_outlined,
                  say('Import a seed .pkt', 'استيراد ملف ‎.pkt كقالب'),
                  _seedHint ??
                      say(
                        'Choose a compatible template for building on this device',
                        'اختر قالبًا متوافقًا ليتمكن هذا الجهاز من إنشاء الملفات',
                      ),
                  _importSeedPkt,
                ),
                action(
                  Icons.phone_iphone,
                  say(
                    'Build a .pkt on this device',
                    'إنشاء ملف ‎.pkt على هذا الجهاز',
                  ),
                  say(
                    'Write a lab file locally without a PC or server',
                    'احفظ ملف المختبر محليًا دون حاسوب آخر أو خادم',
                  ),
                  _buildOnDevice,
                ),
                action(
                  Icons.ios_share_outlined,
                  say('Share the last .pkt', 'مشاركة آخر ملف ‎.pkt'),
                  _artifactName.isEmpty
                      ? say(
                          'Share the last lab file you built',
                          'شارك آخر ملف مختبر أنشأته',
                        )
                      : _artifactName,
                  _shareArtifact,
                ),
                const Divider(height: 1),
                _sheetHeader(theme, say('This conversation', 'هذه المحادثة')),
                if (_messages.any((m) => !m.isError && m.text.isNotEmpty))
                  action(
                    Icons.flag_outlined,
                    say(
                      'Report this chat to NetBuilder',
                      'إبلاغ NetBuilder عن هذه المحادثة',
                    ),
                    say(
                      'Review and confirm the text before sending',
                      'راجع النص وأكّد الإرسال',
                    ),
                    _reportCurrentChat,
                  ),
                action(
                  Icons.forum_outlined,
                  say('Share the transcript', 'مشاركة نص المحادثة'),
                  say(
                    'Share this conversation as a text file (Markdown)',
                    'شارك هذه المحادثة كملف نصي (Markdown)',
                  ),
                  _shareTranscript,
                ),
                action(
                  Icons.download_outlined,
                  say(
                    'Export all chats for training',
                    'تصدير جميع المحادثات للتدريب',
                  ),
                  say(
                    'Save a file on this device; nothing is uploaded.',
                    'احفظ ملفًا على هذا الجهاز دون رفعه إلى الإنترنت.',
                  ),
                  _exportAllChatsForTraining,
                  enabled: !_exportingChats,
                ),
                action(
                  Icons.delete_sweep_outlined,
                  say('Clear this conversation', 'مسح هذه المحادثة'),
                  say(
                    'Review what will be removed before confirming',
                    'راجع ما سيُحذف قبل التأكيد',
                  ),
                  _clearChat,
                ),
                const Divider(height: 1),
                _sheetHeader(theme, say('App details', 'تفاصيل التطبيق')),
                ListTile(
                  leading: const Icon(Icons.psychology_outlined),
                  title: Text(
                    say(
                      'AI backend: $aiStatusText',
                      'خدمة الذكاء الاصطناعي: $aiStatusText',
                    ),
                  ),
                  subtitle: Text(
                    _aiStatus.detail.isEmpty
                        ? say('Running locally.', 'يعمل على هذا الجهاز.')
                        : _aiStatus.detail,
                  ),
                ),
                action(
                  Icons.memory_outlined,
                  say('Context report', 'تقرير سياق المحادثة'),
                  say(
                    'See what the last request included and how much space it used',
                    'اطّلع على ما تضمّنه الطلب الأخير والمساحة التي استخدمها',
                  ),
                  _showContextReport,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sheetHeader(ThemeData theme, String label) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
    child: Semantics(
      header: true,
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );

  Future<void> _clearChat() async {
    final mem = _memory;
    // The id is captured before the dialog: an empty id means "every
    // conversation" to the store, which is how one chat's Clear button used to
    // delete every transcript, summary and change log in the app.
    final id = _conversation;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const LocalizedLabel(
          'Clear this conversation?',
          'مسح هذه المحادثة؟',
        ),
        content: Text(
          'This removes the "$id" transcript, its saved summary, its '
          'structured state and its change log. Other conversations, saved '
          'rules and preferences stay. Attachments are left on disk.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const LocalizedLabel('Clear', 'مسح'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (mem != null && mem.ready) {
      try {
        await mem.clearChat(conversation: id);
      } catch (_) {}
    }
    if (!mounted) return;
    _drafts.remove(id);
    _input.clear();
    _setState(_resetConversationState);
    await _refreshConversations();
  }

  /// Corrections are new, explicit user turns through the same coordinator and
  /// persistence boundary as a typed edit. A dialog never holds mutation authority.
  Future<void> _fixOutcome(OutcomeCorrection correction) async {
    final intent = _lastIntent;
    final shown = _recordedOutcome;
    if (intent == null || _busy || shown == null) return;
    bool current() =>
        mounted &&
        !_busy &&
        _conversation == correction.projectId &&
        _lastIntent?.buildRevision == correction.buildRevision &&
        _recordedOutcome?.interpretation.turnId == correction.turnId;
    if (!current()) return;
    final fixed = await showDialog<String>(
      context: context,
      builder: (_) =>
          SlotFixDialog(label: correction.label, value: correction.value),
    );
    if (fixed == null || !mounted) return;
    if (!current()) {
      _appendSystem(
        'That correction belongs to an earlier project or plan. Nothing was changed; correct the current result instead.',
      );
      return;
    }
    final answer = fixed.trim();
    if (answer.isEmpty || answer == correction.value) return;
    // THE MISPARSE LEDGER: this is the one place a user says "you read that
    // wrong, it was X". The correction is stored with the original wording so
    // a wording that keeps needing the same fix can be proposed as a taught
    // phrase, instead of the same correction being typed every time. The
    // card only ever shows for the latest user turn, so that turn is the
    // wording to record.
    //
    // What is stored must PARSE BACK to the corrected plan. The bare value
    // ("40", "ospf") is not a brief: teaching it made the index replay "40"
    // as the whole request. [MisparseLedger.correctedBrief] rewrites the
    // user's own words, and falls back to the plan's canonical brief when
    // the slot is not written in them.
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        final original = _messages.lastWhere((m) => m.isUser).text;
        final replayable = MisparseLedger.correctedBrief(
          original: original,
          slot: correction.slot,
          value: answer,
          current: intent,
        );
        await mem.recordMisparse(
          original: original,
          understood: correction.value,
          corrected: replayable ?? answer,
          slot: correction.slot,
          source: 'chat-correction',
        );
      } catch (_) {}
    }
    final text = correction.slot == 'routing'
        ? 'change routing to $answer'
        : correction.slot.startsWith('count:')
        ? 'make it $answer ${correction.slot.substring(6)}s'
        : answer;
    _input.text = text;
    await _send();
    if (!mounted || _conversation != correction.projectId) return;
    final result = _recordedOutcome;
    if (result?.disposition == RequestDisposition.commit &&
        result?.interpretation.turnId != correction.turnId) {
      _setState(() {
        _slotFixNote = 'Fixed: $answer ${correction.label}.';
      });
    }
  }

  RequestOutcome? get _recordedOutcome {
    if (_state.requestOutcomeJson.isEmpty) return null;
    try {
      return RequestOutcome.fromJson(jsonDecode(_state.requestOutcomeJson));
    } on FormatException {
      return null;
    }
  }

  /// Display only the outcome attached to this exact user turn. Legacy sessions
  /// without an association do not invent provenance by reparsing old text.
  Widget _intentUnderstood(int index) {
    if (index < 0 || index >= _messages.length) return const SizedBox.shrink();
    final message = _messages[index];
    final outcome = _recordedOutcome;
    if (outcome == null ||
        !message.isUser ||
        _state.requestOutcomeTurnCreatedAt.isEmpty ||
        _state.requestOutcomeTurnCreatedAt != message.createdAt) {
      return const SizedBox.shrink();
    }
    final latest = _messages.lastWhere((turn) => turn.isUser);
    if (!identical(message, latest)) return const SizedBox.shrink();
    final currentResponse =
        _recordedOutcome?.interpretation.responsePreferences;
    if (currentResponse?.configurationOnly == true) {
      return const SizedBox.shrink();
    }
    final snapshot = outcome.candidatePlan;
    final current =
        outcome.interpretation.projectId == _conversation &&
        (snapshot == null ||
            snapshot.buildRevision == _lastIntent?.buildRevision);
    return RequestOutcomeCard(
      outcome: outcome,
      isCurrent: current,
      correctionNote: _slotFixNote ?? '',
      onCorrect: _fixOutcome,
      onReply: (issueId, prompt) {
        if (!current) return;
        _input.text = prompt;
        _input.selection = TextSelection.collapsed(offset: prompt.length);
        _composerFocus.requestFocus();
      },
    );
  }

  /// Whether this turn opens a new calendar day in the transcript.
  ///
  /// A single-day chat stays exactly as it was: the first turn only earns a
  /// date when it is not from today, and later turns earn one when the day
  /// changes. That makes a conversation picked up over several days readable
  /// without putting a redundant "Today" over every fresh chat.
  bool _startsNewDay(int index) {
    final current = DateTime.tryParse(_messages[index].createdAt);
    if (current == null) return false;
    if (index == 0) return HumanLanguage.dayLabel(current) != 'Today';
    final previous = DateTime.tryParse(_messages[index - 1].createdAt);
    if (previous == null) return true;
    final a = current.toLocal();
    final b = previous.toLocal();
    return a.year != b.year || a.month != b.month || a.day != b.day;
  }

  /// A quiet date rule between turns: "Today", "Yesterday" or a full date.
  /// It reads as a separator, not as a message.
  Widget _daySeparator(String createdAt) {
    final parsed = DateTime.tryParse(createdAt);
    if (parsed == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      // A stable key so tests (and future scroll targets) can tell a date
      // rule apart from the sidebar's own date groups.
      key: const ValueKey('day-separator'),
      padding: const EdgeInsets.only(top: AppTheme.s2, bottom: AppTheme.s14),
      child: Row(
        children: [
          const Expanded(child: Divider(endIndent: AppTheme.s12)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.s10),
            child: Text(
              HumanLanguage.dayLabel(parsed),
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppPalette.mutedText(theme.colorScheme),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Expanded(child: Divider(indent: AppTheme.s12)),
        ],
      ),
    );
  }

  Widget _bubble(int index) {
    final message = _messages[index];
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isUser = message.isUser;
    final isError = message.isError;
    final stamped = _stamp(message.createdAt);
    final dark = scheme.brightness == Brightness.dark;

    // THE WORDS ARE THE INTERFACE. The assistant's answer sits on the page
    // with no card behind it and no avatar beside it - a long answer reads
    // as a document, not as one tile in a stack of tiles. The user's turn is
    // the only filled thing on screen, because ownership has to be readable
    // in half a second while scrolling.
    final fill = isError
        ? AppPalette.dangerFill(scheme)
        : isUser
        ? AppPalette.neutralFill(scheme)
        : Colors.transparent;
    final ink = isError
        ? AppPalette.danger(scheme)
        : isUser
        ? scheme.onSurface
        : scheme.onSurface;

    // The key is the message object itself, so a search hit can name the
    // exact turn to scroll to: the result and the bubble are the same
    // object, and a rebuilt transcript derives the same key again. Two
    // live keys can never collide - a message object exists once in the
    // list.
    return KeyedSubtree(
      key: GlobalObjectKey(message),
      child: Semantics(
        // A boundary that does NOT absorb its children, so each turn is its
        // OWN node: a screen reader hears "Assistant said" / "You said"
        // first, then the content as its own node. Without this the ownership
        // label merged into one giant node with the whole answer in it - or
        // into the conversation container - and the speaker was never
        // announced.
        container: true,
        explicitChildNodes: true,
        label: isUser ? 'You said' : 'Assistant said',
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppTheme.s14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: isUser
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            children: [
              if (!isUser && isError) ...[
                _avatar(isUser, isError),
                const SizedBox(width: AppTheme.s10),
              ],
              Flexible(
                child: Column(
                  crossAxisAlignment: isUser
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    _messageHeader(isUser, isError, stamped),
                    Container(
                      // ~66 characters at 14px: the reading-optimised measure
                      // (preset 03, Information Architects).
                      constraints: const BoxConstraints(
                        maxWidth: AppTheme.readingMeasure,
                      ),
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.s14,
                        AppTheme.s12,
                        AppTheme.s14,
                        AppTheme.s12,
                      ),
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(AppTheme.rLg),
                        // A whisper of elevation under an assistant answer on
                        // light surfaces; on dark, separation is contrast.
                        boxShadow: dark || isUser || isError
                            ? null
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 10,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (message.text.trim().isNotEmpty)
                            // The bubble chooses the ink, so text and fill can
                            // never disagree (the invisible-text bug class).
                            Directionality(
                              textDirection: BidiText.isRtl(message.text)
                                  ? TextDirection.rtl
                                  : TextDirection.ltr,
                              child: DefaultTextStyle(
                                style:
                                    (theme.textTheme.bodyMedium ??
                                            const TextStyle())
                                        .copyWith(color: ink, height: 1.5),
                                // Headings, bullets, fenced code and tables
                                // render as such; selection is kept so commands
                                // can be copied.
                                child: SelectionArea(
                                  child: ChatMarkdownView(
                                    source: message.text,
                                    // A `.pkt` path in the answer is a
                                    // control: tap opens Packet Tracer when
                                    // this machine has it, the built-in
                                    // viewer when it does not.
                                    onFilePathTap: (path) =>
                                        _onPktPathTap(path, message),
                                  ),
                                ),
                              ),
                            ),
                          if (message.images.isNotEmpty) ...[
                            const SizedBox(height: AppTheme.s8),
                            Wrap(
                              spacing: AppTheme.s6,
                              runSpacing: AppTheme.s6,
                              children: [
                                for (final image in message.images)
                                  _thumbnail(image),
                              ],
                            ),
                          ],
                          if (message.actions.isNotEmpty) ...[
                            const SizedBox(height: AppTheme.s8),
                            for (var i = 0; i < message.actions.length; i++)
                              if (message.actions[i].kind == 'advice_card')
                                _adviceCard(
                                  index,
                                  i,
                                  message.actions[i],
                                  message.executed.contains(i.toString()),
                                )
                              else if (message.actions[i].kind ==
                                  'image_plan_card')
                                ImagePlanCardWidget(
                                  key: ValueKey('image-plan-card-$index-$i'),
                                  payload: message.actions[i].payload,
                                  done: message.executed.contains(i.toString()),
                                  onInventoryConfirmed: _busy
                                      ? null
                                      : (brief) {
                                          // Only prepare a draft. The image is not attached
                                          // or sent, and another explicit Send starts planning.
                                          if (!mounted ||
                                              _busy ||
                                              _pending.isNotEmpty ||
                                              _input.text.trim().isNotEmpty) {
                                            if (mounted) {
                                              _setState(
                                                () => _status =
                                                    'Keep or clear your current draft before loading this inventory.',
                                              );
                                            }
                                            return;
                                          }
                                          _input.text = brief;
                                          _input.selection =
                                              TextSelection.collapsed(
                                                offset: brief.length,
                                              );
                                        },
                                )
                              else if (message.actions[i].kind == 'brief_card')
                                BriefCardWidget(
                                  key: ValueKey('brief-card-$index-$i'),
                                  onEdit:
                                      !_busy &&
                                          _lastIntent != null &&
                                          !_messages
                                              .skip(index + 1)
                                              .any(
                                                (m) => m.actions.any(
                                                  (a) => a.kind == 'brief_card',
                                                ),
                                              )
                                      ? _editCurrentBrief
                                      : null,
                                  brief: _briefFromPayload(
                                    message.actions[i].payload,
                                  ),
                                  deviceCount:
                                      (message.actions[i].payload['devices']
                                              as num?)
                                          ?.toInt(),
                                )
                              else
                                _actionCard(
                                  index,
                                  i,
                                  message.actions[i],
                                  message.executed.contains(i.toString()),
                                ),
                          ],
                        ],
                      ),
                    ),
                    // The parse of THIS turn, under the turn it belongs to:
                    // what the planner understood, and the questions it still
                    // has - shown before the answer arrives, editable now.
                    if (isUser) _intentUnderstood(index),
                    // The message's own controls, OUTSIDE the bubble: copy,
                    // answer again, remember - quiet utilities under the turn.
                    _messageActions(index, message, isUser),
                    // WHERE an answer came from used to be a small-print
                    // line here; the mode is the app's state, not the
                    // message's, so it lives once in the top bar's AI pill
                    // and no longer repeats under every turn.
                  ],
                ),
              ),
              if (isUser) const SizedBox(width: AppTheme.s10),
              if (isUser) _avatar(isUser, isError),
            ],
          ),
        ),
      ),
    );
  }

  /// Whether this machine can hand a file to the operating system at all:
  /// desktops yes, phones no (there is no Packet Tracer on a phone to open
  /// it with, and no file association to route it).
  bool get _canOpenFiles =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// Hands [path] to the operating system: the file association decides
  /// what opens it - a .pkt lands in Packet Tracer on a machine that has
  /// it. Returns false when the OS could not be asked or refused.
  Future<bool> _openExternally(String path) async {
    try {
      if (Platform.isWindows) {
        // `start` splits its arguments oddly: the empty string is the
        // window-title slot, so a path with spaces stays one argument.
        final r = await Process.run('cmd', ['/c', 'start', '', path]);
        return r.exitCode == 0;
      }
      if (Platform.isMacOS) {
        final r = await Process.run('open', [path]);
        return r.exitCode == 0;
      }
      if (Platform.isLinux) {
        final r = await Process.run('xdg-open', [path]);
        return r.exitCode == 0;
      }
    } catch (_) {
      // A shell that will not cooperate is reported, not thrown: the chat
      // names the folder instead of dying on the user.
    }
    return false;
  }

  /// What tapping a built `.pkt` file does, decided in one place.
  ///
  /// Packet Tracer installed: the OS hands the file over and the real
  /// application opens it. Not installed: the built-in viewer draws the
  /// same network Packet Tracer-style - because the old behaviour on a
  /// machine without the app was a shell dialog asking how to open a file
  /// type it does not know, which reads as the app being broken. Returns
  /// what happened, in the words the chat (or a snackbar) reports.
  Future<({bool handled, String message})> _openPktArtifact(
    String path, {
    List<String> buildWarnings = const [],
  }) async {
    final name = path.split(RegExp(r'[\\/]')).last;
    if (!await File(path).exists()) {
      return (
        handled: false,
        message: 'The file is no longer at its saved location: $path',
      );
    }
    bool installed;
    try {
      installed = await PacketTracerLocator.instance.isInstalled();
    } catch (_) {
      installed = false;
    }
    if (installed) {
      final opened = await _openExternally(path);
      return (
        handled: opened,
        message: opened
            ? 'Opening $name in Packet Tracer.'
            : 'I could not hand the file to the operating system. Open it '
                  'from its folder: $path',
      );
    }
    if (!mounted) {
      return (
        handled: false,
        message: 'The screen closed before the viewer could open.',
      );
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PktViewerScreen(
          filePath: path,
          // This historical link names bytes on disk, not the conversation's
          // current editable draft. Do not draw that draft as a fallback.
          intent: null,
          buildWarnings: buildWarnings,
        ),
      ),
    );
    return (
      handled: true,
      message:
          'Packet Tracer was not found on this device, so the built-in '
          'viewer is showing $name.',
    );
  }

  /// The tap on a `.pkt` path inside an answer. Busy-guarded like every
  /// other chat control, and the outcome is said in a snackbar - a tap that
  /// opened something must say what it did.
  Future<void> _onPktPathTap(String path, ChatMessage message) async {
    if (_busy) return;
    final convo = _conversation;
    final store = _memory;
    final hashes = message.actions
        .where((a) => a.kind == 'pkt_scan' && a.payload['path'] == path)
        .map((a) => a.payload['generatedSha256']?.toString() ?? '')
        .where((h) => RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(h))
        .toSet();
    bool current() =>
        mounted && _conversation == convo && _messages.contains(message);
    if (hashes.length == 1 &&
        message.id != null &&
        store != null &&
        store.ready) {
      final expected = hashes.single.toLowerCase();
      Future<bool> matches(String candidate) async {
        try {
          return candidate.toLowerCase().endsWith('.pkt') &&
              (await digest.sha256.bind(File(candidate).openRead()).first)
                      .toString() ==
                  expected;
        } on FileSystemException {
          return false;
        }
      }

      if (!await matches(path)) {
        if (!mounted || !current()) return;
        final choose = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const LocalizedLabel(
              'Locate original lab file',
              'تحديد موقع ملف المختبر الأصلي',
            ),
            content: const LocalizedLabel(
              'This file is missing or its contents changed. Choose the original .pkt in its new location. Only an exact copy will be linked.',
              'الملف مفقود أو تغيّر محتواه. اختر ملف ‎.pkt الأصلي في موقعه الجديد. لن يتم الربط إلا بنسخة مطابقة.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const LocalizedLabel('Cancel', 'إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const LocalizedLabel('Locate file', 'تحديد موقع الملف'),
              ),
            ],
          ),
        );
        if (choose != true || !current()) return;
        try {
          final picked = await FileDialogs.instance.pickFile(
            type: FileType.custom,
            allowedExtensions: ['pkt'],
          );
          final replacement = picked?.path;
          if (replacement == null || replacement.isEmpty || !current()) return;
          if (!await matches(replacement)) {
            if (mounted && current()) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: LocalizedLabel(
                    'Not the same lab file. Link unchanged.',
                    'الملف مختلف. لم يتغير الارتباط.',
                  ),
                ),
              );
            }
            return;
          }
          if (!mounted || !current()) return;
          final updated = message.copyWith(
            text: message.text.replaceAll(path, replacement),
            actions: [
              for (final a in message.actions)
                if (a.payload['path'] == path &&
                    {'pkt_scan', 'pkt_open', 'pkt_export'}.contains(a.kind))
                  ChatAction(
                    kind: a.kind,
                    summary: a.summary,
                    payload: {
                      ...a.payload,
                      'path': replacement,
                      'name': File(replacement).uri.pathSegments.last,
                    },
                  )
                else
                  a,
            ],
          );
          await store.updateChat(message.id!, updated);
          if (!mounted || !current()) return;
          _setState(() => _messages[_messages.indexOf(message)] = updated);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: LocalizedLabel(
                'Verified file linked. Tap its name to open.',
                'رُبط الملف بعد التحقق. اضغط على اسمه لفتحه.',
              ),
            ),
          );
        } catch (_) {
          if (mounted && current()) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: LocalizedLabel(
                  'Could not relink this file.',
                  'تعذرت إعادة ربط الملف.',
                ),
              ),
            );
          }
        }
        return;
      }
      if (!mounted || !current()) return;
    }
    final result = await _openPktArtifact(path);
    if (!mounted || result.message.isEmpty) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(result.message),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// The small print under an answer naming the backend that produced it
  /// was retired: the AI pill in the top bar carries that state now.
  /// Who said it and when. The name is a label rather than a badge: the
  /// bubble's own alignment already says who spoke, and this is the part a
  /// person scans when they come back to a conversation an hour later.
  Widget _messageHeader(bool isUser, bool isError, String stamped) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s4, left: 2, right: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isError
                ? 'App'
                : isUser
                ? 'You'
                : 'Assistant',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (stamped.isNotEmpty) ...[
            const SizedBox(width: AppTheme.s6),
            Text(
              stamped,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.7,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _avatar(bool isUser, bool isError) {
    final scheme = Theme.of(context).colorScheme;
    // The assistant gets the one saturated mark in the conversation - a
    // solid primary disc with a sparkle - so "who can act on the world"
    // is visible without reading a word. The user stays quiet.
    final background = isError
        ? AppPalette.dangerFill(scheme)
        : isUser
        ? scheme.surfaceContainerHighest
        : scheme.primary;
    final foreground = isError
        ? AppPalette.danger(scheme)
        : isUser
        ? scheme.onSurfaceVariant
        : scheme.onPrimary;
    final icon = isError
        ? Icons.report_gmailerrorred_outlined
        : isUser
        ? Icons.person_outline
        : Icons.auto_awesome;
    return Padding(
      padding: const EdgeInsets.only(top: AppTheme.s18),
      child: CircleAvatar(
        radius: 14,
        backgroundColor: background,
        child: Icon(icon, size: 15, color: foreground),
      ),
    );
  }

  /// HH:mm from the stored ISO string, or '' when the row has no timestamp
  /// (older transcripts) - an invented time would be worse than none.
  static String _stamp(String createdAt) => ChatScreen._stamp(createdAt);

  /// The row under a message. Always visible rather than hover-only: hover
  /// does not exist on a tablet, and a control that appears only on hover is a
  /// control half the users never find.
  Widget _messageActions(int index, ChatMessage message, bool isUser) {
    final theme = Theme.of(context);
    final muted = AppPalette.mutedText(theme.colorScheme);
    final style = TextButton.styleFrom(
      foregroundColor: muted,
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.s4),
      minimumSize: const Size(44, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: theme.textTheme.labelSmall,
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppTheme.s4),
      child: Row(
        children: [
          if (!isUser && SpeechService.ttsSupported)
            TextButton.icon(
              style: style,
              onPressed: () => _speakMessage(message.text),
              icon: Icon(
                _speakingKey == message.text
                    ? Icons.stop_circle_outlined
                    : Icons.volume_up_outlined,
                size: 14,
                color: muted,
              ),
              label: Text(_speakingKey == message.text ? 'Stop' : 'Listen'),
            ),
          Tooltip(
            message: 'Copy message',
            child: TextButton.icon(
              style: style,
              onPressed: () => _copyMessage(message.text),
              icon: Icon(Icons.copy_all_outlined, size: 14, color: muted),
              label: const LocalizedLabel('Copy', 'نسخ'),
            ),
          ),
          if (isUser) ...[
            TextButton.icon(
              style: style,
              onPressed: _busy ? null : () => _editAndResend(index, message),
              icon: const Icon(Icons.edit_outlined, size: 14),
              label: const LocalizedLabel('Edit', 'تعديل'),
            ),
            if (_canReviewLocalEdit(message))
              IconButton(
                tooltip: localizedCopy(
                  context,
                  'Review plan changes',
                  'مراجعة تغييرات المخطط',
                ),
                onPressed: () => _showLocalEditDiff(message),
                icon: Icon(Icons.difference_outlined, size: 17, color: muted),
              ),
          ] else
            PopupMenuButton<String>(
              tooltip: localizedCopy(
                context,
                'More message actions',
                'إجراءات إضافية للرسالة',
              ),
              enabled: !_busy,
              icon: Icon(Icons.more_horiz, size: 18, color: muted),
              onSelected: (value) {
                if (value == 'again') _regenerate();
                if (value == 'remember') _rememberFromMessage(message);
                if (value == 'nothelp') _markNotHelpful(index);
                if (value == 'shorter') {
                  _setVoicePreference(
                    AssistantVoice.lengthKey,
                    AssistantVoice.concise,
                    'Got it - shorter answers from here.',
                  );
                }
                if (value == 'longer') {
                  _setVoicePreference(
                    AssistantVoice.lengthKey,
                    AssistantVoice.detailed,
                    'Got it - more detail from here.',
                  );
                }
                if (value == 'casual') {
                  _setVoicePreference(
                    AssistantVoice.toneKey,
                    AssistantVoice.casual,
                    'Got it - I\'ll keep it casual.',
                  );
                }
                if (value == 'formal') {
                  _setVoicePreference(
                    AssistantVoice.toneKey,
                    AssistantVoice.formal,
                    'Got it - I\'ll keep it formal.',
                  );
                }
              },
              itemBuilder: (context) => [
                // "Answer again" rewinds the LAST turn. Offering it under an
                // older answer made the menu regenerate a different question
                // than the one it was opened on.
                if (message.role == 'model' &&
                    !_messages.skip(index + 1).any((m) => m.isUser) &&
                    !_messages.skip(index + 1).any((m) => m.role == 'system'))
                  PopupMenuItem(
                    value: 'again',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.refresh),
                      title: LocalizedLabel('Answer again', 'إعادة الإجابة'),
                    ),
                  ),
                PopupMenuItem(
                  value: 'remember',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.bookmark_add_outlined),
                    title: LocalizedLabel('Remember as a rule', 'تذكّر كقاعدة'),
                  ),
                ),
                // The one piece of feedback the corpus learns from: the
                // question behind this answer goes on the list of questions
                // it could not answer.
                PopupMenuItem(
                  value: 'nothelp',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.thumb_down_outlined),
                    title: LocalizedLabel('Not helpful', 'غير مفيد'),
                  ),
                ),
                PopupMenuItem(
                  value: 'shorter',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.compress),
                    title: LocalizedLabel('Shorter answers', 'إجابات أقصر'),
                  ),
                ),
                PopupMenuItem(
                  value: 'longer',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.notes),
                    title: LocalizedLabel('More detail', 'تفاصيل إضافية'),
                  ),
                ),
                PopupMenuItem(
                  value: 'casual',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.chat_bubble_outline),
                    title: LocalizedLabel('Less formal', 'أقل رسمية'),
                  ),
                ),
                PopupMenuItem(
                  value: 'formal',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.work_outline),
                    title: LocalizedLabel('More formal', 'أكثر رسمية'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// "Answer again": the last answer and the turn that produced it are
  /// removed - from the screen AND from the store, or the next reload would
  /// grow the old answer back beneath the new one - and the turn is sent
  /// again as a fresh one, so the new answer takes the old one's place
  /// instead of stacking a duplicate under it.
  ///
  /// Guards: nothing in flight, a user turn to re-ask, and a transcript that
  /// ends on the answer being replaced. The rewrite names only the rows of
  /// the conversation that is open.
  Future<void> _regenerate() async {
    if (_busy) return;
    var lastUser = -1;
    for (var i = _messages.length - 1; i >= 0; i--) {
      if (_messages[i].isUser) {
        lastUser = i;
        break;
      }
    }
    final text = lastUser < 0 ? '' : _messages[lastUser].text;
    if (text.trim().isEmpty) {
      _appendSystem('There is nothing to answer again yet.');
      return;
    }
    if (_messages.last.isUser) {
      _appendSystem('The assistant has not answered that yet.');
      return;
    }
    final conversation = _conversation;
    await _truncateFrom(lastUser, _messages[lastUser]);
    // The rewrite belongs to the conversation it was asked in: if the user
    // switched away while the store was being cut, the re-ask must not land
    // in a different transcript.
    if (!mounted || _conversation != conversation) return;
    _input.text = text;
    await _send();
  }

  /// Remove the turn at [index] and everything after it, on screen and in
  /// the store. The one primitive both history rewrites share: "Answer
  /// again" cuts from the last user turn, "Edit and resend" from the turn
  /// being edited.
  ///
  /// The screen is cut first, then the rows: the store cut is what makes the
  /// rewrite real, but the user must never watch a turn they asked to
  /// disappear flicker back because a query was slow. Anything that existed
  /// to serve the removed tail goes with it - quick replies answered it, the
  /// retry buffer held its text, the activity panel described its work. A
  /// store that cannot follow is said out loud rather than swallowed: a
  /// silent failure here is the old branch resurrecting on the next reload,
  /// which is the exact bug this truncation exists to fix.
  Future<void> _truncateFrom(int index, ChatMessage message) async {
    if (index < 0 || index >= _messages.length) return;
    final conversation = _conversation;
    _cancelReveal();
    _setState(() {
      _messages = _messages.sublist(0, index);
      _quickReplies = const [];
      _failedText = null;
      _activity = const [];
    });
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    try {
      await mem.deleteChatFrom(
        conversation,
        fromId: message.id,
        fromCreatedAt: message.createdAt,
        fromRole: message.role,
        fromText: message.text,
      );
    } catch (e) {
      _appendSystem(
        'The transcript could not be rewritten on this device ($e). The '
        'removed turns may come back when this chat is reopened.',
      );
    }
  }

  ChatMessage _makeUserTurn(String text, List<ChatImage> attachments) =>
      ChatMessage(
        role: 'user',
        text: text,
        images: attachments,
        createdAt: DateTime.now().toIso8601String(),
      );

  /// An edited draft reaches here only after its new chat is opened.
  Future<ChatMessage> _commitUserTurn(
    ChatMessage turn, {
    bool openActivity = false,
  }) async {
    final checkpoint = _pendingChatPlanCheckpoint;
    _pendingChatPlanCheckpoint = '';
    final conversation = _conversation;
    _setState(() {
      _messages = [..._messages, turn];
      _activity = const [];
      if (openActivity) _activityOpen = true;
    });
    _jumpToEnd();

    final mem = _memory;
    if (mem == null || !mem.ready) return turn;
    try {
      final id = await mem.logChat(turn, conversation: conversation);
      final stored = turn.copyWith(id: id);
      try {
        if (checkpoint.isNotEmpty) {
          await mem.saveChatPlanCheckpoint(conversation, id, checkpoint);
        }
      } catch (_) {
        // Failing to store an optional checkpoint must not lose a sent turn.
      }
      if (mounted && conversation == _conversation) {
        _setState(() {
          final index = _messages.indexWhere(
            (message) => identical(message, turn),
          );
          if (index >= 0) _messages[index] = stored;
        });
      }
      return stored;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: LocalizedLabel.message(
              'Could not save this message: {0}',
              'تعذّر حفظ الرسالة — {0}',
              ['$e'],
            ),
          ),
        );
      }
      return turn;
    }
  }

  Future<void> _editAndResend(int index, ChatMessage message) async {
    if (_busy || !message.isUser || index < 0 || index >= _messages.length) {
      return;
    }
    final source = _conversation;
    final memory = _memory;
    final id = message.id;
    var canRevert = false;
    try {
      canRevert =
          id != null &&
          memory != null &&
          memory.ready &&
          await memory.hasChatPlanCheckpoint(source, id);
    } catch (_) {}
    if (!mounted ||
        source != _conversation ||
        _busy ||
        index >= _messages.length ||
        !identical(_messages[index], message)) {
      return;
    }
    final later = _messages.length - index - 1;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const LocalizedLabel(
          'Edit or revert message',
          'تعديل الرسالة أو التراجع عنها',
        ),
        content: Text(
          canRevert
              ? 'Start from the local plan before this message in a new chat. This message and ${later == 1 ? '1 later message' : '$later later messages'} stay in the original under Chats. No simulator changes or files are undone.'
              : 'No earlier plan checkpoint is available for this message. You can reuse its text as a new draft without changing this chat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          if (canRevert)
            TextButton(
              onPressed: () => Navigator.pop(context, 'revert'),
              child: const LocalizedLabel(
                'Revert in new chat',
                'التراجع في محادثة جديدة',
              ),
            ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, canRevert ? 'edit' : 'copy'),
            child: Text(canRevert ? 'Edit in new chat' : 'Use as new draft'),
          ),
        ],
      ),
    );
    if (!mounted || source != _conversation || _busy || choice == null) return;
    if (choice == 'revert') {
      await _openChatRevertBranch(message);
      return;
    }
    _setState(() {
      _editingMessage = choice == 'edit' ? message : null;
      _input.text = message.text;
      _input.selection = TextSelection.collapsed(offset: _input.text.length);
    });
    _composerFocus.requestFocus();
  }

  Future<bool> _openChatRevertBranch(ChatMessage message) async {
    final mem = _memory;
    final id = message.id;
    if (_busy || mem == null || !mem.ready || id == null) return false;
    final source = _conversation;
    final branch = 'reverted-${DateTime.now().microsecondsSinceEpoch}';
    _setState(() {
      _busy = true;
      _status = 'Opening the earlier local plan…';
      _chatPlanForkPending = true;
    });
    var saved = false;
    try {
      saved = await mem.forkBeforeChatMessage(source, id, branch);
    } catch (_) {
      // The single store transaction leaves both chats untouched on error.
    }
    if (!mounted || source != _conversation) return false;
    if (!saved) {
      _setState(() {
        _busy = false;
        _chatPlanForkPending = false;
        _status =
            'Could not open the earlier plan. Your original chat is unchanged.';
      });
      return false;
    }
    _input.clear();
    try {
      // The fork deliberately has no artifact or keychain data to restore.
      await _openConversation(branch, localPlanFork: true);
      return mounted && branch == _conversation;
    } finally {
      if (mounted) {
        _setState(() {
          _busy = false;
          _chatPlanForkPending = false;
        });
      }
    }
  }

  Future<void> _sendEditedBranch(ChatMessage message, String text) async {
    final staged = List<ChatImage>.of(_pending);
    if (!await _openChatRevertBranch(message)) return;
    _pending = staged;
    _input.text = text;
    await _send();
  }

  void _cancelMessageEdit() {
    if (_chatPlanForkPending) return;
    _setState(() {
      _editingMessage = null;
      _input.clear();
    });
    _composerFocus.unfocus();
  }

  /// Stop an in-flight progressive reveal WITHOUT writing its answer down.
  /// [settle] always persists - right when the answer survived (the screen
  /// went away, the next turn arrived), wrong when the turn it belongs to
  /// was just truncated: letting it finish would log the removed answer and
  /// grow the deleted branch straight back into the store.
  void _cancelReveal() {
    _reveal?.cancel();
    _reveal = null;
    _revealFinish = null;
    _revealPersist = null;
  }

  /// "Always use OSPF" typed plainly is a preference stated out loud: it
  /// goes into the same rule store the "Remember as a rule" button writes,
  /// so the planner applies it to every later parse. Gated by the
  /// Learn-automatically setting, and quiet when off or already learned.
  Future<void> _autoTeachPreference(String text) async {
    final settings = _settings;
    if (settings == null || !settings.autoTeach) return;
    if (!PlannerMemoryService.isPreferenceStatement(text)) return;
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    try {
      final trimmed = text.trim();
      final already = (await mem.allRules()).any(
        (r) => r.ruleText.trim().toLowerCase() == trimmed.toLowerCase(),
      );
      if (already) return;
      await mem.addRule(trimmed);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Learned as a rule: {0}',
            'تعلّم التطبيق قاعدة — {0}',
            ['$trimmed'],
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      // A rule that fails to save must never cost the turn that stated it.
    }
  }

  /// Save an explicitly requested routing preference without interpreting it
  /// as a change to the plan that happens to be open in this conversation.
  Future<bool> _handleRememberedRoutingRequest(String text) async {
    final request = ClarificationService.rememberedRoutingRequest(text);
    if (request == null) return false;

    final userTurn = _makeUserTurn(text, const []);
    _state.observe(userTurn).withIntent(_lastIntent);
    await _commitUserTurn(userTurn);

    final store = _memory;
    var answer = '';
    if (store == null || !store.ready) {
      answer =
          'I could not save that preference because local memory is '
          'unavailable. The current lab is unchanged.';
    } else {
      try {
        final alreadySaved = (await store.clarificationAnswers()).any(
          (row) =>
              '${row['question_id'] ?? ''}' == DesignBrief.routing &&
              '${row['answer'] ?? ''}'.toLowerCase() == request.protocol &&
              '${row['venue'] ?? ''}'.toLowerCase() == request.venue,
        );
        if (!alreadySaved) {
          await store.rememberClarification(
            DesignBrief.routing,
            request.protocol,
            venue: request.venue,
          );
        }
        final scope = request.venue.isEmpty
            ? 'future labs'
            : 'future ${request.venue} labs';
        answer = alreadySaved
            ? '${request.protocol.toUpperCase()} is already saved for $scope. '
                  'The current lab is unchanged.'
            : 'Saved ${request.protocol.toUpperCase()} for $scope. The '
                  'current lab is unchanged.';
      } catch (_) {
        answer =
            'I could not save that preference in local memory. The '
            'current lab is unchanged.';
      }
    }
    await _appendOfflineAnswer(answer);
    return true;
  }

  /// "This is for the office", "40 users", "I'm a beginner": environment
  /// facts stated in passing, folded into ONE remembered profile instead of
  /// being re-derived per message and forgotten. The advisor falls back to
  /// it whenever a later message leaves a fact unsaid, and the Memory
  /// screen shows and corrects it. Same gates as [_autoTeachPreference] -
  /// Learn-automatically must be on, and a save failure never costs the
  /// turn. Quiet unless something NEW was learned: re-stating a known fact
  /// is not a notification.
  Future<void> _updateEnvironmentProfile(String text) async {
    final settings = _settings;
    if (settings == null || !settings.autoTeach) return;
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    try {
      final merged = EnvironmentProfileService.learnFrom(
        text,
        await mem.environmentProfile(),
      );
      if (merged == null) return;
      await mem.setEnvironmentProfile(merged);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message('Noted: {0}', 'تم التسجيل — {0}', [
            '${merged.summaryLine}',
          ]),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      // Learning the environment must never cost the turn that stated it.
    }
  }

  Widget _thumbnail(ChatImage image) {
    final file = File(image.path);
    return Tooltip(
      message: '${image.name} ${image.sizeLabel}',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: file.existsSync()
            ? Image.file(
                file,
                width: 120,
                height: 80,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _brokenThumb(image),
              )
            : _brokenThumb(image),
      ),
    );
  }

  Widget _brokenThumb(ChatImage image) => Container(
    width: 120,
    height: 80,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).dividerColor),
      borderRadius: BorderRadius.circular(6),
    ),
    child: LocalizedLabel.message(
      'missing\n{0}',
      'مفقود\n{0}',
      ['${image.name}'],
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 10),
    ),
  );

  /// The advice card: an `advice_card` action draws as the structured card
  /// (recommendation highlighted, options, "Plan this") instead of the
  /// standard approve-gated card. "Plan this" sends the advisor's plan-able
  /// sentence as a normal turn - the planner parses it, the validator gates
  /// it - and marks the card done, the same record [_runAction] keeps.
  Widget _adviceCard(
    int messageIndex,
    int actionIndex,
    ChatAction action,
    bool done,
  ) {
    return AdviceCardWidget(
      key: ValueKey('advice-card-$messageIndex-$actionIndex'),
      payload: action.payload,
      onPlanThis: done
          ? null
          : () {
              final brief = '${action.payload['planBrief'] ?? ''}'.trim();
              if (brief.isEmpty) return;
              _markActionExecuted(messageIndex, actionIndex);
              _sendQuickReply(brief);
            },
    );
  }

  /// Record an action as done without an [_runAction] execution behind it -
  /// "Plan this" runs by sending a turn, not by executing a payload.
  void _markActionExecuted(int messageIndex, int actionIndex) {
    final message = _messages[messageIndex];
    final updated = message.copyWith(
      executed: [...message.executed, actionIndex.toString()],
    );
    _setState(() {
      _messages = [..._messages];
      _messages[messageIndex] = updated;
    });
    final mem = _memory;
    if (mem != null && mem.ready && message.id != null) {
      mem.updateChat(message.id!, updated).catchError((_) {});
    }
  }

  Widget _actionCard(
    int messageIndex,
    int actionIndex,
    ChatAction action,
    bool done,
  ) {
    final blockReason = _buildBlockReason(action);
    final actionRevision = (action.payload['revision'] ?? '').toString();
    final actionBuildRevision = (action.payload['buildRevision'] ?? '')
        .toString();
    final expiredBuildCard =
        action.kind == 'pkt_generate' &&
        (_lastIntent == null ||
            actionRevision != _lastIntent!.revision ||
            actionBuildRevision != _lastIntent!.buildRevision);
    final chooseDesignFirst =
        !expiredBuildCard &&
        action.kind == 'pkt_generate' &&
        _lastIntent != null &&
        _lastIntent!.nodes.isNotEmpty &&
        !_hasChosenNetworkDesign(_lastIntent);
    final plan = _lastIntent;
    final card = ChatActionCard(
      action: action,
      done: done,
      busy: _busy,
      target: _target,
      currentPlan: plan,
      ptInstalled: _ptInstalled,
      blockReason: blockReason,
      expiredBuildCard: expiredBuildCard,
      chooseDesignFirst: chooseDesignFirst,
      repairWouldHelp: blockReason != null && _repairWouldHelp(),
      blockingFindings: plan == null ? const [] : _blockingFindings(plan),
      onApprove: () => _runAction(messageIndex, actionIndex),
      onReject: () => _rejectAction(messageIndex, actionIndex, action),
      onModify: () => _modifyAction(messageIndex, actionIndex, action),
      onChooseDesign: () async {
        await _chooseNetworkDesignOnly();
      },
      onFixPlan: () => _sendQuickReply('fix the plan'),
      onShowBlockers: () =>
          _sendQuickReply('what do I need to change to fix the plan?'),
      onApplyFindingFix: (fixKind) => _sendQuickReply('apply fix: $fixKind'),
    );
    final before = _previousIntent;
    if (expiredBuildCard ||
        done ||
        action.kind != 'pkt_generate' ||
        before == null ||
        plan == null ||
        before.projectName != plan.projectName ||
        identical(before, plan)) {
      return card;
    }
    final changes = PlanVersionDiff.compare(before, plan);
    if (changes.isEmpty) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExpansionTile(
          leading: const Icon(Icons.difference_outlined),
          title: Text(
            Localizations.localeOf(context).languageCode == 'ar'
                ? 'مراجعة التغييرات قبل البناء'
                : 'Review changes before building',
          ),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                changes.toMarkdown().replaceAll('**', '').replaceAll('`', ''),
                textDirection: TextDirection.ltr,
              ),
            ),
          ],
        ),
        card,
      ],
    );
  }

  /// Re-send the turn that failed, straight from the retry button.
  Future<void> _retry() async {
    final text = _failedText;
    if (text == null || text.trim().isEmpty) return;
    _failedText = null;
    _input.text = text;
    await _send();
  }

  /// Pick a Packet Tracer save and keep it as this device's template seed.
  ///
  /// This is the step that replaces the whole sidecar template library on a
  /// machine that cannot run the extractor. It happens once: the save is
  /// copied into the app's own documents directory, which on Android is
  /// app-private and needs no runtime permission.
  Future<void> _importSeedPkt() async {
    if (_busy) return;
    _setState(() => _busy = true);
    try {
      final picked = await FileDialogs.instance.pickFile(type: FileType.any);
      if (picked == null) return;
      final path = picked.path;
      if (path == null) {
        _appendSystem(
          'That file has no readable path on this device, so it cannot be '
          'used as a seed. Copy it into Downloads first and pick it there.',
        );
        return;
      }
      final dir = await getApplicationDocumentsDirectory();
      final library = OnDevicePktBuilder.installSeed(File(path), dir);
      if (!mounted) return;
      _setState(() {
        _seedHint =
            '${HumanLanguage.count(library.devices.length, 'device template')}: '
            '${(library.kinds.toList()..sort()).join(', ')}';
      });
      final audit = await OnDevicePktBuilder.auditInBackground(
        await File(path).readAsBytes(),
      );
      if (!mounted) return;
      _appendSystem(
        '**Seed imported.** I can now build '
        '${audit.kinds.toList()..sort()}\n\n'
        'The file stays on this device. Use "Build a .pkt on this device" to '
        'compile the current plan.',
      );
    } on OnDeviceBuildError catch (e) {
      _appendSystem(e.message);
    } catch (e) {
      _appendSystem('Could not import that save: $e');
    } finally {
      if (mounted) _setState(() => _busy = false);
    }
  }

  /// Compile the standing plan into a .pkt on this device.
  ///
  /// The phone's route: no sidecar, no PC, no network. Everything it cannot
  /// do is written into the report rather than left for the user to discover
  /// in Packet Tracer.
  Future<void> _buildOnDevice() async {
    final intent = _lastIntent;
    if (intent == null || intent.nodes.isEmpty) {
      _appendSystem(
        'There is no plan to build yet. Describe the network you want first.',
      );
      return;
    }
    if (_busy) return;
    _setState(() => _busy = true);
    try {
      final identity = _actionIdentity(intent);
      final approved = await PktBuildReview.show(
        context,
        plan: intent,
        readiness: _readiness(intent),
        arabic: BidiText.isRtl(_lastBrief) ? true : null,
      );
      if (!approved || !_actionIsCurrent(identity)) return;
      // engineHealthy: false so every failure answers with guidance instead
      // of silently deferring to an engine this screen is not about.
      final result = await _compilePktOnDevice(
        intent: intent,
        drawing: _layout,
        engineHealthy: false,
      );
      if (result == null) {
        _appendSystem(
          'This device has no bundled template library and no imported '
          'seed. Use "Import a seed .pkt" first - one real Packet Tracer '
          'save teaches this device the device models it can build.',
        );
        return;
      }
      _appendSystem(result.text);
    } finally {
      if (mounted) _setState(() => _busy = false);
    }
  }

  /// Send the last built .pkt out of the app - to a PC over WhatsApp,
  /// Drive, email, whatever the share sheet offers. The build directory is
  /// app-private on Android, so this is the way the file leaves the phone.
  Future<void> _shareArtifact() async {
    final path = _artifactPath.trim();
    if (path.isEmpty) {
      _appendSystem('Nothing to share yet - build a .pkt first.');
      return;
    }
    final file = File(path);
    if (!file.existsSync()) {
      _appendSystem('That file is gone from this device: $path');
      return;
    }
    try {
      final files = <XFile>[XFile(path)];
      // The manifest travels with the file when it exists: it is what
      // tells a generated save apart from a hand-made one on the PC.
      final manifest = File('$path.netbuilder.json');
      if (manifest.existsSync()) files.add(XFile(manifest.path));
      await SharePlus.instance.share(
        ShareParams(
          files: files,
          text: _artifactName.isEmpty ? 'NetBuilder .pkt' : _artifactName,
          title: _artifactName,
        ),
      );
    } catch (e) {
      _appendSystem('Could not open the share sheet: $e');
    }
  }

  /// Share the conversation itself as a markdown document, through the same
  /// system share sheet the .pkt leaves by. The transcript is the record of
  /// what was asked and answered, and it travels as text so it can be pasted
  /// into a ticket or a README exactly as it reads here: message text goes
  /// out verbatim, so fenced code arrives still fenced and runnable.
  ///
  /// No file is written and no network is touched - the share sheet is the
  /// only way out, which is the same boundary the .pkt share keeps.
  Future<void> _shareTranscript() async {
    if (_messages.isEmpty) {
      _appendSystem('Nothing to share yet - this conversation is empty.');
      return;
    }
    // The document itself is [ChatScreen.transcriptMarkdown] - kept pure so
    // the format is pinned by tests, not by a run through the share sheet.
    final text = ChatScreen.transcriptMarkdown(
      _messages,
      conversation: _conversation,
    );
    try {
      await SharePlus.instance.share(
        ShareParams(text: text, title: 'NetBuilder chat - $_conversation'),
      );
    } catch (e) {
      _appendSystem('Could not open the share sheet: $e');
    }
  }

  /// The context report, opened on demand from the tools sheet.
  ///
  /// This used to be a permanent strip between the transcript and the
  /// composer. It is real information - how much of the window the
  /// conversation has used, and what the last request actually carried - but
  /// as always-on furniture it was the first thing that made the chat look
  /// like a debugging console. Asked for, it is exactly the right answer to
  /// "why did the assistant forget that?".
  void _showContextReport() {
    final plan = ContextBudget.plan(
      history: _messages.where((m) => !m.isError).toList(),
      systemContext: '',
      pendingText: _input.text,
      budgetTokens: _contextTokens,
      runtimeWindowTokens: _window.tokens,
      runtimeWindowSource: _window.source,
      runtimeWindowAssumed: _window.isAssumed,
    );
    showChatContextReportSheet(
      context: context,
      plan: plan,
      report: _requestReport ?? plan.report,
      windowHint: _window.hint,
      memoriesBlock: _chat?.lastPlan?.memoriesBlock ?? '',
      memoriesText: _memories,
    );
  }

  /// Says out loud when the runtime - not the app's setting - is what limits
  /// how much conversation the chat can hold, and what to do about it.
  ///
  /// Without this the only explanation lived inside the on-demand context
  /// report: the chat simply "forgot", with nothing on screen connecting that
  /// to Ollama's 4k default.
  Widget _contextWindowNotice() => ContextWindowNotice(
    tokens: _window.tokens,
    source: _window.source,
    hint: _window.hint,
    onDetails: _showContextReport,
    onOpenSettings: _openSettings,
  );

  /// The network this conversation is standing on, in one quiet line above
  /// the box: "Following: 2 routers Â· 4 switches Â· 10 PCs".
  String _standingLabLine() {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) return '';
    final counts = <String, int>{};
    for (final node in plan.nodes) {
      counts.update(node.type, (value) => value + 1, ifAbsent: () => 1);
    }
    const order = <String>[
      'router',
      'wireless-router',
      'switch',
      'wireless',
      'firewall',
      'server',
      'pc',
      'laptop',
      'tablet',
      'phone',
      'printer',
    ];
    const labels = <String, String>{
      'router': 'router',
      'wireless-router': 'wireless router',
      'switch': 'switch',
      'wireless': 'AP',
      'firewall': 'firewall',
      'server': 'server',
      'pc': 'PC',
      'laptop': 'laptop',
      'tablet': 'tablet',
      'phone': 'phone',
      'printer': 'printer',
    };
    final parts = <String>[
      for (final type in order)
        if ((counts[type] ?? 0) > 0)
          HumanLanguage.count(counts[type]!, labels[type]!),
      for (final entry in counts.entries)
        if (!labels.containsKey(entry.key))
          HumanLanguage.count(entry.value, entry.key),
    ];
    if (parts.isEmpty) return '';
    return 'Current lab: ${parts.join(' Â· ')}';
  }

  Widget _composer({required bool compact, required double height}) {
    final scheme = Theme.of(context).colorScheme;
    return ChatComposer(
      compact: compact,
      accessoryHeight: (height * 0.30).clamp(0.0, 210.0),
      busy: _busy,
      standing: _standingLabLine(),
      canCancelWhileBusy:
          !_chatPlanForkPending &&
          (_activeRequestSnapshotPendingToken == null ||
              _generation.isCurrent(_activeRequestSnapshotPendingToken!)),
      editing: _editingMessage != null,
      input: _input,
      focusNode: _composerFocus,
      skillMenu: _skillMenu.isNotEmpty && !_busy ? _skillMenuCard() : null,
      planPrompt: _planPrompt == null
          ? null
          : _planPromptCard(_planPrompt!, scheme),
      quickReplies: _skillMenu.isEmpty && _editingMessage == null
          ? _quickReplies
          : const <String>[],
      pending: _pending,
      voiceAvailable: SpeechService.speechSupported,
      listening: _listening,
      onToggleVoice: _toggleVoiceInput,
      onChooseVoiceLanguage: _chooseVoiceLanguage,
      onSend: _send,
      onCancelGeneration: _cancelGeneration,
      onOpenTools: _openTools,
      showLookup: true,
      onLookup: _settings?.allowsCloud == true && _pending.isEmpty
          ? _lookupLastQuestion
          : null,
      onCancelEdit: _cancelMessageEdit,
      onQuickReply: _sendQuickReply,
      onRemovePending: (image) => _setState(
        () => _pending = _pending.where((i) => i.path != image.path).toList(),
      ),
      onPickImage: _pickImageFiles,
      onAttachScreenshot: _attachScreenshot,
      onPickPkt: _pickPkt,
      onPaste: _pasteText,
    );
  }
}
