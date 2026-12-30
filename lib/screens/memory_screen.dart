import '../l10n/ui_copy.dart';
import '../l10n/localized_label.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../services/file_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/destinations.dart' show l10nOf;
import '../models/build_attempt.dart';
import '../models/build_record.dart';
import '../models/environment_profile.dart';
import '../services/app_diagnostics.dart';
import '../services/app_version.dart';
import '../services/autopilot_service.dart';
import '../services/concept_knowledge.dart';
import '../services/coverage_report.dart';
import '../services/engine_status.dart';
import '../services/fuzzy_hit_promotion.dart';
import '../services/encrypted_backup_service.dart';
import '../services/human_language.dart';
import '../services/knowledge_pack_service.dart';
import '../services/memory_service.dart';
import '../services/misparse_ledger.dart';
import '../services/networking_lookup_service.dart';
import '../services/settings_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/correction_badges.dart';

/// The memory console: everything this app has learned, in one place.
///
/// The screen used to be one very long column: health, phrasings, attempts,
/// the failure journal, corrections, diagnostics, rules and preferences, in
/// the order the features had been added. All of it was real and none of it
/// was findable. It is now a header that always answers "is my memory
/// healthy?", a strip of live numbers, and five tabs - Rules, Phrasings,
/// Learning, Attempts, Tools - so a person can go straight to the store they
/// are thinking about.
class MemoryScreen extends StatefulWidget {
  const MemoryScreen({super.key});
  @override
  State<MemoryScreen> createState() => _MemoryScreenState();
}

enum _MemoryTab {
  rules,
  phrasings,
  learned,
  environment,
  learning,
  attempts,
  tools,
}

class _MemoryScreenState extends State<MemoryScreen> {
  List<LearnedRule> _rules = [];
  List<BuildAttempt> _attempts = [];
  Map<String, String> _prefs = {};

  /// Learned answers from keyed-model replies (question -> answer),  /// newest-seen first. Each row replays offline when the same question is
  /// asked with no key - and can be dropped here.
  List<Map<String, dynamic>> _learnedAnswers = [];

  /// Concept knowledge: the same learnings organized by the THING the
  /// knowledge is about (see [ConceptKnowledge]). A differently-worded
  /// question reaches what an exact match cannot; every row's source and
  /// verification status are shown here and can be corrected or dropped.
  List<KnowledgeConcept> _concepts = [];
  String _conceptQuery = '';

  /// Questions waiting in the learning queue, most recent first. Recorded
  /// from real asks so the user can teach the answer in one place.
  List<({String question, int hits, String lastSeenAt})> _openQuestions =
      const [];

  /// Learned phrasings (words -> resolved brief), newest first. The app's
  /// own replay index: each row is a lesson the user can review and drop.
  List<Map<String, dynamic>> _phrasings = [];

  /// The misparse ledger: corrections the user made to a parse, newest
  /// first. Counted by [MemoryService], not by the sidecar - so the review
  /// list and the rate below still read when the sidecar is offline.
  List<MisparseEntry> _misparse = [];

  /// The rate's own numbers (turns, corrections, and what became of each
  /// row), kept apart from the sidecar health so a missing sidecar never
  /// blanks the strip.
  ({int turns, int corrections, int proposed, int taught, int dismissed})?
  _misparseStats;

  /// One decision at a time: teach/dismiss are writes to the same blob, and
  /// a double tap would file the same lesson twice.
  bool _misparseBusy = false;

  /// The remembered environment (venue, scale, budget, skill), with its
  /// editor's working values. Learned automatically when the user states a
  /// fact in chat; edited here by hand.
  EnvironmentProfile? _envProfile;
  String _envVenue = '';
  final _envScaleCtl = TextEditingController();
  bool _envBudget = false;
  String _envSkill = '';
  final _ruleCtl = TextEditingController();
  final _kCtl = TextEditingController();
  final _vCtl = TextEditingController();
  // Autopilot learning (sidecar failure journal)
  List<String> _suggestions = [];
  Map<String, dynamic>? _stats;
  List<Map<String, dynamic>> _events = [];
  List<Map<String, dynamic>> _experiences = [];
  Map<String, dynamic>? _learningMemory;
  Map<String, dynamic>? _memoryHealth;
  CorrectionSnapshot _corrections = const CorrectionSnapshot.empty();
  bool _correctionsBusy = false;
  String? _correctionsNote;
  bool _learnLoading = false;
  bool _learningRefreshing = false;
  bool _queueBusy = false;
  bool _packBusy = false;
  String? _learnError;
  int _autoSaved = 0;
  Timer? _learningTimer;
  bool _includeScreenshots = false;
  bool _diagnosticsBusy = false;
  bool _backupBusy = false;
  String? _backupStage;
  bool _restoreGuardAvailable = false;
  String? _diagnosticsPath;
  _MemoryTab _tab = _MemoryTab.rules;
  FuzzyHitReport _fuzzyReport = FuzzyHitReport.empty;
  bool _fuzzyLoaded = false;
  MemoryService? _memoryRef;
  bool _memoryReadyHandled = false;

