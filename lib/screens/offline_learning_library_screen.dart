import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/labs/graded_lab_catalog.dart';
import '../services/network_study.dart';
import '../services/network_study_entry.dart';
import '../services/offline_reference_provenance.dart';
import '../theme/app_kit.dart';
import 'lab_challenge_screen.dart';

/// Search is deliberately separate from chat. A search hit is a navigation
/// suggestion, not evidence about the user's network or permission to act.
abstract final class OfflineLearningCatalog {
  static final _marks = RegExp(r'[\u0640\u064b-\u065f\u0670]');
  static final _separator = RegExp(r'[^a-z0-9\u0621-\u063a\u0641-\u064a]+');
  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(_marks, '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(_separator, ' ')
      .trim();

  static final _index = [
    for (final entry in NetworkStudy.entries)
      (
        entry: entry,
        title: _normalize('${entry.title} ${entry.titleAr}'),
        keywords: _normalize(entry.aliases.join(' ')),
      ),
  ];

  static List<NetworkStudyEntry> search(String query, {Set<String>? onlyIds}) {
    final q = _normalize(query);
    final tokens = q.split(' ').where((item) => item.isNotEmpty).toSet();
    final matches = <(NetworkStudyEntry, int)>[];
    for (final record in _index) {
      final item = record.entry;
      if (onlyIds != null && !onlyIds.contains(item.id)) continue;
      if (!tokens.every(
        (token) =>
            record.title.contains(token) || record.keywords.contains(token),
      )) {
        continue;
      }
      final score = q.isEmpty
          ? 0
          : (record.title.contains(q) ? 100 : 0) +
                tokens.where(record.title.contains).length;
      matches.add((item, score));
    }
    return (matches..sort((a, b) {
          final rank = b.$2.compareTo(a.$2);
          return rank == 0 ? a.$1.title.compareTo(b.$1.title) : rank;
        }))
        .map((r) => r.$1)
        .toList();
  }

  /// Only curated connections are shown. A related concept is not a
  /// guarantee that every detail in its lesson is assessable in Packet Tracer.
  static String? practiceId(String id) => switch (id) {
    'ospf-two-way-expected' || 'ospf-no-dr-all-zero' => 'labs-ospf-repair',
    'ospf-area-range-hole' || 'ospf-nssa-translation' => 'labs-ospf-multi-area',
    'vlan-one-path-only' ||
    'switch-monitor-missing-vlan' => 'labs-trunk-repair',
    'trunk-portchannel-members' => 'labs-lacp-repair',
    'paired-dhcp-relay-pair' ||
    'infer-dhcp-selection-versus-capacity' => 'labs-dhcp-relay-build',
    _ => null,
  };
}

class OfflineLearningLibraryScreen extends StatefulWidget {
  const OfflineLearningLibraryScreen({super.key, required this.arabic});
  final bool arabic;

