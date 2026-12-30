import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app/destinations.dart';
import '../screens/first_routed_lab_screen.dart';
import '../services/memory_service.dart';
import '../services/action_ar.dart';
import '../services/capability_registry.dart';
import '../services/human_language.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import 'whats_new.dart';

/// [Intent] wrapper for one arrow-key step, because an enum alone is not an
/// [Intent] and cannot be dispatched.
class _HubMoveIntent extends Intent {
  const _HubMoveIntent(this.step) : super();

  final int step;
}

/// Every feature in the app, as buttons, searchable, from anywhere.
///
/// This is the answer to "I can see the app can do this, where is the
/// button?": the registry lists the capabilities, and this renders all of
/// them, grouped, with the ones that need a plan disabled and explained
/// rather than hidden. A capability that needs a plan is still *visible*,
/// because knowing the app can audit a .pkt is usefulness even before you
/// have one open.
Future<void> showActionHub(BuildContext context, ActionContext host) {
  final size = MediaQuery.sizeOf(context);
  final wide = size.width >= 760;
  if (wide) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(AppTheme.s24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860, maxHeight: 720),
          child: ActionHubPanel(
            host: host,
            onClose: () => Navigator.of(dialogContext).pop(),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => FractionallySizedBox(
      heightFactor: 0.92,
      child: ActionHubPanel(
        host: host,
        onClose: () => Navigator.of(sheetContext).pop(),
      ),
    ),
  );
}

/// The hub's content, separated from how it is presented so a test (or a
/// future full-screen page) can render it directly.
class ActionHubPanel extends StatefulWidget {
  final ActionContext host;
  final VoidCallback onClose;

  const ActionHubPanel({super.key, required this.host, this.onClose = _noop});

  static void _noop() {}

  @override
  State<ActionHubPanel> createState() => _ActionHubPanelState();
}