  @override
  void initState() {
    super.initState();
    try {
      _memoryRef = context.read<MemoryService>();
      _memoryReadyHandled = _memoryRef!.ready;
      _memoryRef!.addListener(_onMemoryChanged);
    } catch (_) {
      // A shell test may mount this screen without providers.
    }
    _refresh();
    _refreshLearning();
    _refreshCorrections();
    _refreshMemoryHealth();
    _refreshMisparse();
    _refreshFuzzy();
    _refreshRestoreGuard();
    _learningTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      // `mounted` alone is not enough: the Navigator keeps a covered page in
      // the tree, so its timer would keep asking the engine forever while the
      // user is on some other screen. Skip the round trips until it is back.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        _refreshLearning(quiet: true);
        // Cheaper than the journal poll: once a minute the teaching-loop
        // state re-syncs, so a stale badge never outlives the run that
        // cleared it.
        _correctionsTick++;
        if (_correctionsTick >= 20) {
          _correctionsTick = 0;
          _refreshCorrections(quiet: true);
          _refreshMemoryHealth(quiet: true);
        }
      }
    });
  }

  int _correctionsTick = 0;

  /// Read /corrections. Best-effort: the card hides when the sidecar is
  /// offline and shows what happened on revert failures.
  Future<void> _refreshCorrections({bool quiet = false}) async {
    if (_correctionsBusy) return;
    _correctionsBusy = true;
    if (!quiet && mounted) setState(() {});
    try {
      final snap = await AutopilotService.of(context).correctionSnapshot();
      if (!mounted) return;
      setState(() {
        _corrections = snap;
        _correctionsNote = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _correctionsNote = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      _correctionsBusy = false;
      if (mounted) setState(() {});
    }
  }

  /// Read /memory/health: which stores exist, how many rows, and whether any
  /// failed to parse (the case that is otherwise invisible). Best-effort.
  Future<void> _refreshMemoryHealth({bool quiet = false}) async {
    try {
      final health = await AutopilotService.of(context).memoryHealth();
      if (!mounted) return;
      setState(() => _memoryHealth = health);
    } catch (_) {
      // Sidecar offline: keep the last value rather than flapping to empty.
    }
  }

  /// Read the misparse ledger: the rate for the health strip, the rows for
  /// the review above the phrasings. It lives in a pref, not in the sidecar
  /// journal, so it reads with the sidecar offline - and a store that is not
  /// there leaves the metric at n/a rather than opening an error banner on
  /// the strip.
  Future<void> _refreshMisparse() async {
    final mem = context.read<MemoryService>();
    if (!mem.ready) return;
    try {
      final stats = await mem.misparseStats();
      final entries = await mem.misparseLedger();
      if (!mounted) return;
      setState(() {
        _misparseStats = stats;
        _misparse = entries;
      });
    } catch (_) {
      // Nothing measured is a number the strip can show; a failure is not.
    }
  }

  ({int stores, int rows, List<String> failed, String autoLearn}) get _health {
    final h = _memoryHealth;
    if (h == null) return (stores: 0, rows: 0, failed: const [], autoLearn: '');
    final failed = (h['parseFailed'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    final stores = (h['stores'] as List? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final auto = (h['autoLearn'] as Map?) ?? const {};
    final totalRows = stores.fold<int>(
      0,
      (sum, s) => sum + ((s['rows'] as num?)?.toInt() ?? 0),
    );
    return (
      stores: stores.length,
      rows: totalRows,
      failed: failed,
      autoLearn:
          'Auto-learn: ${auto['enabled'] == true ? 'on' : 'off'}'
          '${auto['suggestAfterRun'] == true ? '  ·  propose after run' : ''}'
          '${auto['autoTeach'] == true ? '  ·  verify on screen' : ''}',
    );
  }

  /// Un-teach a verified (possibly stale) correction: removes the promoted
  /// entry and flips the row to reverted. Kept next to the row it acts on.
  Future<void> _revertCorrection(CorrectionRow row) async {
    final engine = AutopilotService.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const LocalizedLabel(
          'Un-teach this correction?',
          'هل تريد نسيان هذا التصحيح؟',
        ),
        content: Text(
          'Removes the entry it promoted on the sidecar '
          '(${row.summaryLine}) and marks it reverted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const LocalizedLabel('Un-teach', 'نسيان التصحيح'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await engine.revertCorrection(row.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message('Un-taught {0}', 'تم نسيان {0}', [
            '${row.summaryLine}',
          ]),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Could not un-teach: {0}',
            'تعذّر إلغاء التعليم — {0}',
            ['${e.toString().replaceFirst("Exception: ", "")}'],
          ),
        ),
      );
    }
    await _refreshCorrections();
  }

  /// The store opens in the background after the shell paints; reload the
  /// memory panes once it is available so they do not stay blank.
  void _onMemoryChanged() {
    if (_memoryReadyHandled) return;
    final memory = _memoryRef;
    if (memory == null || !memory.ready || !mounted) return;
    _memoryReadyHandled = true;
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _memoryRef?.removeListener(_onMemoryChanged);
    _ruleCtl.dispose();
    _kCtl.dispose();
    _vCtl.dispose();
    _envScaleCtl.dispose();
    _learningTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final mem = context.read<MemoryService>();
    if (!mem.ready) return;
    _rules = await mem.allRules();
    _attempts = await mem.recentAttempts(limit: 12);
    _prefs = await mem.allPrefs();
    _phrasings = await mem.allPhrasings();
    _learnedAnswers = await mem.allLearnedAnswers();
    _concepts = await mem.allConcepts();
    _openQuestions = await mem.openQuestions();
    _envProfile = await mem.environmentProfile();
    _loadEnvEditor();
    if (mounted) setState(() {});
  }

  /// Fill the environment editor's fields from the stored profile. Called
  /// by [_refresh] and after a save/forget, so user edits are never
  /// clobbered mid-typing by anything but an explicit reload.
  void _loadEnvEditor() {
    final p = _envProfile ?? const EnvironmentProfile();
    setStateSafe(() {
      _envVenue = p.venue;
      _envScaleCtl.text = p.scale > 0 ? '${p.scale}' : '';
      _envBudget = p.budget == true;
      _envSkill = p.skill;
    });
  }

  void setStateSafe(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  /// Save the edited environment. Writes the whole profile: the editor is
  /// the authority once the user has touched it, and the source line says
  /// so.
  Future<void> _saveEnvironment() async {
    final mem = context.read<MemoryService>();
    final scale = int.tryParse(_envScaleCtl.text.trim()) ?? 0;
    final profile = EnvironmentProfile(
      venue: _envVenue,
      scale: scale.clamp(0, 5000),
      budget: _envBudget ? true : null,
      skill: _envSkill,
      source: 'edited on the Memory screen',
    );
    try {
      await mem.setEnvironmentProfile(profile);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            profile.isEmpty
                ? 'Environment cleared'
                : 'Environment saved: ${profile.summaryLine}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Could not save: {0}',
            'تعذّر الحفظ — {0}',
            ['$e'],
          ),
        ),
      );
    }
    await _refresh();
  }

  /// Forget the environment: the advisor goes back to deriving everything
  /// from each message.
  Future<void> _forgetEnvironment() async {
    final mem = context.read<MemoryService>();
    await mem.forgetEnvironmentProfile();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: LocalizedLabel('Environment forgotten', 'تم نسيان البيئة'),
      ),
    );
    await _refresh();
  }

  /// Drop one learned answer. The offline assistant stops replaying it for
  /// that question immediately - the lookup reads the store live.
  Future<void> _forgetLearnedAnswer(int id) async {
    final mem = context.read<MemoryService>();
    await mem.forgetLearnedAnswer(id);
    if (!mounted) return;
    setState(() => _learnedAnswers.removeWhere((a) => a['id'] == id));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: LocalizedLabel('Learned answer forgotten', 'تم نسيان الإجابة'),
      ),
    );
  }

  /// Drop one concept entry. Retrieval reads the store live, so the entry
  /// stops answering immediately - not after a restart. A conflict row is
  /// resolved by deleting it: the stored knowledge keeps standing.
  Future<void> _forgetConcept(int id) async {
    final mem = context.read<MemoryService>();
    await mem.deleteConcept(id);
    if (!mounted) return;
    setState(() => _concepts.removeWhere((c) => c.id == id));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: LocalizedLabel('Concept forgotten', 'تم نسيان المفهوم'),
      ),
    );
  }

  /// Add one USER-WRITTEN concept entry. User-authored explanations are
  /// knowledge the app is entitled to keep: they start verified, and the
  /// provenance line says "you taught me". The topic name is free-form when
  /// it is not one of the curated concepts.
  Future<void> _addConcept() async {
    final nameCtl = TextEditingController();
    final answerCtl = TextEditingController();
    final summaryCtl = TextEditingController();
    final beginnerCtl = TextEditingController();
    final exampleCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const LocalizedLabel('Teach a concept', 'تعليم مفهوم'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: nameCtl,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Topic', 'الموضوع'),
                  hint: LocalizedLabel(
                    'e.g. "Subnet mask" or "Our office Wi-Fi"',
                    'مثل «قناع الشبكة الفرعية» أو «شبكة المكتب اللاسلكية»',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: answerCtl,
                maxLines: 6,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Explanation', 'الشرح'),
                  hint: LocalizedLabel(
                    'What the app will answer with, offline',
                    'الإجابة التي يقدمها التطبيق دون اتصال',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: summaryCtl,
                maxLines: 2,
                decoration: const InputDecoration(
                  label: LocalizedLabel(
                    'Short version (optional)',
                    'نسخة مختصرة (اختياري)',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: beginnerCtl,
                maxLines: 2,
                decoration: const InputDecoration(
                  label: LocalizedLabel(
                    'Beginner version (optional)',
                    'نسخة للمبتدئين (اختياري)',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: exampleCtl,
                maxLines: 2,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Example (optional)', 'مثال (اختياري)'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const LocalizedLabel('Save', 'حفظ'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (nameCtl.text.trim().isEmpty || answerCtl.text.trim().isEmpty) return;
    final mem = context.read<MemoryService>();
    await mem.saveConcept(
      concept: nameCtl.text,
      label: nameCtl.text,
      answer: answerCtl.text,
      summary: summaryCtl.text,
      beginner: beginnerCtl.text,
      example: exampleCtl.text,
    );
    await _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: LocalizedLabel(
          'Concept saved - it answers offline now',
          'حُفظ المفهوم وأصبح متاحًا دون اتصال',
        ),
      ),
    );
  }

  /// Remove ALL learned concept knowledge, after an explicit confirmation.
  /// The exact-answer replay rows and every other memory section are not
  /// touched by this one panel's action.
  Future<void> _clearConcepts() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const LocalizedLabel(
          'Clear all learned concepts?',
          'مسح جميع المفاهيم المكتسبة؟',
        ),
        content: const LocalizedLabel(
          'Every concept the app learned is deleted: paraphrases will no longer reach this knowledge offline. Exact-question replays and the rest of memory are not affected.',
          'ستُحذف جميع المفاهيم المكتسبة ولن تسترجعها الصياغات البديلة محليًا. تظل الأسئلة المطابقة وبقية الذاكرة محفوظة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const LocalizedLabel('Clear', 'مسح'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final mem = context.read<MemoryService>();
    await mem.clearConcepts();
    if (!mounted) return;
    setState(() => _concepts = []);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: LocalizedLabel(
          'Learned concepts cleared',
          'مُسحت المفاهيم المكتسبة',
        ),
      ),
    );
  }

  /// Correct one concept entry. The edited text is what the user means, so
  /// the store marks the row verified; the provenance line still names the
  /// original source. Every field is optional except the explanation.
  Future<void> _editConcept(KnowledgeConcept entry) async {
    final answerCtl = TextEditingController(text: entry.answer);
    final summaryCtl = TextEditingController(text: entry.summary);
    final beginnerCtl = TextEditingController(text: entry.beginner);
    final exampleCtl = TextEditingController(text: entry.example);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: LocalizedLabel.message('Correct: {0}', 'تصحيح {0}', [
          '${entry.displayName}',
        ]),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Source: ${entry.origin == 'user'
                    ? 'you'
                    : entry.source.isEmpty
                    ? 'AI provider'
                    : entry.source} · status ${entry.status}',
                style: Theme.of(c).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: answerCtl,
                maxLines: 6,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Explanation', 'الشرح'),
                  hint: LocalizedLabel(
                    'What the app will answer with',
                    'الإجابة التي يقدمها التطبيق',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: summaryCtl,
                maxLines: 2,
                decoration: const InputDecoration(
                  label: LocalizedLabel(
                    'Short version (optional)',
                    'نسخة مختصرة (اختياري)',
                  ),
                  hint: LocalizedLabel(
                    'Served when asked to explain briefly',
                    'تُعرض عند طلب شرح مختصر',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: beginnerCtl,
                maxLines: 2,
                decoration: const InputDecoration(
                  label: LocalizedLabel(
                    'Beginner version (optional)',
                    'نسخة للمبتدئين (اختياري)',
                  ),
                  hint: LocalizedLabel(
                    'Served when asked to explain simply',
                    'تُعرض عند طلب شرح مبسّط',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: exampleCtl,
                maxLines: 2,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Example (optional)', 'مثال (اختياري)'),
                  hint: LocalizedLabel(
                    'Served when asked for an example',
                    'يُعرض عند طلب مثال',
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const LocalizedLabel('Save', 'حفظ'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (answerCtl.text.trim().isEmpty) return;
    final mem = context.read<MemoryService>();
    await mem.updateConcept(
      entry.id,
      answer: answerCtl.text,
      summary: summaryCtl.text,
      beginner: beginnerCtl.text,
      example: exampleCtl.text,
    );
    await _refresh();
  }

  /// Drop one learned phrasing. The store also refreshes the live index,
  /// so the lesson stops replaying immediately - not after a restart.
  Future<void> _forgetPhrasing(String key) async {
    final mem = context.read<MemoryService>();
    await mem.forgetPhrasing(key);
    if (!mounted) return;
    setState(() => _phrasings.removeWhere((p) => p['phrasing'] == key));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: LocalizedLabel('Phrasing forgotten', 'تم نسيان الصياغة'),
      ),
    );
  }

  /// AUTO-LEARN: recurring failure patterns are filed automatically - no
  /// manual click. They carry an `autopilot` target so they stay review-only
  /// (MemoryService.plannerRuleTexts excludes them): a troubleshooting
  /// sentence must never rewrite a plan on its own. The more runs, the more
  /// advice accumulates (deduped by exact text).
  Future<int> _autoSaveSuggestions(List<String> suggestions) async {
    final mem = context.read<MemoryService>();
    if (!mem.ready || suggestions.isEmpty) return 0;
    final existing = (await mem.allRules()).map((r) => r.ruleText).toSet();
    var saved = 0;
    for (final s in suggestions) {
      if (!existing.contains(s)) {
        await mem.addRule(s, targets: 'autopilot');
        saved++;
      }
    }
    return saved;
  }

  Future<void> _refreshLearning({bool quiet = false}) async {
    if (_learningRefreshing) return;
    _learningRefreshing = true;
    if (!quiet && mounted) {
      setState(() {
        _learnLoading = true;
        _learnError = null;
        _autoSaved = 0;
      });
    }
    try {
      final svc = AutopilotService.of(context);
      final st = await svc.stats();
      final sug = await svc.suggestions();
      final ev = await svc.events(limit: 25);
      final experiences = await svc.learningExperiences();
      final liveMemory = await svc.learningMemory();
      final saved = await _autoSaveSuggestions(sug);
      if (!mounted) return;
      setState(() {
        _stats = st;
        _suggestions = sug;
        _events = ev.reversed.toList(); // newest first
        _experiences = experiences.reversed.toList();
        _learningMemory = liveMemory;
        _autoSaved = saved;
        _learnError = null;
      });
      if (saved > 0 && mounted) await _refresh();
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _learnError = e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      _learningRefreshing = false;
      if (mounted) setState(() => _learnLoading = false);
    }
  }

  Future<void> _exportDiagnostics() async {
    final engine = AutopilotService.of(context);
    SettingsService? settings;
    try {
      settings = context.read<SettingsService>();
    } catch (_) {}
    final info = settings?.installInfo ?? const <String, dynamic>{};
    final engineVersion = EngineStatus.instance.version.trim();
    final header = [
      'app version: ${AppVersion.full}',
      'engine version: ${engineVersion.isEmpty ? 'unknown' : engineVersion}',
      if ('${info['appVersion'] ?? ''}'.trim().isNotEmpty)
        'installed app version: ${info['appVersion']}',
      if ('${info['sidecarVersion'] ?? ''}'.trim().isNotEmpty)
        'installed engine version: ${info['sidecarVersion']}',
      if ('${info['sourceRevision'] ?? ''}'.trim().isNotEmpty)
        'source revision: ${info['sourceRevision']}',
      if ('${info['bundleManifestSha256'] ?? ''}'.trim().isNotEmpty)
        'bundle manifest sha256: ${info['bundleManifestSha256']}',
    ].join('\n');
    setState(() => _diagnosticsBusy = true);
    try {
      final result = await engine.exportDiagnostics(
        includeScreenshots: _includeScreenshots,
        appLogHeader: header,
      );
      if (!mounted) return;
      setState(() => _diagnosticsPath = result['path']?.toString());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: LocalizedLabel(
            'Diagnostics archive created locally.',
            'أُنشئ أرشيف التشخيص محليًا.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Diagnostics export failed: {0}',
            'تعذّر تصدير بيانات التشخيص — {0}',
            ['$e'],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _diagnosticsBusy = false);
    }
  }

  Future<void> _exportMemoryBackup() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      final contents = await context.read<MemoryService>().exportJson();
      final uri = await FileDialogs.instance.saveFile(
        dialogTitle: 'Save NetBuilder memory backup',
        fileName: 'netbuilder_memory_backup.json',
        bytes: Uint8List.fromList(utf8.encode(contents)),
        mimeType: 'application/json',
      );
      final path = fileDialogPath(uri);
      if (path == null) return;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Memory backup saved to {0}',
            'حُفظت نسخة الذاكرة الاحتياطية في {0}',
            ['$path'],
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Backup export failed: {0}',
            'تعذّر تصدير النسخة الاحتياطية — {0}',
            ['$e'],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  /// The same backup, encrypted under a password the user chooses here.
  /// For a backup that will leave the device - a cloud drive, a chat, a USB
  /// stick - where plain JSON would hand chats and saved configs to whoever
  /// finds the file. There is no way back without the password.
  Future<void> _exportEncryptedMemoryBackup() async {
    if (_backupBusy) return;
    final password = await _promptBackupPassword(forExport: true);
    if (password == null || !mounted) return;
    setState(() => _backupBusy = true);
    try {
      final contents = await context.read<MemoryService>().exportJson();
      final envelope = await EncryptedBackupService.encrypt(contents, password);
      final uri = await FileDialogs.instance.saveFile(
        dialogTitle: 'Save encrypted NetBuilder memory backup',
        fileName: 'netbuilder_memory_backup.enc.json',
        bytes: Uint8List.fromList(utf8.encode(envelope)),
        mimeType: 'application/json',
      );
      final path = fileDialogPath(uri);
      if (path == null || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Encrypted backup saved to $path. Keep the password somewhere '
            'safe - it cannot be recovered.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Encrypted export failed: {0}',
            'تعذّر التصدير المشفّر — {0}',
            ['$e'],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  /// Ask for a backup password. [forExport] asks twice (type it, confirm
  /// it) and enforces the minimum length; restore asks once.
  Future<String?> _promptBackupPassword({bool forExport = false}) async {
    final first = TextEditingController();
    final second = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, refreshDialog) {
            final entered = first.text;
            final tooShort =
                forExport &&
                entered.length < EncryptedBackupService.minPasswordLength;
            final mismatch = forExport && second.text != entered;
            return AlertDialog(
              title: Text(
                forExport
                    ? 'Password for the encrypted backup'
                    : 'Password for this encrypted backup',
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: first,
                    obscureText: true,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: forExport ? 'Password' : 'Backup password',
                    ),
                    onChanged: (_) => refreshDialog(() {}),
                  ),
                  if (forExport) ...[
                    const SizedBox(height: AppTheme.s10),
                    TextField(
                      controller: second,
                      obscureText: true,
                      decoration: const InputDecoration(
                        label: LocalizedLabel('Type it again', 'أعد الإدخال'),
                      ),
                      onChanged: (_) => refreshDialog(() {}),
                    ),
                  ],
                  const SizedBox(height: AppTheme.s10),
                  Text(
                    forExport
                        ? 'At least ${EncryptedBackupService.minPasswordLength} '
                              'characters. Anyone with this file and the '
                              'password can read the whole backup; without '
                              'the password, nobody can - including you.'
                        : 'This backup was encrypted. Nothing is restored '
                              'until the password checks out.',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                  if (tooShort)
                    Text(
                      'Too short - ${EncryptedBackupService.minPasswordLength} '
                      'characters minimum.',
                      style: TextStyle(
                        color: Theme.of(dialogContext).colorScheme.error,
                      ),
                    ),
                  if (!tooShort && mismatch)
                    LocalizedLabel(
                      'The two entries do not match.',
                      'الإدخالان غير متطابقين.',
                      style: TextStyle(
                        color: Theme.of(dialogContext).colorScheme.error,
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const LocalizedLabel('Cancel', 'إلغاء'),
                ),
                FilledButton(
                  onPressed: (tooShort || mismatch || entered.isEmpty)
                      ? null
                      : () => Navigator.pop(dialogContext, entered),
                  child: Text(forExport ? 'Encrypt and save' : 'Unlock'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      first.dispose();
      second.dispose();
    }
  }

  static (int, Map<String, int>) _previewMemoryBackup(String contents) {
    final preview = jsonDecode(contents);
    if (preview is! Map) {
      throw const FormatException('This is not a NetBuilder backup.');
    }
    final version = preview['schemaVersion'];
    if (version is! int ||
        version < 1 ||
        version > MemoryService.exportSchemaVersion) {
      throw const FormatException('This backup version is not supported.');
    }
    final counts = <String, int>{};
    for (final (key, since) in [
      ('builds', 1),
      ('attempts', 1),
      ('rules', 1),
      ('conversations', 4),
      ('chat', 3),
      ('changes', 4),
      ('phrasing', 2),
      ('learnedAnswers', 5),
      ('concepts', 6),
      ('clarificationAnswers', 4),
    ]) {
      final rows = preview[key];
      if (rows == null && version < since) continue;
      if (rows is! List ||
          rows.length > 100000 ||
          rows.any((row) => row is! Map)) {
        throw FormatException('Backup section "$key" is invalid or too large.');
      }
      counts[key] = rows.length;
    }
    final prefs = preview['prefs'];
    if (prefs is! Map ||
        counts.values.fold(prefs.length, (n, count) => n + count) > 150000) {
      throw const FormatException(
        'Backup preferences or record count are invalid.',
      );
    }
    return (version, counts);
  }

  Future<void> _restoreMemoryBackup() async {
    if (_backupBusy) return;
    final memory = context.read<MemoryService>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _backupBusy = true);
    try {
      final file = await FileDialogs.instance.pickFile(
        dialogTitle: 'Choose a NetBuilder memory backup',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null || !mounted) return;
      setState(() => _backupStage = 'Reading backup…');
      var lastPercent = -10;
      final bytes = await file.readBounded(
        EncryptedBackupService.maxEnvelopeBytes,
        onProgress: (received, total) {
          if (!mounted || total == null || total <= 0) return;
          final percent = (received * 100 ~/ total).clamp(0, 100).toInt();
          if (percent == 100 || percent >= lastPercent + 10) {
            lastPercent = percent;
            setState(() => _backupStage = 'Reading backup… $percent%');
          }
        },
      );
      if (!mounted) return;
      setState(() => _backupStage = 'Validating backup…');
      var contents = await compute(utf8.decode, bytes);
      if (await compute(EncryptedBackupService.isEncrypted, contents)) {
        if (!mounted) return;
        final password = await _promptBackupPassword();
        if (password == null || !mounted) return;
        setState(
          () => _backupStage = 'Checking backup password and integrity…',
        );
        contents = await compute(
          (input) => EncryptedBackupService.decrypt(input.$1, input.$2),
          (contents, password),
        );
      }
      final review = await compute(_previewMemoryBackup, contents);
      if (!mounted) return;
      final (version, counts) = review;
      final details = counts.entries
          .map((e) => '${e.value} ${e.key}')
          .join(' · ');
      if (!mounted) return;
      var preferBackupSettings = false;
      final choice = await showDialog<(String, bool)?>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, refreshDialog) => AlertDialog(
            title: const LocalizedLabel(
              'Restore or merge memory?',
              'استعادة الذاكرة أم دمجها؟',
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LocalizedLabel.message(
                  'Backup version {0}{1}',
                  'إصدار النسخة الاحتياطية {0}{1}',
                  ['$version', '${details.isEmpty ? '' : '\n$details'}'],
                ),
                const SizedBox(height: AppTheme.s10),
                const LocalizedLabel(
                  'Replace clears current saved history first. Merge keeps current history, adds new backup records, and avoids exact duplicates. Both actions save a local recovery copy first.',
                  'يمسح الاستبدال السجل المحفوظ حاليًا. يحتفظ الدمج به ويضيف السجلات الجديدة دون تكرار. يحفظ الخياران نسخة استعادة محلية أولًا.',
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: preferBackupSettings,
                  onChanged: (value) => refreshDialog(
                    () => preferBackupSettings = value ?? false,
                  ),
                  title: const LocalizedLabel(
                    'For merge, use backup values for matching settings',
                    'استخدام قيم النسخة الاحتياطية للإعدادات المتطابقة عند الدمج',
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const LocalizedLabel(
                  'Credentials remain in secure storage and are not carried by the backup.',
                  'تبقى بيانات الاعتماد في التخزين الآمن ولا تُضمّن في النسخ الاحتياطية.',
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const LocalizedLabel('Cancel', 'إلغاء'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, (
                  'merge',
                  preferBackupSettings,
                )),
                child: const LocalizedLabel(
                  'Merge backup',
                  'دمج النسخة الاحتياطية',
                ),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(dialogContext, ('replace', false)),
                child: const LocalizedLabel('Replace all', 'استبدال الكل'),
              ),
            ],
          ),
        ),
      );
      if (choice == null || !mounted) return;
      setState(() => _backupStage = 'Restoring backup. Keep the app open…');
      final restored = choice.$1 == 'merge'
          ? await memory.mergeJson(contents, preferBackupSettings: choice.$2)
          : await memory.restoreJson(contents);
      if (!mounted) return;
      setState(() => _restoreGuardAvailable = true);
      await _refresh();
      await _refreshMisparse();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            choice.$1 == 'merge'
                ? 'Merged ${restored.values.fold<int>(0, (a, b) => a + b)} new records from backup.'
                : 'Restored ${restored.values.fold<int>(0, (a, b) => a + b)} records from backup.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Backup restore failed; current memory was kept: {0}',
            'تعذّرت الاستعادة واحتُفظ بالذاكرة الحالية — {0}',
            ['$e'],
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _backupBusy = false;
          _backupStage = null;
        });
      }
    }
  }

  Future<void> _refreshRestoreGuard() async {
    try {
      final available = await context.read<MemoryService>().hasRestoreGuard();
      if (mounted) setState(() => _restoreGuardAvailable = available);
    } catch (_) {
      if (mounted) setState(() => _restoreGuardAvailable = false);
    }
  }

  Future<void> _undoLastRestore() async {
    if (_backupBusy || !_restoreGuardAvailable) return;
    final memory = context.read<MemoryService>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const LocalizedLabel(
          'Restore the previous memory state?',
          'استعادة حالة الذاكرة السابقة؟',
        ),
        content: const LocalizedLabel(
          'This reapplies the local copy made before your last restore. The current state will become the next recovery copy.',
          'ستُطبّق النسخة المحلية السابقة لآخر استعادة، وتُحفظ الحالة الحالية كنسخة استعادة تالية.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const LocalizedLabel(
              'Restore previous state',
              'استعادة الحالة السابقة',
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _backupBusy = true);
    try {
      final restored = await memory.restoreLastRestoreGuard();
      if (!mounted) return;
      await _refresh();
      await _refreshMisparse();
      messenger?.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Previous memory restored ({0} records).',
            'استُعيدت الذاكرة السابقة بعدد سجلات {0}.',
            ['${restored.values.fold<int>(0, (a, b) => a + b)}'],
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Could not restore the previous state: {0}',
            'تعذّرت استعادة الحالة السابقة — {0}',
            ['$e'],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mem = context.read<MemoryService>();
    final health = _health;
    final l = l10nOf(context);
    return AppPage(
      maxWidth: 1000,
      header: AppPageHeader(
        hideHeadingInAppBar: true,
        eyebrow: l.memoryEyebrow,
        title: l.destMemoryTitle,
        description: l.memoryDescription,
        actions: [
          IconButton(
            tooltip: l.memoryRefreshTooltip,
            onPressed: () {
              _refresh();
              _refreshLearning();
              _refreshCorrections();
              _refreshMemoryHealth();
              _refreshMisparse();
              _refreshFuzzy();
            },
            icon: const Icon(Icons.refresh),
          ),
          // Clear-all used to sit here beside Refresh, at the highest-
          // visibility spot on the screen. It lives in Tools now, with the
          // other destructive memory actions, behind the same confirm.
        ],
      ),
      children: [
        // No standing explainer banner: the header description already states
        // the on-device promise, and the health strip below carries the facts.
        _healthStrip(health, _misparseStats),
        const SizedBox(height: AppTheme.s14),
        // Seven tabs cannot share a segmented control on a phone without
        // squeezing labels to nothing, so they are a scrollable chip row:
        // every tab reachable, none truncated, counts kept in the label.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _tabChip(
                _MemoryTab.rules,
                Icons.rule_folder_outlined,
                l.memoryTabRules,
                _rules.length,
              ),
              _tabChip(
                _MemoryTab.phrasings,
                Icons.replay,
                l.memoryTabPhrasings,
                _phrasings.length,
              ),
              _tabChip(
                _MemoryTab.learned,
                Icons.lightbulb_outline,
                l.memoryTabQa,
                _learnedAnswers.length,
              ),
              _tabChip(
                _MemoryTab.environment,
                Icons.home_work_outlined,
                l.memoryTabEnvironment,
                _envProfile == null ? 0 : 1,
              ),
              _tabChip(
                _MemoryTab.learning,
                Icons.psychology_outlined,
                l.memoryTabLearning,
                _suggestions.length,
              ),
              _tabChip(
                _MemoryTab.attempts,
                Icons.history_toggle_off,
                l.memoryTabAttempts,
                _attempts.length,
              ),
              _tabChip(
                _MemoryTab.tools,
                Icons.build_outlined,
                l.memoryTabTools,
                null,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTheme.s16),
        if (_learnLoading) const LinearProgressIndicator(),
        if (_learnError != null)
          AppBanner(
            tone: AppTone.warning,
            title: 'Sidecar offline',
            message:
                'Start sidecar/pt_autopilot.py to read the learning journal.'
                '\n$_learnError',
          ),
        switch (_tab) {
          _MemoryTab.rules => _rulesTab(mem),
          _MemoryTab.phrasings => _phrasingsTab(),
          _MemoryTab.learned => _learnedAnswersTab(),
          _MemoryTab.environment => _environmentTab(mem),
          _MemoryTab.learning => _learningTab(),
          _MemoryTab.attempts => _attemptsTab(),
          _MemoryTab.tools => _toolsTab(),
        },
      ],
    );
  }

  Widget _tabChip(_MemoryTab tab, IconData icon, String label, int? count) {
    return Padding(
      padding: const EdgeInsets.only(right: AppTheme.s6),
      child: ChoiceChip(
        avatar: Icon(icon, size: 16),
        label: Text(count == null ? label : '$label ($count)'),
        selected: _tab == tab,
        onSelected: (_) => setState(() => _tab = tab),
      ),
    );
  }

  /// The health strip: the numbers that answer "is my memory intact?", which
  /// is the one question this screen must never make the user hunt for.
  ///
  /// [misparse] comes from the ledger rather than the sidecar health, so the
  /// rate is still there when the sidecar is not.
  Widget _healthStrip(
    ({int stores, int rows, List<String> failed, String autoLearn}) health,
    ({int turns, int corrections, int proposed, int taught, int dismissed})?
    misparse,
  ) {
    // The rate is a measurement, not an alarm: it counts what the user had
    // to fix, so red would punish the one number meant to show progress.
    final turns = misparse?.turns ?? 0;
    final corrections = misparse?.corrections ?? 0;
    final measured = turns > 0;
    return AppMetricGrid(
      metrics: [
        AppMetric(
          label: 'Learning stores',
          value: '${health.stores}',
          icon: Icons.storage_outlined,
          tone: AppTone.accent,
        ),
        AppMetric(
          label: 'Rows on disk',
          value: '${health.rows}',
          icon: Icons.table_rows_outlined,
          tone: AppTone.info,
        ),
        AppMetric(
          label: 'Parse failures',
          value: '${health.failed.length}',
          icon: health.failed.isEmpty
              ? Icons.check_circle_outline
              : Icons.error_outline,
          tone: health.failed.isEmpty ? AppTone.success : AppTone.danger,
          hint: health.failed.isEmpty
              ? 'All stores readable'
              : 'Loaded EMPTY - data on disk is unreadable',
        ),
        AppMetric(
          label: 'Auto-learn',
          value: health.autoLearn.contains('on') ? 'on' : 'off',
          icon: Icons.bolt_outlined,
          tone: health.autoLearn.contains('on')
              ? AppTone.success
              : AppTone.neutral,
        ),
        AppMetric(
          label: 'Misparse rate',
          value: measured
              ? '${(corrections / turns * 100).toStringAsFixed(1)}%'
              : 'n/a',
          icon: Icons.fact_check_outlined,
          tone: measured && corrections == 0
              ? AppTone.success
              : AppTone.neutral,
          hint: measured
              ? 'Your corrections per parsed turn - falling means the '
                    'learned phrasings are landing.'
              : 'Nothing measured yet - one parsed turn starts the count.',
        ),
      ],
    );
  }

  // --- rules ---------------------------------------------------------------

  Widget _rulesTab(MemoryService mem) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPanel(
          icon: Icons.rule_folder_outlined,
          title: 'Learned rules',
          subtitle:
              'Rules change the next plan. Rate one to keep the good ones '
              'trusted - a rule with more misses is ranked lower.',
          children: [
            if (_rules.isEmpty)
              LocalizedLabel(
                'No rules learned yet. Teach the app in the chat ("always use OSPF") or add one below.',
                'لم يتعلم التطبيق قواعد بعد. علّمه في المحادثة مثل «استخدم OSPF دائمًا» أو أضف قاعدة أدناه.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (final r in _rules)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s6),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.s12,
                      AppTheme.s8,
                      AppTheme.s6,
                      AppTheme.s8,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.panelAlt(theme.colorScheme),
                      borderRadius: BorderRadius.circular(AppTheme.rMd),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.ruleText),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  AppTag(
                                    label: r.targets,
                                    tone: AppTone.neutral,
                                  ),
                                  const SizedBox(width: AppTheme.s6),
                                  LocalizedLabel.message(
                                    'hits {0}  ·  miss {1}',
                                    'نجاح {0} · إخفاق {1}',
                                    ['${r.hits}', '${r.misses}'],
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: localizedCopy(
                            context,
                            'This rule helped',
                            'أفادتني القاعدة',
                          ),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.thumb_up_outlined, size: 16),
                          onPressed: () async {
                            await mem.markRule(r.id!, true);
                            await _refresh();
                          },
                        ),
                        IconButton(
                          tooltip: localizedCopy(
                            context,
                            'This rule did not help',
                            'لم تفدني القاعدة',
                          ),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.thumb_down_outlined, size: 16),
                          onPressed: () async {
                            await mem.markRule(r.id!, false);
                            await _refresh();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: AppTheme.s6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ruleCtl,
                    decoration: const InputDecoration(
                      hint: LocalizedLabel(
                        'Add rule manually, e.g. always use OSPF',
                        'إضافة قاعدة يدويًا مثل استخدام OSPF دائمًا',
                      ),
                      prefixIcon: Icon(Icons.add, size: 18),
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.s8),
                FilledButton(
                  onPressed: () async {
                    if (_ruleCtl.text.trim().isEmpty) return;
                    await mem.addRule(_ruleCtl.text.trim());
                    _ruleCtl.clear();
                    await _refresh();
                  },
                  child: const LocalizedLabel('Add rule', 'إضافة قاعدة'),
                ),
              ],
            ),
          ],
        ),
        AppPanel(
          icon: Icons.tune,
          title: 'Preferences',
          subtitle:
              'Key = value pairs the planner consults, e.g. '
              'addressing=10.0.0.0/16.',
          children: [
            if (_prefs.isEmpty)
              LocalizedLabel(
                'No preferences set.',
                'لم تُحدّد تفضيلات.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (final e in _prefs.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s4),
                  child: Row(
                    children: [
                      AppTag(label: e.key, tone: AppTone.info, mono: true),
                      const SizedBox(width: AppTheme.s8),
                      Expanded(
                        child: SelectableText(
                          e.value,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontFamily: AppTheme.monoFont,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            const SizedBox(height: AppTheme.s8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _kCtl,
                    decoration: const InputDecoration(
                      hint: LocalizedLabel('key', 'المفتاح'),
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.s8),
                Expanded(
                  child: TextField(
                    controller: _vCtl,
                    decoration: const InputDecoration(
                      hint: LocalizedLabel('value', 'القيمة'),
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.s8),
                FilledButton(
                  onPressed: () async {
                    if (_kCtl.text.isEmpty) return;
                    await mem.setPref(_kCtl.text.trim(), _vCtl.text.trim());
                    _kCtl.clear();
                    _vCtl.clear();
                    await _refresh();
                  },
                  child: const LocalizedLabel('Save', 'حفظ'),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // --- phrasings -----------------------------------------------------------

  /// The phrasings tab: corrections waiting for a decision first, then the
  /// lessons already in the replay index. Review comes first because it is
  /// the same question - "is this lesson right?" - asked before the lesson
  /// is allowed to replay.
  Widget _phrasingsTab() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_misparseReview(theme), _phrasingsPanel(theme)],
    );
  }

  Widget _phrasingsPanel(ThemeData theme) {
    return AppPanel(
      icon: Icons.replay,
      title: 'Learned phrasings',
      subtitle:
          'When a vague request got clarified, the pair "your words -> the '
          'resolved brief" is remembered. Next time you say it, the parser '
          'replays the plan instead of guessing. On this device only.',
      children: [
        if (_phrasings.isEmpty)
          LocalizedLabel(
            'Nothing learned yet. Clarify a vague request in chat and the words that worked are kept here as a replayable plan.',
            'وضّح طلبًا غامضًا في المحادثة لتُحفظ الصياغة الناجحة هنا كمخطط قابل لإعادة الاستخدام.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (final p in _phrasings)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.s8),
              child: Container(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.s12,
                  AppTheme.s8,
                  AppTheme.s4,
                  AppTheme.s8,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.panelAlt(theme.colorScheme),
                  borderRadius: BorderRadius.circular(AppTheme.rMd),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (p['phrasing'] ?? '').toString(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.arrow_forward,
                                size: 13,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: AppTheme.s6),
                              Expanded(
                                child: Text(
                                  (p['rewrite'] ?? '').toString(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: localizedCopy(
                        context,
                        'Forget this phrasing',
                        'نسيان هذه الصياغة',
                      ),
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () =>
                          _forgetPhrasing((p['phrasing'] ?? '').toString()),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  // --- misparse review -----------------------------------------------------

  /// The corrections the user made to a parse, waiting for a decision.
  ///
  /// Nothing here reaches the parser until Teach is tapped: the ledger only
  /// counts, review decides - the same fail-closed rule the autopilot
  /// teaching loop follows, because an unreviewed guess must not rewrite how
  /// a sentence is read.
  Widget _misparseReview(ThemeData theme) {
    final scheme = theme.colorScheme;
    final proposed = <MisparseEntry>[];
    final history = <MisparseEntry>[];
    for (final e in _misparse) {
      if (e.status == 'proposed') {
        proposed.add(e);
      } else if (e.status == 'taught' || e.status == 'dismissed') {
        history.add(e);
      }
    }
    return AppPanel(
      icon: Icons.fact_check_outlined,
      title: 'Misparse review',
      subtitle:
          'What the app understood, what you meant, and how many times it '
          'took you to fix it. Teach replays your fix on the next parse; '
          'dismiss keeps it out of the parser for good.',
      children: [
        if (_misparse.isNotEmpty)
          Builder(
            builder: (_) {
              final stats = MisparseLedger.stats(_misparse);
              final repeats = stats.recurrencesAfterProposal;
              return Text(
                '${stats.sightings} correction${stats.sightings == 1 ? '' : 's'} '
                'across ${stats.entries} wording${stats.entries == 1 ? '' : 's'}'
                '${repeats == 0 ? '' : ' · $repeats repeat${repeats == 1 ? '' : 's'} after a lesson'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: repeats == 0 ? scheme.onSurfaceVariant : scheme.error,
                ),
              );
            },
          ),
        if (proposed.isEmpty)
          LocalizedLabel(
            'No corrections yet. When the same words needed the same fix three times, the correction is proposed here - and taught only after you approve it.',
            'لا توجد تصحيحات بعد. عند تكرار التصحيح نفسه للصياغة نفسها ثلاث مرات سيُقترح هنا، ولن يتعلمه التطبيق إلا بموافقتك.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        else
          for (final e in proposed) _misparseRow(theme, e),
        if (history.isNotEmpty) ...[
          const SizedBox(height: AppTheme.s4),
          LocalizedLabel.message(
            'Reviewed ({0})',
            'تمت المراجعة ({0})',
            ['${history.length}'],
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              letterSpacing: 0.8,
            ),
          ),
          for (final e in history)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.s4),
              child: Text(
                '${e.original}  ->  ${e.corrected}  ·  ${e.status}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ],
    );
  }

  /// One proposed correction: the three lines the decision needs (the words,
  /// what the app made of them, what they meant) plus how often and how it
  /// arrived, with the two decisions beside them.
  Widget _misparseRow(ThemeData theme, MisparseEntry e) {
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.s12,
          AppTheme.s8,
          AppTheme.s8,
          AppTheme.s8,
        ),
        decoration: BoxDecoration(
          color: AppPalette.panelAlt(scheme),
          borderRadius: BorderRadius.circular(AppTheme.rMd),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.original,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.arrow_forward,
                        size: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: AppTheme.s6),
                      Expanded(
                        child: Text(
                          '${e.understood}  ->  ${e.corrected}',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.s4),
                  Wrap(
                    spacing: AppTheme.s6,
                    runSpacing: AppTheme.s4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AppTag(label: '${e.count}x', tone: AppTone.warning),
                      AppTag(label: e.source, tone: AppTone.neutral),
                      if (e.slot != 'free')
                        AppTag(label: e.slot, tone: AppTone.info, mono: true),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppTheme.s8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(
                  onPressed: _misparseBusy ? null : () => _teachMisparse(e),
                  child: const LocalizedLabel('Teach', 'تعليم'),
                ),
                const SizedBox(width: AppTheme.s4),
                TextButton(
                  onPressed: _misparseBusy ? null : () => _dismissMisparse(e),
                  child: const LocalizedLabel('Dismiss', 'تجاهل'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Teach one proposed correction. This is the only way a misparse lesson
  /// becomes a lesson: the row is marked taught, the fix enters the live
  /// phrasing index, and the phrasing list is re-read so the new lesson is
  /// visible under the very row it came from.
  Future<void> _teachMisparse(MisparseEntry e) async {
    final mem = context.read<MemoryService>();
    setState(() => _misparseBusy = true);
    try {
      final ok = await mem.teachMisparse(e.key, e.corrected);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok ? 'Taught: ${e.corrected}' : 'Could not teach this correction',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _misparseBusy = false);
    }
    await _refreshMisparse();
    await _refresh();
  }

  /// Reject one proposed correction. It stays in the ledger - the rate still
  /// counts it as a fix you had to make - but it never reaches the parser.
  Future<void> _dismissMisparse(MisparseEntry e) async {
    final mem = context.read<MemoryService>();
    setState(() => _misparseBusy = true);
    try {
      await mem.dismissMisparse(e.key, e.corrected);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: LocalizedLabel(
            'Dismissed - counted, never taught',
            'تم التجاهل والتسجيل دون تعلّم',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _misparseBusy = false);
    }
    await _refreshMisparse();
  }

  // --- learning ------------------------------------------------------------

  /// Answers the app learned from keyed-model replies and replays offline.
  /// Review is the point: a wrong lesson is dropped here and the offline
  /// assistant stops giving it immediately.
  Widget _learnedAnswersTab() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _coveragePanel(theme),
        _openQuestionsPanel(theme),
        _knowledgePacksPanel(theme),
        _conceptsPanel(theme),
        AppPanel(
          icon: Icons.lightbulb_outline,
          title: 'Learned answers',
          subtitle:
              'Generated answers and web lookups are kept as drafts for review, '
              'not reused as facts. Repetition does not verify an answer. '
              'Notes you deliberately teach are labeled when recalled.',
          children: [
            if (_learnedAnswers.isEmpty)
              LocalizedLabel(
                'No saved notes or drafts yet.',
                'لا توجد ملاحظات أو مسودات محفوظة.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (final a in _learnedAnswers)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s8),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.s12,
                      AppTheme.s8,
                      AppTheme.s4,
                      AppTheme.s8,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.panelAlt(theme.colorScheme),
                      borderRadius: BorderRadius.circular(AppTheme.rMd),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      (a['question'] ?? '').toString(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall,
                                    ),
                                  ),
                                  const SizedBox(width: AppTheme.s8),
                                  Text(
                                    '${a['seenCount'] ?? 1}x'
                                    '${a['source'] == 'you taught me' ? ' · saved note' : ' · draft'}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: a['source'] == 'you taught me'
                                          ? AppPalette.success(
                                              theme.colorScheme,
                                            )
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                (a['answer'] ?? '').toString(),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: localizedCopy(
                            context,
                            'Forget this answer',
                            'نسيان هذه الإجابة',
                          ),
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => _forgetLearnedAnswer(
                            (a['id'] as num?)?.toInt() ?? 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ],
    );
  }

  /// The honest count of what this device can answer offline, taken from the
  /// same stores the panels below show. It is a view, not a score: waiting
  /// questions are work the learning queue can pick up, not failures.
  Widget _coveragePanel(ThemeData theme) {
    final coverage = KnowledgeCoverage(
      exactAnswers: _learnedAnswers.length,
      concepts: _concepts.length,
      verifiedConcepts: _concepts.where((c) => c.verified).length,
      waiting: _openQuestions.length,
    );
    return AppPanel(
      icon: Icons.donut_small_outlined,
      title: 'Coverage',
      subtitle:
          'Built-in coverage and saved review material. Nothing leaves the device.',
      children: [
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            _coverageTile(
              theme,
              'Concepts',
              '${coverage.concepts}',
              coverage.concepts == 0
                  ? 'none yet'
                  : '${coverage.verifiedPercent}% saved notes',
            ),
            _coverageTile(
              theme,
              'Notes and drafts',
              '${coverage.exactAnswers}',
              'only explicit notes can be recalled',
            ),
            _coverageTile(
              theme,
              'Waiting',
              '${coverage.waiting}',
              'in the learning queue',
            ),
          ],
        ),
        const SizedBox(height: AppTheme.s8),
        Text(
          coverage.summaryLine,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _coverageTile(
    ThemeData theme,
    String label,
    String value,
    String note,
  ) {
    return Container(
      width: 156,
      padding: const EdgeInsets.all(AppTheme.s12),
      decoration: BoxDecoration(
        color: AppPalette.panelAlt(theme.colorScheme),
        borderRadius: BorderRadius.circular(AppTheme.rMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(uiCopy(context, label), style: theme.textTheme.labelMedium),
          const SizedBox(height: 2),
          Text(
            note,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// The concepts panel: what was learned, organized by the THING the
  /// knowledge is about. Searchable, inspectable (source + verification
  /// status on every row), correctable, and clearable - the knowledge
  /// library stays the user's, never a black box.
  Widget _conceptsPanel(ThemeData theme) {
    final query = _conceptQuery.trim().toLowerCase();
    final shown = query.isEmpty
        ? _concepts
        : _concepts
              .where(
                (c) =>
                    c.displayName.toLowerCase().contains(query) ||
                    c.concept.toLowerCase().contains(query) ||
                    c.answer.toLowerCase().contains(query),
              )
              .toList();
    return AppPanel(
      icon: Icons.category_outlined,
      title: 'Concepts',
      subtitle:
          'What the app learned, organized by topic: a differently-worded '
          'question reaches the same knowledge offline. Tap a row to correct '
          'it; the source and verification status are shown on every entry. '
          'On this device only.',
      children: [
        if (_concepts.length > 3)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTheme.s8),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search, size: 20),
                hint: LocalizedLabel('Search concepts', 'البحث في المفاهيم'),
                isDense: true,
              ),
              onChanged: (v) => setStateSafe(() => _conceptQuery = v),
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton.icon(
                onPressed: _addConcept,
                icon: const Icon(Icons.add, size: 18),
                label: const LocalizedLabel('Add your own', 'أضف ما تريد'),
              ),
              if (_concepts.isNotEmpty)
                TextButton.icon(
                  onPressed: _clearConcepts,
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: const LocalizedLabel(
                    'Clear all concepts',
                    'مسح جميع المفاهيم',
                  ),
                ),
            ],
          ),
        ),
        if (shown.isEmpty)
          Text(
            _concepts.isEmpty
                ? 'Nothing learned yet. Ask a question while your API key is '
                      'active and what the model explains is kept here, '
                      'organized by topic as unverified drafts for review.'
                : 'No concept matches "$_conceptQuery".',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (final c in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.s8),
              child: Container(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.s12,
                  AppTheme.s8,
                  AppTheme.s4,
                  AppTheme.s8,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.panelAlt(theme.colorScheme),
                  borderRadius: BorderRadius.circular(AppTheme.rMd),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  c.displayName,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                              const SizedBox(width: AppTheme.s8),
                              Text(
                                '${c.status == 'conflict'
                                    ? 'conflict'
                                    : c.origin == 'user'
                                    ? 'saved note'
                                    : 'draft'}'
                                '${c.seenCount > 1 ? ' · ${c.seenCount}x' : ''}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: c.verified
                                      ? AppPalette.success(theme.colorScheme)
                                      : c.status == 'conflict'
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            c.answer,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            c.origin == 'user'
                                ? 'You · on this device'
                                : 'Learned from '
                                      '${c.source.isEmpty ? 'your AI provider' : c.source}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: localizedCopy(
                        context,
                        'Correct this entry',
                        'تصحيح هذا الإدخال',
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () => _editConcept(c),
                    ),
                    IconButton(
                      tooltip: localizedCopy(
                        context,
                        'Forget this concept',
                        'نسيان هذا المفهوم',
                      ),
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => _forgetConcept(c.id),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  /// The questions the assistant has not answered yet, most recently asked
  /// first. This is the learning queue, not a coverage report: the hit count
  /// is how often it came up, and the answer the user teaches here becomes
  /// offline knowledge for the exact question and for paraphrases of it.
  /// Nothing here ever leaves the device.
  Widget _openQuestionsPanel(ThemeData theme) {
    final allowsCloud = context.watch<SettingsService?>()?.allowsCloud ?? false;
    final hasLookups = _openQuestions.any(
      (q) => NetworkingLookupService.canLookUp(q.question),
    );
    return AppPanel(
      icon: Icons.school_outlined,
      title: 'Learning queue',
      subtitle:
          'Questions the assistant has not answered yet. The count is how '
          'often it came up - the top of this list is worth teaching first. '
          'An answer you add here works offline from then on. On this '
          'device only.',
      children: [
        if (_openQuestions.isEmpty)
          LocalizedLabel(
            'Nothing waiting. Questions the assistant cannot answer land here so they can be taught in one place.',
            'لا توجد أسئلة معلّقة. تظهر هنا الأسئلة التي يعجز المساعد عن إجابتها لتعلّمه من مكان واحد.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else ...[
          if (_queueBusy)
            const Padding(
              padding: EdgeInsets.only(bottom: AppTheme.s8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          for (final q in _openQuestions)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.s8),
              child: Container(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.s12,
                  AppTheme.s8,
                  AppTheme.s6,
                  AppTheme.s8,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.panelAlt(theme.colorScheme),
                  borderRadius: BorderRadius.circular(AppTheme.rMd),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            q.question,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: AppTheme.s8),
                        Text(
                          '${q.hits}x',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTheme.s4),
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: _queueBusy
                              ? null
                              : () => _teachOpenQuestion(q.question),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const LocalizedLabel(
                            'Answer this',
                            'أجب عن هذا',
                          ),
                        ),
                        if (allowsCloud &&
                            NetworkingLookupService.canLookUp(q.question))
                          TextButton.icon(
                            onPressed: _queueBusy
                                ? null
                                : () => _lookupSingleOpenQuestion(q.question),
                            icon: const Icon(Icons.travel_explore, size: 16),
                            label: const LocalizedLabel('Look up', 'بحث'),
                          ),
                        const Spacer(),
                        IconButton(
                          tooltip: localizedCopy(
                            context,
                            'Dismiss this question',
                            'تجاهل السؤال',
                          ),
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: _queueBusy
                              ? null
                              : () => _dismissOpenQuestion(q.question),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AppTheme.s6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (allowsCloud && hasLookups) ...[
                FilledButton.tonalIcon(
                  onPressed: _queueBusy ? null : _resolveOpenQuestionQueue,
                  icon: const Icon(Icons.auto_fix_high, size: 18),
                  label: const LocalizedLabel(
                    'Resolve queue',
                    'معالجة قائمة الانتظار',
                  ),
                ),
                const SizedBox(width: AppTheme.s8),
              ],
              TextButton.icon(
                onPressed: _queueBusy
                    ? null
                    : () async {
                        final mem = context.read<MemoryService>();
                        await mem.clearOpenQuestions();
                        await _refresh();
                      },
                icon: const Icon(Icons.clear_all, size: 18),
                label: const LocalizedLabel(
                  'Clear the queue',
                  'مسح قائمة الانتظار',
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _knowledgePacksPanel(ThemeData theme) {
    return AppPanel(
      icon: Icons.inventory_2_outlined,
      title: 'Knowledge packs',
      subtitle:
          'Share or back up learned answers, concepts, and phrasings as a '
          'redacted, checksummed `.nbpack.json` file. Confirmed local entries '
          'are never overwritten on import.',
      children: [
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            OutlinedButton.icon(
              onPressed: _packBusy ? null : _exportKnowledgePack,
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              label: const LocalizedLabel('Export pack', 'تصدير الحزمة'),
            ),
            FilledButton.tonalIcon(
              onPressed: _packBusy ? null : _importKnowledgePack,
              icon: const Icon(Icons.download_for_offline_outlined, size: 18),
              label: const LocalizedLabel('Import pack', 'استيراد الحزمة'),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _lookupSingleOpenQuestion(String question) async {
    if (_queueBusy) return;
    final mem = context.read<MemoryService>();
    final settings = context.read<SettingsService?>();
    if (!(settings?.allowsCloud ?? false)) return;
    setState(() => _queueBusy = true);
    try {
      final res = await NetworkingLookupService.lookup(question: question);
      if (!mounted) return;
      if (res == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: LocalizedLabel(
              'No usable networking reference found for that item.',
              'لم يُعثر على مرجع شبكات مناسب لهذا العنصر.',
            ),
          ),
        );
      } else {
        await mem.saveLookupAnswer(
          question: question,
          topic: res.title,
          answer: res.text,
          source: res.sourceLabel,
          sourceUrl: res.sourceUrl,
        );
        await _refresh();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: LocalizedLabel.message(
              'Saved for review from {0}.',
              'حُفظ للمراجعة من {0}.',
              ['${res.sourceLabel}'],
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _queueBusy = false);
    }
  }

  Future<void> _resolveOpenQuestionQueue() async {
    if (_queueBusy) return;
    final mem = context.read<MemoryService>();
    final settings = context.read<SettingsService?>();
    if (!(settings?.allowsCloud ?? false)) return;
    final targets = _openQuestions
        .map((q) => q.question)
        .where(NetworkingLookupService.canLookUp)
        .take(10)
        .toList();
    if (targets.isEmpty) return;
    setState(() => _queueBusy = true);
    var resolved = 0;
    try {
      for (final q in targets) {
        if (!mounted) break;
        try {
          final res = await NetworkingLookupService.lookup(question: q);
          if (res != null) {
            await mem.saveLookupAnswer(
              question: q,
              topic: res.title,
              answer: res.text,
              source: res.sourceLabel,
              sourceUrl: res.sourceUrl,
            );
            resolved++;
          }
        } catch (_) {}
      }
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Resolved {0} of {1} questions.',
            'تم حل {0} من أصل {1} سؤالًا.',
            ['$resolved', '${targets.length}'],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _queueBusy = false);
    }
  }

  Future<void> _exportKnowledgePack() async {
    if (_packBusy) return;
    final mem = context.read<MemoryService>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _packBusy = true);
    try {
      final contents = await KnowledgePackService.exportPack(mem);
      final uri = await FileDialogs.instance.saveFile(
        dialogTitle: 'Export NetBuilder knowledge pack',
        fileName: 'netbuilder_knowledge.nbpack.json',
        bytes: Uint8List.fromList(utf8.encode(contents)),
        mimeType: 'application/json',
      );
      final path = fileDialogPath(uri);
      if (path == null) return;
      messenger?.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Knowledge pack exported to {0}',
            'صُدّرت حزمة المعرفة إلى {0}',
            ['$path'],
          ),
        ),
      );
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Knowledge pack export failed: {0}',
            'تعذّر تصدير حزمة المعرفة — {0}',
            ['$e'],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _packBusy = false);
    }
  }

  Future<void> _importKnowledgePack() async {
    if (_packBusy) return;
    final mem = context.read<MemoryService>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final picked = await FileDialogs.instance.pickFile(
      dialogTitle: 'Import NetBuilder knowledge pack',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (picked == null) return;
    setState(() => _packBusy = true);
    try {
      final raw = utf8.decode(await picked.readBytes());
      final summary = await KnowledgePackService.importPack(mem, raw);
      await _refresh();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${summary.importedConcepts} concepts, '
            '${summary.importedAnswers} answers, '
            '${summary.importedPhrasings} phrasings '
            '(${summary.skippedConflicts} kept/skipped).',
          ),
        ),
      );
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Knowledge pack import failed: {0}',
            'تعذّر استيراد حزمة المعرفة — {0}',
            ['$e'],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _packBusy = false);
    }
  }

  /// The default topic for a queued question: the question with its own
  /// question scaffolding stripped, so "what is vxlan flooding?" files under
  /// "vxlan flooding" and a paraphrased ask still overlaps. The user can
  /// edit it before saving.
  static String _topicFromQuestion(String question) {
    var t = question.trim().replaceAll(RegExp(r'[?.!؟]+$'), '').trim();
    for (final prefix in const [
      "what's",
      'what is',
      'what are',
      'whats',
      'what',
      'how do i',
      'how can i',
      'how does',
      'how to',
      'how',
      'why does',
      'why is',
      'why',
      'when should i',
      'when do i',
      'when',
      'where is',
      'which',
      'who',
      'explain',
      'tell me about',
      'describe',
    ]) {
      final re = RegExp(
        '^${RegExp.escape(prefix)}\\b\\s*',
        caseSensitive: false,
      );
      if (re.hasMatch(t)) {
        t = t.replaceFirst(re, '').trim();
        break;
      }
    }
    return t.isEmpty ? question.trim() : t;
  }

  /// Teach one queued question. The answer is written to both offline tiers
  /// by [MemoryService.teachOpenQuestion]: an exact replay for this wording
  /// and concept knowledge for paraphrases. The row leaves the queue.
  Future<void> _teachOpenQuestion(String question) async {
    final topicCtl = TextEditingController(text: _topicFromQuestion(question));
    final answerCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const LocalizedLabel('Teach this answer', 'تعليم هذه الإجابة'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                question,
                style: const TextStyle(fontStyle: FontStyle.italic),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: topicCtl,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Topic', 'الموضوع'),
                  helper: LocalizedLabel(
                    'A differently-worded question finds this too',
                    'يمكن إيجاد الإجابة بصياغة مختلفة للسؤال',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: answerCtl,
                maxLines: 8,
                autofocus: true,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Answer', 'الإجابة'),
                  hint: LocalizedLabel(
                    'What the app should answer with, offline',
                    'الإجابة المطلوبة دون اتصال',
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const LocalizedLabel('Save', 'حفظ'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (answerCtl.text.trim().isEmpty) return;
    final mem = context.read<MemoryService>();
    await mem.teachOpenQuestion(
      question: question,
      topic: topicCtl.text,
      answer: answerCtl.text,
    );
    if (!mounted) return;
    await _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: LocalizedLabel(
          'Saved - this question answers offline now',
          'تم الحفظ ويمكن الإجابة دون اتصال',
        ),
      ),
    );
  }

  Future<void> _dismissOpenQuestion(String question) async {
    final mem = context.read<MemoryService>();
    await mem.dismissOpenQuestion(question);
    if (!mounted) return;
    await _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: LocalizedLabel('Question dismissed', 'تم تجاهل السؤال'),
      ),
    );
  }

  // --- environment ---------------------------------------------------------

  /// The remembered environment: what the advisor knows about the user's
  /// site, learned automatically from stated facts ("this is for the
  /// office, 40 users") and editable here. One profile, not a history -
  /// the newest merge wins, so this screen is where "it remembered wrong"
  /// gets fixed.
  Widget _environmentTab(MemoryService mem) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final p = _envProfile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPanel(
          icon: Icons.home_work_outlined,
          title: 'Environment',
          subtitle:
              'What the advisor remembers about your site. Facts you state '
              'in chat ("this is for the office, 40 users", "I\'m a '
              'beginner") are learned automatically while Learn '
              'automatically is on; anything you edit here is the '
              'authority until you change it.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (p == null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s12),
                  child: LocalizedLabel(
                    'Nothing learned yet. The advisor currently derives everything from each message, exactly as it always has.',
                    'لم يُحفظ شيء بعد. يستنتج المستشار توصياته من كل رسالة.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s12),
                  child: LocalizedLabel.message(
                    'Remembered now: {0}',
                    'حُفظ في الذاكرة — {0}',
                    ['${p.summaryLine.isEmpty ? '(empty)' : p.summaryLine}'],
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (p.updatedAt.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppTheme.s12),
                    child: Text(
                      'Last changed ${p.updatedAt}'
                      '${p.source.isNotEmpty ? ' - ${p.source}' : ''}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
              DropdownButtonFormField<String>(
                key: const ValueKey('env-venue'),
                initialValue: _envVenue,
                decoration: const InputDecoration(
                  label: LocalizedLabel(
                    'Where the network lives',
                    'موقع الشبكة',
                  ),
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: '',
                    child: LocalizedLabel('(not set)', 'غير محدد'),
                  ),
                  DropdownMenuItem(
                    value: 'home',
                    child: LocalizedLabel('Home', 'منزل'),
                  ),
                  DropdownMenuItem(
                    value: 'office',
                    child: LocalizedLabel('Office', 'مكتب'),
                  ),
                  DropdownMenuItem(
                    value: 'school',
                    child: LocalizedLabel(
                      'School / campus',
                      'مدرسة أو حرم جامعي',
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'clinic',
                    child: LocalizedLabel(
                      'Clinic / hospital',
                      'عيادة أو مستشفى',
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'hospitality',
                    child: LocalizedLabel(
                      'Cafe / hotel / shop',
                      'مقهى أو فندق أو متجر',
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'industrial',
                    child: LocalizedLabel(
                      'Industrial / warehouse',
                      'مصنع أو مستودع',
                    ),
                  ),
                ],
                onChanged: (v) => setStateSafe(() => _envVenue = v ?? ''),
              ),
              const SizedBox(height: AppTheme.s12),
              TextField(
                key: const ValueKey('env-scale'),
                controller: _envScaleCtl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  label: LocalizedLabel(
                    'How many people or devices it serves',
                    'عدد الأشخاص أو الأجهزة المستفيدة',
                  ),
                  border: OutlineInputBorder(),
                  hint: LocalizedLabel('e.g. 40', 'مثل 40'),
                ),
              ),
              const SizedBox(height: AppTheme.s12),
              DropdownButtonFormField<String>(
                key: const ValueKey('env-skill'),
                initialValue: _envSkill,
                decoration: const InputDecoration(
                  label: LocalizedLabel(
                    'Networking experience',
                    'الخبرة في الشبكات',
                  ),
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: '',
                    child: LocalizedLabel('(not set)', 'غير محدد'),
                  ),
                  DropdownMenuItem(
                    value: 'beginner',
                    child: LocalizedLabel('Beginner', 'مبتدئ'),
                  ),
                  DropdownMenuItem(
                    value: 'intermediate',
                    child: LocalizedLabel('Intermediate', 'متوسط'),
                  ),
                  DropdownMenuItem(
                    value: 'advanced',
                    child: LocalizedLabel('Advanced', 'متقدم'),
                  ),
                ],
                onChanged: (v) => setStateSafe(() => _envSkill = v ?? ''),
              ),
              const SizedBox(height: AppTheme.s8),
              SwitchListTile(
                key: const ValueKey('env-budget'),
                contentPadding: EdgeInsets.zero,
                title: const LocalizedLabel(
                  'Budget-conscious',
                  'ميزانية محدودة',
                ),
                subtitle: const LocalizedLabel(
                  'Advice then prefers the affordable option first',
                  'تُعطى الأولوية للخيار الأقل تكلفة',
                ),
                value: _envBudget,
                onChanged: (v) => setStateSafe(() => _envBudget = v),
              ),
              const SizedBox(height: AppTheme.s8),
              Row(
                children: [
                  FilledButton(
                    key: const ValueKey('env-save'),
                    onPressed: _saveEnvironment,
                    child: const LocalizedLabel('Save', 'حفظ'),
                  ),
                  const SizedBox(width: AppTheme.s12),
                  if (_envProfile != null)
                    TextButton(
                      onPressed: _forgetEnvironment,
                      child: const LocalizedLabel(
                        'Forget environment',
                        'نسيان البيئة',
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Mine the local diagnostics log for repeated fuzzy spelling fixes.
  /// The same ranking `tool/fuzzy_hit_report.py` prints offline; in-app so
  /// a tester can review and copy the safe entries without exporting logs.
  Future<void> _refreshFuzzy() async {
    try {
      final text = await AppDiagnostics.instance.exportText();
      final report = parseFuzzyHits(text);
      if (mounted) {
        setState(() {
          _fuzzyReport = report;
          _fuzzyLoaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _fuzzyLoaded = true);
    }
  }

  Widget _fuzzyPanel() {
    final report = _fuzzyReport;
    return AppPanel(
      icon: Icons.spellcheck_outlined,
      title: 'Spelling corrections mined from this device',
      subtitle:
          'Repeated fuzzy fixes in the local diagnostics log. Consistent '
          'ones (over 80%) are safe typo-table entries; mixed ones need a '
          'human look before anyone freezes a guess.',
      children: [
        if (!_fuzzyLoaded)
          const LocalizedLabel(
            'Mining the local diagnostics log...',
            'جارٍ تحليل سجل التشخيص المحلي…',
          )
        else if (report.candidates.isEmpty)
          Text(
            'No repeated fuzzy corrections yet '
            '(${report.turns} turns mined).',
          )
        else ...[
          for (final c in report.candidates)
            AppRowTile(
              dense: true,
              icon: Icons.spellcheck_outlined,
              title: '${c.from} -> ${c.to}',
              subtitle:
                  '${c.count} sightings in ${c.turns} turns · '
                  '${(c.consistency * 100).round()}% consistent',
              badges: [
                AppTag(
                  label: c.safeToAdd ? 'safe to add' : 'review',
                  tone: c.safeToAdd ? AppTone.success : AppTone.warning,
                ),
              ],
            ),
          if (report.safe.isNotEmpty) ...[
            const SizedBox(height: AppTheme.s8),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: report.dartSnippet),
                );
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: LocalizedLabel.message(
                      'Copied {0} safe typo entries',
                      'نُسخت {0} تصحيحات إملائية آمنة',
                      ['${report.safe.length}'],
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.copy_all_outlined, size: 18),
              label: const LocalizedLabel(
                'Copy Dart snippet',
                'نسخ مقتطف Dart',
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _learningTab() {
    final theme = Theme.of(context);
    final kinds = (_stats?['kinds'] as Map? ?? {}).map(
      (k, v) => MapEntry(k.toString(), v as Map),
    );
    final kindLine = kinds.isEmpty
        ? 'no journal data yet - run the autopilot once'
        : kinds.entries.map((e) => '${e.key}=${e.value['count']}').join(', ');
    final live =
        (_learningMemory?['learning'] as Map?)?.map(
          (k, v) => MapEntry(k.toString(), v),
        ) ??
        <String, dynamic>{};
    final persistent =
        (live['persistent'] as Map?)?.map(
          (k, v) => MapEntry(k.toString(), v),
        ) ??
        <String, dynamic>{};
    final liveSession = live['session']?.toString() ?? 'not connected';
    final liveEvents = live['events']?.toString() ?? '0';
    final banned = live['bannedCandidates']?.toString() ?? '0';
    final trusted = persistent['trusted']?.toString() ?? '0';
    final quarantined = persistent['quarantined']?.toString() ?? '0';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppMetricGrid(
          metrics: [
            AppMetric(
              label: 'Session',
              value: liveSession,
              icon: Icons.memory,
              tone: liveSession == 'not connected'
                  ? AppTone.warning
                  : AppTone.success,
            ),
            AppMetric(
              label: 'Learning events',
              value: liveEvents,
              icon: Icons.bolt_outlined,
              tone: AppTone.info,
            ),
            AppMetric(
              label: 'Blocked now',
              value: banned,
              icon: Icons.block_outlined,
              tone: AppTone.warning,
              hint: 'failed candidates',
            ),
            AppMetric(
              label: 'Trusted',
              value: trusted,
              icon: Icons.verified_outlined,
              tone: AppTone.success,
            ),
            AppMetric(
              label: 'Quarantined',
              value: quarantined,
              icon: Icons.gavel_outlined,
              tone: quarantined == '0' ? AppTone.neutral : AppTone.danger,
              hint: 'after repeated failure',
            ),
          ],
        ),
        const SizedBox(height: AppTheme.s12),
        AppPanel(
          icon: Icons.psychology_outlined,
          title: 'Autopilot learning (failure journal)',
          subtitle: 'Cross-run problem stats: $kindLine',
          children: [
            LocalizedLabel(
              'This memory is automatic; no save/approve click is needed.',
              'تُحفظ هذه الذاكرة تلقائيًا دون الحاجة إلى حفظ أو موافقة.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppPalette.success(theme.colorScheme),
              ),
            ),
            if (_autoSaved > 0) ...[
              const SizedBox(height: AppTheme.s6),
              AppBanner(
                tone: AppTone.success,
                dense: true,
                message:
                    'RECORDED: ${HumanLanguage.count(_autoSaved, 'recurring pattern')} '
                    'filed below '
                    'for review - they do not change plans until you teach a '
                    'rule that says so.',
              ),
            ],
            const SizedBox(height: AppTheme.s8),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _learnLoading ? null : () => _refreshLearning(),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const LocalizedLabel(
                    'Refresh learning',
                    'تحديث التعلم',
                  ),
                ),
                const SizedBox(width: AppTheme.s8),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      await AutopilotService.of(context).eventsClear();
                    } catch (_) {}
                    await _refreshLearning();
                  },
                  icon: const Icon(Icons.clear_all, size: 18),
                  label: const LocalizedLabel('Clear journal', 'مسح السجل'),
                ),
              ],
            ),
          ],
        ),
        // TEACHING-LOOP CORRECTIONS: stale ones are taught fixes that
        // stopped verifying; rejected ones a teach run disproved. Both are
        // reported here instead of failing silently.
        CorrectionsCard(
          snapshot: _corrections,
          onRefresh: _correctionsBusy ? null : () => _refreshCorrections(),
          onRevert: _revertCorrection,
        ),
        if (_correctionsBusy && _corrections.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTheme.s8),
            child: LocalizedLabel(
              'Reading corrections from the sidecar...',
              'جارٍ قراءة التصحيحات من الخدمة المساعدة…',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (_correctionsNote != null)
          AppBanner(
            tone: AppTone.danger,
            dense: true,
            message: _correctionsNote!,
          ),
        _fuzzyPanel(),
        for (final s in _suggestions)
          AppBanner(
            tone: AppTone.warning,
            title: s,
            message: 'Recorded for review - not applied to plans',
          ),
        if (_experiences.isNotEmpty)
          AppPanel(
            icon: Icons.school_outlined,
            title: 'Structured experiences (${_experiences.length})',
            children: [
              for (final x in _experiences.take(6))
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s4),
                  child: Text(
                    '${x['device'] ?? ''}  ·  ${x['kind'] ?? ''}  ·  '
                    '${x['result'] ?? ''}: ${x['detail'] ?? ''}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        if (_events.isNotEmpty)
          AppPanel(
            icon: Icons.event_note_outlined,
            title: 'Recent events (newest first)',
            actions: [
              AppTag(label: '${_events.length}', tone: AppTone.neutral),
            ],
            child: AppCodeBlock(
              text: _events
                  .take(10)
                  .map(
                    (e) =>
                        '${e['ts'] ?? ''} [${e['kind']}] ${e['detail'] ?? ''}'
                        ' ${(e['recovered'] == true)
                            ? "(recovered)"
                            : (e['recovered'] == false)
                            ? "(UNRECOVERED)"
                            : ""}',
                  )
                  .join('\n'),
              title: 'failure journal',
              maxHeight: 240,
              compact: true,
            ),
          ),
      ],
    );
  }

  // --- attempts ------------------------------------------------------------

  Widget _attemptsTab() {
    final theme = Theme.of(context);
    return AppPanel(
      icon: Icons.history_toggle_off,
      title: 'Recent build attempts',
      subtitle: 'What each run actually did, including the failures.',
      children: [
        if (_attempts.isEmpty)
          LocalizedLabel(
            'No attempts recorded yet.',
            'لا توجد محاولات مسجلة بعد.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (final a in _attempts)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.s6),
              child: AppRowTile(
                icon: a.status == 'verified'
                    ? Icons.verified_outlined
                    : a.status == 'failed'
                    ? Icons.error_outline
                    : Icons.pending_actions,
                tone: a.status == 'verified'
                    ? AppTone.success
                    : a.status == 'failed'
                    ? AppTone.danger
                    : AppTone.neutral,
                title: '${a.projectName}  ·  ${a.status}',
                subtitle:
                    '${a.failureKind ?? 'no failure recorded'}'
                    '${a.correction == null ? '' : '  ·  correction saved'}',
                badges: [
                  if (a.correction != null)
                    const AppTag(label: 'corrected', tone: AppTone.warning),
                ],
              ),
            ),
      ],
    );
  }

  // --- tools ---------------------------------------------------------------

  Widget _toolsTab() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPanel(
          icon: Icons.backup_outlined,
          title: 'Memory backup',
          subtitle:
              'Export or restore local networks, chats, rules, and preferences. '
              'Passwords, keys, and the separate Packet Tracer journal are excluded.',
          children: [
            if (_backupStage case final stage?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(liveRegion: true, child: Text(stage)),
                    const LinearProgressIndicator(),
                  ],
                ),
              ),
            Wrap(
              spacing: AppTheme.s8,
              runSpacing: AppTheme.s8,
              children: [
                FilledButton.icon(
                  onPressed: _backupBusy ? null : _exportMemoryBackup,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: Text(_backupBusy ? 'Working...' : 'Export backup'),
                ),
                OutlinedButton.icon(
                  onPressed: _backupBusy ? null : _exportEncryptedMemoryBackup,
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: const LocalizedLabel(
                    'Export encrypted backup',
                    'تصدير نسخة احتياطية مشفرة',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _backupBusy ? null : _restoreMemoryBackup,
                  icon: const Icon(Icons.restore_outlined, size: 18),
                  label: const LocalizedLabel(
                    'Restore backup',
                    'استعادة نسخة احتياطية',
                  ),
                ),
                if (_restoreGuardAvailable)
                  TextButton.icon(
                    onPressed: _backupBusy ? null : _undoLastRestore,
                    icon: const Icon(Icons.undo, size: 18),
                    label: const LocalizedLabel(
                      'Undo last restore',
                      'التراجع عن آخر استعادة',
                    ),
                  ),
              ],
            ),
          ],
        ),
        AppPanel(
          icon: Icons.archive_outlined,
          title: 'Tester diagnostics',
          subtitle:
              'Creates a local redacted archive you can send to me. It '
              'excludes API keys, passwords, raw configurations, and .pkt '
              'files by default.',
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LocalizedLabel(
                        'Include screenshots',
                        'تضمين لقطات الشاشة',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      LocalizedLabel(
                        'Screenshots may contain visible names or addresses.',
                        'قد تظهر أسماء أو عناوين في اللقطات.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _includeScreenshots,
                  onChanged: _diagnosticsBusy
                      ? null
                      : (value) => setState(() => _includeScreenshots = value),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.s8),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: _diagnosticsBusy ? null : _exportDiagnostics,
                  icon: const Icon(Icons.archive_outlined, size: 18),
                  label: Text(
                    _diagnosticsBusy
                        ? 'Creating archive...'
                        : 'Export diagnostics',
                  ),
                ),
              ],
            ),
            if (_diagnosticsPath != null) ...[
              const SizedBox(height: AppTheme.s8),
              SelectableText(
                'Created: $_diagnosticsPath',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: AppTheme.monoFont,
                ),
              ),
            ],
          ],
        ),
        AppPanel(
          icon: Icons.dangerous_outlined,
          title: 'Clear all memory',
          tone: AppTone.danger,
          subtitle:
              'Deletes every learned rule, phrasing, preference and the '
              'attempt history from this device. It cannot be undone.',
          children: [
            OutlinedButton.icon(
              onPressed: () => _confirmClearAll(context.read<MemoryService>()),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const LocalizedLabel(
                'Clear all memory',
                'مسح الذاكرة بالكامل',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _confirmClearAll(MemoryService mem) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const LocalizedLabel(
          'Clear all local memory?',
          'مسح كل الذاكرة المحلية؟',
        ),
        content: const LocalizedLabel(
          'Every learned rule, phrasing and preference on this device is deleted. Saved networks are not affected.',
          'ستُحذف جميع القواعد والصياغات والتفضيلات المكتسبة على الجهاز. لن تتأثر الشبكات المحفوظة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const LocalizedLabel('Clear', 'مسح'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await mem.clearAll();
      await _refresh();
    }
  }
}