  @override
  State<OfflineLearningLibraryScreen> createState() =>
      _OfflineLearningLibraryScreenState();
}

class _OfflineLearningLibraryScreenState
    extends State<OfflineLearningLibraryScreen> {
  static const _bookmarkKey = 'netbuilder:learning-bookmarks:v1';
  Set<String> _bookmarks = {};
  List<NetworkStudyEntry> _results = [];
  SharedPreferences? _prefs;
  Future<void> _writes = Future<void>.value();
  String _query = '';
  bool _onlyBookmarks = false;
  bool _loaded = false;

  String tr(String en, String ar) => widget.arabic ? ar : en;
  String _title(NetworkStudyEntry entry) =>
      widget.arabic ? entry.titleAr : entry.title;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      _bookmarks = _prefs?.getStringList(_bookmarkKey)?.toSet() ?? {};
    } catch (_) {
      // Search remains available even if this device cannot load saved pins.
    }
    if (!mounted) return;
    _refresh();
  }

  void _refresh() => setState(() {
    _loaded = true;
    _results = OfflineLearningCatalog.search(
      _query,
      onlyIds: _onlyBookmarks ? _bookmarks : null,
    );
  });

  Future<void> _toggle(String id) async {
    final prefs = _prefs;
    if (prefs == null) return;
    if (!_bookmarks.remove(id)) _bookmarks.add(id);
    final snapshot = _bookmarks.toList();
    _refresh();
    _writes = _writes.then((_) async {
      try {
        if (await prefs.setStringList(_bookmarkKey, snapshot)) return;
      } catch (_) {
        // Surface the failure without blocking reading.
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('Bookmark could not be saved.', 'تعذّر حفظ الإشارة المرجعية.'),
            ),
          ),
        );
      }
    });
    await _writes;
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          tr('Offline reference library', 'المكتبة المرجعية دون اتصال'),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: TextField(
              key: const ValueKey('offline-library-query'),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: tr(
                  'Search topics in English or Arabic',
                  'ابحث عن المواضيع بالعربية أو الإنجليزية',
                ),
              ),
              onChanged: (query) {
                _query = query;
                _refresh();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  label: Text(tr('Bookmarks', 'الإشارات المرجعية')),
                  selected: _onlyBookmarks,
                  onSelected: (value) {
                    _onlyBookmarks = value;
                    _refresh();
                  },
                ),
                Text(
                  tr(
                    '${_results.length} entries',
                    'عدد المراجع: ${_results.length}',
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: !_loaded
                ? const Center(child: CircularProgressIndicator())
                : _results.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      tr(
                        'No matching entries. Try a broader topic.',
                        'لا توجد نتائج مطابقة. جرّب موضوعاً أوسع.',
                      ),
                    ),
                  )
                : ListView.builder(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: _results.length,
                    itemBuilder: (context, i) {
                      final entry = _results[i];
                      final pinned = _bookmarks.contains(entry.id);
                      return ListTile(
                        key: ValueKey('offline-reference-${entry.id}'),
                        title: Text(_title(entry)),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _article(entry),
                          ),
                        ),
                        trailing: IconButton(
                          tooltip: pinned
                              ? tr('Remove bookmark', 'أزل الإشارة المرجعية')
                              : tr('Bookmark', 'أضف إشارة مرجعية'),
                          onPressed: _prefs == null
                              ? null
                              : () => _toggle(entry.id),
                          icon: Icon(
                            pinned ? Icons.bookmark : Icons.bookmark_border,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );

  Widget _sourcePanel(NetworkStudyEntry entry) {
    final review = OfflineReferenceProvenance.reviewFor(entry.id);
    return AppPanel(
      title: tr('Source and scope', 'المصدر والنطاق'),
      children: [
        Text(switch (OfflineReferenceProvenance.status(entry, DateTime.now())) {
          OfflineReferenceStatus.sourceMissing => tr(
            'No source recorded for this entry.',
            'لم يُسجَّل مصدر لهذا المرجع.',
          ),
          OfflineReferenceStatus.sourceRecorded => tr(
            'Source listed; review date and scope not recorded.',
            'المصدر مذكور، لكن تاريخ المراجعة ونطاقها غير مسجّلين.',
          ),
          OfflineReferenceStatus.reviewed => tr(
            'The claim below was checked against the primary source.',
            'تمّت مطابقة الادّعاء أدناه مع المصدر الأساسي.',
          ),
          OfflineReferenceStatus.recheckDue => tr(
            'Source recheck due. Use this article as a reference only.',
            'حان موعد إعادة التحقّق من المصدر. استخدم هذا المرجع للاطّلاع فقط.',
          ),
        }),
        if (entry.sourceLabel case final source? when source.trim().isNotEmpty)
          SelectableText(source, textDirection: TextDirection.ltr),
        if (review != null) ...[
          SelectableText(review.edition, textDirection: TextDirection.ltr),
          Text(widget.arabic ? review.scopeAr : review.scope),
          Text(
            tr(
              'Checked: ${review.reviewedOn} · Next review: ${review.recheckOn}',
              'المراجعة: ${review.reviewedOn} • المراجعة التالية: ${review.recheckOn}',
            ),
          ),
          SelectableText(review.url, textDirection: TextDirection.ltr),
        ],
        Text(
          tr(
            'Bundled guidance; not evidence about your network or device version.',
            'مرجع مضمَّن؛ ليس دليلاً على حالة شبكتك أو إصدار جهازك.',
          ),
        ),
        SelectableText(entry.id, textDirection: TextDirection.ltr),
      ],
    );
  }

  Widget _article(NetworkStudyEntry entry) {
    final labId = OfflineLearningCatalog.practiceId(entry.id);
    final lab = labId == null ? null : GradedLabCatalog.byId(labId);
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(tr('Reference', 'مرجع'))),
        body: AppPage(
          maxWidth: 820,
          children: [
            AppPageHeader(title: _title(entry)),
            SelectableText(widget.arabic ? entry.arabic : entry.english),
            const SizedBox(height: 14),
            _sourcePanel(entry),
            if (lab != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        LabChallengeScreen(lab: lab, arabic: widget.arabic),
                  ),
                ),
                icon: const Icon(Icons.route_outlined),
                label: Text(
                  tr(
                    'Related lab: ${lab.title}',
                    'مختبر ذو صلة: ${lab.titleAr}',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