class _ActionHubPanelState extends State<ActionHubPanel> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  String _query = '';

  /// Which result the keyboard is on. Enter runs THIS one, visibly - a query
  /// that happens to match something you did not mean used to run the first
  /// result, which for a device-touching action is the worst possible default.
  int _cursor = 0;

  @override
  void initState() {
    super.initState();
    // Ctrl+K opens this, so the keyboard should already be in the field:
    // the fastest path through the hub is three letters and Enter.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && MediaQuery.sizeOf(context).width >= 760) {
        _focus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool _enabled(AppAction action) => action.id == 'analyze.drift'
      ? widget.host.intent?.nodes.isNotEmpty == true
      : !action.needsPlan || widget.host.hasPlan;

  bool _availableForDevice(AppAction action) {
    if (action.id == 'pt.chooseLayout') return true;
    if (action.id == 'pt.generate') return widget.host.hasChosenLayout;
    if (!SettingsService.isMobile) return true;
    if (!action.phoneAvailable) return false;
    return true;
  }

  /// The hub has to render without a SettingsService (a widget test mounts it
  /// bare), so the changelog card is optional rather than required.
  SettingsService? _settingsOrNull(BuildContext context) {
    try {
      return context.read<SettingsService>();
    } catch (_) {
      return null;
    }
  }

  Future<void> _run(AppAction action) async {
    if (!_enabled(action)) return;
    widget.onClose();
    await action.run(widget.host);
  }

  Future<void> _runFirst() async {
    final matches = _runnable();
    if (matches.isEmpty) return;
    final index = _cursor.clamp(0, matches.length - 1);
    await _run(matches[index]);
  }

  /// Phone users see only actions that have an on-device implementation.
  /// Design selection is shared by both platforms, and a .pkt build stays
  /// hidden until that design is chosen.
  List<AppAction> _matches() => [
    for (final action in CapabilityRegistry.search(_query))
      if (_availableForDevice(action)) action,
  ];

  /// The results the keyboard can walk, in the order they are drawn.
  List<AppAction> _runnable() => [
    for (final action in _matches())
      if (_enabled(action)) action,
  ];

  void _moveCursor(int delta) {
    final count = _runnable().length;
    if (count == 0) return;
    setState(() {
      _cursor = (_cursor + delta) % count;
      if (_cursor < 0) _cursor += count;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final matches = _matches();
    final searching = _query.trim().isNotEmpty;
    final compact = MediaQuery.sizeOf(context).width < 760;
    final changelogSettings = searching ? null : _settingsOrNull(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final runnable = _runnable();
    final selected = runnable.isEmpty
        ? null
        : runnable[_cursor.clamp(0, runnable.length - 1)];
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.arrowDown): _HubMoveIntent(1),
        SingleActivator(LogicalKeyboardKey.arrowUp): _HubMoveIntent(-1),
      },
      child: Actions(
        actions: {
          _HubMoveIntent: CallbackAction<_HubMoveIntent>(
            onInvoke: (intent) => _moveCursor(intent.step),
          ),
        },
        child: Focus(
          // The list is walked with the arrows even though the text field has
          // focus, so this has to be an ancestor of the field too.
          autofocus: true,
          skipTraversal: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.s16,
                  AppTheme.s16,
                  AppTheme.s8,
                  AppTheme.s8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _search,
                        focusNode: _focus,
                        autofocus: !compact,
                        textInputAction: TextInputAction.go,
                        onChanged: (value) => setState(() {
                          _query = value;
                          _cursor = 0;
                        }),
                        onSubmitted: (_) => _runFirst(),
                        decoration: InputDecoration(
                          labelText: ar ? 'ابحث عن ميزة' : 'Find a feature',
                          hintText: ar
                              ? 'تشخيص، تقسيم الشبكة، تصدير'
                              : 'subnet, vlsm, terraform, ledger, diagnose',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: searching
                              ? IconButton(
                                  tooltip: ar ? 'مسح' : 'Clear',
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () => setState(() {
                                    _search.clear();
                                    _query = '';
                                  }),
                                )
                              : null,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: localizedCopy(context, 'Close', 'إغلاق'),
                      icon: const Icon(Icons.close),
                      onPressed: widget.onClose,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppTheme.s16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        ar
                            ? 'عدد النتائج ${matches.length}'
                            : searching
                            ? '${HumanLanguage.count(matches.length, 'feature')} match "$_query"'
                            : compact
                            ? 'Choose a quick action or browse by category.'
                            : '${matches.length} features. Use Up/Down to choose and Enter to open.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (!compact && widget.host.intent != null)
                      Tooltip(
                        message: widget.host.project,
                        child: AppStatusPill(
                          label: ar ? 'الخطة مفتوحة' : 'Plan open',
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppTheme.s8),
              const Divider(height: 1),
              Expanded(
                child: matches.isEmpty
                    ? AppEmptyState(
                        icon: Icons.search_off,
                        title: ar ? 'لا توجد نتائج' : 'Nothing matches that',
                        body: ar
                            ? 'جرّب كلمات مثل شبكة أو تصدير أو تشخيص'
                            : 'Try a plainer word: "subnet", "pkt", "gns3", '
                                  '"export", "diagnose", "theme".',
                      )
                    : ListView(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppTheme.s8,
                          horizontal: AppTheme.s8,
                        ),
                        children: [
                          if (!searching) ...[
                            _quickStart(context, runnable),
                            ListTile(
                              key: const ValueKey('hub-first-routed-lab'),
                              leading: const Icon(Icons.school_outlined),
                              title: Text(
                                ar
                                    ? 'جرّب أول شبكة موجّهة'
                                    : 'Try your first routed lab',
                              ),
                              subtitle: Text(
                                ar
                                    ? 'تدريب محلي لا يغيّر المشروع المفتوح.'
                                    : 'Local practice that leaves your open plan alone.',
                              ),
                              onTap: () {
                                final host = widget.host;
                                final memory = Provider.of<MemoryService?>(
                                  context,
                                  listen: false,
                                );
                                widget.onClose();
                                host.push(
                                  FirstRoutedLabScreen(
                                    arabic: ar,
                                    memory: memory,
                                  ),
                                );
                              },
                            ),
                          ],
                          if (changelogSettings != null)
                            if (compact)
                              ListenableBuilder(
                                listenable: changelogSettings,
                                builder: (context, _) =>
                                    kChangelogEntries.isEmpty ||
                                        changelogSettings.seenChangelog ==
                                            kChangelogEntries.first.version
                                    ? const SizedBox.shrink()
                                    : ExpansionTile(
                                        leading: const Icon(
                                          Icons.auto_awesome_outlined,
                                        ),
                                        title: Text(
                                          ar ? 'ما الجديد' : 'What’s new',
                                        ),
                                        children: [
                                          ChangelogCard(
                                            settings: changelogSettings,
                                          ),
                                        ],
                                      ),
                              )
                            else
                              ChangelogCard(settings: changelogSettings),
                          for (final group in CapabilityRegistry.groupOrder)
                            if (matches.any((a) => a.group == group))
                              _group(context, group, [
                                for (final action in matches)
                                  if (action.group == group) action,
                              ], selected),
                        ],
                      ),
              ),
              if (!compact && !keyboardOpen) const Divider(height: 1),
              if (!compact && !keyboardOpen)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.s16,
                    AppTheme.s8,
                    AppTheme.s16,
                    AppTheme.s12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.keyboard_outlined,
                        size: 14,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: AppTheme.s6),
                      Expanded(
                        child: Text(
                          ar
                              ? 'Ctrl+K للفتح، Esc للإغلاق، الأسهم للاختيار و Enter للتنفيذ'
                              : 'Ctrl+K opens this anywhere. Esc closes it. '
                                    'Up/Down moves the highlight; Enter runs only what is '
                                    'highlighted.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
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
    );
  }

  Widget _quickStart(BuildContext context, List<AppAction> runnable) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final choices = <String, String>{
      'plan.new': ar ? 'خطّط لشبكة' : 'Plan a network',
      'import.inspect': ar ? 'افتح ملف .pkt' : 'Open a .pkt',
      'labs.open': ar ? 'ابدأ التدريب' : 'Practice a lab',
      'tools.subnet': ar ? 'احسب شبكة فرعية' : 'Calculate a subnet',
    };
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppTheme.s8,
        AppTheme.s4,
        AppTheme.s8,
        AppTheme.s12,
      ),
      padding: const EdgeInsets.all(AppTheme.s12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: .35),
        borderRadius: BorderRadius.circular(AppTheme.rLg),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ar ? 'بدء سريع' : 'Quick start',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: AppTheme.s6),
          Wrap(
            spacing: AppTheme.s8,
            runSpacing: AppTheme.s4,
            children: [
              for (final entry in choices.entries)
                if (runnable.where((item) => item.id == entry.key).firstOrNull
                    case final action?)
                  ActionChip(
                    key: ValueKey('hub-quick-${entry.key}'),
                    avatar: Icon(action.icon, size: 17),
                    label: Text(entry.value),
                    onPressed: () => _run(action),
                  ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _group(
    BuildContext context,
    String group,
    List<AppAction> actions,
    AppAction? selected,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.s8,
            AppTheme.s12,
            AppTheme.s8,
            AppTheme.s4,
          ),
          child: Text(
            Localizations.localeOf(context).languageCode == 'ar'
                ? arabicActions[group] ?? group
                : group.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.primary,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (final action in actions)
          _actionTile(context, action, selected: identical(action, selected)),
      ],
    );
  }

  Widget _actionTile(
    BuildContext context,
    AppAction action, {
    bool selected = false,
  }) {
    final theme = Theme.of(context);
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final enabled = _enabled(action);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s6),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: enabled ? 0.25 : 0.12,
                ),
          borderRadius: BorderRadius.circular(AppTheme.rMd),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppTheme.rMd),
            onTap: enabled ? () => _run(action) : null,
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.s12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppTheme.s8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(
                        alpha: enabled ? 0.12 : 0.06,
                      ),
                      borderRadius: BorderRadius.circular(AppTheme.rSm),
                    ),
                    child: Icon(
                      action.icon,
                      size: 18,
                      color: enabled
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.5,
                            ),
                    ),
                  ),
                  const SizedBox(width: AppTheme.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ar
                              ? arabicActions[action.id] ?? action.label
                              : action.label,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: enabled
                                ? null
                                : theme.colorScheme.onSurfaceVariant.withValues(
                                    alpha: 0.7,
                                  ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ar
                              ? arabicActionDetails[action.id] ??
                                    action.description
                              : action.destination?.descriptionFor(
                                      l10nOf(context),
                                    ) ??
                                    action.description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (!enabled || action.touchesDevices) ...[
                          const SizedBox(height: AppTheme.s6),
                          Wrap(
                            spacing: AppTheme.s6,
                            runSpacing: AppTheme.s4,
                            children: [
                              if (!enabled)
                                _Tag(
                                  label: ar
                                      ? 'افتح خطة أولاً'
                                      : 'Open a plan first',
                                  icon: Icons.lock_outline,
                                ),
                              if (action.touchesDevices)
                                _Tag(
                                  label: ar
                                      ? 'يُجري تغييرات خارج التطبيق'
                                      : 'Changes something outside the app',
                                  icon: Icons.warning_amber_rounded,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(
                    enabled ? Icons.chevron_right : Icons.block,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final IconData icon;

  const _Tag({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.s8, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.8),
        ),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: AppTheme.s4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
