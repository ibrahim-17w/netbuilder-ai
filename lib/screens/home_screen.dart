import '../l10n/localized_label.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/build_record.dart';
import '../models/network_intent.dart';
import '../services/human_language.dart';
import '../services/memory_service.dart';
import '../services/project_archive.dart';
import '../widgets/saved_plan_fields_panel.dart';
import '../services/plan_version_service.dart';
import '../services/project_checks.dart';
import '../services/offline_project_checks.dart';
import '../services/revision_restore_impact.dart';
import 'revision_restore_impact_dialog.dart';
import 'project_checks_screen.dart';
import 'site_capacity_screen.dart';
import '../services/topology_draft_store.dart';
import 'revision_comparison_screen.dart';
import 'blueprints_screen.dart';
import 'project_package_actions.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/topology_canvas.dart';
import '../widgets/pkt_build_history_panel.dart';

String _historyText(BuildContext context, String english, String arabic) =>
    Localizations.localeOf(context).languageCode == 'ar' ? arabic : english;

String _statusLabel(BuildContext context, String status) =>
    _historyText(context, status, switch (status) {
      'verified' => 'تم التحقق',
      'corrected' => 'مصحح',
      'planned' => 'مخطط',
      'failed' => 'فشل',
      'checkpoint' => 'نقطة حفظ',
      _ => status,
    });

String _targetLabel(String target) => switch (target) {
  'packet-tracer' => 'Packet Tracer',
  'gns3' => 'GNS3',
  'cisco-ssh' => 'Cisco SSH',
  'aws' => 'AWS',
  _ => target,
};

final _historyMarks = RegExp(r'[\u0610-\u061a\u0640\u064b-\u065f\u0670]');
final _historyAlefs = RegExp(r'[أإآٱ]');
final _historySeparators = RegExp(r'[-_./:,\s]+');
final _historyArabicDigits = RegExp(r'[٠-٩۰-۹]');

