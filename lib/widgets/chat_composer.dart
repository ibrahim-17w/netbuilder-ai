import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_message.dart';
import '../services/bidi_text.dart';
import '../services/settings_service.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';

/// An editor for the original, live draft. It has no submit path: Enter makes
/// a new line, and both Done and system Back leave the draft in the composer.
class _ExpandedPromptDraft extends StatelessWidget {
  const _ExpandedPromptDraft({required this.input});
  final TextEditingController input;

  @override
  Widget build(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(
        title: Text(arabic ? 'تعديل المسودة' : 'Edit draft'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(arabic ? 'تم' : 'Done'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: input,
            builder: (_, value, child) => Directionality(
              textDirection:
                  (value.text.isEmpty ? arabic : BidiText.isRtl(value.text))
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              child: child!,
            ),
            child: TextField(
              key: const ValueKey('expanded-prompt-input'),
              controller: input,
              autofocus: true,
              expands: true,
              maxLines: null,
              minLines: null,
              textAlignVertical: TextAlignVertical.top,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                labelText: arabic ? 'الرسالة' : 'Message',
                alignLabelWithHint: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The message box and the suggestions that sit directly above it.
///
/// This is a leaf widget: it owns no conversation state. The screen supplies
/// the controller, focus node, attachments and callbacks, while the cards for
/// skills and plan questions are built by the screen and passed in ready to
/// display. That keeps the composition root in [ChatScreen] without making the
/// composer reach back into it for every action.
class ChatComposer extends StatelessWidget {
  final bool busy;
  final bool compact;

  /// Voice input: the mic shows only when the platform can listen.
  final bool voiceAvailable;
  final bool listening;
  final VoidCallback? onToggleVoice;
  final VoidCallback? onChooseVoiceLanguage;
  final double accessoryHeight;
  final bool canCancelWhileBusy;
  final bool editing;
  final TextEditingController input;
  final FocusNode focusNode;
  final List<String> quickReplies;
  final List<ChatImage> pending;
  final Widget? skillMenu;
  final Widget? planPrompt;

  /// The network the conversation is standing on, in one quiet line above
  /// the box. Empty when nothing is planned yet. It keeps "build it" from
  /// feeling like a guess about which lab.
  final String standing;
  final VoidCallback onSend;
  final VoidCallback onCancelGeneration;
  final VoidCallback onOpenTools;
  final VoidCallback? onLookup;
  final bool showLookup;
  final VoidCallback onCancelEdit;
  final ValueChanged<String> onQuickReply;
  final ValueChanged<ChatImage> onRemovePending;
  final VoidCallback onPickImage;
  final VoidCallback onAttachScreenshot;
  final VoidCallback onPickPkt;
  final VoidCallback onPaste;

  const ChatComposer({
    super.key,
    required this.busy,
    required this.editing,
    required this.input,
    required this.focusNode,
    required this.quickReplies,
    required this.pending,
    required this.onSend,
    required this.onCancelGeneration,
    required this.onOpenTools,
    this.showLookup = false,
    this.onLookup,
    required this.onCancelEdit,
    required this.onQuickReply,
    required this.onRemovePending,
    required this.onPickImage,
    required this.onAttachScreenshot,
    required this.onPickPkt,
    required this.onPaste,
    this.skillMenu,
    this.planPrompt,
    this.standing = '',
    this.canCancelWhileBusy = true,
    this.voiceAvailable = false,
    this.listening = false,
    this.onToggleVoice,
    this.onChooseVoiceLanguage,
    this.compact = false,
    this.accessoryHeight = 210,
  });

  Future<void> _expandDraft(BuildContext context) async {
    final wasFocused = focusNode.hasFocus;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _ExpandedPromptDraft(input: input),
      ),
    );
    if (context.mounted && wasFocused) focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => _buildAtWidth(
      context,
      bounds.hasBoundedWidth
          ? bounds.maxWidth
          : MediaQuery.sizeOf(context).width,
    ),
  );

  Widget _buildAtWidth(BuildContext context, double width) {
    final scheme = Theme.of(context).colorScheme;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    String say(String en, String ar) => arabic ? ar : en;
    final narrow = width < 600;
    // The real platform capability, not defaultTargetPlatform: the widget-test
    // binding reports android for every test. This is the same switch the
    // phone's offline builder and engine paths use.
    final mobile = SettingsService.isMobile;
    // On a phone the keyboard can take half the screen. While it is open the
    // suggestions are hidden: they were pushing the field up and leaving the
    // person typing into a box with almost no room left.
    // Scaffold consumes the inset before it passes MediaQuery to its body.
    // Read from the view as well; the resized chat layout rebuilds on IME changes.
    final keyboardOpen =
        MediaQuery.viewInsetsOf(context).bottom > 0 ||
        (View.maybeOf(context)?.viewInsets.bottom ?? 0) > 0;
    final phoneComposer = (mobile && narrow) || width < 465;
    // A landscape phone leaves the opening screen about a hundred pixels for
    // the box. Suggestion chips there cost more than they give: the welcome
    // screen above already carries them and scrolls.
    final shortScreen = compact || MediaQuery.sizeOf(context).height < 420;
    final maxAccessories =
        phoneComposer && keyboardOpen && skillMenu == null && planPrompt == null
        ? accessoryHeight.clamp(0.0, 52.0).toDouble()
        : accessoryHeight;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          narrow ? 8 : 12,
          shortScreen ? 2 : 4,
          narrow ? 8 : 12,
          shortScreen ? 4 : (narrow ? 8 : 10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (editing ||
                skillMenu != null ||
                planPrompt != null ||
                quickReplies.isNotEmpty ||
                pending.isNotEmpty ||
                standing.isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxAccessories),
                child: SingleChildScrollView(
                  primary: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (editing)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppTheme.s6),
                          child: Material(
                            color: scheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(AppTheme.rMd),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                    color: scheme.onSecondaryContainer,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      say(
                                        'Editing a draft. Sending opens a new chat from before this message.',
                                        'أنت تعدّل مسودة. يؤدي الإرسال إلى بدء محادثة جديدة من قبل هذه الرسالة.',
                                      ),
                                      style: TextStyle(
                                        color: scheme.onSecondaryContainer,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: onCancelEdit,
                                    child: Text(say('Cancel', 'إلغاء')),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      // The "/" menu: what the app can do, while a command is being
                      // typed. It sits closest to the box because it is about the very
                      // next keystroke.
                      if (skillMenu != null)
                        KeyedSubtree(
                          key: const ValueKey('skill-menu'),
                          child: skillMenu!,
                        ),
                      // A plan question waiting on an answer - the headcount a brief
                      // stated versus the PCs it listed, for one - sits directly above
                      // the box as a short list of options, so it is read and answered
                      // where the next message would be typed.
                      if (planPrompt != null)
                        KeyedSubtree(
                          key: const ValueKey('plan-prompt'),
                          child: planPrompt!,
                        ),
                      // The assistant's own suggestions, as one-tap chips: a chat where
                      // the answer is "say \"use ospf\"" should make that a button, not
                      // a typing exercise.
                      if (skillMenu == null &&
                          planPrompt == null &&
                          pending.isEmpty &&
                          quickReplies.isNotEmpty &&
                          !busy &&
                          !((mobile && keyboardOpen) || shortScreen))
                        Padding(
                          key: const ValueKey('quick-replies'),
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              // Each chip is a suggested NEXT MESSAGE, not a label:
                              // a screen reader hears what tapping it will do.
                              for (final quick in quickReplies.take(4))
                                Semantics(
                                  label: 'Suggested next step: $quick',
                                  button: true,
                                  onTap: () => onQuickReply(quick),
                                  child: ExcludeSemantics(
                                    child: ActionChip(
                                      avatar: const Icon(
                                        Icons.bolt_outlined,
                                        size: 15,
                                      ),
                                      label: Text(
                                        quick,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      onPressed: () => onQuickReply(quick),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      if (pending.isNotEmpty)
                        Padding(
                          key: const ValueKey('pending-chips'),
                          padding: const EdgeInsets.only(bottom: 4),
                          child: phoneComposer
                              ? SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      for (final image in pending)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            right: 6,
                                          ),
                                          child: _attachmentChip(image),
                                        ),
                                    ],
                                  ),
                                )
                              : Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final image in pending)
                                      _attachmentChip(image),
                                  ],
                                ),
                        ),
                      // WHAT THE CONVERSATION IS STANDING ON. One muted line, not a
                      // card: the lab is context for the sentence being typed, and a
                      // chat that has a plan should say so where the next message is
                      // written. Hidden on a landscape phone and while the keyboard is
                      // open, where the transcript needs the rows more.
                      if (standing.isNotEmpty && !shortScreen && !keyboardOpen)
                        Padding(
                          key: const ValueKey('composer-standing-lab'),
                          padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.hub_outlined,
                                size: 13,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  standing,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            // One unified composer capsule - field, attach and send inside a
            // single rounded surface, the way a modern chat input reads. A
            // focus ring (a tinted border plus a soft glow) says "I am
            // listening" the moment the field takes the caret.
            AnimatedBuilder(
              animation: focusNode,
              builder: (context, _) {
                final focused = focusNode.hasFocus;
                final attach = PopupMenuButton<String>(
                  tooltip: say('Attach', 'إضافة مرفق'),
                  icon: const Icon(Icons.add_circle_outline),
                  onSelected: (value) {
                    if (value == 'image') {
                      onPickImage();
                    } else if (value == 'screenshot') {
                      onAttachScreenshot();
                    } else if (value == 'pkt') {
                      onPickPkt();
                    } else if (value == 'paste') {
                      onPaste();
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'image',
                      child: ListTile(
                        dense: true,
                        leading: const Icon(Icons.add_photo_alternate_outlined),
                        title: Text(
                          say('Photo or image file', 'صورة أو ملف صورة'),
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'screenshot',
                      child: ListTile(
                        dense: true,
                        leading: const Icon(Icons.photo_library_outlined),
                        title: Text(
                          say(
                            'Screenshot from the run',
                            'لقطة شاشة من التشغيل',
                          ),
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'pkt',
                      child: ListTile(
                        dense: true,
                        leading: const Icon(Icons.router_outlined),
                        title: Text(
                          say(
                            'Packet Tracer save (.pkt)',
                            'ملف Packet Tracer ‏(.pkt)',
                          ),
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'paste',
                      child: ListTile(
                        dense: true,
                        leading: const Icon(Icons.content_paste),
                        title: Text(
                          say('Paste clipboard text', 'لصق نص من الحافظة'),
                        ),
                      ),
                    ),
                  ],
                );
                final field = ValueListenableBuilder<TextEditingValue>(
                  valueListenable: input,
                  // The app's chrome stays LTR; the field follows the
                  // sentence being typed, so an Arabic brief gets a
                  // right-aligned caret and an English one stays LTR.
                  builder: (context, value, child) => Directionality(
                    textDirection:
                        (value.text.isEmpty
                            ? arabic
                            : BidiText.isRtl(value.text))
                        ? TextDirection.rtl
                        : TextDirection.ltr,
                    child: child!,
                  ),
                  child: CallbackShortcuts(
                    bindings: <ShortcutActivator, VoidCallback>{
                      const SingleActivator(LogicalKeyboardKey.enter): onSend,
                      const SingleActivator(LogicalKeyboardKey.numpadEnter):
                          onSend,
                    },
                    child: TextField(
                      controller: input,
                      focusNode: focusNode,
                      // NEVER DISABLED WHILE THE ASSISTANT ANSWERS. The box
                      // used to lock the moment a turn started, so a thought
                      // that arrived mid-answer had to be remembered by the
                      // user instead of written down. A disabled field also
                      // swallows the caret and the Android keyboard, which
                      // reads as "the app is broken" rather than "busy".
                      autofocus: !mobile,
                      minLines: 1,
                      // A phone gets fewer visible lines: six rows plus
                      // the chips and the keyboard left the transcript
                      // with almost nothing. A landscape phone gets two:
                      // a long restored draft otherwise grew the box
                      // until the opening screen overflowed. The text
                      // still scrolls inside the field.
                      maxLines: shortScreen
                          ? 2
                          : narrow
                          ? 4
                          : 6,
                      // On a touch platform the IME action key inserts a
                      // newline: Android used to replace Return with Send,
                      // so a multi-line brief could not be written. A
                      // desktop keyboard keeps Send, because there Enter
                      // is the shortcut above and the action only backs
                      // the synthetic submit path.
                      textInputAction: mobile
                          ? TextInputAction.newline
                          : TextInputAction.send,
                      // Keep the caret clear of the keyboard when the
                      // field scrolls into view.
                      scrollPadding: EdgeInsets.fromLTRB(
                        20,
                        20,
                        20,
                        phoneComposer ? 16 : (mobile ? 96 : 20),
                      ),
                      decoration: InputDecoration(
                        // labelText gives the field a real accessible
                        // name; the hint teaches the shortcuts.
                        labelText: say('Message', 'الرسالة'),
                        contentPadding: phoneComposer
                            ? const EdgeInsets.fromLTRB(12, 8, 12, 5)
                            : null,
                        // An invitation, not a manual: the old hint
                        // described the box's mechanics. This one says
                        // what the app is for and what it will do with
                        // the sentence.
                        hintText: narrow || mobile
                            ? say(
                                'Describe a lab or ask a question',
                                'صف مختبرًا أو اطرح سؤالًا',
                              )
                            : say(
                                'Describe a lab or ask a question (Enter sends - Shift+Enter = new line)',
                                'صف مختبرًا أو اطرح سؤالًا (Enter للإرسال، وShift+Enter لسطر جديد)',
                              ),
                        // The capsule IS the field's surface: the fill and
                        // outline are removed so the input melts into it.
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                      // An explicit submit action still sends: some IMEs
                      // ignore the configured newline action, and the
                      // test harness delivers one. A real Android Return
                      // key sends newline (above), so this never turns
                      // "skip line" back into "send".
                      onSubmitted: (_) => onSend(),
                    ),
                  ),
                );
                final toolsTip = say(
                  'Tools: run, capture, and integrations',
                  'أدوات المحادثة وملفات المختبر',
                );
                final showToolLabel =
                    width >= 680 &&
                    MediaQuery.textScalerOf(context).scale(12) < 16;
                final tools = showToolLabel
                    ? Tooltip(
                        message: toolsTip,
                        child: TextButton.icon(
                          icon: const Icon(Icons.grid_view_rounded, size: 18),
                          label: Text(say('Tools', 'الأدوات')),
                          onPressed: busy ? null : onOpenTools,
                        ),
                      )
                    : IconButton(
                        tooltip: toolsTip,
                        icon: const Icon(Icons.grid_view_rounded, size: 19),
                        onPressed: busy ? null : onOpenTools,
                      );
                final lookupTip = onLookup == null
                    ? say(
                        'Look up online (Cloud mode required)',
                        'البحث على الإنترنت يتطلب الوضع السحابي',
                      )
                    : say('Look up online', 'البحث على الإنترنت');
                final lookupIconOnly =
                    phoneComposer &&
                    (width < 370 ||
                        MediaQuery.textScalerOf(context).scale(10) > 13);
                final lookup = !showLookup
                    ? null
                    : lookupIconOnly
                    ? IconButton(
                        tooltip: lookupTip,
                        icon: const Icon(Icons.travel_explore, size: 19),
                        onPressed: busy || editing ? null : onLookup,
                      )
                    : Tooltip(
                        message: lookupTip,
                        child: narrow
                            ? TextButton(
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(50, 48),
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: busy || editing ? null : onLookup,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.travel_explore, size: 19),
                                    Text(
                                      say('Look up', 'بحث'),
                                      style: const TextStyle(fontSize: 10),
                                    ),
                                  ],
                                ),
                              )
                            : TextButton.icon(
                                onPressed: busy || editing ? null : onLookup,
                                icon: const Icon(
                                  Icons.travel_explore,
                                  size: 19,
                                ),
                                label: Text(say('Look up', 'بحث')),
                              ),
                      );
                final voice = voiceAvailable && onToggleVoice != null
                    ? IconButton(
                        tooltip: listening
                            ? say('Stop voice input', 'إيقاف الإدخال الصوتي')
                            : say('Speak your message', 'إملاء الرسالة'),
                        icon: Icon(
                          listening ? Icons.mic : Icons.mic_none_outlined,
                        ),
                        color: listening ? scheme.primary : null,
                        onPressed: busy ? null : onToggleVoice,
                        onLongPress: busy || listening
                            ? null
                            : onChooseVoiceLanguage,
                      )
                    : null;
                final submit = ValueListenableBuilder<TextEditingValue>(
                  valueListenable: input,
                  builder: (context, value, _) {
                    final hasText = value.text.trim().isNotEmpty;
                    return AnimatedContainer(
                      duration: AppTheme.motionFast,
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: busy || hasText
                            ? scheme.primary
                            : scheme.surfaceContainerHighest,
                        boxShadow: busy || hasText
                            ? [
                                BoxShadow(
                                  color: scheme.primary.withValues(alpha: 0.30),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: IconButton.filled(
                        tooltip: busy
                            ? canCancelWhileBusy
                                  ? say('Stop generating', 'إيقاف الرد')
                                  : say(
                                      'Saving requested change',
                                      'جارٍ حفظ التغيير المطلوب',
                                    )
                            : editing
                            ? say('Update message', 'تحديث الرسالة')
                            : say('Send', 'إرسال'),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: busy || hasText
                              ? scheme.onPrimary
                              : scheme.onSurfaceVariant,
                          elevation: 0,
                        ),
                        icon: busy
                            ? canCancelWhileBusy
                                  ? const Icon(Icons.stop)
                                  : const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                            : const Icon(Icons.send),
                        onPressed: busy
                            ? canCancelWhileBusy
                                  ? onCancelGeneration
                                  : null
                            : (input.text.trim().isEmpty ? null : onSend),
                      ),
                    );
                  },
                );
                return AnimatedContainer(
                  key: const ValueKey('composer-capsule'),
                  duration: AppTheme.motionFast,
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.fromLTRB(4, 4, 6, 4),
                  decoration: BoxDecoration(
                    color: AppPalette.raised(scheme),
                    borderRadius: BorderRadius.circular(
                      phoneComposer ? 22 : 28,
                    ),
                    border: Border.all(
                      color: focused
                          ? scheme.primary.withValues(alpha: 0.55)
                          : AppPalette.hairline(scheme),
                      width: focused ? 1.4 : 1,
                    ),
                    boxShadow: focused
                        ? [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.12),
                              blurRadius: 16,
                            ),
                          ]
                        : null,
                  ),
                  child: phoneComposer
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            field,
                            Row(
                              key: const ValueKey('phone-composer-actions'),
                              children: [
                                attach,
                                tools,
                                IconButton(
                                  key: const ValueKey('expand-prompt-draft'),
                                  icon: const Icon(Icons.open_in_full),
                                  tooltip: say('Expand draft', 'توسيع المسودة'),
                                  onPressed: () => _expandDraft(context),
                                ),
                                Expanded(
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [?lookup, ?voice],
                                    ),
                                  ),
                                ),
                                submit,
                              ],
                            ),
                          ],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            attach,
                            Expanded(child: field),
                            tools,
                            ?lookup,
                            ?voice,
                            const SizedBox(width: 2),
                            submit,
                          ],
                        ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _attachmentChip(ChatImage image) => InputChip(
    avatar: const Icon(Icons.image_outlined, size: 16),
    label: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 172),
      child: Text(
        image.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12),
      ),
    ),
    onDeleted: () => onRemovePending(image),
  );
}