String _historySearchKey(String value) => value
    .toLowerCase()
    .replaceAll(_historyMarks, '')
    .replaceAll(_historyAlefs, 'ا')
    .replaceAll('ى', 'ي')
    .replaceAllMapped(_historyArabicDigits, (m) {
      final digit = m[0]!.codeUnitAt(0);
      return (digit - (digit >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
    })
    .replaceAll(_historySeparators, ' ')
    .trim();

/// Every network this app has built.
///
/// The list is the app's own memory of its work: what was asked, which target
/// it was built for, and how it ended. It reads newest first, is searchable,
/// and opening a row restores the plan exactly as it was compiled.
///
/// The list grew a filter and a sort because a real build history stops being
/// a list you read and becomes a list you search: "what failed last week",
/// "the branch lab I built in March". Both are guesses about the same data,
/// so they can never disagree with the rows below them.
class HomeScreen extends StatefulWidget {
  final void Function(BuildRecord) onOpen;
  final VoidCallback? onNewBuild;

  /// Doors to the .pkt file screens, which live in the library now rather
  /// than as rival destinations. Null in tests that mount the list alone.
  final VoidCallback? onOpenFiles;
  final VoidCallback? onInspectPkt;
  final VoidCallback? onBlankCanvas;

  const HomeScreen({
    super.key,
    required this.onOpen,
    this.onNewBuild,
    this.onOpenFiles,
    this.onInspectPkt,
    this.onBlankCanvas,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// How the list is ordered. Named, so the menu and the header cannot drift.
enum _HistorySort {
  newest('Newest first'),
  oldest('Oldest first'),
  name('By name'),
  status('By status');

  final String label;
  const _HistorySort(this.label);
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();
  List<BuildRecord> _items = [];
  bool _loading = true;

  /// Why the list could not be read, verbatim. Null means the read worked -
  /// which is the only way to tell "no networks yet" from "I could not look".
  String? _loadError;
  MemoryService? _memoryRef;
  bool _memoryReadyHandled = false;
  String _query = '';
  String? _statusFilter;
  String? _targetFilter;
  _HistorySort _sort = _HistorySort.newest;
  final Set<int> _selectedForCompare = {};

  @override
  void initState() {
    super.initState();
    try {
      _memoryRef = context.read<MemoryService>();
      _memoryReadyHandled = _memoryRef!.ready;
      _memoryRef!.addListener(_onMemoryChanged);
    } catch (_) {
      // A shell test may mount the list without providers.
    }
    _refresh();
  }

  @override
  void dispose() {
    _memoryRef?.removeListener(_onMemoryChanged);
    _search.dispose();
    super.dispose();
  }

  /// Startup opens memory after the shell paints. If this list mounted first,
  /// read it again once the store is available instead of leaving the
  /// "memory is not open" state on screen forever.
  void _onMemoryChanged() {
    if (_memoryReadyHandled) return;
    final memory = _memoryRef;
    if (memory == null || !memory.ready || !mounted) return;
    _memoryReadyHandled = true;
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _loading = true);
    try {
      final mem = context.read<MemoryService>();
      if (!mem.ready) {
        _items = [];
        _loadError =
            'The local memory database is not open, so the saved networks '
            'cannot be listed. Planning, the toolkit and .pkt work do not need '
            'it, so the rest of the app still works.';
      } else {
        final hidden = await ProjectArchive(mem).archivedBuildIds();
        _items = await mem.recentBuilds(limit: 200, skipIds: hidden);
        _loadError = null;
      }
    } catch (e) {
      _items = [];
      _loadError = e.toString().replaceFirst('Exception: ', '');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _blueprints() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlueprintsScreen(onOpen: widget.onOpen),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _importPackage() async {
    final record = await ProjectPackageActions.import(context);
    if (record == null || !mounted) return;
    await _refresh();
    widget.onOpen(record);
  }

  /// Everything that is not filtering or comparing lives behind one
  /// overflow menu, so the toolbar stays: search, status, refresh - and
  /// nothing else competing with the list. Blueprints, package import and
  /// sorting are all still here, one tap away.
  Widget _moreMenu() => PopupMenuButton<String>(
    tooltip: _historyText(context, 'More actions', 'إجراءات أخرى'),
    icon: const Icon(Icons.more_vert),
    onSelected: (value) {
      switch (value) {
        case 'archive':
          unawaited(_openArchive());
        case 'files':
          widget.onOpenFiles?.call();
        case 'inspect':
          widget.onInspectPkt?.call();
        case 'blank':
          widget.onBlankCanvas?.call();
        case 'blueprints':
          _blueprints();
        case 'import':
          _importPackage();
        case 'refresh':
          _refresh();
        default:
          if (value.startsWith('sort:')) {
            setState(
              () => _sort = _HistorySort.values.byName(
                value.substring('sort:'.length),
              ),
            );
          }
      }
    },
    itemBuilder: (context) => [
      if (widget.onOpenFiles != null)
        const PopupMenuItem(
          value: 'files',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.folder_open_outlined),
            title: LocalizedLabel('Packet Tracer files', 'ملفات Packet Tracer'),
          ),
        ),
      if (widget.onInspectPkt != null)
        const PopupMenuItem(
          value: 'inspect',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.manage_search),
            title: LocalizedLabel('Open & inspect .pkt', 'فتح ملف ‎.pkt وفحصه'),
          ),
        ),
      if (widget.onBlankCanvas != null)
        const PopupMenuItem(
          value: 'blank',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.dashboard_customize_outlined),
            title: LocalizedLabel('Blank canvas', 'لوحة فارغة'),
          ),
        ),
      const PopupMenuItem(
        value: 'blueprints',
        child: ListTile(
          dense: true,
          leading: Icon(Icons.copy_all_outlined),
          title: LocalizedLabel('Your blueprints', 'مخططاتك'),
        ),
      ),
      const PopupMenuItem(
        value: 'import',
        child: ListTile(
          dense: true,
          leading: Icon(Icons.file_open_outlined),
          title: LocalizedLabel('Import project', 'استيراد مشروع'),
        ),
      ),
      const PopupMenuItem(
        value: 'refresh',
        child: ListTile(
          dense: true,
          leading: Icon(Icons.refresh),
          title: LocalizedLabel('Refresh', 'تحديث'),
        ),
      ),
      const PopupMenuDivider(),
      const PopupMenuItem(
        value: 'archive',
        child: LocalizedLabel('Archived projects', 'المشاريع المؤرشفة'),
      ),
      const PopupMenuItem(
        enabled: false,
        child: LocalizedLabel('Sort by', 'الترتيب حسب'),
      ),
      for (final option in _HistorySort.values)
        CheckedPopupMenuItem<String>(
          value: 'sort:${option.name}',
          checked: _sort == option,
          child: Text(option.label),
        ),
    ],
  );

  List<BuildRecord> _visible(BuildContext context) {
    final terms = _historySearchKey(
      _query,
    ).split(' ').where((s) => s.isNotEmpty).toList();
    bool matches(BuildRecord item) {
      if (_statusFilter != null &&
          item.status.trim().toLowerCase() != _statusFilter) {
        return false;
      }
      final target = item.target.trim().toLowerCase();
      if (_targetFilter != null && target != _targetFilter) return false;
      if (terms.isEmpty) return true;
      final haystack = _historySearchKey(
        '${item.projectName} ${item.instruction} ${item.target} '
        '${item.status} ${_statusLabel(context, item.status)}',
      );
      return terms.every(haystack.contains);
    }

    final rows = _items.where(matches).toList();
    switch (_sort) {
      case _HistorySort.newest:
        rows.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case _HistorySort.oldest:
        rows.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      case _HistorySort.name:
        rows.sort(
          (a, b) => _historySearchKey(
            a.projectName,
          ).compareTo(_historySearchKey(b.projectName)),
        );
      case _HistorySort.status:
        rows.sort((a, b) {
          final byStatus = a.status.compareTo(b.status);
          return byStatus != 0 ? byStatus : b.createdAt.compareTo(a.createdAt);
        });
    }
    return rows;
  }

  List<String> get _targets {
    final targets = _items
        .map((item) => item.target.trim().toLowerCase())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList();
    return targets..sort();
  }

  bool get _hasFilters =>
      _query.trim().isNotEmpty ||
      _statusFilter != null ||
      _targetFilter != null;

  void _clearFilters() {
    _search.clear();
    setState(() {
      _query = '';
      _statusFilter = null;
      _targetFilter = null;
    });
  }

  /// Which statuses actually exist in the history, so the filter row offers
  /// real choices instead of a fixed menu of things that may not be there.
  List<String> get _statuses {
    final seen = <String>{};
    for (final item in _items) {
      final status = item.status.trim().toLowerCase();
      if (status.isNotEmpty) seen.add(status);
    }
    final order = ['verified', 'corrected', 'planned', 'failed'];
    final known = order.where(seen.contains).toList();
    final rest = seen.where((s) => !order.contains(s)).toList()..sort();
    return [...known, ...rest];
  }

  List<Widget> _fileActions(BuildContext context) => [
    if (widget.onInspectPkt != null)
      OutlinedButton.icon(
        key: const ValueKey('saved-inspect-pkt'),
        onPressed: widget.onInspectPkt,
        icon: const Icon(Icons.manage_search),
        label: Text(_historyText(context, 'Inspect a .pkt', 'فحص ملف .pkt')),
      ),
    if (widget.onOpenFiles != null)
      OutlinedButton.icon(
        key: const ValueKey('saved-pkt-files'),
        onPressed: widget.onOpenFiles,
        icon: const Icon(Icons.folder_open_outlined),
        label: Text(
          _historyText(context, 'Packet Tracer files', 'ملفات Packet Tracer'),
        ),
      ),
  ];

  Future<void> _openGeneratedFiles() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (pageContext) => Scaffold(
          appBar: AppBar(
            title: Text(
              _historyText(pageContext, 'Generated files', 'الملفات المنشأة'),
            ),
          ),
          body: AppPage(
            maxWidth: 1000,
            children: [
              PktBuildHistoryPanel(
                empty: AppEmptyState(
                  icon: Icons.file_present_outlined,
                  title: _historyText(
                    pageContext,
                    'No generated .pkt files yet',
                    'لم يتم إنشاء ملفات .pkt بعد',
                  ),
                  body: _historyText(
                    pageContext,
                    'Export a saved plan to find its file and linked version here.',
                    'صدّر مخططاً محفوظاً لتجد ملفه ونسخته المرتبطة هنا.',
                  ),
                ),
                onOpenPlan: (record) {
                  Navigator.pop(pageContext);
                  if (mounted) widget.onOpen(record);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickActions(BuildContext context) => Wrap(
    spacing: AppTheme.s8,
    runSpacing: AppTheme.s8,
    children: [
      if (widget.onNewBuild != null)
        FilledButton.icon(
          onPressed: widget.onNewBuild,
          icon: const Icon(Icons.add),
          label: Text(
            _historyText(context, 'Plan in chat', 'التخطيط في المحادثة'),
          ),
        ),
      ..._fileActions(context),
      OutlinedButton.icon(
        key: const ValueKey('saved-generated-files'),
        onPressed: _openGeneratedFiles,
        icon: const Icon(Icons.history_outlined),
        label: Text(
          _historyText(context, 'Generated files', 'الملفات المنشأة'),
        ),
      ),
      OutlinedButton.icon(
        onPressed: _importPackage,
        icon: const Icon(Icons.file_open_outlined),
        label: Text(_historyText(context, 'Import project', 'استيراد مشروع')),
      ),
    ],
  );

  Widget _controls(BuildContext context, int count) {
    String t(String english, String arabic) =>
        _historyText(context, english, arabic);
    final total = _items.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppTheme.s8,
            runSpacing: AppTheme.s6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _HistoryFilter(
                key: const ValueKey('saved-filter-status'),
                tooltip: t('Filter by status', 'تصفية حسب الحالة'),
                icon: Icons.filter_alt_outlined,
                allLabel: t('All statuses', 'كل الحالات'),
                value: _statusFilter,
                values: _statuses,
                labelFor: (value) => _statusLabel(context, value),
                onChanged: (value) => setState(() => _statusFilter = value),
              ),
              _HistoryFilter(
                key: const ValueKey('saved-filter-target'),
                tooltip: t('Filter by platform', 'تصفية حسب المنصة'),
                icon: Icons.devices_outlined,
                allLabel: t('All platforms', 'كل المنصات'),
                value: _targetFilter,
                values: _targets,
                labelFor: _targetLabel,
                onChanged: (value) => setState(() => _targetFilter = value),
              ),
              IconButton(
                tooltip: t('Refresh', 'تحديث'),
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
              ),
              _moreMenu(),
              if (_hasFilters)
                TextButton(
                  key: const ValueKey('saved-reset-filters'),
                  onPressed: _clearFilters,
                  child: Text(
                    t('Reset search and filters', 'إعادة ضبط البحث والتصفية'),
                  ),
                ),
            ],
          ),
          Wrap(
            spacing: AppTheme.s12,
            runSpacing: AppTheme.s6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  t(
                    '$count of $total saved versions',
                    '$count من $total نسخة محفوظة',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (_selectedForCompare.isNotEmpty) ...[
                if (_selectedForCompare.length == 2)
                  OutlinedButton.icon(
                    onPressed: _compareSelected,
                    icon: const Icon(Icons.compare_arrows, size: 17),
                    label: Text(t('Compare versions', 'مقارنة النسخ')),
                  )
                else
                  Text(
                    t(
                      'Select another version to compare.',
                      'اختر نسخة أخرى للمقارنة.',
                    ),
                  ),
                TextButton(
                  onPressed: () => setState(_selectedForCompare.clear),
                  child: Text(t('Clear selection', 'إلغاء التحديد')),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String t(String english, String arabic) =>
        _historyText(context, english, arabic);
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    // A failed read must never masquerade as an empty history. File browsing
    // stays available when it does not depend on the local memory database.
    if (_loadError != null) {
      return AppPage(
        maxWidth: 1000,
        children: [
          AppEmptyState(
            icon: Icons.error_outline,
            danger: true,
            title: t(
              'Saved networks could not be read',
              'تعذرت قراءة الشبكات المحفوظة',
            ),
            body: '$_loadError',
            actions: [
              FilledButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                label: Text(t('Try again', 'إعادة المحاولة')),
              ),
              if (widget.onNewBuild != null)
                OutlinedButton.icon(
                  onPressed: widget.onNewBuild,
                  icon: const Icon(Icons.forum_outlined),
                  label: Text(t('Plan in chat', 'التخطيط في المحادثة')),
                ),
              ..._fileActions(context),
            ],
          ),
        ],
      );
    }
    if (_items.isEmpty) {
      return AppPage(
        maxWidth: 1000,
        children: [
          AppEmptyState(
            icon: Icons.hub_outlined,
            title: t('No saved plans yet', 'لا توجد مخططات محفوظة بعد'),
            body: t(
              'Start with a description in chat or bring a project from another device. If you already have a Packet Tracer file, inspect it without creating a plan.',
              'ابدأ بوصف شبكة في المحادثة أو استورد مشروعاً من جهاز آخر. إذا كان لديك ملف Packet Tracer، يمكنك فحصه من دون إنشاء مخطط.',
            ),
            actions: [
              _quickActions(context),
              OutlinedButton.icon(
                onPressed: _blueprints,
                icon: const Icon(Icons.copy_all_outlined),
                label: Text(t('Your blueprints', 'قوالبك')),
              ),
              if (widget.onBlankCanvas != null)
                OutlinedButton.icon(
                  onPressed: widget.onBlankCanvas,
                  icon: const Icon(Icons.dashboard_customize_outlined),
                  label: Text(t('Blank canvas', 'لوحة فارغة')),
                ),
              TextButton.icon(
                key: const ValueKey('saved-open-archive'),
                onPressed: _openArchive,
                icon: const Icon(Icons.archive_outlined),
                label: Text(t('Archived projects', 'المشاريع المؤرشفة')),
              ),
              TextButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                label: Text(t('Refresh', 'تحديث')),
              ),
            ],
          ),
        ],
      );
    }

    final visible = _visible(context);
    final gutter = AppTheme.gutter(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            gutter,
            AppTheme.s10,
            gutter,
            AppTheme.s8,
          ),
          child: AppSearchField(
            key: const ValueKey('saved-search'),
            controller: _search,
            label: t('Search your networks', 'البحث في شبكاتك'),
            hint: t('Project, brief or platform', 'المشروع أو الوصف أو المنصة'),
            onChanged: (value) => setState(() => _query = value),
            trailing: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: t('Clear search', 'مسح البحث'),
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                  ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // One lazily-built list rather than shrink-wrapping every saved
              // version inside another scroll view. Keep tools scrollable
              // when the keyboard or accessibility text consumes space.
              final horizontal = ((constraints.maxWidth - 1000) / 2).clamp(
                gutter,
                double.infinity,
              );
              final header = <Widget>[
                _controls(context, visible.length),
                if (!_hasFilters) ...[
                  _quickActions(context),
                  const SizedBox(height: AppTheme.s12),
                  HistoryDashboard(items: _items),
                  const SizedBox(height: AppTheme.s12),
                ],
                if (visible.isEmpty)
                  AppEmptyState(
                    icon: Icons.search_off,
                    title: t('Nothing matches that', 'لا توجد نتائج مطابقة'),
                    body: t(
                      'Search by any words from the project, brief or platform, or try removing a filter.',
                      'ابحث بأي كلمات من اسم المشروع أو الوصف أو المنصة، أو أزل أحد عوامل التصفية.',
                    ),
                  ),
              ];
              return ListView.builder(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  horizontal,
                  AppTheme.s8,
                  horizontal,
                  AppTheme.s24,
                ),
                itemCount: header.length + visible.length,
                itemBuilder: (context, index) => index < header.length
                    ? header[index]
                    : _row(context, visible[index - header.length]),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, BuildRecord record) {
    final theme = Theme.of(context);
    final status = _status(record, theme);
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s8),
      child: AppPanel(
        dense: true,
        padding: EdgeInsets.zero,
        onTap: () => widget.onOpen(record),
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.s14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (record.id != null)
                Checkbox(
                  key: ValueKey('saved-compare-${record.id}'),
                  semanticLabel: _historyText(
                    context,
                    'Select ${record.projectName} for comparison',
                    'تحديد ${record.projectName} للمقارنة',
                  ),
                  value: _selectedForCompare.contains(record.id),
                  onChanged: (selected) => setState(() {
                    if (selected == true) {
                      if (_selectedForCompare.length == 2) {
                        _selectedForCompare.remove(_selectedForCompare.first);
                      }
                      _selectedForCompare.add(record.id!);
                    } else {
                      _selectedForCompare.remove(record.id);
                    }
                  }),
                ),
              if (!compact) ...[
                AppIconBubble(icon: status.icon, tone: status.tone, size: 34),
                const SizedBox(width: AppTheme.s12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // A Wrap, not a Row: a name, a status pill and a target tag
                    // do not fit on one line of a 360dp phone at 1.5x text, and
                    // a clipped tag is worse than a second line.
                    Wrap(
                      spacing: AppTheme.s8,
                      runSpacing: AppTheme.s4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 320),
                          child: Text(
                            record.projectName,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        AppTag(
                          label: _statusLabel(context, status.label),
                          tone: status.tone,
                          icon: status.icon,
                        ),
                        AppTag(
                          label: _targetLabel(record.target),
                          tone: AppTone.neutral,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTheme.s6),
                    Text(
                      record.instruction,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    if ((record.error ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: AppTheme.s6),
                      Text(
                        record.error!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppTheme.s8),
                    Wrap(
                      spacing: AppTheme.s10,
                      runSpacing: AppTheme.s4,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule,
                              size: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: AppTheme.s4),
                            Flexible(
                              child: Tooltip(
                                message: _whenFull(record.createdAt),
                                child: Text(
                                  _when(record.createdAt),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if ((record.fix ?? '').trim().isNotEmpty)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.build_circle_outlined,
                                size: 12,
                                color: AppPalette.warning(theme.colorScheme),
                              ),
                              const SizedBox(width: AppTheme.s4),
                              Flexible(
                                child: Text(
                                  record.fix!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: AppPalette.warning(
                                      theme.colorScheme,
                                    ),
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppTheme.s8),
              Column(
                children: [
                  PopupMenuButton<String>(
                    tooltip: _historyText(
                      context,
                      'Row actions',
                      'إجراءات النسخة',
                    ),
                    iconSize: 16,
                    padding: EdgeInsets.zero,
                    onSelected: (value) => _rowAction(value, record),
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'export-package',
                        child: LocalizedLabel(
                          'Export project package',
                          'تصدير حزمة المشروع',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'attachments',
                        child: LocalizedLabel(
                          'Imported attachments',
                          'المرفقات المستوردة',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'blueprint',
                        child: LocalizedLabel('Save as blueprint', 'حفظ كمخطط'),
                      ),
                      const PopupMenuItem(
                        value: 'checks',
                        child: LocalizedLabel('Project checks', 'فحوص المشروع'),
                      ),
                      PopupMenuItem(
                        value: 'site-capacity',
                        child: Text(
                          Localizations.localeOf(context).languageCode == 'ar'
                              ? 'سعة المواقع'
                              : 'Site capacity',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'checkpoint',
                        child: LocalizedLabel(
                          'Save named checkpoint',
                          'حفظ نقطة استعادة باسم',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'copy-brief',
                        child: LocalizedLabel('Copy the brief', 'نسخ الوصف'),
                      ),
                      const PopupMenuItem(
                        value: 'copy-json',
                        child: LocalizedLabel(
                          'Copy the plan JSON',
                          'نسخ المخطط بصيغة JSON',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'archive-project',
                        child: LocalizedLabel(
                          'Archive project',
                          'أرشفة المشروع',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'restore-version',
                        child: LocalizedLabel(
                          'Restore this version',
                          'استعادة هذه النسخة',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'compare-revisions',
                        child: LocalizedLabel(
                          'Compare saved revisions',
                          'مقارنة النسخ المحفوظة',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _rowAction(String action, BuildRecord record) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    switch (action) {
      case 'export-package':
        await ProjectPackageActions.export(context, record);
      case 'attachments':
        await ProjectPackageActions.attachments(context, record);
      case 'blueprint':
        try {
          await BlueprintsScreen.savePlan(
            context,
            NetworkIntent.fromJson(
              Map<String, dynamic>.from(jsonDecode(record.intentJson)),
            ),
          );
        } catch (e) {
          messenger?.showSnackBar(
            SnackBar(
              content: LocalizedLabel.message(
                'Could not save blueprint: {0}',
                'تعذّر حفظ المخطط — {0}',
                ['$e'],
              ),
            ),
          );
        }
      case 'checks':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ProjectChecksScreen(record: record),
          ),
        );
      case 'site-capacity':
        final scope = LocalProjectScope.record(record);
        if (scope == null) {
          messenger?.showSnackBar(
            const SnackBar(
              content: LocalizedLabel(
                'Save the project before planning capacity.',
                'احفظ المشروع قبل تخطيط السعة.',
              ),
            ),
          );
          return;
        }
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SiteCapacityScreen(
              scope: scope,
              projectName: record.projectName,
            ),
          ),
        );
      case 'compare-revisions':
        final memory = context.read<MemoryService>();
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                RevisionComparisonScreen(memory: memory, anchor: record),
          ),
        );
      case 'archive-project':
        await _archive(record);
      case 'restore-version':
        // RESTORE IS AN EDIT: a new version is written parented to the
        // project's newest row, and it opens for review. History keeps both
        // originals - nothing is rewritten.
        final mem = context.read<MemoryService>();
        if (!mem.ready) return;
        final versions = await PlanVersionService.timeline(
          mem,
          projectKey: PlanVersionService.projectKeyOf(record),
        );
        final latest = versions.isEmpty ? null : versions.last;
        final projectKey = PlanVersionService.projectKeyOf(record);
        final checkStore = ProjectChecks(mem, projectKey);
        List<ProjectCheck>? checks;
        OfflineCheckRun? offline;
        try {
          checks = await checkStore.load();
          offline = await OfflineProjectChecks(checkStore).load();
        } catch (_) {
          // A missing/unreadable history is reported, never treated as proof.
        }
        final impact = RevisionRestoreImpact.describe(
          original: record,
          latest: latest,
          checks: checks,
          lastModeledRun: offline,
        );
        if (!mounted ||
            !await confirmRevisionRestore(context, record, impact)) {
          return;
        }
        final current = (await PlanVersionService.timeline(
          mem,
          projectKey: projectKey,
        )).lastOrNull;
        if (!mounted) return;
        if (current?.id != latest?.id ||
            current?.intentJson != latest?.intentJson) {
          messenger?.showSnackBar(
            const SnackBar(
              content: LocalizedLabel(
                'Project history changed. Review the restore again.',
                'تغيّر سجل المشروع. راجع الاستعادة مجددًا.',
              ),
            ),
          );
          return;
        }
        final restored = await PlanVersionService.restoreVersion(
          memory: mem,
          original: record,
          latest: latest,
        );
        if (!mounted) return;
        await _refresh();
        widget.onOpen(restored);
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              'Version #${record.id ?? '?'} restored as a new version '
              '(#${restored.id ?? '?'}); both originals are kept.',
            ),
          ),
        );
      case 'checkpoint':
        final name = TextEditingController();
        final checkpointName = await showDialog<String>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const LocalizedLabel(
              'Save plan checkpoint',
              'حفظ نقطة استعادة للمخطط',
            ),
            content: TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(
                label: LocalizedLabel('Checkpoint name', 'اسم نقطة الاستعادة'),
                hint: LocalizedLabel(
                  'Before adding guest Wi-Fi',
                  'قبل إضافة شبكة الضيوف اللاسلكية',
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const LocalizedLabel('Cancel', 'إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, name.text.trim()),
                child: const LocalizedLabel(
                  'Save checkpoint',
                  'حفظ نقطة استعادة',
                ),
              ),
            ],
          ),
        );
        name.dispose();
        if (checkpointName == null || checkpointName.isEmpty || !mounted) {
          return;
        }
        try {
          await context.read<MemoryService>().logBuild(
            BuildRecord(
              projectName: record.projectName,
              instruction:
                  'Checkpoint: $checkpointName · ${record.instruction}',
              intentJson: record.intentJson,
              target: record.target,
              success: false,
              status: 'checkpoint',
              createdAt: DateTime.now(),
            ),
          );
          if (!mounted) return;
          messenger?.showSnackBar(
            const SnackBar(
              content: LocalizedLabel(
                'Named checkpoint saved in history.',
                'حُفظت نقطة الاستعادة في السجل.',
              ),
            ),
          );
          await _refresh();
        } catch (e) {
          if (!mounted) return;
          messenger?.showSnackBar(
            SnackBar(
              content: LocalizedLabel.message(
                'Could not save checkpoint: {0}',
                'تعذّر حفظ نقطة الاستعادة — {0}',
                ['$e'],
              ),
            ),
          );
        }
      case 'copy-brief':
        await Clipboard.setData(ClipboardData(text: record.instruction));
        messenger?.showSnackBar(
          const SnackBar(
            content: LocalizedLabel('Brief copied', 'تم نسخ الوصف'),
          ),
        );
      case 'copy-json':
        await Clipboard.setData(ClipboardData(text: record.intentJson));
        messenger?.showSnackBar(
          const SnackBar(
            content: LocalizedLabel(
              'Plan JSON copied',
              'تم نسخ المخطط بصيغة JSON',
            ),
          ),
        );
    }
  }

  Future<void> _archive(BuildRecord record) async {
    final archive = ProjectArchive(context.read<MemoryService>());
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: LocalizedLabel.message('Archive {0}?', 'أرشفة {0}؟', [
          '${record.projectName}',
        ]),
        content: const LocalizedLabel(
          'Hide this project from the main list. All versions and evidence are kept on this device.',
          'إخفاء المشروع من القائمة الرئيسية مع الاحتفاظ بجميع النسخ والأدلة على الجهاز.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const LocalizedLabel('Archive project', 'أرشفة المشروع'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    try {
      if (!await archive.archive(record)) return;
      _selectedForCompare.clear();
      if (mounted) await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: LocalizedLabel(
              'Could not archive this project.',
              'تعذرت أرشفة المشروع.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _openArchive() async {
    final archive = ProjectArchive(context.read<MemoryService>());
    try {
      final rows = await archive.list();
      if (!mounted) return;
      final scope = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const LocalizedLabel('Archived projects', 'المشاريع المؤرشفة'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (rows.isEmpty)
                    const LocalizedLabel(
                      'No archived projects on this device.',
                      'لا توجد مشاريع مؤرشفة على هذا الجهاز.',
                    ),
                  for (final item in rows)
                    ListTile(
                      title: Text(item.name),
                      subtitle: LocalizedLabel.message(
                        '{0} saved versions',
                        'عدد النسخ المحفوظة {0}',
                        ['${item.versions}'],
                      ),
                      trailing: TextButton(
                        onPressed: () => Navigator.pop(c, item.scope),
                        child: const LocalizedLabel('Restore', 'استعادة'),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const LocalizedLabel('Close', 'إغلاق'),
            ),
          ],
        ),
      );
      if (scope == null || !mounted) return;
      await archive.restore(scope);
      if (mounted) await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: LocalizedLabel(
              'Could not update the local archive.',
              'تعذر تحديث الأرشيف المحلي.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _compareSelected() async {
    if (_selectedForCompare.length != 2) return;
    final records =
        _items
            .where((r) => r.id != null && _selectedForCompare.contains(r.id))
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (records.length != 2) return;
    NetworkIntent? beforeIntent;
    NetworkIntent? afterIntent;
    try {
      final before = NetworkIntent.fromJson(
        Map<String, dynamic>.from(jsonDecode(records[0].intentJson) as Map),
      );
      final after = NetworkIntent.fromJson(
        Map<String, dynamic>.from(jsonDecode(records[1].intentJson) as Map),
      );
      beforeIntent = before;
      afterIntent = after;
    } catch (_) {
      beforeIntent = null;
      afterIntent = null;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const LocalizedLabel(
          'Plan version comparison',
          'مقارنة نسخ المخطط',
        ),
        content: SizedBox(
          width: 780,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${records[0].projectName} · ${_whenFull(records[0].createdAt)}',
                ),
                LocalizedLabel.message('compared with {0}', 'مقارنة مع {0}', [
                  '${_whenFull(records[1].createdAt)}',
                ]),
                const SizedBox(height: AppTheme.s12),
                if (beforeIntent != null && afterIntent != null) ...[
                  const LocalizedLabel(
                    'Topology preview',
                    'معاينة الشبكة',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: AppTheme.s8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            const LocalizedLabel(
                              'A: Earlier version',
                              'أ — النسخة الأقدم',
                            ),
                            SizedBox(
                              height: 230,
                              child: TopologyCanvas(
                                key: ValueKey('before-${records[0].id}'),
                                intent: beforeIntent,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppTheme.s8),
                      Expanded(
                        child: Column(
                          children: [
                            const LocalizedLabel(
                              'B: Newer version',
                              'ب — النسخة الأحدث',
                            ),
                            SizedBox(
                              height: 230,
                              child: TopologyCanvas(
                                key: ValueKey('after-${records[1].id}'),
                                intent: afterIntent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.s12),
                ],
                if (beforeIntent != null && afterIntent != null)
                  SavedPlanFieldsPanel(before: beforeIntent, after: afterIntent)
                else
                  const LocalizedLabel(
                    'These saved plan versions could not be read.',
                    'تعذرت قراءة النسخ المحفوظة.',
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const LocalizedLabel('Close', 'إغلاق'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              widget.onOpen(records[0]);
            },
            child: const LocalizedLabel(
              'Open earlier version',
              'فتح النسخة الأقدم',
            ),
          ),
        ],
      ),
    );
  }

  ({String label, IconData icon, AppTone tone}) _status(
    BuildRecord record,
    ThemeData theme,
  ) {
    return switch (record.status) {
      'verified' => (
        label: 'verified',
        icon: Icons.verified_outlined,
        tone: AppTone.success,
      ),
      'failed' => (
        label: 'failed',
        icon: Icons.error_outline,
        tone: AppTone.danger,
      ),
      'corrected' => (
        label: 'corrected',
        icon: Icons.build_outlined,
        tone: AppTone.warning,
      ),
      'planned' => (
        label: 'planned',
        icon: Icons.schedule,
        tone: AppTone.accent,
      ),
      'checkpoint' => (
        label: 'checkpoint',
        icon: Icons.bookmark_outline,
        tone: AppTone.info,
      ),
      _ => (
        label: record.status,
        icon: Icons.pending_actions,
        tone: AppTone.neutral,
      ),
    };
  }

  /// "3 hours ago" reads faster than a timestamp when scanning a list, and the
  /// exact time is still there in the tooltip.
  static String _when(DateTime when) {
    final now = DateTime.now();
    final diff = now.difference(when);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) {
      return '${HumanLanguage.count(diff.inMinutes, 'minute')} ago';
    }
    if (diff.inHours < 24) {
      return '${HumanLanguage.count(diff.inHours, 'hour')} ago';
    }
    if (diff.inDays < 7) {
      return '${HumanLanguage.count(diff.inDays, 'day')} ago';
    }
    return _whenFull(when).split(' ').first;
  }

  /// The whole truth about when a build happened, to the minute, in local
  /// time. This is what the tooltip promises, so it has to be a real time and
  /// not another relative phrase.
  static String _whenFull(DateTime when) {
    final local = when.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}

/// Menu choices are restricted to values present in this local history.
class _HistoryFilter extends StatelessWidget {
  final String? value;
  final List<String> values;
  final String tooltip;
  final String allLabel;
  final IconData icon;
  final String Function(String) labelFor;
  final ValueChanged<String?> onChanged;

  const _HistoryFilter({
    super.key,
    required this.value,
    required this.values,
    required this.tooltip,
    required this.allLabel,
    required this.icon,
    required this.labelFor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selection = value;
    return PopupMenuButton<String>(
      tooltip: tooltip,
      initialValue: selection ?? '',
      onSelected: (choice) => onChanged(choice.isEmpty ? null : choice),
      itemBuilder: (context) => [
        PopupMenuItem(value: '', child: Text(allLabel)),
        for (final item in values)
          PopupMenuItem(value: item, child: Text(labelFor(item))),
      ],
      child: _MenuChip(
        icon: icon,
        label: selection == null ? allLabel : labelFor(selection),
        active: selection != null,
      ),
    );
  }
}

/// A toolbar control that looks like an outlined button but is really a menu
/// trigger. Written out because a disabled `OutlinedButton` used as a menu
/// child paints greyed-out, which reads as "this control is unavailable" - the
/// opposite of what it means.
class _MenuChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;

  const _MenuChip({
    required this.icon,
    required this.label,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = active ? scheme.primary : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.s12,
        vertical: AppTheme.s8,
      ),
      decoration: BoxDecoration(
        color: active
            ? scheme.primary.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppTheme.rMd),
        border: Border.all(
          color: active
              ? scheme.primary.withValues(alpha: 0.4)
              : AppPalette.hairline(scheme),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: fg),
          const SizedBox(width: AppTheme.s6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(color: fg),
            ),
          ),
          const SizedBox(width: AppTheme.s4),
          Icon(Icons.expand_more, size: 16, color: fg),
        ],
      ),
    );
  }
}

/// Build-history dashboard: a glanceable strip of the user's build record -
/// total builds, verified rate, failures needing attention, and activity in
/// the last 7 days.  Computed from the same records the list shows, so it
/// can never disagree with it.
class HistoryDashboard extends StatelessWidget {
  final List<BuildRecord> items;

  const HistoryDashboard({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final builds = items.where((r) => r.status != 'checkpoint').toList();
    final total = builds.length;
    final verified = builds.where((r) => r.status == 'verified').length;
    final failed = builds.where((r) => r.status == 'failed').length;
    final weekAgo = DateTime.now().subtract(const Duration(days: 7));
    final recent = builds.where((r) => r.createdAt.isAfter(weekAgo)).length;
    final rate = total == 0 ? 0 : (verified * 100 / total).round();

    final cells = [
      (
        label: _historyText(context, 'Builds', 'التصاميم'),
        value: '$total',
        icon: Icons.inventory_2_outlined,
        color: theme.colorScheme.primary,
      ),
      (
        label: _historyText(context, 'Verified rate', 'نسبة التحقق'),
        value: '$rate%',
        icon: Icons.verified_outlined,
        color: AppPalette.success(theme.colorScheme),
      ),
      (
        label: _historyText(context, 'Needs attention', 'تتطلب الانتباه'),
        value: '$failed',
        icon: Icons.report_gmailerrorred_outlined,
        color: failed > 0 ? theme.colorScheme.error : theme.colorScheme.outline,
      ),
      (
        label: _historyText(context, 'Last 7 days', 'آخر ٧ أيام'),
        value: '$recent',
        icon: Icons.trending_up,
        color: theme.colorScheme.tertiary,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppTheme.s8;
        final nominalWidth = 150.0 * MediaQuery.textScalerOf(context).scale(1);
        final columns = (constraints.maxWidth / nominalWidth).floor().clamp(
          1,
          4,
        );
        final tileWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final cell in cells)
              SizedBox(
                width: tileWidth,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppTheme.s12,
                    horizontal: AppTheme.s12,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.panelAlt(theme.colorScheme),
                    borderRadius: BorderRadius.circular(AppTheme.rMd),
                    border: Border.all(
                      color: AppPalette.hairline(theme.colorScheme),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(cell.icon, size: 14, color: cell.color),
                          const SizedBox(width: AppTheme.s6),
                          Expanded(
                            child: Text(
                              cell.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.s6),
                      Text(
                        cell.value,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: cell.color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
